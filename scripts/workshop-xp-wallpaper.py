#!/usr/bin/env python3
"""Wallpaper for the XP theme, painted from scratch: a deep blue sky fading to pale at the
horizon, soft drifting clouds, and a smooth rolling green hill with sunlit and shaded slopes.
No photograph is used; everything is generated here (numpy + Pillow), so it can ship with the
repo's scripts instead of an image.

    workshop-xp-wallpaper.py [folder] [WIDTHxHEIGHT]    default ~/Pictures/Wallpapers/xp, 2560x1440
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

rng = np.random.default_rng(2001)


def smooth_noise(h, w, scale, octaves=5):
    """Fractal value noise in 0..1 (a sum of upscaled random grids)."""
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        gh, gw = max(2, int(h / scale * 2 ** o)), max(2, int(w / scale * 2 ** o))
        grid = rng.random((gh, gw)).astype(np.float32)
        layer = np.asarray(Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC),
                           np.float32) / 255
        out += layer * amp
        total += amp
        amp *= 0.5
    return out / total


def mix(a, b, t):
    t = t[..., None]
    return a * (1 - t) + b * t


def paint(w, h):
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    # sky: deep blue at the top, pale near the horizon
    top, mid, low = np.array([18, 86, 214], np.float32), np.array([70, 140, 236], np.float32), \
        np.array([178, 214, 250], np.float32)
    t = np.clip(y / 0.72, 0, 1) * np.ones_like(x)
    sky = np.where((t < 0.55)[..., None], mix(top, mid, t / 0.55), mix(mid, low, (t - 0.55) / 0.45))
    # clouds: soft white wisps, denser in a band across the upper middle
    n = smooth_noise(h, w, 420, 6)
    band = np.exp(-((y - 0.33) / 0.2) ** 2) * np.ones_like(x)
    cloud = np.clip((n - 0.47) * 3.2, 0, 1) * band
    cloud = np.asarray(Image.fromarray((cloud * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(w / 260)),
                       np.float32) / 255
    sky = mix(sky, np.array([250, 252, 255], np.float32), np.clip(cloud * 1.15, 0, 0.92))
    # hill: one broad swell from the left, a gentler rise to the right
    xs = x[0]
    ridge = (0.60 - 0.13 * np.exp(-((xs - 0.30) / 0.30) ** 2) - 0.05 * np.exp(-((xs - 0.95) / 0.22) ** 2)
             + 0.012 * np.sin(xs * 9.0))
    ridge_px = ridge * h
    yy = np.arange(h, dtype=np.float32)[:, None]
    inside = np.clip((yy - ridge_px[None, :]) / 1.6, 0, 1)        # anti-aliased edge
    depth = np.clip((yy - ridge_px[None, :]) / (h * 0.45), 0, 1)  # 0 at the ridge, 1 lower down
    slope = np.gradient(ridge)[None, :] * w                        # >0: facing right (shaded)
    light = np.clip(0.55 - slope * 2.2, 0, 1) * np.exp(-depth * 1.6)
    grass_hi, grass, grass_lo = (np.array([126, 200, 64], np.float32), np.array([62, 150, 32], np.float32),
                                 np.array([28, 96, 20], np.float32))
    g = mix(grass, grass_hi, light)
    g = mix(g, grass_lo, np.clip(depth * 0.85 - light * 0.3, 0, 1))
    texture = smooth_noise(h, w, 60, 4)
    g = g * (0.94 + 0.12 * texture[..., None])
    img = mix(sky, g, inside)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def main():
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.home() / "Pictures" / "Wallpapers" / "xp"
    w, h = (int(v) for v in (sys.argv[2] if len(sys.argv) > 2 else "2560x1440").split("x"))
    folder.mkdir(parents=True, exist_ok=True)
    out = folder / "Rolling-Hills.png"
    paint(w, h).save(out, optimize=True)
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
