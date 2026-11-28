#!/usr/bin/env python3
"""Workshop boot splash (Plymouth): shown while Linux starts, before the login screen, and on
shutdown. Matches the login splash: the current theme's wallpaper, blurred and darkened, with
"workshop" and a slim accent bar that fills as the system starts. Under the XP theme: black, a
"Workshop xp" wordmark and three blue blocks sliding through a progress box. A disk password
prompt, if one is needed, is a pill field with accent dots.

    workshop-plymouth.py              build it for the current theme and install it (asks for
                                      your password: sudo copies it to /usr/share/plymouth,
                                      makes it the default and rebuilds the boot image)
    workshop-plymouth.py --build      only build it, into ~/.local/share/workshop/plymouth
    workshop-plymouth.py --preview P  build it and draw a picture of it to P (PNG)
    workshop-plymouth.py --undo       go back to the previous Plymouth theme (also sudo)

The splash lives in the boot image, so it can't follow theme switches by itself: run this
again after changing theme if you want the boot splash to match. Nothing here can stop the
system booting; at worst Plymouth falls back to a plain splash.
"""
import configparser
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
NAME = "workshop"
STAGE = HOME / ".local/share/workshop/plymouth" / NAME
SYSTEM = Path("/usr/share/plymouth/themes") / NAME
PREVIOUS = HOME / ".config/workshop/plymouth-previous"
SPLASH_WALLPAPER = HOME / ".local/share/workshop/splash-wallpaper"


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def current_theme():
    try:
        return (HOME / ".config/workshop/theme").read_text().strip() or "graphite"
    except OSError:
        return "graphite"


def accent_colour():
    try:
        return hex_rgb(json.loads((HOME / ".config/workshop/palette.json").read_text())["accent"])
    except (OSError, ValueError, KeyError):
        return (255, 106, 0)


def font_file(pattern):
    r = subprocess.run(["fc-match", "-f", "%{file}", pattern], capture_output=True, text=True)
    return r.stdout.strip() or None


def mono_family():
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(HOME / ".config/kdeglobals")
    try:
        return c.get("General", "fixed").split(",")[0]
    except configparser.Error:
        return "monospace"


def font(pattern, size):
    f = font_file(pattern)
    try:
        return ImageFont.truetype(f, size) if f else ImageFont.load_default(size)
    except OSError:
        return ImageFont.load_default(size)


def pill(w, h, fill, outline=None, width=1):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((0, 0, w - 1, h - 1), radius=h // 2, fill=fill,
                                         outline=outline, width=width)
    return im


def text_image(txt, fnt, colour):
    box = fnt.getbbox(txt)
    im = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((2 - box[0], 2 - box[1]), txt, font=fnt, fill=colour)
    return im


# ---- the Workshop style ----------------------------------------------------------------------
SCRIPT = r"""
# Workshop boot splash (built by scripts/workshop-plymouth.py)
W = Window.GetWidth(); H = Window.GetHeight(); X = Window.GetX(); Y = Window.GetY();
Window.SetBackgroundTopColor(%(bg)s);
Window.SetBackgroundBottomColor(%(bg)s);

bg.image = Image("background.png");
if (bg.image) {
    bg.sprite = Sprite(bg.image.Scale(W, H));
    bg.sprite.SetPosition(X, Y, -100);
}

word.image = Image("wordmark.png");
word.sprite = Sprite(word.image);
word.x = X + W / 2 - word.image.GetWidth() / 2;
word.y = Y + H * 0.45 - word.image.GetHeight() / 2;
word.sprite.SetPosition(word.x, word.y, 10);

track.image = Image("track.png");
track.sprite = Sprite(track.image);
track.x = X + W / 2 - track.image.GetWidth() / 2;
track.y = word.y + word.image.GetHeight() + 36;
track.sprite.SetPosition(track.x, track.y, 10);

fill.image = Image("fill.png");
fill.sprite = Sprite(fill.image.Scale(8, fill.image.GetHeight()));
fill.sprite.SetPosition(track.x, track.y, 11);

fun progress_callback(duration, progress) {
    w = Math.Int(track.image.GetWidth() * progress);
    if (w < 8) w = 8;
    fill.sprite.SetImage(fill.image.Scale(w, fill.image.GetHeight()));
}
Plymouth.SetBootProgressFunction(progress_callback);
%(common)s
"""

# password prompt and messages, shared by both styles
COMMON = r"""
entry.image = Image("entry.png");
entry.sprite = Sprite(entry.image);
entry.sprite.SetPosition(X + W / 2 - entry.image.GetWidth() / 2, Y + H * 0.62, 20);
entry.sprite.SetOpacity(0);
bullet.image = Image("bullet.png");
prompt.sprite = Sprite();
prompt.sprite.SetPosition(X + W / 2 - entry.image.GetWidth() / 2, Y + H * 0.62 - 34, 20);

fun display_password_callback(text, count) {
    entry.sprite.SetOpacity(1);
    prompt.sprite.SetImage(Image.Text(text, 1, 1, 1, 0.75));
    prompt.sprite.SetOpacity(1);
    for (i = 0; global.bullets[i]; i++) global.bullets[i].SetOpacity(0);
    for (i = 0; i < count && i < 24; i++) {
        if (!global.bullets[i]) global.bullets[i] = Sprite(bullet.image);
        global.bullets[i].SetPosition(X + W / 2 - entry.image.GetWidth() / 2 + 24 + i * 18,
                               Y + H * 0.62 + entry.image.GetHeight() / 2 - bullet.image.GetHeight() / 2, 21);
        global.bullets[i].SetOpacity(1);
    }
}
fun display_normal_callback() {
    entry.sprite.SetOpacity(0);
    prompt.sprite.SetOpacity(0);
    for (i = 0; global.bullets[i]; i++) global.bullets[i].SetOpacity(0);
}
Plymouth.SetDisplayPasswordFunction(display_password_callback);
Plymouth.SetDisplayNormalFunction(display_normal_callback);

message.sprite = Sprite();
message.sprite.SetPosition(X + 32, Y + H - 48, 20);
fun message_callback(text) {
    message.sprite.SetImage(Image.Text(text, 1, 1, 1, 0.6));
}
Plymouth.SetMessageFunction(message_callback);
"""

# ---- the XP style ----------------------------------------------------------------------------
SCRIPT_XP = r"""
# Workshop XP boot splash (built by scripts/workshop-plymouth.py): black, a wordmark, and
# three blue blocks sliding through a rounded box. No original artwork.
W = Window.GetWidth(); H = Window.GetHeight(); X = Window.GetX(); Y = Window.GetY();
Window.SetBackgroundTopColor(0, 0, 0);
Window.SetBackgroundBottomColor(0, 0, 0);

word.image = Image("wordmark.png");
word.sprite = Sprite(word.image);
word.x = X + W / 2 - word.image.GetWidth() / 2;
word.y = Y + H * 0.42 - word.image.GetHeight() / 2;
word.sprite.SetPosition(word.x, word.y, 10);

box.image = Image("box.png");
box.sprite = Sprite(box.image);
box.x = X + W / 2 - box.image.GetWidth() / 2;
box.y = word.y + word.image.GetHeight() + 60;
box.sprite.SetPosition(box.x, box.y, 10);

block.image = Image("block.png");
for (i = 0; i < 3; i++) blocks[i] = Sprite(block.image);
global.pos = 0;
fun refresh_callback() {
    global.pos = global.pos + 2;
    if (global.pos > box.image.GetWidth() + 34) global.pos = 0;
    for (i = 0; i < 3; i++) {
        bx = box.x + global.pos - 34 + i * 11;
        blocks[i].SetPosition(bx, box.y + 4, 11);
        if (bx < box.x + 3 || bx > box.x + box.image.GetWidth() - 12) blocks[i].SetOpacity(0);
        else blocks[i].SetOpacity(1);
    }
}
Plymouth.SetRefreshFunction(refresh_callback);
%(common)s
"""


def build(theme=None):
    theme = theme or current_theme()
    xp = theme == "xp"
    accent = accent_colour()
    shutil.rmtree(STAGE, ignore_errors=True)
    STAGE.mkdir(parents=True)

    # shared: the password pill and its dots
    pill(420, 52, (255, 255, 255, 20), (255, 255, 255, 40), 1).save(STAGE / "entry.png")
    dot = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
    ImageDraw.Draw(dot).ellipse((0, 0, 9, 9), fill=(0x3a, 0x6f, 0xf0, 255) if xp else accent + (255,))
    dot.save(STAGE / "bullet.png")

    if xp:
        big, small = font("Tahoma:bold", 72), font("Tahoma:bold:italic", 46)
        a, b = text_image("Workshop", big, (255, 255, 255, 255)), text_image("xp", small, (255, 138, 28, 255))
        word = Image.new("RGBA", (a.width + 10 + b.width, a.height), (0, 0, 0, 0))
        word.paste(a, (0, 0), a)
        word.paste(b, (a.width + 10, 0), b)
        word.save(STAGE / "wordmark.png")
        box = Image.new("RGBA", (156, 20), (0, 0, 0, 0))
        ImageDraw.Draw(box).rounded_rectangle((0, 0, 155, 19), radius=5, fill=(0, 0, 0, 255),
                                              outline=(184, 184, 184, 255), width=2)
        box.save(STAGE / "box.png")
        blk = Image.new("RGBA", (9, 12))
        for y in range(12):   # light top to deep blue
            t = y / 11
            top, mid, bot = (154, 192, 255), (58, 111, 240), (28, 63, 184)
            c = [round(top[i] + (mid[i] - top[i]) * t / 0.45) for i in range(3)] if t < 0.45 else \
                [round(mid[i] + (bot[i] - mid[i]) * (t - 0.45) / 0.55) for i in range(3)]
            ImageDraw.Draw(blk).line((0, y, 8, y), fill=tuple(c) + (255,))
        blk.save(STAGE / "block.png")
        script = SCRIPT_XP % {"common": COMMON}
    else:
        bg = (14, 14, 16)
        wall = SPLASH_WALLPAPER if SPLASH_WALLPAPER.exists() else None
        if wall:
            im = Image.open(wall).convert("RGB")
            # cover 1280x720 (Plymouth stretches it to the screen; it's blurred anyway)
            scale = max(1280 / im.width, 720 / im.height)
            im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
            im = im.crop(((im.width - 1280) // 2, (im.height - 720) // 2, (im.width + 1280) // 2, (im.height + 720) // 2))
            im = im.filter(ImageFilter.GaussianBlur(18))
            im = Image.eval(im, lambda v: int(v * 0.55))   # darker, like the login splash
            im.save(STAGE / "background.png", optimize=True)
            small = im.resize((1, 1), Image.BOX).getpixel((0, 0))
            bg = tuple(int(v * 0.6) for v in small)
        fnt = font(f"{mono_family()}:medium", 64)
        txt = text_image("workshop", fnt, (255, 255, 255, 255))
        word = Image.new("RGBA", (txt.width + 22, txt.height), (0, 0, 0, 0))
        word.paste(txt, (0, 0), txt)
        d = ImageDraw.Draw(word)   # the accent dot after the word, on its baseline
        d.ellipse((txt.width + 6, txt.height - 18, txt.width + 20, txt.height - 4), fill=accent + (255,))
        word.save(STAGE / "wordmark.png")
        pill(240, 4, (255, 255, 255, 40)).save(STAGE / "track.png")
        pill(240, 4, accent + (255,)).save(STAGE / "fill.png")
        script = SCRIPT % {"bg": ", ".join(f"{v / 255:.3f}" for v in bg), "common": COMMON}

    (STAGE / f"{NAME}.script").write_text(script)
    (STAGE / f"{NAME}.plymouth").write_text(
        "[Plymouth Theme]\nName=Workshop\n"
        f"Description=Workshop boot splash ({theme}), built by workshop-plymouth.py\n"
        "ModuleName=script\n\n[script]\n"
        f"ImageDir={SYSTEM}\nScriptFile={SYSTEM}/{NAME}.script\n")
    print(f"built the {theme} boot splash in {STAGE}")
    return xp


def preview(out, xp, size=(2560, 1440)):
    """A picture of the splash, laid out as the script lays it out (Plymouth itself can only be
    seen on a real boot)."""
    W, H = size
    if (STAGE / "background.png").exists():
        im = Image.open(STAGE / "background.png").convert("RGBA").resize(size)
    else:
        im = Image.new("RGBA", size, (0, 0, 0, 255))
    word = Image.open(STAGE / "wordmark.png")
    wx, wy = W // 2 - word.width // 2, int(H * (0.42 if xp else 0.45)) - word.height // 2
    im.alpha_composite(word, (wx, wy))
    if xp:
        box, blk = Image.open(STAGE / "box.png"), Image.open(STAGE / "block.png")
        bx, by = W // 2 - box.width // 2, wy + word.height + 60
        im.alpha_composite(box, (bx, by))
        for i in range(3):
            im.alpha_composite(blk, (bx + 60 + i * 11, by + 4))
    else:
        track, fill = Image.open(STAGE / "track.png"), Image.open(STAGE / "fill.png")
        tx, ty = W // 2 - track.width // 2, wy + word.height + 36
        im.alpha_composite(track, (tx, ty))
        im.alpha_composite(fill.resize((int(track.width * 0.6), fill.height)), (tx, ty))
    im.convert("RGB").save(out)
    print(f"preview: {out}")


def sudo(script):
    r = subprocess.run(["sudo", "bash", "-euc", script])
    if r.returncode:
        sys.exit("stopped: the root step failed (nothing else was changed after it)")


def rebuild_cmd():
    return "limine-mkinitcpio" if shutil.which("limine-mkinitcpio") else "mkinitcpio -P"


def install():
    before = subprocess.run(["plymouth-set-default-theme"], capture_output=True, text=True).stdout.strip()
    if before and before != NAME:
        PREVIOUS.parent.mkdir(parents=True, exist_ok=True)
        PREVIOUS.write_text(before + "\n")
    print(f"Installing to {SYSTEM} and rebuilding the boot image (needs your password)...")
    sudo(f"rm -rf '{SYSTEM}'; cp -r '{STAGE}' '{SYSTEM}'; chmod -R a+rX '{SYSTEM}'; "
         f"plymouth-set-default-theme {NAME}; {rebuild_cmd()}")
    print(f"Done: the Workshop boot splash shows from the next boot (it replaced '{before or 'none'}').")


def undo():
    prev = PREVIOUS.read_text().strip() if PREVIOUS.exists() else "cachyos"
    print(f"Going back to the '{prev}' boot splash (needs your password)...")
    sudo(f"plymouth-set-default-theme {prev}; {rebuild_cmd()}; rm -rf '{SYSTEM}'")
    print("Done: from the next boot.")


def main():
    a = sys.argv[1:]
    if "-h" in a or "--help" in a:
        sys.exit(__doc__)
    if not shutil.which("plymouth-set-default-theme"):
        sys.exit("Plymouth isn't installed")
    if "--undo" in a:
        undo()
        return
    xp = build()
    if "--preview" in a:
        preview(a[a.index("--preview") + 1], xp)
    elif "--build" not in a:
        install()


if __name__ == "__main__":
    main()
