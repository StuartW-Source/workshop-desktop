#!/usr/bin/env python3
"""What's using disk space, and what's waiting to update: for the warning lamps' card.

    workshop-storage.py storage    JSON: disks, and the space each clean-up would free
    workshop-storage.py disks      JSON: every mounted drive and its use (quick)
    workshop-storage.py effects    JSON: KWin effects that are on but not loading, and the rebuild command
    workshop-storage.py updates    JSON: pending updates (official repos, and AUR with paru/yay)

Nothing is changed here: each storage item carries the command that cleans it, which the card
runs in a terminal (so anything that needs your password asks there). Measuring takes a second
or two; it only runs when the card's page opens.
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()


def sh(*cmd, timeout=15):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def du(path, timeout=6):
    """Bytes under a path (0 if missing or too slow to measure)."""
    p = Path(path)
    if not p.exists():
        return 0
    out = sh("du", "-sb", "--one-file-system", str(p), timeout=timeout)
    try:
        return int(out.split()[0])
    except (IndexError, ValueError):
        return 0


FILESYSTEMS = {"btrfs", "ext4", "ext3", "xfs", "f2fs", "ntfs", "ntfs3", "fuseblk", "exfat", "vfat", "bcachefs", "zfs"}


def mounted(text):
    """[(mount point, removable)] from /proc/mounts: one per drive (device), at its shortest mount
    point (Btrfs subvolumes share one). Boot partitions are left out; USB sticks and the like
    (under /run/media or /media) are marked removable."""
    found = {}
    for line in text.splitlines():
        parts = line.split()
        if len(parts) < 3 or not parts[0].startswith("/dev/") or parts[2] not in FILESYSTEMS:
            continue
        mount = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), parts[1])   # "\040" = space
        if mount == "/boot" or mount.startswith(("/boot/", "/efi")):
            continue
        dev = parts[0]
        if dev not in found or len(mount) < len(found[dev]):
            found[dev] = mount
    return sorted(((m, m.startswith(("/run/media/", "/media/"))) for m in found.values()),
                  key=lambda x: (x[1], x[0] != "/", x[0]))


def disk_name(mount):
    return "System" if mount == "/" else mount.rstrip("/").rsplit("/", 1)[-1]


def disks():
    try:
        text = Path("/proc/mounts").read_text()
    except OSError:
        return []
    out = []
    for mount, removable in mounted(text):
        try:
            st = os.statvfs(mount)
        except OSError:
            continue
        size, free = st.f_blocks * st.f_frsize, st.f_bavail * st.f_frsize
        if size:
            out.append({"name": disk_name(mount), "mount": mount, "removable": removable, "size": size,
                        "used": size - free, "percent": round(100 * (size - free) / size)})
    return out


def journal_bytes():
    m = re.search(r"take up ([\d.]+)([BKMGT])", sh("journalctl", "--disk-usage"))
    if not m:
        return 0
    return int(float(m.group(1)) * {"B": 1, "K": 1 << 10, "M": 1 << 20, "G": 1 << 30, "T": 1 << 40}[m.group(2)])


def orphans():
    names = sh("pacman", "-Qdtq").split()
    if not names:
        return [], 0
    total = 0
    for m in re.finditer(r"Installed Size\s*:\s*([\d.]+)\s*(B|KiB|MiB|GiB)", sh("pacman", "-Qi", *names)):
        total += int(float(m.group(1)) * {"B": 1, "KiB": 1 << 10, "MiB": 1 << 20, "GiB": 1 << 30}[m.group(2)])
    return names, total


def flatpak_unused():
    if not shutil.which("flatpak"):
        return []
    out = sh("flatpak", "uninstall", "--unused", "--assumeno", timeout=20)
    return [l.split()[1] for l in out.splitlines() if re.match(r"\s*\d+\.\s", l) and len(l.split()) > 1]


def storage():
    items = []
    cache = Path("/var/cache/pacman/pkg")
    keep = "sudo paccache -rk2 && sudo paccache -ruk0" if shutil.which("paccache") else ""
    items.append({"key": "pkgcache", "label": "Package cache",
                  "detail": "old versions of installed packages, and packages you removed",
                  "bytes": du(cache), "action": "Keep 2 versions", "command": keep})
    jb = journal_bytes()
    big = jb > 250 << 20
    items.append({"key": "journal", "label": "System logs", "detail": "the systemd journal",
                  "bytes": jb, "action": "Trim to 200 MB" if big else "",
                  "command": "sudo journalctl --vacuum-size=200M" if big else ""})
    names, size = orphans()
    items.append({"key": "orphans", "label": "Unused packages",
                  "detail": (f"{len(names)} installed as dependencies and no longer needed" if names
                             else "none: every dependency is still needed"),
                  "bytes": size, "action": "Remove" if names else "",
                  "command": "sudo pacman -Rns $(pacman -Qdtq)" if names else ""})
    fl = flatpak_unused()
    if shutil.which("flatpak"):
        items.append({"key": "flatpak", "label": "Unused Flatpak runtimes",
                      "detail": f"{len(fl)} no longer used by any app" if fl else "none",
                      "bytes": 0, "count": len(fl), "action": "Remove" if fl else "",
                      "command": "flatpak uninstall --unused" if fl else ""})
    helper = "paru" if shutil.which("paru") else "yay" if shutil.which("yay") else ""
    if helper:
        items.append({"key": "aur", "label": "AUR build cache", "detail": f"{helper}'s downloaded sources and builds",
                      "bytes": du(HOME / ".cache" / helper), "action": "Clean",
                      "command": f"{helper} -Sc --aur"})
    trash = HOME / ".local/share/Trash"
    items.append({"key": "trash", "label": "Trash", "detail": "files you deleted",
                  "bytes": du(trash), "action": "Empty",
                  "command": "ktrash6 --empty" if shutil.which("ktrash6") else f"rm -rf {trash}/files/* {trash}/info/*"})
    items.append({"key": "cache", "label": "App caches", "detail": "~/.cache: apps rebuild these as needed",
                  "bytes": du(HOME / ".cache", timeout=8), "action": "Open", "command": "dolphin ~/.cache", "gui": True})
    return {"disks": disks(), "items": items}


# Third-party KWin effects built against one KWin version: (effect id, name, package)
KWIN_EFFECTS = [("better_blur_dx", "Better Blur", "kwin-effects-better-blur-dx"),
                ("kwin4_effect_shapecorners", "Rounded Corners", "kwin-effect-rounded-corners-git")]
# updates after which those effects have to be rebuilt
KWIN_ABI = {"kwin", "kwin-x11", "kwin-wayland", "qt6-base", "qt6-declarative", "kwayland", "libplasma"}


def rebuild_command(packages):
    helper = "paru" if shutil.which("paru") else "yay" if shutil.which("yay") else "paru"
    return f"{helper} -S --rebuild {' '.join(packages)}"


def installed_effects():
    """[(id, name, package)] of the third-party effects that are installed and switched on."""
    out = []
    for fx, name, pkg in KWIN_EFFECTS:
        if sh("pacman", "-Qq", pkg).strip() and sh("kreadconfig6", "--file", "kwinrc", "--group", "Plugins",
                                                   "--key", fx + "Enabled").strip() == "true":
            out.append((fx, name, pkg))
    return out


def effects(loaded=None):
    """Effects that are switched on but not loaded (what a KWin update does to a third-party
    effect built for the old one), with the command that rebuilds them."""
    if loaded is None:
        loaded = sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.loadedEffects").split()
    stale = [{"id": fx, "name": name, "package": pkg} for fx, name, pkg in installed_effects() if fx not in loaded]
    return {"stale": stale, "command": rebuild_command([x["package"] for x in stale]) if stale else ""}


def guard(updates):
    """A warning when this update brings a new KWin (or Qt): the effects will need rebuilding."""
    names = {u["name"] for u in updates}
    because = sorted(names & KWIN_ABI)
    fx = installed_effects()
    if not because or not fx:
        return None
    return {"because": because, "effects": [name for _, name, _ in fx],
            "command": rebuild_command([pkg for _, _, pkg in fx])}


def updates():
    out = []
    for line in sh("checkupdates", timeout=60).splitlines():
        p = line.split()
        if len(p) >= 4:
            out.append({"name": p[0], "from": p[1], "to": p[3], "source": "repo"})
    helper = "paru" if shutil.which("paru") else "yay" if shutil.which("yay") else ""
    if helper:
        for line in sh(helper, "-Qua", timeout=60).splitlines():
            p = line.split()
            if len(p) >= 4 and p[2] == "->":
                out.append({"name": p[0], "from": p[1], "to": p[3], "source": "aur"})
    return {"updates": out, "guard": guard(out)}


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "effects":
        print(json.dumps(effects()))
    elif cmd == "disks":
        print(json.dumps({"disks": disks()}))
    elif cmd == "storage":
        print(json.dumps(storage()))
    elif cmd == "updates":
        print(json.dumps(updates()))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
