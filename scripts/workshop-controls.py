#!/usr/bin/env python3
"""Quick toggles for the Workshop quick panel.

    workshop-controls state              JSON: dnd (your switch), held (an app is holding popups), night, mic_muted, sinks [{name, desc, default}]
    workshop-controls dnd on|off         Do Not Disturb (Plasma's own setting, applied live)
    workshop-controls night on|off       night light, constant warm colour (KWin, applied live)
    workshop-controls mic toggle         mute / unmute the default microphone
    workshop-controls brightness ID PCT  set a screen's brightness (ids are in the state's displays)
    workshop-controls awake on [MIN]|off keep the PC awake (no dimming, lock or sleep)
    workshop-controls focus on [MIN]|off a focus session: Do Not Disturb, then a notification
    workshop-controls sink <name>        make an output the default (moves playing streams too)
    workshop-controls source <name>      make an input the default
    workshop-controls monitor on|off     hear your microphone through the default output
"""
import json
import subprocess
import sys
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent

NIGHT_TEMP = 4200   # Kelvin while night light is on
MONITOR_TAG = "WorkshopMicMonitor"   # media.name of the loopback, so it can be found again


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def kw(file, group, key, value=None):
    cmd = ["kwriteconfig6", "--file", file, "--group", group, "--key", key]
    run(*(cmd + (["--delete"] if value is None else [str(value)]) + ["--notify"]))


def prop(service, path, iface, name):
    return run("qdbus6", service, path, "org.freedesktop.DBus.Properties.Get", iface, name).stdout.strip()


def monitor_modules():
    """Module ids of our mic-monitor loopback(s)."""
    out = run("pactl", "list", "short", "modules").stdout
    return [line.split()[0] for line in out.splitlines() if "module-loopback" in line and MONITOR_TAG in line]


def dnd_until(text, now=None):
    """True if plasmanotifyrc's DoNotDisturb "Until" ("2099,1,1,0,0,0") is still in the future."""
    from datetime import datetime
    try:
        parts = [int(float(x)) for x in text.strip().split(",")]
        return datetime(*parts[:6]) > (now or datetime.now())
    except (TypeError, ValueError):
        return False


def dnd_set():
    """Do Not Disturb as *you* set it (not an app holding notifications back for a while)."""
    return dnd_until(run("kreadconfig6", "--file", "plasmanotifyrc", "--group", "DoNotDisturb",
                         "--key", "Until").stdout)


def state():
    sinks = []
    default = run("pactl", "get-default-sink").stdout.strip()
    try:
        for s in json.loads(run("pactl", "-f", "json", "list", "sinks").stdout or "[]"):
            sinks.append({"name": s["name"], "desc": s.get("description", s["name"]),
                          "default": s["name"] == default})
    except ValueError:
        pass
    return {
        "dnd": dnd_set(),
        # popups are being held back by an app (a fullscreen video, a game), not by your switch
        "held": not dnd_set() and prop("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                       "org.freedesktop.Notifications", "Inhibited") == "true",
        "night": prop("org.kde.KWin.NightLight", "/org/kde/KWin/NightLight",
                      "org.kde.KWin.NightLight", "enabled") == "true",
        "mic_muted": "yes" in run("pactl", "get-source-mute", "@DEFAULT_SOURCE@").stdout,
        "monitor": bool(monitor_modules()),
        "displays": displays(),
        "awake": json.loads(run(sys.executable, str(SCRIPTS / "workshop-awake.py"), "status").stdout or "{}"),
        "focus": json.loads(run(sys.executable, str(SCRIPTS / "workshop-focus.py"), "status").stdout or "{}"),
        "sinks": sinks,
    }


BRIGHT = ["qdbus6", "org.kde.ScreenBrightness", "/org/kde/ScreenBrightness"]


def displays():
    """Each screen's brightness as a percentage: [{id, label, percent}] (monitors included, via DDC)."""
    out = []
    names = run(*BRIGHT, "org.kde.ScreenBrightness.DisplaysDBusNames").stdout.split()
    for d in names:
        if not d.replace("_", "").isalnum():
            continue
        def prop(p):
            return run(*BRIGHT[:2], f"/org/kde/ScreenBrightness/{d}", f"org.kde.ScreenBrightness.Display.{p}").stdout.strip()
        try:
            cur, top = int(prop("Brightness")), int(prop("MaxBrightness"))
        except ValueError:
            continue
        if top > 0:
            out.append({"id": d, "label": prop("Label") or d, "percent": round(100 * cur / top)})
    return out


def set_brightness(display, percent):
    known = {d["id"] for d in displays()}
    if display not in known:
        sys.exit(f"brightness: no such screen ({', '.join(sorted(known)) or 'none found'})")
    try:
        pct = max(1, min(100, int(percent)))
    except ValueError:
        sys.exit("brightness: a percentage from 1 to 100")
    top = int(run(*BRIGHT[:2], f"/org/kde/ScreenBrightness/{display}", "org.kde.ScreenBrightness.Display.MaxBrightness").stdout.strip())
    run(*BRIGHT[:2], f"/org/kde/ScreenBrightness/{display}", "org.kde.ScreenBrightness.Display.SetBrightness", str(round(top * pct / 100)), "0")


def on_off(args):
    """True / False for "on" / "off"; anything else is an error (never guessed as "off")."""
    if len(args) < 2 or args[1] not in ("on", "off"):
        sys.exit(f"{args[0]}: on or off")
    return args[1] == "on"


def audio_device(kind, name):
    """The device's name if it exists ("sinks" or "sources"), else a clean error."""
    names = [l.split("\t")[1] for l in run("pactl", "list", "short", kind).stdout.splitlines() if "\t" in l]
    if name not in names:
        sys.exit(f"no such {kind[:-1]}: {name}")
    return name


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "state":
        print(json.dumps(state()))
    elif a[0] == "dnd" and len(a) > 1:
        # the notifications applet's own switch: DND until a date (far future = until turned off)
        if on_off(a):
            kw("plasmanotifyrc", "DoNotDisturb", "Until", "2099,1,1,0,0,0")
        else:
            kw("plasmanotifyrc", "DoNotDisturb", "Until")
    elif a[0] == "night" and len(a) > 1:
        night = on_off(a)
        if night:
            kw("kwinrc", "NightColor", "Mode", "Constant")
            kw("kwinrc", "NightColor", "NightTemperature", NIGHT_TEMP)
        kw("kwinrc", "NightColor", "Active", "true" if night else "false")
    elif a[0] == "brightness" and len(a) == 3:   # <display id> <1-100>
        set_brightness(a[1], a[2])
    elif a[0] == "awake" and len(a) > 1:   # keep the PC awake: on [minutes] | off
        if a[1] not in ("on", "off"):
            sys.exit("awake: on or off")
        run(sys.executable, str(SCRIPTS / "workshop-awake.py"), *a[1:])
    elif a[0] == "focus" and len(a) > 1:   # a focus session: on [minutes] | off
        if a[1] not in ("on", "off"):
            sys.exit("focus: on or off")
        run(sys.executable, str(SCRIPTS / "workshop-focus.py"), "start" if a[1] == "on" else "stop", *a[2:])
    elif a[0] == "mic" and a[1:] == ["toggle"]:
        run("pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle")
    elif a[0] == "source" and len(a) > 1:
        run("pactl", "set-default-source", audio_device("sources", a[1]))
    elif a[0] == "monitor" and len(a) > 1:
        monitor = on_off(a)
        for mid in monitor_modules():
            run("pactl", "unload-module", mid)
        if monitor:   # low latency, follows the default input and output
            run("pactl", "load-module", "module-loopback", "latency_msec=25",
                f"sink_input_properties=media.name={MONITOR_TAG}",
                f"source_output_properties=media.name={MONITOR_TAG}")
    elif a[0] == "sink" and len(a) > 1:
        audio_device("sinks", a[1])
        run("pactl", "set-default-sink", a[1])
        # move what's already playing to the new output
        for line in run("pactl", "list", "short", "sink-inputs").stdout.splitlines():
            run("pactl", "move-sink-input", line.split()[0], a[1])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
