#!/usr/bin/env python3
"""Small helpers shared by the Workshop scripts: colour maths, terminal palettes, and telling
the Workshop widgets to reload (palette and theme) at once."""
import colorsys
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


def notify_widgets():
    """Bump workshopStamp on every Workshop widget so it re-reads palette.json / the theme now."""
    stamp = str(int(time.time() * 1000))
    script = ("var all = desktops().concat(panels());"
              " all.forEach(function (c) { c.widgets().forEach(function (w) {"
              " if (w.type.indexOf('org.workshop.') !== 0) return;"
              " w.currentConfigGroup = ['General'];"
              f" w.writeConfig('workshopStamp', '{stamp}');"
              " }); });")
    subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                    "org.kde.PlasmaShell.evaluateScript", script], capture_output=True, text=True)
