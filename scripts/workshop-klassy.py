#!/usr/bin/env python3
"""Generate the Workshop Klassy preset from Klassy's stock preset, import it and make
Klassy the window decoration. Corner radius matches the bar islands (12 px).

Usage: workshop-klassy.py [--no-apply]
"""
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
BASE = Path("/usr/lib/qt6/plugins/org.kde.kdecoration3.kcm/klassydecoration/presets/Klassy.klpw")
OUT = REPO / "presets" / "klassy" / "Workshop.klpw"
NAME = "Workshop"

CHANGES = {
    "WindowCornerRadius": "12",            # same as the islands
    "RoundAllCornersWhenNoBorders": "true",
    "KwinBorderSize": "NoSides",           # no side/bottom borders; corners stay round
    "ButtonShape": "ShapeSmallCircle",     # small round buttons, gauge-light style
    "ButtonCornerRadius": "SameAsWindow",
    "TitleAlignment": "AlignCenterFullWidth",
    "TitleBarTopMargin": "4",
    "TitleBarBottomMargin": "4",
    "DrawTitleBarSeparator": "false",
}


def main():
    text = BASE.read_text()
    text = text.replace("[Windeco Preset Klassy]", f"[Windeco Preset {NAME}]")
    for k, v in CHANGES.items():
        text, n = re.subn(rf"(?m)^{k}=.*$", f"{k}={v}", text)
        if n == 0:
            sys.exit(f"key {k} not found in {BASE}; Klassy version changed?")
    OUT.write_text(text)
    print("wrote", OUT)
    if "--no-apply" in sys.argv:
        return
    subprocess.run(["klassy-settings", "-i", str(OUT)], check=True)
    subprocess.run(["klassy-settings", "-w", NAME], check=True)
    for k, v in (("library", "org.kde.klassy"), ("theme", "Klassy")):
        subprocess.run(["kwriteconfig6", "--file", "kwinrc", "--group", "org.kde.kdecoration2",
                        "--key", k, v], check=True)
    subprocess.run(["qdbus6", "org.kde.KWin", "/KWin", "reconfigure"], check=True)
    print("Klassy active with preset", NAME)


if __name__ == "__main__":
    main()
