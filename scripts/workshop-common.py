#!/usr/bin/env python3
"""Small helpers shared by the Workshop scripts: colour maths, terminal palettes, and telling
the Workshop widgets to reload (palette and theme) at once."""
import colorsys
import json
import subprocess
import time


def hex_(rgb):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(c))) for c in rgb)


def from_hls(h, l, s):
    return tuple(c * 255 for c in colorsys.hls_to_rgb(h % 1.0, max(0, min(1, l)), max(0, min(1, s))))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def terminal_colours(p):
    """16 ANSI colours: standard hues, pulled slightly toward the accent."""
    acc = hex_to_rgb(p["accent"])
    hues = {"red": 0.0, "green": 0.33, "yellow": 0.13, "blue": 0.6, "magenta": 0.83, "cyan": 0.5}
    order = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]
    bg, fg = hex_to_rgb(p["bg"]), hex_to_rgb(p["fg"])
    normal, bright = [], []
    for name in order:
        if name == "black":
            n, b = mix(bg, fg, 0.18), mix(bg, fg, 0.38)
        elif name == "white":
            n, b = mix(bg, fg, 0.78), fg
        else:
            n = mix(from_hls(hues[name], 0.55, 0.62), acc, 0.12)
            b = mix(from_hls(hues[name], 0.68, 0.72), acc, 0.12)
        normal.append(n)
        bright.append(b)
    return bg, fg, normal, bright


def notify_widgets(types=None):
    """Bump workshopStamp on Workshop widgets (all, or the given plugin ids) so they re-read
    palette.json now. Theme switches don't need this (widgets follow the colour scheme); it's
    for palette changes without one, such as game mode. Each write costs plasmashell a config
    save, so tell only the widgets that care."""
    stamp = str(int(time.time() * 1000))
    only = json.dumps(list(types)) if types else "null"
    script = ("var all = desktops().concat(panels());"
              f" var only = {only};"
              " all.forEach(function (c) { c.widgets().forEach(function (w) {"
              " if (w.type.indexOf('org.workshop.') !== 0) return;"
              " if (only && only.indexOf(w.type) < 0) return;"
              " w.currentConfigGroup = ['General'];"
              f" w.writeConfig('workshopStamp', '{stamp}');"
              " }); });")
    subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                    "org.kde.PlasmaShell.evaluateScript", script], capture_output=True, text=True)


def detach_from_plasmashell():
    """Re-run this command outside plasmashell if a widget started it.

    Widgets run commands through Plasma's executable engine, so those processes live in
    plasmashell's systemd unit. Anything that restarts plasmashell (a bar rebuild, e.g. when
    switching to or from the XP theme) would then be killed together with it, half way, and
    nothing would start the shell again: a black desktop. So in that case hand the command to a
    transient user unit of its own (systemd-run) and let the original process exit."""
    import os
    import subprocess
    import sys
    if os.environ.get("WORKSHOP_DETACHED"):
        return
    try:
        cgroup = open("/proc/self/cgroup").read()
    except OSError:
        return
    if "plasma-plasmashell.service" not in cgroup:
        return
    r = subprocess.run(["systemd-run", "--user", "--collect", "--quiet", "--setenv=WORKSHOP_DETACHED=1",
                        f"--setenv=HOME={os.environ.get('HOME', '')}", "--", sys.executable,
                        os.path.abspath(sys.argv[0]), *sys.argv[1:]])
    if r.returncode == 0:
        sys.exit(0)
