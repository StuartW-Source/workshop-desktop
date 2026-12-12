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

UNIT = "workshop-awake"


def active():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT]).returncode == 0


def ends():
    r = subprocess.run(["systemctl", "--user", "show", UNIT, "-p", "ActiveEnterTimestampMonotonic", "-p", "RuntimeMaxUSec"],
                       capture_output=True, text=True).stdout
    props = dict(l.split("=", 1) for l in r.splitlines() if "=" in l)
    try:
        started = int(props["ActiveEnterTimestampMonotonic"]) / 1e6
        limit = props.get("RuntimeMaxUSec", "infinity")
        if limit in ("infinity", ""):
            return 0
        secs = float(limit.rstrip("s")) if limit.rstrip("s").replace(".", "").isdigit() else 0
        return int(time.time() + (started + secs - time.clock_gettime(time.CLOCK_MONOTONIC)))
    except (KeyError, ValueError):
        return 0


def start(minutes=0):
    if active():
        return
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
