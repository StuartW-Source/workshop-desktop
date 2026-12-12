#!/usr/bin/env python3
"""Keep the PC awake: no screen dimming, screen lock or sleep while it is on.

    workshop-awake on [MINUTES]     start (for MINUTES, else until you turn it off)
    workshop-awake off              stop
    workshop-awake status           JSON: {"on": true|false, "ends": epoch or 0}

It runs as a user unit (workshop-awake) that holds Plasma's power-management and screensaver
inhibitions, so it lasts across Plasma restarts and is released the moment it stops, including
if it is killed.
"""
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

UNIT = "workshop-awake"


def active():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT]).returncode == 0


STATE = Path.home() / ".cache" / "workshop" / "awake.json"


def ends():
    """When a timed keep-awake ends (epoch seconds), 0 if it has no end."""
    try:
        return int(json.loads(STATE.read_text()).get("ends", 0))
    except (OSError, ValueError, TypeError):
        return 0


def start(minutes=0):
    if active():
        return
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps({"ends": int(time.time() + minutes * 60) if minutes else 0}))
    cmd = ["systemd-run", "--user", f"--unit={UNIT}", "--collect", "--quiet"]
    if minutes:
        cmd.append(f"--property=RuntimeMaxSec={int(minutes) * 60}")
    r = subprocess.run(cmd + [sys.executable, os.path.abspath(__file__), "hold"], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stderr.strip() or "couldn't start")


def hold():
    """The unit's job: take the inhibitions and wait."""
    import dbus
    bus = dbus.SessionBus()
    cookies = []
    for svc, path, iface in (("org.freedesktop.PowerManagement", "/org/freedesktop/PowerManagement/Inhibit",
                              "org.freedesktop.PowerManagement.Inhibit"),
                             ("org.freedesktop.ScreenSaver", "/ScreenSaver", "org.freedesktop.ScreenSaver")):
        try:
            obj = dbus.Interface(bus.get_object(svc, path), iface)
            cookies.append((obj, obj.Inhibit("Workshop", "Keep awake")))
        except dbus.DBusException:
            pass

    def release(*_):
        for obj, cookie in cookies:
            try:
                obj.UnInhibit(cookie)
            except Exception:
                pass
        sys.exit(0)
    signal.signal(signal.SIGTERM, release)
    signal.signal(signal.SIGINT, release)
    while True:
        time.sleep(3600)


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "on":
        try:
            minutes = max(0, min(1440, int(a[1]))) if len(a) > 1 else 0
        except ValueError:
            sys.exit("MINUTES: a whole number")
        start(minutes)
    elif a[0] == "off":
        subprocess.run(["systemctl", "--user", "stop", UNIT], capture_output=True)
    elif a[0] == "status":
        on = active()
        print(json.dumps({"on": on, "ends": ends() if on else 0}))
    elif a[0] == "hold":
        hold()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
