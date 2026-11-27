#!/usr/bin/env python3
"""Place the Workshop desktop widgets on the left screen (DP-2).

Removes any org.workshop.* widgets already on that screen's desktop, then adds the
layout below. Positions are in pixels from the top-left of the screen (below the bar).
Safe to re-run.

Usage: workshop-desktop-widgets.py [--layout dashboard|glance] [--dry-run]
  dashboard  the full instrument cluster (Blueprint)
  glance     one rounded glance card (the minimalist themes)
"""
import json
import subprocess
import sys
import time

CONNECTOR = "DP-2"  # left monitor

# (plugin, x, y, width, height): gauge cluster (tachometer in the middle), odometer
# under it, GPU boost gauge on the right of the cluster, character bottom-left, gear clock
# to the right
DASHBOARD = [
    ("org.workshop.coolant", 70, 150, 240, 240),
    ("org.workshop.tachometer", 320, 90, 330, 330),
    ("org.workshop.fuel", 660, 150, 240, 240),
    ("org.workshop.gpu", 910, 150, 240, 240),
    ("org.workshop.odometer", 300, 440, 370, 150),
    ("org.workshop.character", 80, 420, 210, 210),
    ("org.workshop.gearclock", 1220, 80, 460, 460),
]
GLANCE = [
    ("org.workshop.glance", 80, 1030, 600, 320),   # bottom left (above the autohide dock)
]
LAYOUTS = {"dashboard": DASHBOARD, "glance": GLANCE}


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
    name = sys.argv[sys.argv.index("--layout") + 1] if "--layout" in sys.argv else "dashboard"
    LAYOUT = LAYOUTS[name]
    screen = plasma_screen_for(CONNECTOR)
    find = f"var d = desktopsForActivity(currentActivity()).filter(function (c) {{ return c.screen === {screen}; }})[0];"
    # Remove first, in its own call: removal is deferred, and widgets added in the same call
    # get pushed aside to avoid the ones still being removed.
    remove_js = find + "\nd.widgets().forEach(function (w) { if (w.type.indexOf('org.workshop.') === 0) w.remove(); });"
    lines = [find]
    for plugin, x, y, w, h in LAYOUT:
        lines.append(f"d.addWidget({json.dumps(plugin)}, {x}, {y}, {w}, {h});")
    lines.append(f"print('placed {len(LAYOUT)} widgets');")
    js = "\n".join(lines)
    if "--dry-run" in sys.argv:
        print(f"// Plasma screen {screen} = {CONNECTOR}\n{js}")
        return
    run_js(remove_js)
    # removal is deferred: wait until the old widgets are gone (usually well under a second)
    left = find + "\nprint(d.widgets().filter(function (w) { return w.type.indexOf('org.workshop.') === 0; }).length);"
    for _ in range(40):
        time.sleep(0.05)
        if run_js(left).strip() == "0":
            break
    time.sleep(0.15)
    print(f"screen {screen} ({CONNECTOR}), {name}:", run_js(js).strip())


if __name__ == "__main__":
    main()
