#!/usr/bin/env python3
"""Place the Workshop desktop widgets on the left screen (DP-2).

Removes any org.workshop.* widgets already on that screen's desktop, then adds the
layout below. Positions are in pixels from the top-left of the screen (below the bar).
Safe to re-run.

Usage: workshop-desktop-widgets.py [--dry-run]
"""
import json
import subprocess
import sys

CONNECTOR = "DP-2"  # left monitor

# (plugin, x, y, width, height): the gauge cluster, tachometer in the middle
LAYOUT = [
    ("org.workshop.coolant", 70, 150, 240, 240),
    ("org.workshop.tachometer", 320, 90, 330, 330),
    ("org.workshop.fuel", 660, 150, 240, 240),
]


def plasma_screen_for(connector):
    """Plasma screen number for a connector name (screen order != connector order)."""
    js = ("for (var i = 0; i < screenCount; i++) { var g = screenGeometry(i);"
          " print(i + ' ' + g.x + ' ' + g.y + '\\n'); }")
    out = run_js(js)
    kscreen = subprocess.run(["kscreen-doctor", "-j"], capture_output=True, text=True, check=True)
    outputs = json.loads(kscreen.stdout)["outputs"]
    pos = next((o["pos"]["x"], o["pos"]["y"]) for o in outputs if o["name"] == connector)
    for line in out.splitlines():
        i, x, y = line.split()
        if (int(x), int(y)) == pos:
            return int(i)
    sys.exit(f"no Plasma screen at {connector} {pos}")


def run_js(js):
    r = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                        "org.kde.PlasmaShell.evaluateScript", js],
                       capture_output=True, text=True, check=True)
    return r.stdout


def main():
    screen = plasma_screen_for(CONNECTOR)
    lines = [
        f"var d = desktopsForActivity(currentActivity()).filter(function (c) {{ return c.screen === {screen}; }})[0];",
        "d.widgets().forEach(function (w) { if (w.type.indexOf('org.workshop.') === 0) w.remove(); });",
    ]
    for plugin, x, y, w, h in LAYOUT:
        lines.append(f"d.addWidget({json.dumps(plugin)}, {x}, {y}, {w}, {h});")
    lines.append("print('ok ' + d.widgets().length);")
    js = "\n".join(lines)
    if "--dry-run" in sys.argv:
        print(f"// Plasma screen {screen} = {CONNECTOR}\n{js}")
        return
    print(f"screen {screen} ({CONNECTOR}):", run_js(js).strip())


if __name__ == "__main__":
    main()
