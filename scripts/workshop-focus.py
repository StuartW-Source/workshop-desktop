#!/usr/bin/env python3
"""A focus session: Do Not Disturb for a set time, then a gentle notification.

    workshop-focus start [MINUTES]    begin (default: the saved length, 25)
    workshop-focus stop               end early
    workshop-focus length [MINUTES]   print or set the default length (5-180)
    workshop-focus status             JSON: {"on", "left" (seconds), "minutes"}

Do Not Disturb is switched on for the session and put back as it was afterwards (if it was
already on, it stays on). It runs as a user unit (workshop-focus), so it carries on if Plasma
restarts, and the DND is restored even if the unit is stopped.
"""
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
STATE = HOME / ".cache" / "workshop" / "focus.json"
CONFIG = HOME / ".config" / "workshop" / "focus.json"
CONTROLS = HOME / ".local" / "bin" / "workshop-controls"
UNIT = "workshop-focus"


def active():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT]).returncode == 0


def default_minutes():
    try:
        return max(5, min(180, int(json.loads(CONFIG.read_text()).get("minutes", 25))))
    except (OSError, ValueError, TypeError):
        return 25


def dnd(on):
    subprocess.run([str(CONTROLS), "dnd", "on" if on else "off"], capture_output=True)


def dnd_now():
    r = subprocess.run([str(CONTROLS), "state"], capture_output=True, text=True)
    try:
        return bool(json.loads(r.stdout).get("dnd"))
    except ValueError:
        return False


def run(minutes):
    """The unit's job."""
    was_on = dnd_now()
    STATE.parent.mkdir(parents=True, exist_ok=True)
    try:   # keep the end time start() announced; only now is the real DND state known
        end = json.loads(STATE.read_text())["until"]
    except (OSError, ValueError, KeyError):
        end = time.time() + minutes * 60
    STATE.write_text(json.dumps({"until": end, "minutes": minutes, "dnd_was_on": was_on}))
    dnd(True)

    def finish(*_):
        if not was_on:
            dnd(False)
        STATE.unlink(missing_ok=True)
        sys.exit(0)
    signal.signal(signal.SIGTERM, finish)
    signal.signal(signal.SIGINT, finish)
    while time.time() < end:
        time.sleep(min(5, max(0.1, end - time.time())))
    if not was_on:
        dnd(False)
    STATE.unlink(missing_ok=True)
    subprocess.run(["notify-send", "--app-name=Workshop", "--icon=appointment-soon", "Focus session finished",
                    f"{minutes} minutes done. Time for a break."])


def status():
    if not active():
        return {"on": False, "left": 0, "minutes": default_minutes()}
    try:
        st = json.loads(STATE.read_text())
        return {"on": True, "left": max(0, int(st["until"] - time.time())), "minutes": st["minutes"]}
    except (OSError, ValueError, KeyError):
        return {"on": True, "left": 0, "minutes": default_minutes()}


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "start":
        try:
            minutes = max(1, min(480, int(a[1]))) if len(a) > 1 else default_minutes()
        except ValueError:
            sys.exit("MINUTES: a whole number")
        if not active():
            STATE.parent.mkdir(parents=True, exist_ok=True)   # the length is known at once (status reads it)
            STATE.write_text(json.dumps({"until": time.time() + minutes * 60, "minutes": minutes, "dnd_was_on": False}))
            r = subprocess.run(["systemd-run", "--user", f"--unit={UNIT}", "--collect", "--quiet", sys.executable,
                                os.path.abspath(__file__), "run", str(minutes)], capture_output=True, text=True)
            if r.returncode:
                sys.exit(r.stderr.strip() or "couldn't start")
    elif a[0] == "run" and len(a) > 1:
        run(int(a[1]))
    elif a[0] == "stop":
        subprocess.run(["systemctl", "--user", "stop", UNIT], capture_output=True)
    elif a[0] == "length":
        if len(a) > 1:
            try:
                m = int(a[1])
            except ValueError:
                sys.exit("MINUTES: a whole number from 5 to 180")
            CONFIG.parent.mkdir(parents=True, exist_ok=True)
            CONFIG.write_text(json.dumps({"minutes": max(5, min(180, m))}) + "\n")
        else:
            print(default_minutes())
    elif a[0] == "status":
        print(json.dumps(status()))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
