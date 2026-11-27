#!/usr/bin/env python3
"""Derive a palette from a wallpaper and push it to the desktop.

    workshop-palette <image> [--no-accent] [--no-widgets] [--no-konsole] [--dry-run]

Extracts: accent (the most vivid colour), accent2 (a second, different hue), bg (a dark
tone from the image), fg (near-white tinted toward the accent).

Pushes to:
  - Plasma accent colour   plasma-apply-colorscheme --accent-color (Panel Colorizer island
                           borders use the accent, so the bar follows automatically)
  - Widget palette         ~/.config/workshop/palette.json: accent, needle, led, glow,
                           second (other keys, e.g. style, are kept)
  - Konsole                ~/.local/share/konsole/Workshop.colorscheme + Workshop.profile,
                           set as Konsole's default profile
  - Ghostty                ~/.config/ghostty/themes/workshop (written, not enabled; add
                           `theme = workshop` to your Ghostty config to use it)
The derived palette is saved to ~/.config/workshop/wallpaper-palette.json.
"""
import colorsys
import configparser
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image

HOME = Path.home()
WORKSHOP = HOME / ".config" / "workshop"


# ---- colour helpers ------------------------------------------------------------------------
def hex_(rgb):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(c))) for c in rgb)


def hls(rgb):
    return colorsys.rgb_to_hls(*(c / 255 for c in rgb))


def from_hls(h, l, s):
    return tuple(c * 255 for c in colorsys.hls_to_rgb(h % 1.0, max(0, min(1, l)), max(0, min(1, s))))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def hue_dist(a, b):
    d = abs(a - b) % 1.0
    return min(d, 1 - d)


# ---- extraction --------------------------------------------------------------------------------
def extract(path):
    img = Image.open(path).convert("RGB")
    img.thumbnail((240, 240))
    q = img.quantize(colors=12, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()[: 12 * 3]
    counts = sorted(q.getcolors(), reverse=True)  # [(count, index)]
    total = sum(c for c, _ in counts)
    colours = [(c / total, tuple(pal[i * 3: i * 3 + 3])) for c, i in counts]

    def vivid_score(share, rgb):
        h, l, s = hls(rgb)
        if s < 0.2 or l < 0.12 or l > 0.92:
            return 0
        return s * (1 - abs(l - 0.55)) * (share ** 0.35)

    ranked = sorted(colours, key=lambda x: vivid_score(*x), reverse=True)
    if vivid_score(*ranked[0]) == 0:
        base = (255, 106, 0)  # monochrome wallpaper: keep racing orange
    else:
        base = ranked[0][1]
    h, l, s = hls(base)
    accent = from_hls(h, min(max(l, 0.52), 0.62), max(s, 0.75))

    h2 = None
    for _, rgb in ranked[1:]:
        hh, ll, ss = hls(rgb)
        if ss > 0.2 and hue_dist(hh, h) > 0.11:
            h2 = hh
            break
    if h2 is None:
        h2 = h + 0.5  # complementary
    accent2 = from_hls(h2, 0.62, 0.7)

    darkest = min(colours, key=lambda x: hls(x[1])[1])[1]
    dh, dl, ds = hls(darkest)
    bg = from_hls(dh, 0.085, min(ds, 0.35))
    fg = mix((240, 242, 245), accent, 0.06)
    return {"accent": hex_(accent), "accent2": hex_(accent2), "bg": hex_(bg), "fg": hex_(fg),
            "source": str(path)}


# ---- pushes ------------------------------------------------------------------------------------
def push_accent(p, dry):
    cmd = ["plasma-apply-colorscheme", "--accent-color", p["accent"]]
    print("accent:", " ".join(cmd))
    if not dry:
        subprocess.run(cmd, check=False, capture_output=True)


def notify_widgets():
    """Bump workshopStamp on every Workshop widget so it re-reads palette.json / the theme now."""
    stamp = str(int(__import__("time").time() * 1000))
    script = ("var all = desktops().concat(panels());"
              " all.forEach(function (c) { c.widgets().forEach(function (w) {"
              " if (w.type.indexOf('org.workshop.') !== 0) return;"
              " w.currentConfigGroup = ['General'];"
              f" w.writeConfig('workshopStamp', '{stamp}');"
              " }); });")
    subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                    "org.kde.PlasmaShell.evaluateScript", script], capture_output=True, text=True)


def push_widgets(p, dry):
    f = WORKSHOP / "palette.json"
    data = json.loads(f.read_text()) if f.exists() else {}
    # the second needle keeps the theme's contrasting colour, so dual needles stay distinct
    data.update({"accent": p["accent"], "needle": p["accent"], "led": p["accent"], "glow": p["accent"]})
    print("widgets:", f, {k: data.get(k) for k in ("accent", "needle", "second")})
    if not dry:
        f.write_text(json.dumps(data, indent=2) + "\n")
        notify_widgets()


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


def push_konsole(p, dry):
    bg, fg, normal, bright = terminal_colours(p)
    rgb = lambda c: ",".join(str(round(x)) for x in c)
    lines = ["[General]", "Description=Workshop", "Opacity=1", "Blur=false", "",
             "[Background]", f"Color={rgb(bg)}", "", "[BackgroundIntense]", f"Color={rgb(mix(bg, fg, 0.06))}", "",
             "[Foreground]", f"Color={rgb(fg)}", "", "[ForegroundIntense]", f"Color={rgb(fg)}", ""]
    for i, (n, b) in enumerate(zip(normal, bright)):
        lines += [f"[Color{i}]", f"Color={rgb(n)}", "", f"[Color{i}Intense]", f"Color={rgb(b)}", ""]
    kdir = HOME / ".local" / "share" / "konsole"
    scheme, profile = kdir / "Workshop.colorscheme", kdir / "Workshop.profile"
    print("konsole:", scheme)
    if dry:
        return
    kdir.mkdir(parents=True, exist_ok=True)
    scheme.write_text("\n".join(lines))
    if not profile.exists():
        profile.write_text("[Appearance]\nColorScheme=Workshop\n\n[General]\nName=Workshop\nParent=FALLBACK/\n")
    subprocess.run(["kwriteconfig6", "--file", "konsolerc", "--group", "Desktop Entry",
                    "--key", "DefaultProfile", "Workshop.profile"], check=False)


def push_ghostty(p, dry):
    bg, fg, normal, bright = terminal_colours(p)
    out = HOME / ".config" / "ghostty" / "themes" / "workshop"
    lines = [f"palette = {i}={hex_(c)}" for i, c in enumerate(normal + bright)]
    lines += [f"background = {hex_(bg)}", f"foreground = {hex_(fg)}", f"cursor-color = {p['accent']}",
              f"selection-background = {hex_(mix(bg, hex_to_rgb(p['accent']), 0.35))}",
              f"selection-foreground = {hex_(fg)}"]
    print("ghostty:", out, "(not enabled)")
    if not dry:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text("\n".join(lines) + "\n")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    if len(args) != 1:
        sys.exit(__doc__)
    path = Path(args[0].removeprefix("file://")).expanduser()
    dry = "--dry-run" in flags
    p = extract(path)
    print(json.dumps(p, indent=2))
    if not dry:
        WORKSHOP.mkdir(parents=True, exist_ok=True)
        (WORKSHOP / "wallpaper-palette.json").write_text(json.dumps(p, indent=2) + "\n")
    if "--no-accent" not in flags:
        push_accent(p, dry)
    if "--no-widgets" not in flags:
        push_widgets(p, dry)
    if "--no-konsole" not in flags:
        push_konsole(p, dry)
        push_ghostty(p, dry)


if __name__ == "__main__":
    main()
