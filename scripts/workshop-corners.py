#!/usr/bin/env python3
"""Window corners: floating windows rounded on all four corners, maximised (and full-height
tiled) windows only on the top two, fullscreen windows square.

    workshop-corners.py          write the patched corner shaders for this machine's screens
    workshop-corners.py --undo   remove them (the effect goes back to rounding every corner)

The rounded-corners effect (kwin-effect-rounded-corners) rounds all four corners of every window
and has no per-corner setting, and its shader can't tell a maximised window from a floating one
(both have shadows). So this writes copies of its two shaders into ~/.local/share/kwin/shaders
(KWin looks there before /usr/share) with one change: a window at least as tall as the shortest
screen, less a margin for bars and docks, keeps square bottom corners. Re-run after changing
screens or after the effect's package updates (workshop-kwin.sh runs it).
"""
import json
import re
import subprocess
import sys
from pathlib import Path

SYSTEM = Path("/usr/share/kwin/shaders")
LOCAL = Path.home() / ".local" / "share" / "kwin" / "shaders"
NAMES = ("shapecorners.frag", "shapecorners_core.frag")
MARGIN = 120   # px: the top bar (40), the XP taskbar (30), a dock, window gaps


def shortest_screen():
    """Height of the shortest enabled screen in logical pixels (as KWin sizes windows)."""
    try:
        data = json.loads(subprocess.run(["kscreen-doctor", "-j"], capture_output=True, text=True).stdout)
        heights = []
        for o in data["outputs"]:
            if not o.get("enabled"):
                continue
            mode = next(m for m in o["modes"] if m["id"] == o["currentModeId"])
            size = mode["size"]
            h = size["width"] if o.get("rotation") in (2, 8) else size["height"]   # portrait
            heights.append(h / (o.get("scale") or 1))
        return min(heights)
    except (OSError, ValueError, KeyError, StopIteration):
        return 1080


def patch(text, min_height):
    """Only the window's own bottom corners (the branch in run(), not the shadow's)."""
    old = "    } else if (coord0.y > windowSize.y - r) {"
    i = text.rindex(old)
    if "vec4 run(" not in text[:i]:
        raise ValueError("shader layout changed")
    new = (f"    }} else if (coord0.y > windowSize.y - r && windowSize.y < {min_height:.1f}) {{\n"
           "        // Workshop: rounded bottom corners only on windows shorter than the screen;\n"
           "        // maximised and full-height tiled windows keep square bottoms")
    return text[:i] + new + text[i + len(old):]


def main():
    if "--undo" in sys.argv:
        for n in NAMES:
            (LOCAL / n).unlink(missing_ok=True)
        print("corner shaders removed")
        return
    if not all((SYSTEM / n).exists() for n in NAMES):
        sys.exit("kwin-effect-rounded-corners isn't installed")
    min_height = shortest_screen() - MARGIN
    LOCAL.mkdir(parents=True, exist_ok=True)
    for n in NAMES:
        (LOCAL / n).write_text(patch((SYSTEM / n).read_text(), min_height))
    print(f"corner shaders: bottoms square from {min_height:.0f} px tall")


if __name__ == "__main__":
    main()
