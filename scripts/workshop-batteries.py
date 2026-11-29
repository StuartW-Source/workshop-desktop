#!/usr/bin/env python3
"""Batteries of your devices, for the quick panel: JSON, lowest first.

    workshop-batteries          {"devices": [{"name", "kind", "percent", "charging", "source"}]}

Sources: MouseForge (the wireless mouse), UPower (Bluetooth and USB devices that report a
battery: headsets, controllers, keyboards, mice, pens) and KDE Connect (paired phones and
tablets, only if KDE Connect is already running: it is never started for this). The PC's own
battery, if it has one, is left to Plasma's battery widget.
"""
import json
import re
import shutil
import subprocess

KINDS = {"mouse": "mouse", "keyboard": "keyboard", "headset": "headset", "headphones": "headset",
         "gaming-input": "controller", "phone": "phone", "tablet": "tablet", "pen": "pen",
         "touchpad": "mouse", "media-player": "player", "speakers": "speaker"}


def run(*cmd, timeout=4):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def mouseforge():
    if not shutil.which("mouseforge"):
        return []
    out = []
    for line in run("mouseforge", "battery").splitlines():
        m = re.match(r"^(.*):\s*(\d+)%( \(charging\))?", line)
        if m:
            out.append({"name": m.group(1).replace(" - ", " ").split("  ")[0].strip(), "kind": "mouse",
                        "percent": int(m.group(2)), "charging": bool(m.group(3)), "source": "mouseforge"})
    return out


def upower():
    if not shutil.which("upower"):
        return []
    out = []
    for block in run("upower", "--dump").split("\n\n"):
        if "native-path" not in block or "DisplayDevice" in block.splitlines()[0]:
            continue
        kind = next((KINDS[k] for k in KINDS if re.search(rf"^\s+{re.escape(k)}\s*$", block, re.M)), None)
        pct = re.search(r"percentage:\s+([\d.]+)%", block)
        if not kind or not pct or "power supply:         yes" in block:
            continue   # the PC's own battery or a charger: not ours to show
        model = re.search(r"model:\s+(.+)", block)
        state = re.search(r"state:\s+(\S+)", block)
        out.append({"name": model.group(1).strip() if model else kind.title(), "kind": kind,
                    "percent": round(float(pct.group(1))), "charging": bool(state and state.group(1) == "charging"),
                    "source": "upower"})
    return out


def kdeconnect():
    # only if KDE Connect is running already: asking its service would start it
    if "org.kde.kdeconnect" not in run("qdbus6").split():
        return []
    out = []
    for dev in run("qdbus6", "org.kde.kdeconnect", "/modules/kdeconnect", "org.kde.kdeconnect.daemon.devices",
                   "true", "true").split():
        base = f"/modules/kdeconnect/devices/{dev}"
        charge = run("qdbus6", "org.kde.kdeconnect", f"{base}/battery", "org.kde.kdeconnect.device.battery.charge").strip()
        if not charge.lstrip("-").isdigit() or int(charge) < 0:
            continue
        name = run("qdbus6", "org.kde.kdeconnect", base, "org.kde.kdeconnect.device.name").strip() or "Phone"
        kind = run("qdbus6", "org.kde.kdeconnect", base, "org.kde.kdeconnect.device.type").strip() or "phone"
        charging = run("qdbus6", "org.kde.kdeconnect", f"{base}/battery",
                       "org.kde.kdeconnect.device.battery.isCharging").strip() == "true"
        out.append({"name": name, "kind": "tablet" if kind == "tablet" else "phone", "percent": int(charge),
                    "charging": charging, "source": "kdeconnect"})
    return out


def devices():
    found = mouseforge()
    names = {d["name"].lower() for d in found}
    for d in upower() + kdeconnect():
        if d["name"].lower() not in names:   # a mouse MouseForge already reports
            found.append(d)
            names.add(d["name"].lower())
    return sorted(found, key=lambda d: d["percent"])


if __name__ == "__main__":
    print(json.dumps({"devices": devices()}))
