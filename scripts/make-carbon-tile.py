#!/usr/bin/env python3
"""Generate the 2x2 twill carbon-fibre tile used by the widgets (plasmoids/shared/carbon.png).
Each cell is a tow of fibres shaded across its width, alternating horizontal and vertical."""
from pathlib import Path
from PIL import Image

CELL = 8
DARK, LIGHT = (20, 21, 24), (52, 55, 61)
img = Image.new("RGB", (CELL * 2, CELL * 2))
px = img.load()


def shade(t):
    # bright band in the middle of each tow, dark at the edges
    k = 1 - abs(t - 0.45) * 2
    k = max(0.0, min(1.0, k)) ** 1.6
    return tuple(int(d + (l - d) * k) for d, l in zip(DARK, LIGHT))


for cy in range(2):
    for cx in range(2):
        horizontal = (cx + cy) % 2 == 0
        for y in range(CELL):
            for x in range(CELL):
                t = (y + 0.5) / CELL if horizontal else (x + 0.5) / CELL
                fibre = 0.92 if ((x if horizontal else y) % 2) else 1.0  # fine fibre lines
                c = shade(t)
                px[cx * CELL + x, cy * CELL + y] = tuple(int(v * fibre) for v in c)

out = Path(__file__).resolve().parent.parent / "plasmoids" / "shared" / "carbon.png"
img.save(out)
print("wrote", out, img.size)
