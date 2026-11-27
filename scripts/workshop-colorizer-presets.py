#!/usr/bin/env python3
"""Generate the Workshop Panel Colorizer presets and link them into ~/.config.

Presets are partial configs: Panel Colorizer merges them with its own defaults.
For now they use system colours, so they follow the Plasma colour scheme. Phase 4/5
will feed them a palette instead.

Usage: workshop-colorizer-presets.py [--no-install]
"""
import json
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "presets" / "panel-colorizer"
INSTALL_DIR = Path.home() / ".config" / "panel-colorizer" / "presets"

ISLANDS = "Workshop Islands"
SOLID = "Workshop Solid"


def color(system="backgroundColor", cset="Window", alpha=1.0, custom=None, enabled=True):
    return {
        "enabled": enabled,
        "sourceType": 0 if custom else 1,  # 0 = custom, 1 = system colour
        "systemColor": system,
        "systemColorSet": cset,
        "custom": custom or "#000000",
        "alpha": alpha,
    }


def corners(r):
    return {"enabled": r > 0, "corner": {k: r for k in ("topLeft", "topRight", "bottomRight", "bottomLeft")}}


def sides(top=0, bottom=0, left=0, right=0):
    return {"enabled": any((top, bottom, left, right)),
            "side": {"top": top, "bottom": bottom, "left": left, "right": right}}


def shadow(alpha, size, y=0):
    return {
        "background": {"enabled": alpha > 0, "color": color(custom="#000000", alpha=alpha),
                       "size": size, "xOffset": 0, "yOffset": y},
        "foreground": {"enabled": False, "color": color(custom="#000000"),
                       "size": 4, "xOffset": 0, "yOffset": 0},
    }


def border(width, col):
    return {"enabled": width > 0, "width": width, "color": col, "customSides": False}


def islands():
    return {
        # Faint tint + blur across the whole bar, so the gaps between islands are frosted.
        "panel": {"normal": {
            "enabled": True,
            "blurBehind": True,
            "backgroundColor": color("backgroundColor", "Window", 0.18),
            "foregroundColor": color("textColor", "Window", enabled=False),
            "radius": corners(0),
            "border": border(0, color("highlightColor", "View")),
            "shadow": shadow(0, 0),
        }},
        "widgets": {"normal": {
            "enabled": True,
            "blurBehind": True,
            "backgroundColor": color("backgroundColor", "Window", 0.88),
            "foregroundColor": color("textColor", "Window", enabled=False),
            "radius": corners(12),
            "margin": sides(top=4, bottom=4),
            "padding": sides(left=4, right=4),
            "spacing": 6,
            "border": border(1, color("highlightColor", "View", 0.35)),
            "shadow": shadow(0.45, 8, 1),
        }},
        "trayWidgets": {"normal": {"enabled": False}},
        "nativePanel": {
            "background": {"enabled": True, "opacity": 0, "shadow": False},
            "floatingDialogs": True,
            "floatingDialogsAllowOverride": False,
            "fillAreaOnDeFloat": True,
        },
    }


def solid():
    return {
        "panel": {"normal": {
            "enabled": True,
            "blurBehind": False,
            "backgroundColor": color("backgroundColor", "Window", 1.0),
            "foregroundColor": color("textColor", "Window", enabled=False),
            "radius": corners(0),
            "border": border(0, color("highlightColor", "View")),
            "shadow": shadow(0.4, 6),
        }},
        "widgets": {"normal": {
            "enabled": True,
            "blurBehind": False,
            "backgroundColor": color("backgroundColor", "Button", 0.55),
            "foregroundColor": color("textColor", "Window", enabled=False),
            "radius": corners(8),
            "margin": sides(top=5, bottom=5),
            "padding": sides(left=4, right=4),
            "spacing": 6,
            "border": border(0, color("highlightColor", "View")),
            "shadow": shadow(0, 0),
        }},
        "trayWidgets": {"normal": {"enabled": False}},
        "nativePanel": {
            "background": {"enabled": True, "opacity": 0, "shadow": False},
            "floatingDialogs": True,
            "floatingDialogsAllowOverride": False,
            "fillAreaOnDeFloat": True,
        },
    }


def main():
    install = "--no-install" not in sys.argv
    for name, build in ((ISLANDS, islands), (SOLID, solid)):
        d = OUT / name
        d.mkdir(parents=True, exist_ok=True)
        (d / "settings.json").write_text(json.dumps({"globalSettings": build()}, indent=1) + "\n")
        if install:
            INSTALL_DIR.mkdir(parents=True, exist_ok=True)
            # Copied, not symlinked: Colorizer lists presets with `find -type d`,
            # which skips symlinks.
            shutil.copytree(d, INSTALL_DIR / name, dirs_exist_ok=True)
        print(f"wrote {d}/settings.json" + (f" -> installed to {INSTALL_DIR}" if install else ""))


if __name__ == "__main__":
    main()
