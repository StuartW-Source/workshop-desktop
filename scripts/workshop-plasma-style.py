#!/usr/bin/env python3
"""Generate a small Plasma style ("desktop theme") per Workshop theme: rounded popups.

    workshop-plasma-style.py <theme-name> [colors-file]

Writes ~/.local/share/plasma/desktoptheme/workshop-<name>/ with:
  dialogs/background.svg  (+ translucent/ and solid/ variants)  bar popups, rounded
  widgets/tooltip.svg     (+ translucent/)                        tooltips, rounded
  colors                  optional: Plasma-only colours (Mist: light bar and popups while
                          apps stay dark); without it Plasma follows the system scheme
Everything else falls back to the stock Breeze style. Frames are drawn with the
ColorScheme-* stylesheet classes, so they take the colours Plasma gives them.

Each frame has the nine FrameSvg pieces (topleft, top, ..., center), hint-*-margin elements
for the content padding, matching mask-* pieces (so blur behind a popup follows the rounded
shape) and shadow-* pieces (a soft shadow KWin draws around the popup).
"""
import json
import shutil
import sys
from pathlib import Path

HOME = Path.home()
STYLES = HOME / ".local" / "share" / "plasma" / "desktoptheme"

STYLE_CSS = """<style type="text/css" id="current-color-scheme">
.ColorScheme-Background { color:#232629; }
.ColorScheme-Text { color:#eff0f1; }
</style>"""


def frame_svg(radius, pad=0, fill_opacity=1, edge_opacity=0, shadow=0, shadow_opacity=0, states=None):
    """One SVG holding the frame, mask and shadow pieces for a rounded rectangle.
    With `states` ({prefix: (css class, opacity)}), only those prefixed frames are drawn
    (task-manager highlights: hover-, focus-, ...)."""
    R, S = radius, shadow
    out = []

    def piece(prefix, ox, oy, fill_attrs, edge):
        """Nine pieces of a rounded frame laid out from (ox, oy), each 2R wide/high."""
        e = edge
        g = []
        # corners: quarter discs, with the hairline following the arc
        # corners: quarter discs; the hairline is a 1 px quarter ring (filled, not stroked, so
        # every piece's bounds stay exactly R x R)
        r1 = R - 1
        arcs = {  # name: (disc, ring, x, y)
            "topleft": (f"M{R},{R} L0,{R} A{R},{R} 0 0 1 {R},0 Z",
                        f"M0,{R} A{R},{R} 0 0 1 {R},0 L{R},1 A{r1},{r1} 0 0 0 1,{R} Z", 0, 0),
            "topright": (f"M0,{R} L0,0 A{R},{R} 0 0 1 {R},{R} Z",
                         f"M0,0 A{R},{R} 0 0 1 {R},{R} L{R - 1},{R} A{r1},{r1} 0 0 0 0,1 Z", 2 * R, 0),
            "bottomleft": (f"M{R},0 L{R},{R} A{R},{R} 0 0 1 0,0 Z",
                           f"M{R},{R} A{R},{R} 0 0 1 0,0 L1,0 A{r1},{r1} 0 0 0 {R},{R - 1} Z", 0, 2 * R),
            "bottomright": (f"M0,0 L{R},0 A{R},{R} 0 0 1 0,{R} Z",
                            f"M{R},0 A{R},{R} 0 0 1 0,{R} L0,{R - 1} A{r1},{r1} 0 0 0 {R - 1},0 Z", 2 * R, 2 * R),
        }
        for name, (shape, ring, x, y) in arcs.items():
            g.append(f'<g id="{prefix}{name}" transform="translate({ox + x},{oy + y})">'
                     f'<path d="{shape}" {fill_attrs}/>'
                     + (f'<path d="{ring}" class="ColorScheme-Text" fill="currentColor" fill-opacity="{e}"/>' if e else "")
                     + '</g>')
        sides = {  # x, y, w, h, hairline rect (x, y, w, h) in local coords
            "top": (R, 0, R, R, (0, 0, R, 1)),
            "bottom": (R, 2 * R, R, R, (0, R - 1, R, 1)),
            "left": (0, R, R, R, (0, 0, 1, R)),
            "right": (2 * R, R, R, R, (R - 1, 0, 1, R)),
            "center": (R, R, R, R, None),
        }
        for name, (x, y, w, h, line) in sides.items():
            g.append(f'<g id="{prefix}{name}" transform="translate({ox + x},{oy + y})">'
                     f'<rect width="{w}" height="{h}" {fill_attrs}/>'
                     + (f'<rect x="{line[0]}" y="{line[1]}" width="{line[2]}" height="{line[3]}" class="ColorScheme-Text" '
                        f'fill="currentColor" fill-opacity="{e}"/>' if e and line else "")
                     + '</g>')
        return g

    if states:
        for i, (prefix, (cls, op)) in enumerate(states.items()):
            out += piece(prefix + "-", i * 4 * R, 0, f'class="{cls}" fill="currentColor" fill-opacity="{op}"', 0)
        # grouped-task arrows (small triangles), as in Breeze
        y = 3 * R
        tri = {"top": "M0,6 L6,0 L12,6 Z", "bottom": "M0,0 L12,0 L6,6 Z",
               "left": "M6,0 L6,12 L0,6 Z", "right": "M0,0 L6,6 L0,12 Z"}
        for i, (side, d) in enumerate(tri.items()):
            out.append(f'<g id="group-expander-{side}" transform="translate({i * 16},{y})">'
                       f'<path d="{d}" class="ColorScheme-Text" fill="currentColor" fill-opacity="0.7"/></g>')
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{max(len(states) * 4 * R, 64)}" height="{3 * R + 16}">\n'
                + STYLE_CSS.replace(".ColorScheme-Text", ".ColorScheme-Highlight { color:#3daee9; }\n.ColorScheme-NegativeText { color:#da4453; }\n.ColorScheme-Text")
                + "\n" + "\n".join(out) + "\n</svg>\n")
    fill = f'class="ColorScheme-Background" fill="currentColor" fill-opacity="{fill_opacity}"'
    out += piece("", 0, 0, fill, edge_opacity)
    out += piece("mask-", 4 * R, 0, 'fill="#000000"', 0)
    # content padding (smaller than the corner radius, so content isn't pushed in too far)
    for side, (x, y, w, h) in {"top": (0, 4 * R, 4, pad), "bottom": (8, 4 * R, 4, pad),
                               "left": (16, 4 * R, pad, 4), "right": (16 + pad + 4, 4 * R, pad, 4)}.items():
        out.append(f'<rect id="hint-{side}-margin" x="{x}" y="{y}" width="{w}" height="{h}" fill="none"/>')

    # shadow: S px soft falloff around the frame
    oy = 5 * R
    a = shadow_opacity
    out.append(f'<defs>'
               f'<radialGradient id="sc" cx="1" cy="1" r="1"><stop offset="0" stop-opacity="{a}"/><stop offset="1" stop-opacity="0"/></radialGradient>'
               f'<linearGradient id="sv" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-opacity="{a}"/><stop offset="1" stop-opacity="0"/></linearGradient>'
               f'</defs>')
    def corner(name, x, y, rot):
        return (f'<g id="shadow-{name}" transform="translate({x},{y})"><rect width="{S}" height="{S}" fill="url(#sc)" '
                f'transform="rotate({rot} {S / 2} {S / 2})"/></g>')
    def side(name, x, y, rot, w, h):
        return (f'<g id="shadow-{name}" transform="translate({x},{y})"><rect width="{w}" height="{h}" fill="url(#sv)" '
                f'transform="rotate({rot} {w / 2} {h / 2})"/></g>')
    out += [corner("topleft", 0, oy, 0), corner("topright", 2 * S, oy, 90),
            corner("bottomright", 2 * S, oy + 2 * S, 180), corner("bottomleft", 0, oy + 2 * S, 270),
            side("top", S, oy, 0, S, S), side("right", 2 * S, oy + S, 90, S, S),
            side("bottom", S, oy + 2 * S, 180, S, S), side("left", 0, oy + S, 270, S, S),
            f'<rect id="shadow-center" x="{S}" y="{oy + S}" width="{S}" height="{S}" fill="none"/>']
    # the shadow starts a little inside the frame, so it tucks under the rounded corners
    tuck = max(2, R // 3)
    for s_, (x, y, w, h) in {"top": (0, oy + 3 * S, 2, S - tuck), "bottom": (4, oy + 3 * S, 2, S - tuck),
                             "left": (8, oy + 3 * S, S - tuck, 2), "right": (8 + S, oy + 3 * S, S - tuck, 2)}.items():
        out.append(f'<rect id="shadow-hint-{s_}-margin" x="{x}" y="{y}" width="{w}" height="{h}" fill="none"/>')

    width, height = max(8 * R, 3 * S + 40), 5 * R + 4 * S
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}">\n'
            + STYLE_CSS + "\n" + "\n".join(out) + "\n</svg>\n")


def build(name, title, colors_file=None, radius=16):
    d = STYLES / f"workshop-{name}"
    if d.exists():
        shutil.rmtree(d)
    (d / "dialogs").mkdir(parents=True)
    meta = {"KPlugin": {"Id": f"workshop-{name}", "Name": f"Workshop {title}",
                        "Description": "Rounded popups for the Workshop desktop",
                        "Authors": [{"Name": "Workshop desktop"}], "License": "GPL-2.0-or-later",
                        "Version": "1.0", "Category": ""},
            "X-Plasma-API-Minimum-Version": "6.0"}
    (d / "metadata.json").write_text(json.dumps(meta, indent=2) + "\n")
    # pieces: (relative path, radius, padding, fill opacity, edge opacity, shadow size, shadow opacity)
    dialog = dict(radius=radius, pad=10, edge_opacity=0.10, shadow=28, shadow_opacity=0.32)
    tip = dict(radius=max(10, radius - 4), pad=7, edge_opacity=0.10, shadow=18, shadow_opacity=0.25)
    files = {
        "dialogs/background.svg": dict(dialog, fill_opacity=1),
        "solid/dialogs/background.svg": dict(dialog, fill_opacity=1),
        "translucent/dialogs/background.svg": dict(dialog, fill_opacity=0.94),
        "widgets/tooltip.svg": dict(tip, fill_opacity=1),
        "solid/widgets/tooltip.svg": dict(tip, fill_opacity=1),
        "translucent/widgets/tooltip.svg": dict(tip, fill_opacity=0.94),
    }
    # the dock (a floating panel): a rounded pill, slightly translucent so blur shows through
    panel = dict(radius=18, pad=6, edge_opacity=0.10, shadow=24, shadow_opacity=0.30)
    files.update({
        "widgets/panel-background.svg": dict(panel, fill_opacity=1),
        "solid/widgets/panel-background.svg": dict(panel, fill_opacity=1),
        "translucent/widgets/panel-background.svg": dict(panel, fill_opacity=0.86),
    })
    # task manager highlights: soft rounded tints instead of Breeze's square ones
    tasks = {"normal": ("ColorScheme-Text", 0.0), "hover": ("ColorScheme-Text", 0.10),
             "focus": ("ColorScheme-Text", 0.16), "attention": ("ColorScheme-NegativeText", 0.30),
             "minimized": ("ColorScheme-Text", 0.0), "progress": ("ColorScheme-Highlight", 0.35)}
    files["widgets/tasks.svg"] = dict(radius=10, states=tasks)
    for rel, kw in files.items():
        f = d / rel
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(frame_svg(**kw))
    if colors_file:
        shutil.copy(colors_file, d / "colors")
    return f"workshop-{name}"


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    print(build(sys.argv[1], sys.argv[1].title(), sys.argv[2] if len(sys.argv) > 2 else None))
