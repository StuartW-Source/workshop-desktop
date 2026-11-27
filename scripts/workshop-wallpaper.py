#!/usr/bin/env python3
"""Workshop wallpaper tool (used by the wallpaper switcher widget too).

    workshop-wallpaper set <image> [--screen N | --screen all] [--no-palette] [--no-remember]
    workshop-wallpaper folders          # JSON: wallpaper folders and image counts
    workshop-wallpaper status           # JSON: current wallpaper per screen, Wallpaper Engine

Folders: every subfolder of ~/Pictures/Wallpapers (one per theme: graphite, mist,
blueprint, ...) plus ~/Pictures/Wallpaper if it exists.

`set` changes only the given Plasma screen (default: all screens) through Plasma's
scripting API, so per-screen wallpapers survive. Then it runs workshop-palette on the
image unless --no-palette is given.
"""
import json
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
ROOT = HOME / "Pictures" / "Wallpapers"
EXTRA = [HOME / "Pictures" / "Wallpaper"]
THEMES = ["graphite", "mist", "midnight", "crimson", "forest", "blueprint"]
IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".avif", ".jxl"}
SCRIPTS = Path(__file__).resolve().parent
WE_PLUGIN = "com.github.catsout.wallpaperEngineKde"
WE_WORKSHOP = HOME / ".local/share/Steam/steamapps/workshop/content/431960"


def js(script):
    r = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                        "org.kde.PlasmaShell.evaluateScript", script],
                       capture_output=True, text=True, check=True)
    return r.stdout


def folders():
    ROOT.mkdir(parents=True, exist_ok=True)
    for t in THEMES:
        (ROOT / t).mkdir(exist_ok=True)
    out = []
    for d in sorted(p for p in ROOT.iterdir() if p.is_dir()) + [p for p in EXTRA if p.is_dir()]:
        n = sum(1 for f in d.iterdir() if f.suffix.lower() in IMAGE_EXT)
        out.append({"name": d.name, "path": str(d), "count": n})
    return out


def wallpaper_engine():
    r = subprocess.run(["kpackagetool6", "-t", "Plasma/Wallpaper", "-l"], capture_output=True, text=True)
    installed = WE_PLUGIN.lower() in r.stdout.lower()
    items = sorted(p.name for p in WE_WORKSHOP.iterdir()) if WE_WORKSHOP.is_dir() else []
    return {"installed": installed, "plugin": WE_PLUGIN, "workshopItems": len(items)}


def status():
    out = js("desktopsForActivity(currentActivity()).forEach(function (d) {"
             " d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];"
             " var g = screenGeometry(d.screen);"
             " print(d.screen + '\\t' + d.wallpaperPlugin + '\\t' + d.readConfig('Image') + '\\t'"
             " + [g.x, g.y, g.width, g.height].join(',') + '\\n'); });")
    screens = []
    for line in out.splitlines():
        if line.strip():
            s, plugin, img, geo = (line.split("\t") + ["", "", ""])[:4]
            x, y, w, h = ([int(v) for v in geo.split(",")] + [0, 0, 0, 0])[:4] if geo else (0, 0, 0, 0)
            screens.append({"screen": int(s), "plugin": plugin, "image": img,
                            "geometry": {"x": x, "y": y, "width": w, "height": h}})
    return {"screens": screens, "wallpaperEngine": wallpaper_engine()}


MEMORY = Path.home() / ".config" / "workshop" / "theme-wallpapers.json"


def current_theme():
    f = Path.home() / ".config" / "workshop" / "theme"
    return f.read_text().strip() if f.exists() else ""


def load_memory():
    try:
        return json.loads(MEMORY.read_text())
    except (OSError, ValueError):
        return {}


def remember(theme, screen, path):
    """Each theme remembers the wallpaper last picked while it was active: one for all screens
    ("all"), plus any per-screen choices made after it."""
    if not theme or theme == "stock":
        return
    mem = load_memory()
    entry = {} if screen == "all" else mem.get(theme, {})
    entry[str(screen)] = str(path)
    mem[theme] = entry
    MEMORY.parent.mkdir(parents=True, exist_ok=True)
    MEMORY.write_text(json.dumps(mem, indent=1) + "\n")


def remembered(theme):
    """{screen: path} for a theme, keeping only files that still exist ("all" first)."""
    entry = load_memory().get(theme, {})
    keys = sorted(entry, key=lambda k: k != "all")
    return [(k, entry[k]) for k in keys if Path(entry[k]).is_file()]


def set_wallpaper(image, screen="all", palette=True, keep=True):
    path = Path(image.removeprefix("file://")).expanduser().resolve()
    if not path.is_file():
        sys.exit(f"no such image: {path}")
    cond = "true" if screen == "all" else f"d.screen === {int(screen)}"
    out = js("var n = 0; desktopsForActivity(currentActivity()).forEach(function (d) {"
             f" if (!({cond})) return;"
             " d.wallpaperPlugin = 'org.kde.image';"
             " d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];"
             f" d.writeConfig('Image', {json.dumps(path.as_uri())});"
             " n++; }); print(n);")
    print(f"set {path.name} on {out.strip()} screen(s)")
    if keep:
        remember(current_theme(), screen, path)
    if palette:
        subprocess.run([sys.executable, str(SCRIPTS / "workshop-palette.py"), str(path)], check=False)


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "folders":
        print(json.dumps(folders()))
    elif a[0] == "status":
        print(json.dumps(status(), indent=2))
    elif a[0] == "set" and len(a) >= 2:
        screen = "all"
        if "--screen" in a:
            screen = a[a.index("--screen") + 1]
        set_wallpaper(a[1], screen, "--no-palette" not in a, "--no-remember" not in a)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
