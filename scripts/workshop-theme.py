#!/usr/bin/env python3
"""Switch the whole desktop between the Workshop themes.

    workshop-theme <name> [--instant] [--no-wallpaper]   any theme in presets/themes (see list)
    workshop-theme blur [0-15]        bar blur (no number: print it)
    workshop-theme style [theme|classic|kissa]   the look on any theme (no name: print it)
    workshop-theme delete <name> [--dry-run] [--json] [--keep-pictures] [--yes]   remove a theme and
                                      what only it uses (see workshop-theme-delete.py)
    workshop-theme current | list [--json]
    workshop-theme build            # only (re)generate theme files, apply nothing
    workshop-theme snapshot         # apply each theme in turn and save it as konsave profile
                                    # workshop-<name>, then return to the current theme
    workshop-theme auto             # day/night schedule as JSON
    workshop-theme auto on [--day mist] [--night graphite] [--at 07:00 19:00]
    workshop-theme auto off [same options: saved for later]
    workshop-theme auto on --sun LAT LON   change at sunrise and sunset there instead of fixed times
    workshop-theme auto on --no-sun        back to the fixed times

A theme (presets/themes/<name>.json) sets: colour scheme, Plasma style, icons, cursor, fonts,
Klassy decoration preset, blur strength, Panel Colorizer island preset, widget palette,
Kando dial colours, Konsole profile, and the wallpaper (first image of its folder, if any).
Everything applies live: no logout. Already-open apps pick up fonts/icons when restarted.
"""
import copy
import functools
import importlib.util
import json
import os
from concurrent.futures import ThreadPoolExecutor
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
THEMES = REPO / "presets" / "themes"
WORKSHOP = HOME / ".config" / "workshop"
COLORIZER_PRESETS = HOME / ".config" / "panel-colorizer" / "presets"
KLASSY_BASE = Path("/usr/lib/qt6/plugins/org.kde.kdecoration3.kcm/klassydecoration/presets/Klassy.klpw")


def load_module(name, file):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cz = load_module("cz", "workshop-colorizer-presets.py")
wp = load_module("wp", "workshop-common.py")


def sh(*cmd, check=False, quiet=True):
    r = subprocess.run(cmd, capture_output=quiet, text=True)
    if check and r.returncode != 0:
        sys.exit(f"failed: {' '.join(cmd)}\n{r.stderr}")
    return r


def js(script):
    return sh("qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript",
              script).stdout


def kw(file, group, key, value):
    sh("kwriteconfig6", "--file", file, "--group", group, "--key", key, str(value))


def load(name):
    f = THEMES / f"{name}.json"
    if not f.exists():
        sys.exit(f"unknown theme {name!r}; have: {', '.join(p.stem for p in sorted(THEMES.glob('*.json')))}")
    return with_fonts(styled(tinted(json.loads(f.read_text()))))


# ---- looks: the same colours in the classic Workshop style or Kissa's -------------------------
# "theme" (each theme's own look), "classic" (pills, dots, gauge bars, rounded windows, IBM Plex
# Sans) or "kissa" ([ bracketed ] islands, numbered desktops, CPU:12% text readouts, square
# windows, Iosevka). XP keeps its own look whatever is chosen.
STYLE_FILE = WORKSHOP / "style"
STYLES = ("theme", "classic", "kissa")
CLASSIC_KLASSY = {"WindowCornerRadius": "18", "ButtonShape": "ShapeSmallCircle", "KwinBorderSize": "None",
                  "TitleAlignment": "AlignCenterFullWidth", "DrawTitleBarSeparator": "false",
                  "TitleBarTopMargin": "4.5", "TitleBarBottomMargin": "4.5", "RoundAllCornersWhenNoBorders": "true"}
KISSA_KLASSY = {**CLASSIC_KLASSY, "WindowCornerRadius": "3", "ButtonShape": "ShapeSmallSquare",
                "TitleAlignment": "AlignLeft", "TitleBarTopMargin": "3.5", "TitleBarBottomMargin": "3.5"}


# the widgets whose look follows the style (readouts, desktop numbers, notification cards)
STYLED_WIDGETS = ["org.workshop.desktopdots", "org.workshop.tachometer", "org.workshop.gpu",
                  "org.workshop.fuel", "org.workshop.pitboard", "org.workshop.themeswitcher"]


def current_style():
    try:
        v = STYLE_FILE.read_text().strip()
    except OSError:
        return "theme"
    return v if v in STYLES else "theme"


def own_style(t):
    return "kissa" if t.get("widgets", {}).get("style") == "terminal" else "classic"


def styled(t, style=None):
    """The theme in the chosen look: only fonts, corners, the islands' shape and the widget
    style change; every colour stays the theme's."""
    style = style or current_style()
    if style == "theme" or t.get("layout") == "xp" or style == own_style(t):
        return t
    t = copy.deepcopy(t)
    c, w, i = t["colors"], t["widgets"], t["islands"]
    if style == "kissa":
        t.update(font="Iosevka", fontFallback="JetBrains Mono", fontSize=10,
                 mono="Iosevka", monoFallback="JetBrains Mono", monoSize=11,
                 plasmaRadius=3, klassy=dict(KISSA_KLASSY))
        i.update(radius=0, sides={"left": 2, "right": 2}, border=c["fg"], borderAlpha=0.7,
                 shadowAlpha=0, shadowSize=0, vMargin=6, bgAlpha=min(i.get("bgAlpha", 0.94), 0.9))
        w.update(style="terminal",
                 labels=[w.get("accent", c["accent"]), c["accent2"], w.get("second", c["accent2"]),
                         w.get("warn", c["neutral"]), w.get("ok", c["positive"])])
    else:
        for k in ("fontFallback", "monoFallback", "plasmaRadius", "titleFont"):
            t.pop(k, None)
        t.update(font="IBM Plex Sans", fontSize=10, mono="JetBrains Mono", monoSize=10,
                 klassy=dict(CLASSIC_KLASSY))
        i.pop("sides", None)
        i.update(radius=16, border=c["accent"], borderAlpha=0.14, shadow="#000000", shadowAlpha=0.35,
                 shadowSize=6, vMargin=4, bgAlpha=0.94)
        w.pop("labels", None)
        w["style"] = "minimal"
    return t


def set_style(style):
    """Choose the look and re-apply the current theme in it (behind the veil)."""
    if style not in STYLES:
        sys.exit(f"style: one of {', '.join(STYLES)}")
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    STYLE_FILE.write_text(style + "\n")
    cur = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else ""
    if cur and (THEMES / f"{cur}.json").exists() and load(cur).get("layout") != "xp":   # XP keeps its look
        apply(cur, restyle=True)


@functools.lru_cache(maxsize=None)
def font_installed(family):
    r = sh("fc-list", ":", "family")
    return any(family.lower() == name.strip().lower()
               for line in r.stdout.splitlines() for name in line.split(","))


def with_fonts(t):
    """"fontFallback" / "monoFallback": used when the theme's font isn't installed (Kissa's
    Iosevka is a package of its own: ttc-iosevka)."""
    for key in ("font", "mono"):
        alt = t.get(key + "Fallback")
        if alt and not font_installed(t[key]):
            t[key] = alt
    return t


TINTED = ("window", "view", "alt", "button", "header")


def tinted(t):
    """"windowTint": mix the window, view, button and title-bar colours a little toward the
    accent, so apps take on the theme's colour instead of reading as near-black."""
    f = float(t.get("windowTint", 0))
    if f > 0:
        c = t["colors"]
        acc = hex_to_rgb(c["accent"])
        for k in TINTED:
            base = hex_to_rgb(c[k])
            c[k] = "#%02x%02x%02x" % tuple(round(b + (a - b) * f) for b, a in zip(base, acc))
    return t


def tag(t):
    return "Workshop" + t["title"].replace(" ", "")


# ---- generators ----------------------------------------------------------------------------
def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def rgbs(h):
    return ",".join(str(c) for c in hex_to_rgb(h))


def build_colorscheme(t):
    """Breeze Dark's structure with the theme's colours."""
    c = t["colors"]
    light = sum(hex_to_rgb(c["window"])) / 3 > 140   # e.g. XP's beige windows
    text = Path(f"/usr/share/color-schemes/{'BreezeLight' if light else 'BreezeDark'}.colors").read_text()
    groups = {
        "Colors:Window": (c["window"], c["alt"]),
        "Colors:View": (c["view"], c["alt"]),
        "Colors:Button": (c["button"], c["alt"]),
        "Colors:Header": (c["header"], c["alt"]),
        "Colors:Header][Inactive": (c["window"], c["alt"]),
        "Colors:Tooltip": (c["window"], c["alt"]),
        "Colors:Complementary": (c["view"], c["alt"]),
        "Colors:Selection": (c["accent"], c["accent"]),
    }
    out, group = [], None
    for line in text.splitlines():
        m = re.match(r"^\[(.+)\]$", line)
        if m:
            group = m.group(1)
            out.append(line)
            continue
        if "=" in line and group in groups:
            key = line.split("=", 1)[0]
            bg, alt = groups[group]
            sel = group == "Colors:Selection"
            fg = c["selectionFg"] if sel else c["fg"]
            val = {
                "BackgroundNormal": bg, "BackgroundAlternate": alt,
                "ForegroundNormal": fg, "ForegroundInactive": fg if sel else c["fgInactive"],
                "ForegroundActive": fg if sel else c["accent"], "ForegroundLink": fg if sel else c["accent"],
                "ForegroundVisited": fg if sel else c["accent2"],
                "ForegroundNegative": c["negative"], "ForegroundNeutral": c["neutral"],
                "ForegroundPositive": c["positive"],
                "DecorationFocus": c["accent"], "DecorationHover": c["accent"],
            }.get(key)
            if val:
                line = f"{key}={rgbs(val)}"
        elif "=" in line and group == "General":
            key = line.split("=", 1)[0]
            if key == "ColorScheme":
                line = f"ColorScheme={tag(t)}"
            elif key == "Name":
                line = f"Name=Workshop {t['title']}"
        elif "=" in line and group == "WM":
            key = line.split("=", 1)[0]
            val = {"activeBackground": c["header"], "activeBlend": c["header"], "activeForeground": c["fg"],
                   "inactiveBackground": c["window"], "inactiveBlend": c["window"],
                   "inactiveForeground": c["fgInactive"]}.get(key)
            if val:
                line = f"{key}={rgbs(val)}"
        out.append(line)
    dst = HOME / ".local" / "share" / "color-schemes" / f"{tag(t)}.colors"
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text("\n".join(out) + "\n")
    shutil.copy(dst, REPO / "presets" / "themes" / f"{tag(t)}.colors")
    return tag(t)


def build_klassy(t):
    text = KLASSY_BASE.read_text().replace("[Windeco Preset Klassy]", f"[Windeco Preset {tag(t)}]")
    for k, v in t["klassy"].items():
        text, n = re.subn(rf"(?m)^{k}=.*$", f"{k}={v}", text)
        if not n:
            sys.exit(f"Klassy key {k} not in {KLASSY_BASE}")
    dst = REPO / "presets" / "klassy" / f"{tag(t)}.klpw"
    dst.write_text(text)
    return dst


BLUR_FILE = WORKSHOP / "bar-blur"   # 0-15, set from the quick panel's slider


def bar_blur():
    try:
        return max(0, min(15, int(BLUR_FILE.read_text().strip())))
    except (OSError, ValueError):
        return 0


def colorizer_widget(t):
    i = t["islands"]
    blur = bar_blur()
    # Better Blur DX blurs the whole plasmashell window unless Colorizer hands KWin a mask.
    # Blur 0: the islands ask for blur, which shrinks the mask to the (solid) islands, so the
    # gaps between them stay clear. Blur > 0: islands don't, the panel does (build_colorizer),
    # so the strip is blurred; the pills keep their normal, near-opaque colour, so the blur only
    # shows in the gaps between them.
    alpha = i["bgAlpha"]
    return {
        "enabled": True,
        "blurBehind": blur == 0,
        "backgroundColor": cz.color(custom=i["bg"], alpha=round(alpha, 3)),
        "foregroundColor": cz.color("textColor", "Window", enabled=False),
        "radius": cz.corners(i["radius"]),
        "margin": cz.sides(top=i.get("vMargin", 4), bottom=i.get("vMargin", 4)),
        "spacing": 3,
        "border": island_border(i),
        "shadow": {
            "background": {"enabled": i["shadowAlpha"] > 0, "color": cz.color(custom=i["shadow"], alpha=i["shadowAlpha"]),
                           "size": i["shadowSize"], "xOffset": 0, "yOffset": 1},
            "foreground": {"enabled": False, "color": cz.color(custom="#000000"), "size": 4, "xOffset": 0, "yOffset": 0},
        },
    }


def island_border(i, kind=None):
    """A 1 px edge all round, or "sides": only the island's outer ends get an edge (Kissa's
    [ ] brackets: "left" on its first widget, "right" on its last; kind = start, end, solo, or
    None for the widgets in between, which get none)."""
    b = cz.border(1, cz.color(custom=i["border"], alpha=i["borderAlpha"]))
    if i.get("sides"):
        ends = {"start": ("left",), "end": ("right",), "solo": ("left", "right")}.get(kind, ())
        w = {k: int(i["sides"].get(k, 0)) if k in ends else 0 for k in ("left", "right", "top", "bottom")}
        b.update(enabled=any(w.values()), width=max(w.values()), customSides=True,
                 custom={"widths": w, "margin": cz.sides(), "radius": cz.corners(i["radius"])})
    return b


def gradient(stops, alpha=1.0):
    """A vertical Colorizer gradient from [(position, colour), ...]."""
    c = cz.color(custom=stops[0][1], alpha=alpha)
    c["sourceType"] = 5
    c["gradient"] = {"stops": [{"color": col, "position": pos} for pos, col in stops], "orientation": 1}
    return c


def build_colorizer_taskbar(t):
    """XP layout: a gradient taskbar, no islands; the notification area (tray, Pit Board, clock)
    gets its own lighter gradient with a shaded left edge, via per-widget overrides."""
    tb = t["taskbar"]
    preset = {
        "panel": {"normal": {
            "enabled": True, "blurBehind": False,
            "backgroundColor": gradient(tb["bar"]),
            "foregroundColor": cz.color(custom="#ffffff", enabled=False),
            "radius": cz.corners(0), "border": cz.border(0, cz.color(custom="#000000")),
            "shadow": cz.shadow(0, 0), "padding": cz.sides(),
        }},
        "widgets": {"normal": {"enabled": True, "blurBehind": False,
                               "backgroundColor": cz.color(custom="#000000", alpha=0, enabled=False),
                               "foregroundColor": cz.color(custom="#ffffff", enabled=False),
                               "radius": cz.corners(0), "margin": cz.sides(), "spacing": 0,
                               "border": cz.border(0, cz.color(custom="#000000")), "shadow": cz.shadow(0, 0)}},
        "trayWidgets": {"normal": {"enabled": False}},
        "nativePanel": {"background": {"enabled": True, "opacity": 0, "shadow": False},
                        "floatingDialogs": False, "floatingDialogsAllowOverride": True, "fillAreaOnDeFloat": True},
    }
    name = f"Workshop {t['title']} Taskbar"
    d = REPO / "presets" / "panel-colorizer" / name
    d.mkdir(parents=True, exist_ok=True)
    (d / "settings.json").write_text(json.dumps({"globalSettings": preset}, indent=1) + "\n")
    shutil.copytree(d, COLORIZER_PRESETS / name, dirs_exist_ok=True)

    area = cz.deep_merge(cz.colorizer_default_widget(), {
        "enabled": True, "blurBehind": False,
        "backgroundColor": gradient(tb["tray"]),
        "foregroundColor": cz.color(custom="#ffffff", enabled=False),
        "radius": cz.corners(0), "margin": cz.sides(), "spacing": 0,
        "padding": cz.sides(left=4, right=4),
        "border": cz.border(0, cz.color(custom="#000000")), "shadow": cz.shadow(0, 0)})
    start = copy.deepcopy(area)
    start["padding"] = cz.sides(left=12, right=4)
    start["border"] = {"enabled": True, "customSides": True, "width": 1,
                       "custom": {"widths": {"left": 1, "right": 0, "top": 0, "bottom": 0},
                                  "margin": cz.sides(), "radius": cz.corners(0)},
                       "color": cz.color(custom=tb["trayEdge"])}
    overrides = {"XP tray": {"disabledFallback": True, "normal": area},
                 "XP tray start": {"disabledFallback": True, "normal": start}}
    return COLORIZER_PRESETS / name, overrides


def build_colorizer(t):
    if t.get("layout") == "xp":
        return build_colorizer_taskbar(t)
    i = t["islands"]
    preset = {
        "panel": {"normal": {
            # pill themes: no frosted band unless bar blur is on, then the whole strip (gaps
            # included) is blurred with a faint tint so the band reads as glass
            "enabled": True, "blurBehind": i.get("panelBlur", True) or bar_blur() > 0,
            "backgroundColor": cz.color(custom=i.get("panelBg", t["colors"]["window"]),
                                        alpha=max(i["panelAlpha"], round(0.10 * bar_blur() / 15, 3))),
            "foregroundColor": cz.color("textColor", "Window", enabled=False),
            "radius": cz.corners(0), "border": cz.border(0, cz.color("highlightColor", "View")),
            "shadow": cz.shadow(0, 0),
            "padding": cz.sides(left=cz.ISLAND_PAD + 4, right=cz.ISLAND_PAD + 4),
        }},
        "widgets": {"normal": colorizer_widget(t)},
        "trayWidgets": {"normal": {"enabled": False}},
        "nativePanel": {"background": {"enabled": True, "opacity": 0, "shadow": False},
                        "floatingDialogs": True, "floatingDialogsAllowOverride": True, "fillAreaOnDeFloat": True},
    }
    name = f"Workshop {t['title']} Islands"
    d = REPO / "presets" / "panel-colorizer" / name
    d.mkdir(parents=True, exist_ok=True)
    (d / "settings.json").write_text(json.dumps({"globalSettings": preset}, indent=1) + "\n")
    shutil.copytree(d, COLORIZER_PRESETS / name, dirs_exist_ok=True)

    base = cz.deep_merge(cz.colorizer_default_widget(), colorizer_widget(t))
    overrides = {}
    for kind, (left, right) in {"start": (cz.ISLAND_PAD, 0), "end": (0, cz.ISLAND_PAD),
                                "solo": (cz.ISLAND_PAD, cz.ISLAND_PAD)}.items():
        normal = copy.deepcopy(base)
        normal["margin"] = cz.sides(top=i.get("vMargin", 4), bottom=i.get("vMargin", 4), left=left, right=right)
        normal["border"] = island_border(i, kind)
        overrides[f"Workshop island {kind}"] = {"disabledFallback": True, "normal": normal}
    return COLORIZER_PRESETS / name, overrides


def term_palette(t):
    """Terminal colours: the theme's view colours, or its own "terminal" block."""
    c = t["colors"]
    p = {"accent": c["accent"], "accent2": c["accent2"], "bg": c["view"], "fg": c["fg"]}
    p.update(t.get("terminal", {}))
    return p


def build_konsole(t):
    c = t["colors"]
    p = term_palette(t)
    bg, fg, normal, bright = wp.terminal_colours(p)
    rgb = lambda col: ",".join(str(round(x)) for x in col)
    name = f"Workshop-{t['title'].replace(' ', '')}"
    lines = ["[General]", f"Description=Workshop {t['title']}", "Opacity=1", "",
             "[Background]", f"Color={rgb(bg)}", "", "[BackgroundIntense]", f"Color={rgb(bg)}", "",
             "[Foreground]", f"Color={rgb(fg)}", "", "[ForegroundIntense]", f"Color={rgb(fg)}", ""]
    for i, (n, b) in enumerate(zip(normal, bright)):
        lines += [f"[Color{i}]", f"Color={rgb(n)}", "", f"[Color{i}Intense]", f"Color={rgb(b)}", ""]
    kdir = HOME / ".local" / "share" / "konsole"
    kdir.mkdir(parents=True, exist_ok=True)
    (kdir / f"{name}.colorscheme").write_text("\n".join(lines))
    (kdir / f"{name}.profile").write_text(
        f"[Appearance]\nColorScheme={name}\nFont={t['mono']},{t['monoSize']},-1,5,400,0,0,0,0,0,0,0,0,0,0,1\n\n"
        f"[General]\nName={name}\nParent=FALLBACK/\n")
    return f"{name}.profile"


GHOSTTY = HOME / ".config" / "ghostty"


def build_ghostty(t):
    """Ghostty theme file `workshop-<name>` (colours only; opacity/blur stay in the config)."""
    c = t["colors"]
    p = term_palette(t)
    bg, fg, normal, bright = wp.terminal_colours(p)
    lines = [f"# Workshop {t['title']} (generated by workshop-theme)"]
    lines += [f"palette = {i}={wp.hex_(col)}" for i, col in enumerate(normal + bright)]
    lines += [f"background = {wp.hex_(bg)}", f"foreground = {wp.hex_(fg)}",
              f"cursor-color = {p['accent']}",
              f"selection-background = {wp.hex_(wp.mix(bg, wp.hex_to_rgb(p['accent']), 0.35))}",
              f"selection-foreground = {wp.hex_(fg)}"]
    name = f"workshop-{t['name']}"
    (GHOSTTY / "themes").mkdir(parents=True, exist_ok=True)
    (GHOSTTY / "themes" / name).write_text("\n".join(lines) + "\n")
    return name


def ghostty_set_theme(theme):
    """Point Ghostty's `theme =` line at `theme` and ask running Ghostty to reload (SIGUSR2).
    Does nothing if it already points there."""
    cfg = GHOSTTY / "config.ghostty"
    if not cfg.exists():
        cfg = GHOSTTY / "config"
    if not cfg.exists():
        return
    lines = cfg.read_text().splitlines()
    idx = next((i for i, l in enumerate(lines) if l.split("=")[0].strip() == "theme"), None)
    new = f"theme = {theme}"
    if idx is not None and lines[idx].strip() == new:
        return
    if idx is None:
        lines.append(new)
    else:
        lines[idx] = new
    cfg.write_text("\n".join(lines) + "\n")
    sh("pkill", "-USR2", "-x", "ghostty")


ps = load_module("ps", "workshop-plasma-style.py")


def build_plasma_style(t):
    """`plasmaStyle: "workshop"` = generate rounded popups (workshop-<name>); with
    `plasmaColors`, the bar and its popups get their own colours (Mist: light bar, dark apps)."""
    if t["plasmaStyle"] != "workshop":
        return t["plasmaStyle"]
    colors = None
    if t.get("plasmaColors"):
        bar = dict(t, colors=t["plasmaColors"], title=t["title"] + " Bar")
        colors = HOME / ".local" / "share" / "color-schemes" / (build_colorscheme(bar) + ".colors")
    style = ps.build(t["name"], t["title"], colors, radius=t.get("plasmaRadius", 16))
    if t.get("layout") == "xp":
        load_module("xpdeco", "workshop-xp-decoration.py").write_task_buttons(
            HOME / ".local" / "share" / "plasma" / "desktoptheme" / style)
    return style


def build(t):
    return {
        "plasmaStyle": build_plasma_style(t),
        "ghostty": build_ghostty(t),
        "scheme": build_colorscheme(t),
        "klassy": build_klassy(t),
        "colorizer": build_colorizer(t),
        "konsole": build_konsole(t),
    }


# ---- appliers ------------------------------------------------------------------------------
def qfont(family, size, bold=False):
    return f"{family},{size},-1,5,{700 if bold else 400},0,0,0,0,0,0,0,0,0,0,1"


def link_fonts(t):
    """"fontFiles": font files another package installs outside fontconfig's paths (XP: Wine's
    own free Tahoma), linked into ~/.local/share/fonts once."""
    files = [Path(f) for f in t.get("fontFiles", []) if Path(f).exists()]
    dest = HOME / ".local" / "share" / "fonts"
    new = [f for f in files if not (dest / f.name).exists()]
    if new:
        dest.mkdir(parents=True, exist_ok=True)
        for f in new:
            (dest / f.name).symlink_to(f)
        sh("fc-cache", "-f", str(dest))


def apply_fonts(t):
    ui, mono = qfont(t["font"], t["fontSize"]), qfont(t["mono"], t["monoSize"])
    tf = t.get("titleFont", {})
    title = qfont(tf.get("family", t["font"]), tf.get("size", t["fontSize"]), tf.get("bold", False))
    # unchanged fonts (every Workshop theme uses the same): skip, since telling every app to
    # reload its fonts makes them all relayout
    cur = [sh("kreadconfig6", "--file", "kdeglobals", "--group", g, "--key", k).stdout.strip()
           for g, k in (("General", "font"), ("General", "fixed"), ("WM", "activeFont"))]
    if cur == [ui, mono, title]:
        return False
    for key, val in (("font", ui), ("menuFont", ui), ("toolBarFont", ui), ("fixed", mono),
                     ("smallestReadableFont", qfont(t["font"], max(8, t["fontSize"] - 2)))):
        kw("kdeglobals", "General", key, val)
    kw("kdeglobals", "WM", "activeFont", title)
    # tell running Qt/KDE apps to reload fonts
    sh("dbus-send", "--session", "--type=signal", "/KDEPlatformTheme", "org.kde.KDEPlatformTheme.refreshFonts")
    # GTK apps: same fonts (their colours already follow the scheme through Breeze GTK)
    gtk_font = f"{t['font']} {t['fontSize']}"
    sh("gsettings", "set", "org.gnome.desktop.interface", "font-name", gtk_font)
    sh("gsettings", "set", "org.gnome.desktop.interface", "monospace-font-name", f"{t['mono']} {t['monoSize']}")
    for ver in ("gtk-3.0", "gtk-4.0"):
        ini = HOME / ".config" / ver / "settings.ini"
        if ini.exists():
            sh("kwriteconfig6", "--file", str(ini), "--group", "Settings", "--key", "gtk-font-name", gtk_font)
    return True


def clear_app_schemes():
    """KDE apps can pin their own colour scheme (Settings > Window Color Scheme), e.g. Dolphin
    shipped with CachyOS's EmeraldDark. Clear those so every app follows the theme. Takes
    effect when the app is next opened."""
    for rc in (HOME / ".config").glob("*rc"):
        try:
            text = rc.read_text(errors="ignore")
        except OSError:
            continue
        if "[UiSettings]" in text and "\nColorScheme=" in text:
            r = sh("kreadconfig6", "--file", rc.name, "--group", "UiSettings", "--key", "ColorScheme")
            if r.stdout.strip():
                kw(rc.name, "UiSettings", "ColorScheme", "")
                sh("kwriteconfig6", "--file", rc.name, "--group", "UiSettings", "--key", "ColorScheme", "--delete")


LAYOUT_FILE = WORKSHOP / "bar-layout"
DECO_FILE = WORKSHOP / "decoration-state"   # what the window decoration was last set to


def kread(file, group, key):
    return sh("kreadconfig6", "--file", file, "--group", group, "--key", key).stdout.strip()
LAYOUT_MARKER = {"workshop": "org.workshop.desktopdots", "xp": "org.workshop.xpstart"}


def typeface_changes(t):
    """True when the theme's UI or monospace typeface differs from the current one (Kissa's
    Iosevka, XP's Tahoma; the other themes share theirs)."""
    cur = [sh("kreadconfig6", "--file", "kdeglobals", "--group", "General", "--key", k).stdout.split(",")[0].strip()
           for k in ("font", "fixed")]
    return cur != [t["font"], t["mono"]]


def restart_shell():
    """Restart plasmashell and wait for the new one to be up and to have settled."""
    old = sh("pgrep", "-x", "plasmashell").stdout.strip()
    sh("systemctl", "--user", "stop", "plasma-plasmashell")
    sh("systemctl", "--user", "reset-failed", "plasma-plasmashell")   # restarts close together
    sh("systemctl", "--user", "start", "plasma-plasmashell")
    for _ in range(80):
        pid = sh("pgrep", "-x", "plasmashell").stdout.strip()
        if pid and pid != old and sh("qdbus6", "org.kde.plasmashell", "/PlasmaShell").returncode == 0:
            break
        time.sleep(0.25)
    time.sleep(1.5)        # panels and widgets load
    wait_settled(10.0)


def wait_for_shell(timeout=40):
    for _ in range(timeout * 2):
        if sh("qdbus6", "org.kde.plasmashell", "/PlasmaShell").returncode == 0:
            time.sleep(2)   # panels and widgets finish loading
            return
        time.sleep(0.5)


def ensure_workshop_bar(t):
    """Build the bar the theme wants: the Workshop top bar and dock, or XP's bottom taskbar.
    Also rebuilds it if it's missing (e.g. after restoring an old konsave profile)."""
    want = t.get("layout", "workshop")
    have = LAYOUT_FILE.read_text().strip() if LAYOUT_FILE.exists() else "workshop"
    out = js("var n = 0; panels().forEach(function (p) { p.widgets().forEach(function (w) {"
             f" if (w.type === '{LAYOUT_MARKER[want]}') n++; }}); }}); print(n);")
    if want != have or out.strip() in ("", "0"):
        print(f"bar: building the {want} layout")
        sh(sys.executable, str(SCRIPTS / "workshop-bar.py"), "--layout", want, quiet=False)
        wait_for_shell()
        (WORKSHOP / "desktop-layout").unlink(missing_ok=True)  # apply places the theme's layout


def apply_desktop(t):
    """Desktop widgets for the theme: "glance" card or "dashboard"; only redone on a change."""
    want = t.get("desktop", "glance")
    f = WORKSHOP / "desktop-layout"
    if f.exists() and f.read_text().strip() == want:
        return
    sh(sys.executable, str(SCRIPTS / "workshop-desktop-widgets.py"), "--layout", want, quiet=False)
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    f.write_text(want + "\n")


def apply_colorizer(preset_dir, overrides):
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    # Colorizer ignores a request for the preset path it last loaded (it remembers it in memory),
    # so a changed preset in the same folder never shows. Alternate with a copy (" ~") whenever
    # the path would be the same as last time.
    cur_file = WORKSHOP / "islands-preset"
    current = cur_file.read_text().strip() if cur_file.exists() else ""
    if str(preset_dir) == current:
        alt = Path(str(preset_dir) + " ~")
        shutil.copytree(preset_dir, alt, dirs_exist_ok=True)
        preset_dir = alt
    (WORKSHOP / "island-overrides.json").write_text(json.dumps(overrides) + "\n")
    (WORKSHOP / "islands-preset").write_text(str(preset_dir) + "\n")
    # swap the override contents (associations stay) and the autoload preset, live
    auto = json.dumps({"enabled": True, "normal": str(preset_dir)})
    js("panels().forEach(function (p) { p.widgets().forEach(function (w) {"
       " if (w.type !== 'luisbocanegra.panel.colorizer') return;"
       " w.currentConfigGroup = ['General'];"
       " var cur = {}; try { cur = JSON.parse(w.readConfig('configurationOverrides')); } catch (e) {}"
       f" cur.overrides = {json.dumps(overrides)};"
       " if (!cur.associations) cur.associations = [];"
       " w.writeConfig('configurationOverrides', JSON.stringify(cur));"
       f" w.writeConfig('presetAutoloading', {json.dumps(auto)});"
       " }); });")
    services = [s for s in sh("qdbus6").stdout.split() if s.startswith("luisbocanegra.panel.colorizer.")]
    for s in services:
        sh("qdbus6", s, "/preset", "preset", str(preset_dir))


def apply_widgets_palette(t):
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    pal = dict(t["widgets"])
    try:   # game mode's flag survives a theme switch
        if json.loads((WORKSHOP / "gamemode.json").read_text()).get("on"):
            pal["gameMode"] = True
    except (OSError, ValueError):
        pass
    (WORKSHOP / "palette.json").write_text(json.dumps(pal, indent=2) + "\n")


def apply_kando(t):
    cfg = HOME / ".config" / "kando" / "config.json"
    if not cfg.exists():
        return
    data = json.loads(cfg.read_text())
    for key in ("menuThemeColors", "darkMenuThemeColors"):
        colors = data.get(key) or {}
        colors["workshop-dial"] = t["kando"]
        data[key] = colors
    cfg.write_text(json.dumps(data, indent=2) + "\n")  # Kando watches its config and reloads


wl = load_module("wl", "workshop-wallpaper.py")


def apply(name, veil=True, wallpaper=True, restyle=False):
    """Apply a theme. Switches run one at a time: a second one (a double click, the day/night
    timer, a look change) waits for the first to finish instead of interleaving with it, which
    could leave one theme's colours with another's wallpaper."""
    import fcntl
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    with open(WORKSHOP / ".theme.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _apply(name, veil, wallpaper, restyle)


def _apply(name, veil=True, wallpaper=True, restyle=False):
    t = load(name)

    def prepare():  # nothing here changes the screen, so it runs while the veil fades in
        b = build(t)
        if t["cursor"].startswith("Workshop-Cursor-") and not (HOME / ".icons" / t["cursor"]).is_dir():
            sh(sys.executable, str(SCRIPTS / "workshop-cursors.py"), name)   # recoloured Bibata
        link_fonts(t)
        # theme-specific pieces built by their own scripts (XP: decoration, wallpaper)
        if t.get("decoration", {}).get("build"):
            sh(sys.executable, str(SCRIPTS / t["decoration"]["build"]))
        folder = HOME / "Pictures" / "Wallpapers" / t["wallpapers"]
        if t.get("wallpaperBuild") and not any(folder.glob("*.png")):
            sh(sys.executable, str(SCRIPTS / t["wallpaperBuild"]), str(folder))
        sh("klassy-settings", "-i", str(b["klassy"]))
        return b

    with ThreadPoolExecutor(1) as prep:
        prepared = prep.submit(prepare)
        veiled = veil_in(t, wallpaper) if veil else False
        b = prepared.result()
    current_layout_was = (WORKSHOP / "bar-layout").read_text().strip() if (WORKSHOP / "bar-layout").exists() else "workshop"
    restarted = False
    try:
        ensure_workshop_bar(t)
        if typeface_changes(t) and current_layout_was == t.get("layout", "workshop"):
            # plasmashell keeps the typeface it started with: write the fonts and restart it
            # (under the veil) before anything else talks to it, so nothing it is told is lost
            apply_fonts(t)
            restart_shell()
            restarted = True
        # Config writes that share a file stay in one sequence; independent ones run side by
        # side. kwinrc keys are written first, before Klassy and KWin reload.
        deco = t.get("decoration", {"library": "org.kde.klassy", "theme": "Klassy"})
        switcher = t.get("switcher", "org.workshop.switcher")   # Alt+Tab (kwin/switcher*)
        deco_key = json.dumps([deco, t.get("roundedCorners", True),
                               Path(b["klassy"]).read_text() if "decoration" not in t else "", switcher])
        kw("kwinrc", "TabBox", "LayoutName", switcher)   # read by KWin on the reconfigure below
        kw("ksplashrc", "KSplash", "Theme", t.get("splash", "org.workshop.splash"))   # next login
        kw("ksplashrc", "KSplash", "Engine", "KSplashQML")
        deco_was = DECO_FILE.read_text() if DECO_FILE.exists() else ""
        blur_was = kread("kwinrc", "Effect-better-blur-dx", "BlurStrength")
        kw("kwinrc", "org.kde.kdecoration2", "library", deco["library"])  # an old profile may have Breeze
        kw("kwinrc", "org.kde.kdecoration2", "theme", deco["theme"])
        # no borders on the Workshop themes (Klassy then rounds only the top corners; windows
        # still resize from invisible edges); XP's thin blue frame on XP
        kw("kwinrc", "org.kde.kdecoration2", "BorderSize", deco.get("borderSize", "None"))
        kw("kwinrc", "org.kde.kdecoration2", "BorderSizeAuto", "false")
        corners = t.get("roundedCorners", True)   # the rounded-corners effect (XP: off)
        kw("kwinrc", "Plugins", "kwin4_effect_shapecornersEnabled", "true" if corners else "false")
        kw("kwinrc", "Effect-better-blur-dx", "BlurStrength", bar_blur() or t["blurStrength"])

        def kdeglobals():  # colour scheme, icons and fonts all write kdeglobals
            # the tool skips a scheme that's "already set", even if its colours were rebuilt:
            # forget the current name first so it always writes the colours
            sh("kwriteconfig6", "--file", "kdeglobals", "--group", "General", "--key", "ColorScheme", "--delete")
            sh("plasma-apply-colorscheme", b["scheme"])
            sh("/usr/lib/plasma-changeicons", t["icons"])
            apply_fonts(t)
            clear_app_schemes()

        def kwin():
            # Window colours come from the colour scheme, so between Workshop themes the
            # decoration itself doesn't change: reloading Klassy and reconfiguring KWin (which
            # stalls the compositor for a moment) only happens when it does.
            if deco_key != deco_was:
                if "decoration" not in t:
                    sh("klassy-settings", "-w", tag(t))
                sh("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")
                sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects."
                   + ("loadEffect" if t.get("roundedCorners", True) else "unloadEffect"), "kwin4_effect_shapecorners")
                DECO_FILE.write_text(deco_key)
            if blur_was != str(bar_blur() or t["blurStrength"]):
                sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.reconfigureEffect", "better_blur_dx")

        def plasmashell():  # these all go through plasmashell's scripting, one after another
            apply_colorizer(*b["colorizer"])
            apply_widgets_palette(t)
            apply_desktop(t)
            if wallpaper:
                wl.apply_theme(t["name"])   # also the desktops of screens that are off

        jobs = [kdeglobals, kwin, plasmashell,
                lambda: sh("plasma-apply-desktoptheme", b["plasmaStyle"]),
                lambda: sh("plasma-apply-cursortheme", t["cursor"])]
        with ThreadPoolExecutor(len(jobs)) as pool:
            futures = [pool.submit(j) for j in jobs]
            apply_kando(t)
            kw("konsolerc", "Desktop Entry", "DefaultProfile", b["konsole"])
            ghostty_set_theme(b["ghostty"])
            for f in futures:
                f.result()
        if restyle:   # same colours, new look: the widgets don't see a colour change, so tell them
            wp.notify_widgets(STYLED_WIDGETS)
        (WORKSHOP / "theme").write_text(name + "\n")
        # (no widget stamp: widgets re-read palette.json and the theme when the colour scheme
        # changes, which this switch just did)
        print(f"theme: {t['title']}")
    finally:
        if veiled:
            veil_out(layout_changed=current_layout_was != t.get("layout", "workshop") or restarted)


def set_bar_blur(level):
    """Quick-panel slider: blur behind the bar's pills, 0 (off, solid pills) to 15. Remembered
    across theme switches. Also sets Better Blur DX's strength, which popups and the dock share."""
    try:
        level = max(0, min(15, int(level)))
    except (TypeError, ValueError):
        sys.exit(f"blur: a whole number from 0 to 15, got {level!r}")
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    BLUR_FILE.write_text(f"{level}\n")
    name = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else "graphite"
    if name == "stock":
        return
    t = load(name)
    apply_colorizer(*build_colorizer(t))
    kw("kwinrc", "Effect-better-blur-dx", "BlurStrength", level or t["blurStrength"])
    sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.reconfigureEffect", "better_blur_dx")
    print(f"bar blur: {level}")


# ---- the veil -------------------------------------------------------------------------------
# A theme switch restyles everything at once (colours, Plasma style, icons, cursor, wallpaper,
# widgets), and plasmashell is busy for a moment doing it. The launcher (always running) covers
# every screen with a softly blurred picture of the new theme's wallpaper (scripts/
# workshop-veil.qml), the switch happens underneath, and once plasmashell has settled the veil
# fades away: one smooth dissolve, never a frozen or half-restyled desktop. Without the
# launcher the switch is simply direct.
LAUNCHER = ["qdbus6", "org.workshop.Launcher", "/Launcher"]


def launcher_call(method, *args):
    try:
        r = subprocess.run(LAUNCHER + [f"org.workshop.Launcher.{method}", *args],
                           capture_output=True, text=True, timeout=2)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return r.stdout.strip() if r.returncode == 0 else None


def theme_wallpaper(t):
    """The picture the theme is about to show on the first screen (for the veil)."""
    pics = wl.theme_pictures(t["name"])
    return str(pics[0][1]) if pics else ""


def veil_in(t, wallpaper=True):
    """Fade the veil in; True once it covers the screens (False: no launcher, switch directly)."""
    img = theme_wallpaper(t) if wallpaper else ""
    if launcher_call("veilIn", img, t["colors"]["window"]) is None:
        return False
    deadline = time.monotonic() + 1.0   # picture decode (up to 0.3 s) + the 0.28 s fade
    while time.monotonic() < deadline:
        if launcher_call("veilState") == "shown":
            break
        time.sleep(0.03)
    return True


def plasmashell_ticks():
    try:
        pid = subprocess.run(["pgrep", "-xo", "plasmashell"], capture_output=True, text=True).stdout.split()[0]
        f = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        return pid, int(f[11]) + int(f[12])
    except (IndexError, OSError, ValueError):
        return None, None


def wait_settled(longest):
    """Wait until plasmashell has finished restyling: under a fifth of a core for two samples in
    a row (100 ms each), at least 0.3 s and at most `longest` seconds."""
    hz = os.sysconf("SC_CLK_TCK")
    start = time.monotonic()
    calm = 0
    pid, last = plasmashell_ticks()
    while time.monotonic() - start < longest:
        time.sleep(0.1)
        now_pid, now = plasmashell_ticks()
        busy = now is None or now_pid != pid or (now - last) / hz / 0.1 > 0.2
        pid, last = now_pid, now
        calm = 0 if busy else calm + 1
        if calm >= 2 and time.monotonic() - start >= 0.3:
            return


def veil_out(layout_changed=False):
    # a layout change (to or from XP) restarts plasmashell: give it longer
    wait_settled(6.0 if layout_changed else 2.5)
    time.sleep(0.12)   # one more frame or two for KWin
    launcher_call("veilOut")


# ---- automatic theme by time of day ---------------------------------------------------------
AUTO_FILE = WORKSHOP / "autotheme.json"
AUTO_DEFAULT = {"enabled": False, "day": "mist", "night": "graphite", "dayAt": "07:00",
                "nightAt": "19:00", "last": 0}
UNITS = HOME / ".config" / "systemd" / "user"
AUTO_UNIT = "workshop-autotheme"


def auto_load():
    cfg = dict(AUTO_DEFAULT)
    try:
        cfg.update(json.loads(AUTO_FILE.read_text()))
    except (OSError, ValueError):
        pass
    return cfg


def auto_save(cfg):
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    AUTO_FILE.write_text(json.dumps(cfg, indent=1) + "\n")


def hhmm(v):
    h, m = (int(x) for x in v.split(":"))
    if not (0 <= h < 24 and 0 <= m < 60):
        raise ValueError(v)
    return h, m


def sun_times(lat, lon, day=None):
    """Local sunrise and sunset ("HH:MM", "HH:MM") for a place and date (NOAA's general solar
    equations, good to a minute or two). None if the sun doesn't rise or set that day."""
    import datetime as dt
    import math
    day = day or dt.date.today()
    n = day.timetuple().tm_yday
    g = 2 * math.pi / 365 * (n - 1)
    eqt = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g)
                    - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
    decl = (0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g)
            + 0.000907 * math.sin(2 * g) - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g))
    la = math.radians(lat)
    c = (math.cos(math.radians(90.833)) / (math.cos(la) * math.cos(decl))) - math.tan(la) * math.tan(decl)
    if not -1 <= c <= 1:
        return None
    ha = math.degrees(math.acos(c))
    noon_utc = 720 - 4 * lon - eqt                      # minutes after midnight UTC
    offset = dt.datetime.combine(day, dt.time(12)).astimezone().utcoffset().total_seconds() / 60
    out = []
    for mins in (noon_utc - 4 * ha, noon_utc + 4 * ha):
        m = int(round(mins + offset)) % 1440
        out.append(f"{m // 60:02d}:{m % 60:02d}")
    return tuple(out)


def with_sun(cfg, day=None):
    """The schedule with today's sunrise and sunset in place of the fixed times, if set up."""
    sun = cfg.get("sun")
    if not sun:
        return cfg
    t = sun_times(sun["lat"], sun["lon"], day)
    return {**cfg, "dayAt": t[0], "nightAt": t[1]} if t else cfg


def auto_slot(cfg, now=None):
    """(theme due now, when that period started) for the schedule."""
    import datetime as dt
    now = now or dt.datetime.now()
    cfg = with_sun(cfg, now.date())
    starts = []
    for key, theme in (("dayAt", cfg["day"]), ("nightAt", cfg["night"])):
        h, m = hhmm(cfg[key])
        for back in (0, 1):
            t = (now - dt.timedelta(days=back)).replace(hour=h, minute=m, second=0, microsecond=0)
            if t <= now:
                starts.append((t, theme))
    start, theme = max(starts)
    return theme, start.timestamp()


def auto_units(cfg):
    """A user timer that fires at both switch times, after login, and after a missed switch."""
    UNITS.mkdir(parents=True, exist_ok=True)
    tool = HOME / ".local" / "bin" / "workshop-theme"
    (UNITS / f"{AUTO_UNIT}.service").write_text(
        "[Unit]\nDescription=Workshop theme by time of day\nAfter=plasma-plasmashell.service\n\n"
        f"[Service]\nType=oneshot\nExecStart={tool} auto tick\n")
    (UNITS / f"{AUTO_UNIT}.timer").write_text(
        "[Unit]\nDescription=Workshop theme by time of day\n\n[Timer]\n"
        + ("OnCalendar=*:0/10\n" if cfg.get("sun") else f"OnCalendar=*-*-* {cfg['dayAt']}:00\nOnCalendar=*-*-* {cfg['nightAt']}:00\n") +
        "OnStartupSec=20\nPersistent=true\nAccuracySec=1s\n\n[Install]\nWantedBy=timers.target\n")
    sh("systemctl", "--user", "daemon-reload")


def auto_tick():
    """Apply the scheduled theme once per period. A theme you pick by hand stays until the next
    switch time."""
    cfg = auto_load()
    if not cfg["enabled"]:
        return
    theme, started = auto_slot(cfg)
    if cfg.get("last", 0) >= started:
        return
    for _ in range(60):  # at login, wait for the desktop shell
        if sh("qdbus6", "org.kde.plasmashell", "/PlasmaShell").returncode == 0:
            break
        time.sleep(1)
    current = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else ""
    if theme != current:
        apply(theme)
    cfg["last"] = time.time()
    auto_save(cfg)


def schedule_status(cfg):
    theme, _ = auto_slot(cfg)
    shown = with_sun(cfg)
    return {**{k: shown[k] for k in ("enabled", "day", "night", "dayAt", "nightAt")},
            "sun": bool(cfg.get("sun")), "now": theme}


def auto_cmd(args, a):
    cfg = auto_load()
    if not args:
        print(json.dumps(schedule_status(cfg)))
        return
    themes = {f.stem for f in THEMES.glob("*.json")}
    if args[0] in ("on", "off"):   # both take the schedule options, so edits are kept while off
        for opt, key in (("--day", "day"), ("--night", "night")):
            if opt in a:
                v = a[a.index(opt) + 1] if a.index(opt) + 1 < len(a) else ""
                if v not in themes:
                    sys.exit(f"unknown theme: {v}")
                cfg[key] = v
        if "--no-sun" in a:
            cfg.pop("sun", None)
        if "--sun" in a:
            i = a.index("--sun")
            try:
                lat, lon = float(a[i + 1]), float(a[i + 2])
                if not (-66 <= lat <= 66 and -180 <= lon <= 180):
                    raise ValueError
            except (ValueError, IndexError):
                sys.exit("--sun: latitude and longitude in degrees (latitude between -66 and 66), e.g. --sun 51.5 -0.12")
            cfg["sun"] = {"lat": lat, "lon": lon}
        if "--at" in a:
            i = a.index("--at")
            try:
                hhmm(a[i + 1]); hhmm(a[i + 2])
            except (ValueError, IndexError):
                sys.exit("--at: two times, HH:MM HH:MM (day starts, night starts), e.g. --at 07:00 19:00")
            cfg["dayAt"], cfg["nightAt"] = a[i + 1], a[i + 2]
    if args[0] == "on":
        cfg["enabled"], cfg["last"] = True, 0
        auto_save(cfg)
        auto_units(cfg)
        sh("systemctl", "--user", "enable", "--now", f"{AUTO_UNIT}.timer")
        sh("systemctl", "--user", "restart", f"{AUTO_UNIT}.timer")  # pick up new times
        shown = with_sun(cfg)
        print(f"auto theme: {cfg['day']} from {shown['dayAt']}, {cfg['night']} from {shown['nightAt']}"
              + (" (sunrise and sunset)" if cfg.get("sun") else ""))
        auto_tick()
    elif args[0] == "off":
        cfg["enabled"] = False
        auto_save(cfg)
        sh("systemctl", "--user", "disable", "--now", f"{AUTO_UNIT}.timer")
        print("auto theme: off")
    elif args[0] == "tick":
        auto_tick()
    else:
        sys.exit(__doc__)


# ---- main -------------------------------------------------------------------------------------
def theme_list():
    """Every theme in presets/themes, in their order: name, title, description and the swatch
    the pickers draw (from the theme's "swatch", else from its colours)."""
    out = []
    for f in THEMES.glob("*.json"):
        try:
            t = json.loads(f.read_text())
        except (OSError, ValueError):
            continue
        c = t.get("colors", {})
        base, accent = c.get("window", "#202020"), c.get("accent", "#888888")
        sw = {"color": wp.hex_(wp.mix(wp.hex_to_rgb(base), wp.hex_to_rgb(accent), 0.12)),
              "ring": accent, "base": base, "accent": accent, **t.get("swatch", {})}
        out.append({"name": t["name"], "title": t.get("title", t["name"].title()),
                    "description": t.get("description", ""), "order": t.get("order", 80), **sw})
    return sorted(out, key=lambda t: (t["order"], t["name"]))


def main():
    a = sys.argv[1:]
    flags = {x for x in a if x.startswith("--")}
    args = [x for x in a if not x.startswith("--")]
    if not args or args[0] in ("-h", "help"):
        sys.exit(__doc__)
    cmd = args[0]
    if cmd == "list":
        themes = theme_list()
        if "--json" in flags:   # for the theme switcher and the quick panel
            if "--picker" in flags:
                f = WORKSHOP / "theme"
                print(json.dumps({"themes": themes, "current": f.read_text().strip() if f.exists() else "",
                                  "style": current_style(), "auto": schedule_status(auto_load())}))
            else:
                print(json.dumps(themes))
        else:
            for t in themes:
                print(f"{t['name']:10} {t['title']:12} {t['description']}")
    elif cmd == "current":
        f = WORKSHOP / "theme"
        print(f.read_text().strip() if f.exists() else "none")
    elif cmd == "build":
        for f in sorted(THEMES.glob("*.json")):
            build(json.loads(f.read_text()))
            print("built", f.stem)
    elif cmd == "blur":
        if len(args) > 1:
            set_bar_blur(args[1])
        else:
            print(bar_blur())
    elif cmd == "delete":
        sys.argv = [sys.argv[0]] + a[1:]
        load_module("tdel", "workshop-theme-delete.py").main()
    elif cmd == "style":
        if len(args) > 1:
            wp.detach_from_plasmashell()   # re-applying may restart plasmashell
            set_style(args[1])
        else:
            print(current_style())
    elif cmd == "auto":
        if args[1:2] == ["on"]:
            wp.detach_from_plasmashell()   # turning it on applies the scheduled theme now
        auto_cmd(args[1:], a)
    elif cmd == "snapshot":
        cur = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else "graphite"
        for f in sorted(THEMES.glob("*.json")):
            apply(f.stem, veil=False)
            time.sleep(2)
            sh("konsave", "-s", f"workshop-{f.stem}", "-f", quiet=False)
        if cur != "stock":
            apply(cur, veil=False)
    else:
        # a theme switch may rebuild the bar and restart plasmashell: never run that inside it
        wp.detach_from_plasmashell()
        # behind the veil by default; --instant switches directly
        apply(cmd, veil="--instant" not in flags, wallpaper="--no-wallpaper" not in flags)


if __name__ == "__main__":
    main()
