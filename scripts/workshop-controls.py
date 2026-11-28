#!/usr/bin/env python3
"""Quick toggles for the Workshop quick panel.

    workshop-controls state              JSON: dnd, night, mic_muted, sinks [{name, desc, default}]
    workshop-controls dnd on|off         Do Not Disturb (Plasma's own setting, applied live)
    workshop-controls night on|off       night light, constant warm colour (KWin, applied live)
    workshop-controls mic toggle         mute / unmute the default microphone
    workshop-controls sink <name>        make an output the default (moves playing streams too)
"""
import json
import subprocess
import sys

NIGHT_TEMP = 4200   # Kelvin while night light is on


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def kw(file, group, key, value=None):
    cmd = ["kwriteconfig6", "--file", file, "--group", group, "--key", key]
    run(*(cmd + (["--delete"] if value is None else [str(value)]) + ["--notify"]))


def prop(service, path, iface, name):
    return run("qdbus6", service, path, "org.freedesktop.DBus.Properties.Get", iface, name).stdout.strip()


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
        "dnd": prop("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                    "org.freedesktop.Notifications", "Inhibited") == "true",
        "night": prop("org.kde.KWin.NightLight", "/org/kde/KWin/NightLight",
                      "org.kde.KWin.NightLight", "enabled") == "true",
        "mic_muted": "yes" in run("pactl", "get-source-mute", "@DEFAULT_SOURCE@").stdout,
        "sinks": sinks,
    }


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "state":
        print(json.dumps(state()))
    elif a[0] == "dnd" and len(a) > 1:
        # the notifications applet's own switch: DND until a date (far future = until turned off)
        if a[1] == "on":
            kw("plasmanotifyrc", "DoNotDisturb", "Until", "2099,1,1,0,0,0")
        else:
            kw("plasmanotifyrc", "DoNotDisturb", "Until")
    elif a[0] == "night" and len(a) > 1:
        if a[1] == "on":
            kw("kwinrc", "NightColor", "Mode", "Constant")
            kw("kwinrc", "NightColor", "NightTemperature", NIGHT_TEMP)
        kw("kwinrc", "NightColor", "Active", "true" if a[1] == "on" else "false")
    elif a[0] == "mic":
        run("pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle")
    elif a[0] == "sink" and len(a) > 1:
        run("pactl", "set-default-sink", a[1])
        # move what's already playing to the new output
        for line in run("pactl", "list", "short", "sink-inputs").stdout.splitlines():
            run("pactl", "move-sink-input", line.split()[0], a[1])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
