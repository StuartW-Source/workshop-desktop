#!/usr/bin/env python3
"""Workshop line icons: one consistent set for the launcher's folder chips, the quick panel and
the cards, drawn here as SVG paths on a 24 px grid (1.8 px round strokes) and written to
plasmoids/shared/wi-<name>.svg. They're drawn black; widgets colour them with
Kirigami.Icon { isMask: true; color: ... } so they follow the theme.

    scripts/workshop-icons.py            write the SVGs
    scripts/workshop-icons.py preview    also render a preview sheet (PNG) to the path given
"""
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "plasmoids" / "shared"

C = lambda x, y, r: f'<circle cx="{x}" cy="{y}" r="{r}"/>'
R = lambda x, y, w, h, rx: f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}"/>'
P = lambda d: f'<path d="{d}"/>'
DOT = lambda x, y, r=1.1: f'<circle cx="{x}" cy="{y}" r="{r}" fill="#000" stroke="none"/>'

ICONS = {
    # launcher folders
    "recent": C(12, 12, 8.5) + P("M12 7.5V12l3 2"),
    "all": R(4, 4, 6.5, 6.5, 2) + R(13.5, 4, 6.5, 6.5, 2) + R(4, 13.5, 6.5, 6.5, 2) + R(13.5, 13.5, 6.5, 6.5, 2),
    "files": P("M8 3.5h6l4.5 4.5v10.5a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2v-13a2 2 0 0 1 2-2z") + P("M14 3.5V8h4.5"),
    "internet": C(12, 12, 8.5) + '<ellipse cx="12" cy="12" rx="3.6" ry="8.5"/>' + P("M3.5 12h17"),
    "development": P("M8.5 8l-4 4 4 4") + P("M15.5 8l4 4-4 4") + P("M13.3 6l-2.6 12"),
    "games": P("M7.6 7.5h8.8a4 4 0 0 1 3.9 3.2l.8 4a2.5 2.5 0 0 1-4.2 2.2L15 15h-6l-1.9 1.9a2.5 2.5 0 0 1-4.2-2.2l.8-4A4 4 0 0 1 7.6 7.5z")
             + P("M8 10v3.4") + P("M6.3 11.7h3.4") + DOT(15.3, 10.9) + DOT(17.3, 12.7),
    "graphics": P("M15 4.5l4.5 4.5L9.5 19H5v-4.5z") + P("M12.6 6.9l4.5 4.5"),
    "multimedia": C(12, 12, 8.5) + P("M10.2 8.6v6.8l5.6-3.4z"),
    "office": R(5, 3.5, 14, 17, 2.5) + P("M8.5 8.5h7") + P("M8.5 12h7") + P("M8.5 15.5h4"),
    "education": P("M2.5 9.5L12 5l9.5 4.5L12 14z") + P("M6.5 11.6V16c1.6 1.5 3.4 2.3 5.5 2.3s3.9-.8 5.5-2.3v-4.4") + P("M21.5 9.5v5"),
    "system": R(6.5, 6.5, 11, 11, 2.2) + R(9.5, 9.5, 5, 5, 1)
              + P("M9.5 3.5v3M14.5 3.5v3M9.5 17.5v3M14.5 17.5v3M3.5 9.5h3M3.5 14.5h3M17.5 9.5h3M17.5 14.5h3"),
    "settings": P("M4 6.5h8.5M16.5 6.5H20") + C(14.5, 6.5, 2) + P("M4 12h2.5M10.5 12H20") + C(8.5, 12, 2)
                + P("M4 17.5h10.5M18.5 17.5H20") + C(16.5, 17.5, 2),
    "utilities": P("M14.2 4.3a4.6 4.6 0 0 0-1.1 4.9l-8 8a1.9 1.9 0 0 0 2.7 2.7l8-8a4.6 4.6 0 0 0 4.9-1.1 4.6 4.6 0 0 0 1-4.6l-2.6 2.6-2.6-.7-.7-2.6 2.6-2.6a4.6 4.6 0 0 0-4.2 1.1z"),
    # launcher / cards
    "search": C(10.5, 10.5, 6.2) + P("M15.2 15.2l4.8 4.8"),
    "keys": R(3.5, 6.5, 17, 11, 2.5) + P("M7 10.5h.01M10.5 10.5h.01M14 10.5h.01M17 10.5h.01") + P("M8 14h8"),
    "clipboard": R(5.5, 4.5, 13, 16, 2.5) + R(9, 3, 6, 3.2, 1.2) + P("M9 11h6M9 14.5h4"),
    "calculator": R(5, 3.5, 14, 17, 2.5) + R(8, 6.5, 8, 3, 1) + DOT(9, 13) + DOT(12, 13) + DOT(15, 13) + DOT(9, 16.5) + DOT(12, 16.5) + DOT(15, 16.5),
    "run": P("M7 5.5v13l11-6.5z"),
    # quick panel
    "bell": P("M6 16.5v-5a6 6 0 0 1 12 0v5l1.5 1.5h-15z") + P("M10 20.2a2.1 2.1 0 0 0 4 0"),
    "bell-off": P("M6 16.5v-5a6 6 0 0 1 12 0v5l1.5 1.5h-15z") + P("M10 20.2a2.1 2.1 0 0 0 4 0") + P("M4 3.5l16 17"),
    "sun": C(12, 12, 4) + P("M12 2.8v2.2M12 19v2.2M2.8 12H5M19 12h2.2M5.5 5.5l1.6 1.6M16.9 16.9l1.6 1.6M5.5 18.5l1.6-1.6M16.9 7.1l1.6-1.6"),
    "moon": P("M19.5 14.6A8 8 0 1 1 9.4 4.5a6.4 6.4 0 0 0 10.1 10.1z"),
    "mic": R(9, 3.5, 6, 11, 3) + P("M5.5 11.5a6.5 6.5 0 0 0 13 0") + P("M12 18v2.5"),
    "mic-off": R(9, 3.5, 6, 11, 3) + P("M5.5 11.5a6.5 6.5 0 0 0 13 0") + P("M12 18v2.5") + P("M4 3.5l16 17"),
    # the quick panel's bar button: two toggle switches
    # (top one on: filled, its knob a hole; bottom one off: outlined, knob on the left)
    "controls": '<path fill="#000" fill-rule="evenodd" stroke="none" d="M6.6 3.6h10.8a4 4 0 0 1 0 8H6.6a4 4 0 0 1 0-8zM15 7.6a2.4 2.4 0 1 0 4.8 0a2.4 2.4 0 1 0-4.8 0z"/>'
                + R(2.9, 13.1, 18.2, 7.4, 3.7) + DOT(6.9, 16.8, 2.2),
    "speaker": P("M4 9.5h3.4L12 5.5v13l-4.6-4H4z") + P("M15.5 9a4.2 4.2 0 0 1 0 6") + P("M18 6.6a7.6 7.6 0 0 1 0 10.8"),
    "folder": P("M3.5 7.5a2 2 0 0 1 2-2h4l2 2.2h7a2 2 0 0 1 2 2v7.8a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"),
    "terminal": R(3.5, 4.5, 17, 15, 2.5) + P("M7.5 9.5l3 2.5-3 2.5") + P("M12.5 15h4"),
    "image": R(3.5, 5, 17, 14, 2.5) + C(9, 10, 1.6) + P("M3.8 16.6l4.7-4.1 3.8 3.3 3-2.5 4.9 4"),
    "camera": P("M4 8.5a2 2 0 0 1 2-2h2l1.5-2h5L16 6.5h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z") + C(12, 12.6, 3.4),
    "lock": R(5, 10.5, 14, 10, 2.5) + P("M8 10.5V8a4 4 0 0 1 8 0v2.5") + P("M12 14.5v2"),
    "reboot": P("M19.4 13a7.5 7.5 0 1 1-2.1-6.3") + P("M19.5 4.5v4.2h-4.2"),
    "shutdown": P("M12 3.5v8") + P("M7.3 6.6a7.5 7.5 0 1 0 9.4 0"),
    "logout": P("M10 4.5H6.5a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2H10") + P("M15.5 8l4 4-4 4") + P("M9.5 12h10"),
    "blur": DOT(6.5, 6.5, 1.7) + DOT(12, 6.5, 1.4) + DOT(17.5, 6.5, 1.1) + DOT(6.5, 12, 1.4) + DOT(12, 12, 1.1)
            + DOT(17.5, 12, .85) + DOT(6.5, 17.5, 1.1) + DOT(12, 17.5, .85) + DOT(17.5, 17.5, .6),
    "back": P("M14.5 5.5L8 12l6.5 6.5"),
    "awake": P("M5 10h11v4.5a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z") + P("M16 11.5h1.4a2.2 2.2 0 0 1 0 4.4H16")
             + P("M8 4v2.4") + P("M11 4v2.4") + P("M14 4v2.4"),
    "focus": C(12, 13.5, 7) + P("M12 10.2v3.6l2.3 1.6") + P("M9.5 3.5h5") + P("M12 3.5v3"),
}

HEAD = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" '
        'stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">')


def write():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("wi-*.svg"):
        if old.stem[3:] not in ICONS:
            old.unlink()
    for name, body in ICONS.items():
        (OUT / f"wi-{name}.svg").write_text(f"{HEAD}{body}</svg>\n")
    print(f"wrote {len(ICONS)} icons to {OUT}")


def preview(png):
    from PyQt6.QtCore import QRectF, Qt
    from PyQt6.QtGui import QColor, QFont, QGuiApplication, QImage, QPainter
    from PyQt6.QtSvg import QSvgRenderer
    app = QGuiApplication(sys.argv[:1])
    cols, cell = 8, 110
    rows = (len(ICONS) + cols - 1) // cols
    img = QImage(cols * cell, rows * cell, QImage.Format.Format_ARGB32)
    img.fill(QColor("#141814"))
    p = QPainter(img)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    p.setFont(QFont("IBM Plex Sans", 9))
    for i, name in enumerate(ICONS):
        x, y = (i % cols) * cell, (i // cols) * cell
        svg = (OUT / f"wi-{name}.svg").read_text().replace("#000", "#e5f1e9")
        r = QSvgRenderer(svg.encode())
        r.render(p, QRectF(x + 31, y + 16, 48, 48))
        p.setPen(QColor("#8aa092"))
        p.drawText(QRectF(x, y + 74, cell, 24), Qt.AlignmentFlag.AlignHCenter, name)
    p.end()
    img.save(png)
    print("preview:", png)


if __name__ == "__main__":
    write()
    if len(sys.argv) > 2 and sys.argv[1] == "preview":
        preview(sys.argv[2])
