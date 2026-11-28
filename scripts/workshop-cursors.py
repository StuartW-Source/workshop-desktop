#!/usr/bin/env python3
"""Workshop cursors: Bibata Modern recoloured for each theme.

    workshop-cursors.py            build every theme's cursor set
    workshop-cursors.py forest     just one

Bibata Modern Ice (white body, dark outline) is recoloured pixel by pixel: each pixel's
brightness picks a colour between the theme's outline colour (dark parts) and its body colour
(light parts), keeping the alpha and anti-aliasing. Body = the theme's "cursor" colour (its
ink, slightly tinted on Crimson / Forest / Midnight), outline = its background. Mist gets the
reverse (dark body, light outline), like Bibata Classic. Sizes up to 48 px are kept (enough for
up to 2x scaling of the default 24 px), so each set is a few MB.

Output: ~/.local/share/icons/Workshop-Cursor-<Theme> (linked from ~/.icons, which is where
Plasma's cursor list looks), used by the theme JSON's "cursor".
"""
import json
import os
import shutil
import struct
import sys
from pathlib import Path

SRC = Path("/usr/share/icons/Bibata-Modern-Ice/cursors")
DEST = Path.home() / ".local" / "share" / "icons"
THEMES = Path(__file__).resolve().parent.parent / "presets" / "themes"
MAX_SIZE = 48
IMAGE = 0xFFFD0002


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def recolour(data, body, outline):
    """Rewrite an Xcursor file: drop images above MAX_SIZE, recolour the rest."""
    magic, hsize, version, ntoc = struct.unpack_from("<4sIII", data, 0)
    if magic != b"Xcur":
        raise ValueError("not an Xcursor file")
    images = []
    for i in range(ntoc):
        typ, sub, pos = struct.unpack_from("<III", data, 16 + i * 12)
        if typ != IMAGE or sub > MAX_SIZE:
            continue
        csize, ctype, csub, cver, w, h, xhot, yhot, delay = struct.unpack_from("<9I", data, pos)
        px = bytearray(data[pos + 36: pos + 36 + w * h * 4])
        for j in range(0, len(px), 4):
            b, g, r, a = px[j], px[j + 1], px[j + 2], px[j + 3]
            if a == 0:
                continue
            # premultiplied: brightness of the un-premultiplied colour
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / a
            lum = 0.0 if lum < 0 else 1.0 if lum > 1 else lum
            for k, (o, f) in zip((2, 1, 0), zip(outline, body)):   # r, g, b
                px[j + k] = round((o + (f - o) * lum) * a / 255)
        images.append((csub, struct.pack("<9I", 36, IMAGE, csub, cver, w, h, xhot, yhot, delay) + bytes(px)))
    n = len(images)
    out = bytearray(struct.pack("<4sIII", b"Xcur", 16, version, n))
    pos = 16 + n * 12
    toc, body_bytes = bytearray(), bytearray()
    for sub, chunk in images:
        toc += struct.pack("<III", IMAGE, sub, pos)
        body_bytes += chunk
        pos += len(chunk)
    return bytes(out + toc + body_bytes)


def colours(theme):
    t = json.loads((THEMES / f"{theme}.json").read_text())
    pal = t.get("palette", {})
    c = t.get("cursorColours", {})
    body = c.get("body") or pal.get("ink") or "#ffffff"
    outline = c.get("outline") or pal.get("bg") or "#000000"
    return t, rgb(body), rgb(outline)


def build(theme):
    t, body, outline = colours(theme)
    name = f"Workshop-Cursor-{t['title']}"
    out = DEST / name
    tmp = DEST / f".{name}.tmp"
    shutil.rmtree(tmp, ignore_errors=True)
    (tmp / "cursors").mkdir(parents=True)
    for f in sorted(SRC.iterdir()):
        dst = tmp / "cursors" / f.name
        if f.is_symlink():
            os.symlink(os.readlink(f), dst)
        else:
            dst.write_bytes(recolour(f.read_bytes(), body, outline))
    (tmp / "index.theme").write_text(
        f"[Icon Theme]\nName={name}\nComment=Bibata Modern recoloured for the Workshop "
        f"{t['title']} theme\nInherits=Bibata-Modern-Ice\n")
    shutil.rmtree(out, ignore_errors=True)
    tmp.rename(out)
    # Plasma's cursor settings (and plasma-apply-cursortheme) only list ~/.icons, so link it there
    link = Path.home() / ".icons" / name
    link.parent.mkdir(exist_ok=True)
    if link.is_symlink() or not link.exists():
        link.unlink(missing_ok=True)
        link.symlink_to(out)
    size = sum(p.stat().st_size for p in out.rglob("*") if p.is_file() and not p.is_symlink())
    print(f"{name}: body #{bytes(body).hex()}, outline #{bytes(outline).hex()}, {size / 1e6:.1f} MB")
    return name


def main():
    if not SRC.is_dir():
        sys.exit("Bibata-Modern-Ice isn't installed (bibata-cursor-theme-bin)")
    names = sys.argv[1:] or sorted(p.stem for p in THEMES.glob("*.json"))
    for n in names:
        build(n)


if __name__ == "__main__":
    main()
