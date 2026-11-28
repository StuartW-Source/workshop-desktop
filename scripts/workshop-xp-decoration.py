#!/usr/bin/env python3
"""Window decoration for the XP theme: an Aurorae (SVG) theme in the style of the early-2000s
blue title bars. Drawn here from scratch (no original artwork used): a glossy blue gradient
title bar with rounded top corners, thin blue window frame, square blue minimise / maximise
buttons and a red-orange close button with white glyphs. Inactive windows get a pale
lavender-blue version.

    workshop-xp-decoration.py          write presets/aurorae/WorkshopXP and install it to
                                       ~/.local/share/aurorae/themes/WorkshopXP

KWin id: __aurorae__svg__WorkshopXP (set by workshop-theme for the XP theme).
"""
import shutil
from pathlib import Path

NAME = "WorkshopXP"
REPO = Path(__file__).resolve().parent.parent
SRC = REPO / "presets" / "aurorae" / NAME
DEST = Path.home() / ".local" / "share" / "aurorae" / "themes" / NAME

TOP = 29        # title bar: edge 4 + title 22 + edge 3
SIDE = 4        # left / right / bottom frame
RADIUS = 7      # rounded top corners
BTN = 21

# (top highlight, upper, middle, lower glow, bottom) for the title gradient; frame (outer, inner)
ACTIVE = {"stops": ["#3b8dfa", "#0b5ff0", "#0055ea", "#0a64f6", "#0042cc"], "frame": ("#0032c0", "#1c6cf0"),
          "text": "255,255,255", "shadow": "10,24,100"}
INACTIVE = {"stops": ["#a8c2f2", "#8aa9e6", "#7d9fe2", "#89aaea", "#7393d8"], "frame": ("#6f8fd6", "#93b0ea"),
            "text": "216,228,248", "shadow": "90,110,170"}


def gradient(gid, stops, x1=0, y1=0, x2=0, y2=1):
    offs = [0, 0.12, 0.5, 0.86, 1]
    s = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in zip(offs, stops))
    return f'<linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{s}</linearGradient>'


def frame_parts(prefix, pal, x0, rounded=True):
    """The nine FrameSvg pieces for one state, laid out from x0. Returns (defs, body)."""
    g = f"g-{prefix}"
    outer, inner = pal["frame"]
    defs = gradient(g, pal["stops"])
    r = RADIUS if rounded else 0
    w = 16   # width of the corner pieces (≥ the radius) and of the stretchable middle
    b = []
    # top-left: rounded corner, title gradient, dark outline
    tl = (f'<path d="M{x0} {TOP} V{r} Q{x0} 0 {x0 + r} 0 H{x0 + w} V{TOP} Z" fill="url(#{g})"/>'
          f'<path d="M{x0 + 0.5} {TOP} V{r} Q{x0 + 0.5} 0.5 {x0 + r} 0.5 H{x0 + w}" fill="none" stroke="{outer}" stroke-width="1"/>'
          f'<path d="M{x0 + 1.5} {TOP} V{r + 0.5} Q{x0 + 1.5} 1.5 {x0 + r + 0.5} 1.5 H{x0 + w}" fill="none" stroke="#ffffff" stroke-opacity="0.35" stroke-width="1"/>')
    b.append(f'<g id="{prefix}-topleft">{tl}</g>')
    x = x0 + w
    b.append(f'<g id="{prefix}-top"><rect x="{x}" y="0" width="{w}" height="{TOP}" fill="url(#{g})"/>'
             f'<rect x="{x}" y="0" width="{w}" height="1" fill="{outer}"/>'
             f'<rect x="{x}" y="1" width="{w}" height="1" fill="#ffffff" fill-opacity="0.35"/></g>')
    x += w
    tr = (f'<path d="M{x} 0 H{x + w - r} Q{x + w} 0 {x + w} {r} V{TOP} H{x} Z" fill="url(#{g})"/>'
          f'<path d="M{x} 0.5 H{x + w - r} Q{x + w - 0.5} 0.5 {x + w - 0.5} {r} V{TOP}" fill="none" stroke="{outer}" stroke-width="1"/>'
          f'<path d="M{x} 1.5 H{x + w - r - 0.5} Q{x + w - 1.5} 1.5 {x + w - 1.5} {r + 0.5} V{TOP}" fill="none" stroke="#ffffff" stroke-opacity="0.35" stroke-width="1"/>')
    b.append(f'<g id="{prefix}-topright">{tr}</g>')
    # sides and bottom: a 4 px frame, dark outside, lighter blue inside
    y = TOP + 20
    def side(x, flip=False):
        cols = [outer, inner, inner, outer] if not flip else [outer, inner, inner, outer]
        return "".join(f'<rect x="{x + i}" y="{y}" width="1" height="{w}" fill="{c}"/>' for i, c in enumerate(cols))
    b.append(f'<g id="{prefix}-left">{side(x0)}</g>')
    b.append(f'<g id="{prefix}-center"><rect x="{x0 + SIDE}" y="{y}" width="{w}" height="{w}" fill="{inner}"/></g>')
    b.append(f'<g id="{prefix}-right">{side(x0 + SIDE + w)}</g>')
    y2 = y + w
    def bottom(x, width):
        return "".join(f'<rect x="{x}" y="{y2 + i}" width="{width}" height="1" fill="{c}"/>'
                       for i, c in enumerate([inner, inner, inner, outer]))
    b.append(f'<g id="{prefix}-bottomleft">{bottom(x0, SIDE)}'
             f'<rect x="{x0}" y="{y2}" width="1" height="{SIDE}" fill="{outer}"/></g>')
    b.append(f'<g id="{prefix}-bottom">{bottom(x0 + SIDE, w)}</g>')
    b.append(f'<g id="{prefix}-bottomright">{bottom(x0 + SIDE + w, SIDE)}'
             f'<rect x="{x0 + SIDE + w + SIDE - 1}" y="{y2}" width="1" height="{SIDE}" fill="{outer}"/></g>')
    return defs, "".join(b)


def decoration_svg():
    defs, body = [], []
    for i, (prefix, pal, rounded) in enumerate([("decoration", ACTIVE, True), ("decoration-inactive", INACTIVE, True),
                                                ("decoration-maximized", ACTIVE, False),
                                                ("decoration-maximized-inactive", INACTIVE, False)]):
        d, b = frame_parts(prefix, pal, i * 80, rounded)
        defs.append(d)
        body.append(b)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="320" height="80" viewBox="0 0 320 80">'
            f'<defs>{"".join(defs)}</defs>{"".join(body)}</svg>\n')


# ---- buttons ----------------------------------------------------------------------------------
BLUE = {"normal": ("#5d9cfb", "#2a6ae6", "#1650d6"), "hover": ("#86b6ff", "#3f80f2", "#2560e0"),
        "pressed": ("#1d55cc", "#2a62da", "#4a86f0"), "inactive": ("#b6cbf2", "#93afe6", "#86a3df")}
RED = {"normal": ("#f0906c", "#e1562c", "#c23c16"), "hover": ("#ffb08c", "#f06a3e", "#d24a20"),
       "pressed": ("#b8380f", "#cc4a22", "#e66a40"), "inactive": ("#e9b8a8", "#d99a86", "#cf8a74")}


def glyph(kind, x, y, colour):
    s = f'stroke="{colour}" fill="none" stroke-linecap="square"'
    if kind == "close":
        return f'<path d="M{x + 6} {y + 6}L{x + 15} {y + 15}M{x + 15} {y + 6}L{x + 6} {y + 15}" {s} stroke-width="2.2"/>'
    if kind == "minimize":
        return f'<rect x="{x + 5}" y="{y + 13}" width="7" height="2.5" fill="{colour}"/>'
    if kind == "maximize":
        return (f'<rect x="{x + 5.5}" y="{y + 5.5}" width="10" height="10" {s} stroke-width="1.2"/>'
                f'<rect x="{x + 5}" y="{y + 5}" width="11" height="2.5" fill="{colour}"/>')
    # restore: two overlapping windows
    return (f'<rect x="{x + 8.5}" y="{y + 4.5}" width="8" height="7" {s} stroke-width="1.2"/>'
            f'<rect x="{x + 8}" y="{y + 4}" width="9" height="2" fill="{colour}"/>'
            f'<rect x="{x + 4.5}" y="{y + 9.5}" width="8" height="7" fill="none" stroke="{colour}" stroke-width="1.2"/>'
            f'<rect x="{x + 4}" y="{y + 9}" width="9" height="2" fill="{colour}"/>')


def button_svg(kind):
    pal = RED if kind == "close" else BLUE
    states = [("active", "normal", "#ffffff"), ("hover", "hover", "#ffffff"), ("pressed", "pressed", "#ffffff"),
              ("inactive", "inactive", "#ffffff"), ("hover-inactive", "hover", "#ffffff"),
              ("pressed-inactive", "pressed", "#ffffff"), ("deactivated", "inactive", "#e8eefc"),
              ("deactivated-inactive", "inactive", "#e8eefc")]
    defs, body = [], []
    for i, (state, look, ink) in enumerate(states):
        x = i * (BTN + 4)
        top, mid, bot = pal[look]
        gid = f"b{i}"
        defs.append(f'<linearGradient id="{gid}" x1="0" y1="0" x2="1" y2="1">'
                    f'<stop offset="0" stop-color="{top}"/><stop offset="0.55" stop-color="{mid}"/>'
                    f'<stop offset="1" stop-color="{bot}"/></linearGradient>')
        body.append(f'<g id="{state}-center">'
                    f'<rect x="{x + 0.5}" y="0.5" width="{BTN - 1}" height="{BTN - 1}" rx="3" fill="url(#{gid})" '
                    f'stroke="#ffffff" stroke-width="1"/>'
                    f'{glyph(kind, x, 0, ink)}</g>')
    w = len(states) * (BTN + 4)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{BTN}" viewBox="0 0 {w} {BTN}">'
            f'<defs>{"".join(defs)}</defs>{"".join(body)}</svg>\n')


# ---- taskbar buttons (Plasma style widgets/tasks.svg) ------------------------------------------
# prefix: (gradient top -> bottom, border, top highlight, bottom shade)
TASKS = {
    "normal": (["#4a8ef7", "#3c80f1", "#3477ea", "#2f6fe2"], "#1c4cc0", "#8dbcff", "#2560d2"),
    "minimized": (["#4a8ef7", "#3c80f1", "#3477ea", "#2f6fe2"], "#1c4cc0", "#8dbcff", "#2560d2"),
    "hover": (["#68a6ff", "#559af9", "#4a8ff3", "#4386ec"], "#2358cc", "#b2d3ff", "#3473de"),
    "focus": (["#1a46b4", "#1e4fc2", "#2155c8", "#2358cc"], "#10358f", "#123a9c", "#2c66dc"),
    "attention": (["#ffb35a", "#f79a32", "#ef8a1f", "#e47c12"], "#b45a06", "#ffd7a0", "#d06e0c"),
    "progress": (["#6ccf5c", "#4fbb3e", "#43ad33", "#3aa02c"], "#2a7a1f", "#a9eb9c", "#36952a"),
}


def task_svg():
    """Nine-piece frames per state: 2 px rounded border, glossy vertical gradient in the centre,
    content margins from hint elements."""
    defs, body = [], []
    for i, (prefix, (stops, border, hi, shade)) in enumerate(TASKS.items()):
        ox = i * 40
        gid = f"t{i}"
        defs.append(f'<linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1">'
                    + "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in zip((0, 0.3, 0.7, 1), stops))
                    + '</linearGradient>')
        def g(name, x, y, w, h, inner):
            body.append(f'<g id="{prefix}-{name}" transform="translate({ox + x},{y})">{inner}</g>')
        r = lambda x, y, w, h, c: f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{c}"/>'
        g("topleft", 0, 0, 2, 2, r(1, 0, 1, 1, border) + r(0, 1, 1, 1, border) + r(1, 1, 1, 1, hi))
        g("top", 2, 0, 16, 2, r(0, 0, 16, 1, border) + r(0, 1, 16, 1, hi))
        g("topright", 18, 0, 2, 2, r(0, 0, 1, 1, border) + r(1, 1, 1, 1, border) + r(0, 1, 1, 1, hi))
        g("left", 0, 2, 2, 16, r(0, 0, 1, 16, border) + r(1, 0, 1, 16, hi) + f'<rect x="1" y="0" width="1" height="16" fill="url(#{gid})" fill-opacity="0.6"/>')
        g("center", 2, 2, 16, 16, f'<rect width="16" height="16" fill="url(#{gid})"/>')
        g("right", 18, 2, 2, 16, r(1, 0, 1, 16, border) + f'<rect x="0" y="0" width="1" height="16" fill="url(#{gid})"/>')
        g("bottomleft", 0, 18, 2, 2, r(0, 0, 1, 1, border) + r(1, 1, 1, 1, border) + r(1, 0, 1, 1, shade))
        g("bottom", 2, 18, 16, 2, r(0, 0, 16, 1, shade) + r(0, 1, 16, 1, border))
        g("bottomright", 18, 18, 2, 2, r(1, 0, 1, 1, border) + r(0, 1, 1, 1, border) + r(0, 0, 1, 1, shade))
        # content margins: room around the icon and label
        for side, (w, h) in {"left": (6, 1), "right": (6, 1), "top": (1, 3), "bottom": (1, 3)}.items():
            body.append(f'<rect id="{prefix}-hint-{side}-margin" x="{ox}" y="{24 + list("lrtb").index(side[0]) * 6}" '
                        f'width="{w}" height="{h}" fill="none"/>')
    # grouped-task arrows
    tri = {"top": "M0,6 L6,0 L12,6 Z", "bottom": "M0,0 L12,0 L6,6 Z", "left": "M6,0 L6,12 L0,6 Z", "right": "M0,0 L6,6 L0,12 Z"}
    for i, (side, d) in enumerate(tri.items()):
        body.append(f'<g id="group-expander-{side}" transform="translate({i * 16},60)"><path d="{d}" fill="#ffffff"/></g>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{len(TASKS) * 40}" height="80">'
            f'<defs>{"".join(defs)}</defs>{"".join(body)}</svg>\n')


def flat_panel_svg():
    """A taskbar background with no margins (Panel Colorizer draws the gradient on top); the
    Workshop style's panel background is a padded pill made for the floating dock."""
    parts = "".join(f'<rect id="{n}" x="{i * 2}" y="0" width="1" height="1" fill="#245edb" fill-opacity="0.01"/>'
                    for i, n in enumerate(("topleft", "top", "topright", "left", "center", "right",
                                           "bottomleft", "bottom", "bottomright")))
    hints = "".join(f'<rect id="hint-{s}-margin" x="{i * 2}" y="4" width="1" height="1" fill="none"/>'
                    for i, s in enumerate(("top", "bottom", "left", "right")))
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="20" height="8">{parts}{hints}</svg>\n'


def write_task_buttons(style_dir):
    """XP-style window buttons and a flat, margin-free taskbar, into a Plasma style folder."""
    d = Path(style_dir)
    f = d / "widgets" / "tasks.svg"
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(task_svg())
    for rel in ("widgets/panel-background.svg", "solid/widgets/panel-background.svg",
                "translucent/widgets/panel-background.svg"):
        (d / rel).parent.mkdir(parents=True, exist_ok=True)
        (d / rel).write_text(flat_panel_svg())


RC = f"""[General]
ActiveTextColor={ACTIVE['text']}
InactiveTextColor={INACTIVE['text']}
UseTextShadow=true
ActiveTextShadowColor={ACTIVE['shadow']}
InactiveTextShadowColor={INACTIVE['shadow']}
TextShadowOffsetX=1
TextShadowOffsetY=1
TitleAlignment=Left
TitleVerticalAlignment=Center
Animation=120
DecorationPosition=0

[Layout]
BorderLeft={SIDE}
BorderRight={SIDE}
BorderBottom={SIDE}
TitleEdgeTop=4
TitleEdgeBottom=3
TitleEdgeLeft=6
TitleEdgeRight=5
TitleEdgeTopMaximized=2
TitleEdgeBottomMaximized=2
TitleEdgeLeftMaximized=4
TitleEdgeRightMaximized=3
TitleBorderLeft=6
TitleBorderRight=6
TitleHeight=22
ButtonWidth={BTN}
ButtonHeight={BTN}
ButtonSpacing=2
ButtonMarginTop=1
ButtonMarginTopMaximized=1
ExplicitButtonSpacer=8
PaddingTop=0
PaddingBottom=0
PaddingLeft=0
PaddingRight=0
"""

METADATA = f"""[Desktop Entry]
Name=Workshop XP
Comment=Blue glossy title bars in the style of the early 2000s (Workshop XP theme)
X-KDE-PluginInfo-Author=Workshop
X-KDE-PluginInfo-Name={NAME}
X-KDE-PluginInfo-Version=1.0
X-KDE-PluginInfo-License=GPL
X-Plasma-API=declarativeappletscript
"""


def main():
    SRC.mkdir(parents=True, exist_ok=True)
    (SRC / "decoration.svg").write_text(decoration_svg())
    for kind in ("close", "minimize", "maximize", "restore"):
        (SRC / f"{kind}.svg").write_text(button_svg(kind))
    (SRC / f"{NAME}rc").write_text(RC)
    (SRC / "metadata.desktop").write_text(METADATA)
    shutil.rmtree(DEST, ignore_errors=True)
    DEST.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(SRC, DEST)
    print(f"installed {DEST}")


if __name__ == "__main__":
    main()
