#!/usr/bin/env python3
"""Wallpapers for the Kissa theme, painted from scratch: layered hills under a low sun, in the
theme's earthy colours (olive, sage, terracotta, mauve, cream), with a little film grain. Two
of them: dusk (a warm ochre sky) and night (a slate-blue sky, a pale moon and a few stars). No
photograph is used; everything is generated here (numpy + Pillow).

    workshop-kissa-wallpaper.py [folder] [WIDTHxHEIGHT]    default ~/Pictures/Wallpapers/kissa, 2560x1440
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

rng = np.random.default_rng(1985)


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32)


def ridge(w, base, amp, scale, seed):
    """A hill line: y (0..1 from the top) for every column, from a few soft sine waves and noise."""
    r = np.random.default_rng(seed)
    x = np.linspace(0, 1, w, dtype=np.float32)
    y = np.full(w, base, np.float32)
    for k in range(1, 5):
        y += amp / k * np.sin(2 * np.pi * (x * scale * k + r.random()))
    bumps = r.random(max(4, int(scale * 12)))
    y += amp * 0.25 * np.interp(x, np.linspace(0, 1, len(bumps)), bumps).astype(np.float32)
    return y


def paint(w, h, sky_top, sky_low, sun, sun_xy, sun_r, hills, stars=0, glow_k=0.35):
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    xx = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    t = np.clip(yy / 0.72, 0, 1) ** 1.4
    img = rgb(sky_top) * (1 - t[..., None]) + rgb(sky_low) * t[..., None]
    img = np.broadcast_to(img, (h, w, 3)).copy()
    # the sun (or moon): a soft disc and a wide glow
    d = np.sqrt(((xx - sun_xy[0]) * w / h) ** 2 + (yy - sun_xy[1]) ** 2)
    glow = np.exp(-(d / (sun_r * 5)) ** 2) * glow_k
    disc = np.clip((sun_r - d) / (sun_r * 0.06), 0, 1)
    s = rgb(sun)
    img = img * (1 - glow[..., None]) + s * glow[..., None]
    img = img * (1 - disc[..., None]) + s * disc[..., None]
    if stars:
        n = stars
        sx, sy = rng.integers(0, w, n), rng.integers(0, int(h * 0.55), n)
        b = rng.random(n) ** 3
        for x, y, v in zip(sx, sy, b):
            img[y, x] = img[y, x] * (1 - v) + rgb("#efe6cf") * v
    # hills, far to near: each a flat colour with a little haze toward the top of the hill
    rows = np.arange(h, dtype=np.float32)[:, None]
    for colour, base, amp, scale, seed in hills:
        top = ridge(w, base, amp, scale, seed)[None, :] * h
        inside = np.clip(rows - top, 0, 1)
        shade = np.clip((rows - top) / (h * 0.35), 0, 1)[..., None]
        c = rgb(colour)
        hill = c * (1 - 0.25 * shade) + rgb(sky_low) * 0.0
        img = img * (1 - inside[..., None]) + hill * inside[..., None]
    # film grain
    img += rng.normal(0, 4.0, (h, w, 1)).astype(np.float32)
    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    return out.filter(ImageFilter.GaussianBlur(0.6))


def main():
    folder = Path(sys.argv[1]).expanduser() if len(sys.argv) > 1 else Path.home() / "Pictures/Wallpapers/kissa"
    w, h = (int(v) for v in (sys.argv[2] if len(sys.argv) > 2 else "2560x1440").split("x"))
    folder.mkdir(parents=True, exist_ok=True)
    dusk = paint(w, h, "#2b2620", "#b07a4c", "#ead9b0", (0.68, 0.56), 0.085, [
        ("#6e5a63", 0.52, 0.035, 1.3, 1),    # far: mauve haze
        ("#6f7656", 0.60, 0.040, 1.0, 2),    # sage
        ("#4d4a35", 0.69, 0.035, 1.7, 3),    # olive
        ("#2c2820", 0.80, 0.030, 2.3, 4),    # near: dark earth
    ])
    dusk.save(folder / "kissa-dusk.png", optimize=True)
    night = paint(w, h, "#15171c", "#3f4a5a", "#e3dcc6", (0.27, 0.30), 0.05, [
        ("#3b3c48", 0.55, 0.035, 1.2, 5),
        ("#363a30", 0.63, 0.040, 1.1, 6),
        ("#2a2a22", 0.72, 0.035, 1.8, 7),
        ("#18160f", 0.82, 0.030, 2.4, 8),
    ], stars=420, glow_k=0.16)
    night.save(folder / "kissa-night.png", optimize=True)
    print(f"wrote kissa-dusk.png and kissa-night.png in {folder}")


if __name__ == "__main__":
    main()
