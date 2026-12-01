#!/usr/bin/env python3
"""Make a Workshop theme from wallpapers: the colours are picked from the pictures.

    workshop-theme-maker <name> --from <folder or images...> [--title Title] [--preview out.png]
    workshop-theme-maker <name> --from ... --dry-run          only print what it would pick

    e.g. workshop-theme-maker forever --from ~/Pictures/Wallpapers/Forever --title Forever
         workshop-theme forever

<name> is the theme's id (lower case: letters, digits, dashes); --title is what the switcher
shows (default: the name with a capital). --from takes a folder (every .jpg/.png/.webp in it)
or picture files.

It looks at the pictures (small copies, so it takes a moment), takes the dark field for the
window and bar colours and the two most vivid, most present colours for the accents, checks
that text and accents stay readable on the background (contrast), and writes
presets/themes/<name>.json in the same shape as the built-in themes (colour scheme, icons
matched to the accent, cursor, islands, widgets, Kando, animated wallpaper effect). The
pictures are copied to ~/Pictures/Wallpapers/<name>. Then apply it: workshop-theme <name>.
It shows up in the theme switcher and the quick panel by itself.
"""
import colorsys
import json
import re
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parent.parent
THEMES = REPO / "presets" / "themes"
WALLS = Path.home() / "Pictures" / "Wallpapers"
PICTURES = {".jpg", ".jpeg", ".png", ".webp"}
# Tela circle icon colours and their hue (degrees)
ICONS = [("red", 0), ("orange", 28), ("yellow", 48), ("green", 130), ("blue", 212), ("purple", 275), ("pink", 325)]


# ---- colour helpers ----------------------------------------------------------------------------
def hx(rgb):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(c * 255))) for c in rgb)


def hsv(h, s, v):
    return colorsys.hsv_to_rgb((h % 360) / 360, max(0, min(1, s)), max(0, min(1, v)))


def lum(rgb):
    def ch(c):
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def hue_dist(a, b):
    d = abs(a - b) % 360
    return min(d, 360 - d)


# ---- reading the pictures ----------------------------------------------------------------------
def pixels(paths):
    """(h degrees, s, v) for every pixel of small copies of the pictures."""
    out = []
    for p in paths:
        try:
            im = Image.open(p).convert("RGB")
        except (OSError, ValueError, Image.DecompressionBombError) as e:
            print(f"skipping {Path(p).name}: not a readable picture ({type(e).__name__})", file=sys.stderr)
            continue
        im.thumbnail((200, 200))
        for r, g, b in (im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()):
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            out.append((h * 360, s, v))
    return out


def pick(paths):
    """(accent, second accent, hue of the dark field). Vivid pixels are grouped into 15° hue
    slices; a colour family is a slice plus its two neighbours (so a glow from violet to magenta
    counts as one family), weighted by saturation and brightness. The accent is the strongest
    family, the second the strongest at least 60° away."""
    import math
    W = [[0.0, 0.0, 0.0, 0.0, 0.0] for _ in range(24)]   # weight, cos, sin, s, v (weighted)
    dark = []
    for h, s, v in pixels_cache(paths):
        if s > 0.45 and v > 0.45:
            w = s * v ** 1.5
            b = W[int(h // 15) % 24]
            b[0] += w
            b[1] += math.cos(math.radians(h)) * w
            b[2] += math.sin(math.radians(h)) * w
            b[3] += s * w
            b[4] += v * w
        elif v < 0.3 and s > 0.25:
            dark.append(h)
    if not any(b[0] for b in W):
        raise SystemExit("no vivid colours in these pictures (or none could be read): pick more colourful ones")

    def family(i):
        tot = [sum(W[(i + d) % 24][k] for d in (-1, 0, 1)) for k in range(5)]
        if not tot[0]:
            return None
        return (math.degrees(math.atan2(tot[2], tot[1])) % 360, tot[3] / tot[0], tot[4] / tot[0], tot[0])

    fams = [f for f in (family(i) for i in range(24)) if f]
    fams.sort(key=lambda f: -f[3])
    accent = fams[0]
    accent2 = next((f for f in fams if hue_dist(f[0], accent[0]) >= 60), fams[min(1, len(fams) - 1)])
    if len(dark) > 200:
        x = sum(math.cos(math.radians(h)) for h in dark)
        y = sum(math.sin(math.radians(h)) for h in dark)
        base_h = math.degrees(math.atan2(y, x)) % 360
    else:
        base_h = accent[0]
    return accent, accent2, base_h


_CACHE = {}


def pixels_cache(paths):
    key = tuple(map(str, paths))
    if key not in _CACHE:
        _CACHE[key] = pixels(paths)
    return _CACHE[key]


def readable(rgb_hsv, bg, need):
    """Lighten (and slightly desaturate) a colour until it reaches `need` contrast on bg."""
    h, s, v = rgb_hsv
    s, v = min(s, 0.82), max(v, 0.8)   # accents stay bright enough to read as accents
    for _ in range(40):
        c = hsv(h, s, v)
        if contrast(c, bg) >= need:
            return c
        v = min(1, v + 0.03)
        s = max(0.35, s - 0.02)
    return hsv(h, s, v)


def icon_set(h):
    return "Tela-circle-" + min(ICONS, key=lambda c: hue_dist(c[1], h))[0] + "-dark"


def effect(h):
    """The animated wallpaper effect that suits the accent: warm embers, cool stars, else fireflies."""
    if hue_dist(h, 30) <= 35:
        return "embers"
    if 170 <= h <= 260:
        return "stars"
    return "fireflies"


# ---- the theme ---------------------------------------------------------------------------------
def wallpaper_folder(name, paths):
    """The folder the theme's pictures live in: the pictures' own folder when they are already
    one folder in ~/Pictures/Wallpapers (any capitalisation), else ~/Pictures/Wallpapers/<name>."""
    parents = {Path(p).resolve().parent for p in paths}
    if len(parents) == 1:
        folder = parents.pop()
        if folder.parent == WALLS.resolve():
            return folder
    return WALLS / name


def make(name, title, paths):
    accent_hsv, accent2_hsv, base_h = pick(paths)
    bs = 0.55   # how much colour the dark field keeps
    view = hsv(base_h, bs, 0.065)
    window = hsv(base_h, bs, 0.085)
    alt = hsv(base_h, bs, 0.11)
    button = hsv(base_h, bs * 0.9, 0.14)
    island = hsv(base_h, bs, 0.06)
    fg = hsv(base_h, 0.06, 0.97)
    fg_dim = hsv(base_h, 0.16, 0.66)
    accent = readable(accent_hsv[:3], window, 4.5)
    accent2 = readable(accent2_hsv[:3], window, 3.0)
    bezel = mix(window, accent, 0.18)
    ah = accent_hsv[0]
    t = {
        "name": name,
        "title": title,
        "description": f"Made from its wallpapers: {hx(accent)} on a dark {hx(window)} field, {hx(accent2)} as the second colour.",
        "windowTint": 0.06,
        "colors": {
            "window": hx(window), "view": hx(view), "alt": hx(alt), "button": hx(button), "header": hx(window),
            "fg": hx(fg), "fgInactive": hx(fg_dim), "accent": hx(accent), "accent2": hx(accent2),
            "selectionFg": hx(view), "negative": "#ef5a7a", "neutral": "#e0b25b", "positive": "#6cc58a",
        },
        "plasmaStyle": "workshop",
        "icons": icon_set(ah),
        "cursor": f"Workshop-Cursor-{title}",
        "cursorColours": {"body": hx(hsv(base_h, 0.05, 0.98)), "outline": hx(hsv(ah, 0.75, 0.3))},
        "font": "IBM Plex Sans", "fontSize": 10, "mono": "JetBrains Mono", "monoSize": 10,
        "klassy": {
            "WindowCornerRadius": "18", "ButtonShape": "ShapeSmallCircle", "KwinBorderSize": "None",
            "TitleAlignment": "AlignCenterFullWidth", "DrawTitleBarSeparator": "false",
            "TitleBarTopMargin": "4.5", "TitleBarBottomMargin": "4.5", "RoundAllCornersWhenNoBorders": "true",
        },
        "blurStrength": 10,
        "islands": {
            "bg": hx(island), "bgAlpha": 0.94, "border": hx(accent), "borderAlpha": 0.14, "radius": 16,
            "shadow": "#000000", "shadowAlpha": 0.35, "shadowSize": 6, "panelAlpha": 0, "panelBlur": False, "vMargin": 4,
        },
        "widgets": {
            "style": "minimal", "ink": hx(fg), "dim": hx(fg_dim), "bezel": hx(bezel), "face": hx(hsv(base_h, bs, 0.075)),
            "accent": hx(accent), "needle": hx(fg), "led": hx(accent), "glow": hx(accent), "second": hx(accent2),
            "warn": "#e0b25b", "danger": "#ef5a7a", "ok": "#6cc58a",
        },
        "kando": {
            "background-color": hx(window), "ring-color": hx(bezel),
            "tick-color": "rgba(%d,%d,%d,0.35)" % tuple(round(c * 255) for c in fg),
            "accent-color": hx(accent), "icon-color": hx(fg), "text-color": hx(fg),
        },
        "wallpapers": wallpaper_folder(name, paths).name,
        "desktop": "glance",
        "live": {"effect": effect(ah), "tint": hx(mix(accent, (1, 1, 1), 0.35)), "intensity": 90},
        "defaultWallpaper": Path(paths[0]).name,
        "swatch": {"color": hx(mix(window, accent, 0.12)), "ring": hx(accent), "base": hx(window), "accent": hx(accent)},
        "order": 80,
    }
    checks = {"text on window": contrast(fg, window), "accent on window": contrast(accent, window),
              "dim text on window": contrast(fg_dim, window)}
    return t, checks


def preview(t, out):
    c = t["colors"]
    im = Image.new("RGB", (520, 160), c["window"])
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((16, 16, 504, 60), 22, fill=t["islands"]["bg"], outline=c["accent"])
    d.text((36, 30), f"{t['title']}   CPU 12% 45°   GPU 31% 52°", fill=c["fg"])
    for i, k in enumerate(("window", "view", "alt", "button", "accent", "accent2", "fg", "fgInactive")):
        d.rounded_rectangle((16 + i * 62, 80, 70 + i * 62, 140), 10, fill=c[k])
    im.save(out)


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help") or "--from" not in a:
        sys.exit(__doc__)
    name = a[0].lower()
    if not re.fullmatch(r"[a-z][a-z0-9-]{1,20}", name):
        sys.exit("name: lower-case letters, digits and dashes, starting with a letter")
    i = a.index("--from") + 1
    sources = []
    while i < len(a) and not a[i].startswith("--"):
        p = Path(a[i]).expanduser()
        sources += sorted(f for f in p.iterdir() if f.suffix.lower() in PICTURES) if p.is_dir() else [p]
        i += 1
    sources = [s for s in sources if s.is_file() and s.suffix.lower() in PICTURES]

    def readable(f):
        try:
            with Image.open(f) as im:
                im.verify()
            return True
        except (OSError, ValueError, SyntaxError):
            print(f"skipping {f.name}: not a readable picture", file=sys.stderr)
            return False
    sources = [s for s in sources if readable(s)]   # a corrupt file is neither used nor copied
    if not sources:
        sys.exit("no pictures found (.jpg, .png or .webp)")
    title = a[a.index("--title") + 1] if "--title" in a else name.title()
    t, checks = make(name, title, sources)
    print(f"{title}: accent {t['colors']['accent']}, second {t['colors']['accent2']}, "
          f"window {t['colors']['window']}, icons {t['icons']}, effect {t['live']['effect']}")
    print("contrast: " + ", ".join(f"{k} {v:.1f}" for k, v in checks.items()))
    if "--preview" in a:
        preview(t, a[a.index("--preview") + 1])
    if "--dry-run" in a:
        return
    if (THEMES / f"{name}.json").exists() and "--force" not in a:
        sys.exit(f"{name} already exists (--force replaces it)")
    (THEMES / f"{name}.json").write_text(json.dumps(t, indent=2, ensure_ascii=False) + "\n")
    folder = wallpaper_folder(name, sources)
    folder.mkdir(parents=True, exist_ok=True)
    for s in sources:
        if s.resolve().parent != folder.resolve():
            shutil.copy2(s, folder / s.name)
    print(f"wrote {THEMES / (name + '.json')} and {len(sources)} picture(s) in {folder}")
    print(f"apply it: workshop-theme {name}")


if __name__ == "__main__":
    main()
