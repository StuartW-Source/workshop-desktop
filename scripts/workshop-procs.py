#!/usr/bin/env python3
"""What is using the PC: your busiest apps by CPU, memory or GPU, for the system cards.

    workshop-procs top cpu|ram|gpu [N]     JSON: [{name, value, text, pids}], busiest first
    workshop-procs end <name> [--force]    ask an app to quit (SIGTERM; --force: SIGKILL)

Each app is all of its processes together (a browser's dozens of helpers count as one), named
after its program. CPU and GPU are measured over about half a second; memory is what the app holds
(resident, not shared); GPU comes from the kernel's per-process DRM counters (AMD and Intel) and
shows only for apps that use the GPU. Only your own processes are listed, and `end` will not touch
the desktop itself (Plasma, KWin, the session, audio) or itself.
"""
import json
import os
import re
import signal
import sys
import time
from pathlib import Path

UID = os.getuid()
PAGE = os.sysconf("SC_PAGE_SIZE")
HZ = os.sysconf("SC_CLK_TCK")
PROTECTED = {"plasmashell", "kwin_wayland", "kwin_wayland_wrapper", "kwin_x11", "systemd", "(sd-pam)", "dbus-daemon",
             "dbus-broker", "dbus-broker-launch", "pipewire", "pipewire-pulse", "wireplumber", "Xwayland",
             "kded6", "kglobalacceld", "kscreenlocker_greet", "ksmserver", "sddm", "plasma-login", "python3"}
# names that tell you nothing: a launcher for something else
WRAPPERS = {"python", "python3", "bash", "sh", "zsh", "fish", "node", "electron", "java", "wine", "wine64",
            "wine-preloader", "proton", "reaper", "pressure-vessel", "bwrap", "flatpak-spawn", "env"}


def app_name(pid):
    """A readable program name: the kernel's process name, unless that is a generic launcher
    (python3, electron, wine...), in which case what it was asked to run: python3 tool.py -> tool,
    electron --user-data-dir=~/.config/kando -> kando."""
    try:
        comm = Path(f"/proc/{pid}/comm").read_text().strip()
    except OSError:
        return ""
    if comm not in WRAPPERS:
        return comm
    try:
        argv = [x.decode(errors="replace") for x in Path(f"/proc/{pid}/cmdline").read_bytes().split(b"\0") if x]
    except OSError:
        return comm
    for x in argv[1:12]:
        if x.startswith("--user-data-dir=") or x.startswith("--app="):
            return os.path.basename(x.split("=", 1)[1].rstrip("/")) or comm
        if not x.startswith("-") and (x.endswith((".py", ".sh", ".exe", ".asar", ".js", ".jar")) or "/" in x):
            return re.sub(r"\.(py|sh|asar|js|jar|exe)$", "", os.path.basename(x.rstrip("/"))) or comm
    return comm


def own_pids():
    out = []
    for d in Path("/proc").iterdir():
        if d.name.isdigit():
            try:
                if d.stat().st_uid == UID:
                    out.append(int(d.name))
            except OSError:
                pass
    return out


def cpu_ticks(pid):
    try:
        f = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        return int(f[11]) + int(f[12])   # utime + stime
    except (OSError, IndexError, ValueError):
        return None


def resident(pid):
    try:
        f = Path(f"/proc/{pid}/statm").read_text().split()
        return max(0, int(f[1]) - int(f[2])) * PAGE   # resident minus shared
    except (OSError, IndexError, ValueError):
        return 0


def gpu_ns(pid):
    """(busy nanoseconds, VRAM bytes) from the process's DRM file descriptors (each client once)."""
    busy, vram, seen = 0, 0, set()
    try:
        fds = list(Path(f"/proc/{pid}/fdinfo").iterdir())
    except OSError:
        return 0, 0
    for fd in fds:
        try:
            text = fd.read_text()
        except OSError:
            continue
        if "drm-driver" not in text:
            continue
        cid = re.search(r"drm-client-id:\s*(\d+)", text)
        key = (cid.group(1) if cid else fd.name, re.search(r"drm-pdev:\s*(\S+)", text).group(1) if "drm-pdev" in text else "")
        if key in seen:
            continue
        seen.add(key)
        for m in re.finditer(r"drm-engine-(gfx|render|compute):\s*(\d+) ns", text):
            busy += int(m.group(2))
        m = re.search(r"drm-memory-vram:\s*(\d+) KiB", text)
        if m:
            vram += int(m.group(1)) * 1024
    return busy, vram


def human(b):
    for unit, size in (("GiB", 1 << 30), ("MiB", 1 << 20), ("KiB", 1 << 10)):
        if b >= size:
            return f"{b / size:.1f} {unit}" if unit == "GiB" else f"{b / size:.0f} {unit}"
    return f"{b} B"


def is_protected(name):
    return name in PROTECTED or name.startswith(("startplasma", "plasma", "kwin", "systemd", "pipewire", "wireplumber"))


def busiest(metric, n=5, window=0.5):
    pids = own_pids()
    first = {}
    if metric in ("cpu", "gpu"):
        for p in pids:
            first[p] = (cpu_ticks(p), gpu_ns(p)[0] if metric == "gpu" else 0)
    t0 = time.monotonic()
    if first:
        time.sleep(window)
    dt = max(time.monotonic() - t0, 0.001)
    apps = {}
    for p in pids:
        name = app_name(p)
        if not name:
            continue
        a = apps.setdefault(name, {"name": name, "pids": [], "value": 0.0, "vram": 0})
        a["pids"].append(p)
        if metric == "ram":
            a["value"] += resident(p)
        elif metric == "cpu":
            t1 = cpu_ticks(p)
            if t1 is not None and first.get(p, (None,))[0] is not None:
                a["value"] += (t1 - first[p][0]) / HZ / dt * 100
        else:
            busy, vram = gpu_ns(p)
            a["value"] += max(0, busy - first.get(p, (0, 0))[1]) / 1e9 / dt * 100
            a["vram"] += vram
    rows = []
    for a in sorted(apps.values(), key=lambda x: -x["value"]):
        if metric == "gpu" and a["value"] < 0.5 and a["vram"] < (50 << 20):
            continue
        if a["value"] <= 0 and metric != "ram":
            continue
        text = human(a["value"]) if metric == "ram" else f"{a['value']:.0f}%"
        if metric == "gpu" and a["vram"]:
            text += f" · {human(a['vram'])}"
        rows.append({"name": a["name"], "value": round(a["value"], 1), "text": text, "pids": a["pids"][:200],
                     "protected": is_protected(a["name"])})
        if len(rows) >= n:
            break
    return rows


def end(name, force=False):
    if name in PROTECTED or not name:
        sys.exit(f"{name or '?'}: not something to end from here")
    sent = 0
    for p in own_pids():
        if p != os.getpid() and app_name(p) == name:
            try:
                os.kill(p, signal.SIGKILL if force else signal.SIGTERM)
                sent += 1
            except OSError:
                pass
    if not sent:
        sys.exit(f"{name}: no such app running")
    print(f"asked {sent} process(es) of {name} to {'stop' if force else 'quit'}")


def main():
    a = sys.argv[1:]
    if len(a) >= 2 and a[0] == "top" and a[1] in ("cpu", "ram", "gpu"):
        try:
            n = max(1, min(12, int(a[2]))) if len(a) > 2 else 5
        except ValueError:
            sys.exit("N: a whole number")
        print(json.dumps(busiest(a[1], n)))
    elif len(a) >= 2 and a[0] == "end":
        end(a[1], "--force" in a)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
