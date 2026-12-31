#!/usr/bin/env python3
"""Workshop wallpaper tool (used by the wallpaper switcher widget too).

    workshop-wallpaper set <image> [--screen N | --screen all] [--no-remember]
    workshop-wallpaper set <image> --desktop N|current [--screen ...]   only on one virtual desktop
    workshop-wallpaper span <image> [--no-remember]   one picture across all screens (made for two
                                        monitors): each screen shows its part, by where it sits
    workshop-wallpaper desktops [clear]  # JSON: desktops and their own images; clear: same everywhere
    workshop-wallpaper live on|off      # animated (Workshop Live) or plain still wallpapers
    workshop-wallpaper folders          # create the theme folders; JSON: folders and image counts
    workshop-wallpaper status           # JSON: current wallpaper and geometry per screen
    workshop-wallpaper theme            # show the current theme's wallpapers again (every screen)

Folders: one per theme under ~/Pictures/Wallpapers (named after the theme files in presets/themes).

`set` changes only the given Plasma screen (default: all screens) through Plasma's
scripting API, so per-screen wallpapers survive, and remembers it as the current theme's
wallpaper (unless --no-remember). The theme's colours are never changed by a wallpaper.
With --desktop the image is only for that virtual desktop (Workshop Live cross-fades as you
switch); each theme remembers its per-desktop picks too.
"""
import json
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
ROOT = HOME / "Pictures" / "Wallpapers"
THEMES = sorted(p.stem for p in (Path(__file__).resolve().parent.parent / "presets" / "themes").glob("*.json"))
IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".avif", ".jxl"}
SCRIPTS = Path(__file__).resolve().parent


def js(script):
    r = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                        "org.kde.PlasmaShell.evaluateScript", script],
                       capture_output=True, text=True, check=True)
    return r.stdout


def folders():
    ROOT.mkdir(parents=True, exist_ok=True)
    have = {d.name.lower() for d in ROOT.iterdir() if d.is_dir()}
    for t in THEMES:   # each theme's folder ("wallpapers" in its file: "Forever" for forever)
        try:
            name = json.loads((REPO / "presets" / "themes" / f"{t}.json").read_text()).get("wallpapers", t)
        except (OSError, ValueError):
            name = t
        if name.lower() not in have:
            (ROOT / name).mkdir(exist_ok=True)
            have.add(name.lower())
    out = []
    for d in sorted(p for p in ROOT.iterdir() if p.is_dir()):
        n = sum(1 for f in d.iterdir() if f.suffix.lower() in IMAGE_EXT)
        out.append({"name": d.name, "path": str(d), "count": n})
    return out



def status():
    out = js("desktopsForActivity(currentActivity()).forEach(function (d) {"
             " d.currentConfigGroup = ['Wallpaper', d.wallpaperPlugin, 'General'];"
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
    return {"screens": screens}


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
    old = mem.get(theme, {})
    entry = {k: v for k, v in old.items() if k == "desktops"} if screen in ("all", "span") else old
    if screen not in ("all", "span"):
        entry.pop("span", None)   # a picture for one screen ends a spanned one
    entry[str(screen)] = str(path)
    mem[theme] = entry
    MEMORY.parent.mkdir(parents=True, exist_ok=True)
    MEMORY.write_text(json.dumps(mem, indent=1) + "\n")


def remembered(theme):
    """{screen: path} for a theme, keeping only files that still exist ("all" first)."""
    entry = {k: v for k, v in load_memory().get(theme, {}).items() if k != "desktops"}
    if "span" in entry:   # one picture across the screens: nothing per screen goes with it
        entry = {"span": entry["span"]}
    keys = sorted(entry, key=lambda k: k != "all")
    return [(k, entry[k]) for k in keys if Path(entry[k]).is_file()]


LIVE_PLUGIN = "org.workshop.livewall"
LIVE_SWITCH = Path.home() / ".config" / "workshop" / "live-wallpaper"   # "on" / "off"
REPO = SCRIPTS.parent


def live_installed():
    return (Path.home() / ".local" / "share" / "plasma" / "wallpapers" / LIVE_PLUGIN).is_dir()


def live_enabled():
    installed = live_installed()
    try:
        on = LIVE_SWITCH.read_text().strip() != "off"
    except OSError:
        on = True
    return installed and on


LIVE_SETTINGS = Path.home() / ".config" / "workshop" / "live.json"


def live_settings():
    """Your settings on top of each theme's: effect strength (% of the theme's), pausing, and
    pulsing with music."""
    cfg = {"strength": 100, "pauseOnMaximized": True, "music": True}
    try:
        cfg.update(json.loads(LIVE_SETTINGS.read_text()))
    except (OSError, ValueError):
        pass
    return cfg


def theme_intensity(theme):
    try:
        t = json.loads((REPO / "presets" / "themes" / f"{theme}.json").read_text())
        return t.get("live", {}).get("intensity", 100)
    except (OSError, ValueError):
        return 100


def live_config(path, theme):
    """Workshop Live settings for an image: the theme's effect and colour, your strength."""
    mine = live_settings()
    cfg = {"Image": path.as_uri(), "Effect": "none", "Tint": "#ffffff", "Intensity": 100,
           "Drift": True, "PauseOnMaximized": bool(mine["pauseOnMaximized"]), "MusicReact": bool(mine["music"])}
    try:
        t = json.loads((REPO / "presets" / "themes" / f"{theme}.json").read_text())
        live = t.get("live", {})
        cfg.update(Effect=live.get("effect", "none"), Tint=live.get("tint", "#ffffff"))
    except (OSError, ValueError):
        pass
    cfg["Intensity"] = round(theme_intensity(theme) * mine["strength"] / 100)
    return cfg


def save_live_settings(**change):
    """Save and apply live to every screen showing Workshop Live (no image reload)."""
    cfg = {**live_settings(), **change}
    LIVE_SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    LIVE_SETTINGS.write_text(json.dumps(cfg, indent=1) + "\n")
    inten = round(theme_intensity(current_theme()) * cfg["strength"] / 100)
    js("desktops().forEach(function (d) {"   # every desktop, also one whose screen is off right now
       f" if (d.wallpaperPlugin !== '{LIVE_PLUGIN}') return;"
       f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General'];"
       f" d.writeConfig('Intensity', {inten});"
       f" d.writeConfig('PauseOnMaximized', {json.dumps(bool(cfg['pauseOnMaximized']))});"
       f" d.writeConfig('MusicReact', {json.dumps(bool(cfg['music']))}); }});")


# ---- per-desktop wallpapers ----------------------------------------------------------------
def kwin_desktops():
    """[(position, id, name)] of the virtual desktops, and the current one's position."""
    def get(prop, literal=False):
        cmd = ["qdbus6"] + (["--literal"] if literal else []) + [
            "org.kde.KWin", "/VirtualDesktopManager", "org.freedesktop.DBus.Properties.Get",
            "org.kde.KWin.VirtualDesktopManager", prop]
        return subprocess.run(cmd, capture_output=True, text=True).stdout
    import re
    found = re.findall(r'(\d+), "([0-9a-f-]{36})", "([^"]*)"', get("desktops", True))
    desks = sorted((int(pos), did, name) for pos, did, name in found)
    cur = get("current").strip()
    pos = next((d[0] for d in desks if d[1] == cur), 0)
    return desks, pos


def desktop_images(screen="all"):
    """{screen: [url per desktop]} as stored in Workshop Live."""
    cond = "true" if screen == "all" else f"d.screen === {int(screen)}"
    out = js("var r = {}; desktopsForActivity(currentActivity()).forEach(function (d) {"
             f" if (!({cond})) return;"
             f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General'];"
             " r[d.screen] = d.wallpaperPlugin === " + json.dumps(LIVE_PLUGIN) +
             " ? (d.readConfig('DesktopImages') || '') : ''; }); print(JSON.stringify(r));")
    res = {}
    for k, v in json.loads(out.strip() or "{}").items():
        try:
            res[k] = json.loads(v) if v else []
        except ValueError:
            res[k] = []
    return res


def write_desktop_images(lists):
    """lists: {screen: [url, ...]}; switches those screens to Workshop Live if needed."""
    for screen, urls in lists.items():
        while urls and not urls[-1]:
            urls.pop()
        st = next((x for x in status()["screens"] if str(x["screen"]) == str(screen)), None)
        switch = ""
        if st and st["plugin"] != LIVE_PLUGIN and st["image"]:
            cfg = live_config(Path(st["image"].removeprefix("file://")), current_theme())
            switch = (f" d.wallpaperPlugin = '{LIVE_PLUGIN}';"
                      f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General'];"
                      + "".join(f" d.writeConfig({json.dumps(k)}, {json.dumps(v)});" for k, v in cfg.items()))
        js("desktopsForActivity(currentActivity()).forEach(function (d) {"
           f" if (d.screen !== {int(screen)}) return;" + switch +
           f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General'];"
           f" d.writeConfig('DesktopImages', {json.dumps(json.dumps(urls) if urls else '')}); }});")


def set_desktop_wallpaper(image, desk, screen="all", keep=True):
    if not live_installed():
        sys.exit("per-desktop wallpapers need Workshop Live (scripts/workshop-livewall.sh)")
    path = Path(image.removeprefix("file://")).expanduser().resolve()
    if not path.is_file():
        sys.exit(f"no such image: {path}")
    desks, cur = kwin_desktops()
    n = cur if desk == "current" else int(desk)
    lists = desktop_images(screen)
    for urls in lists.values():
        urls.extend([""] * (n + 1 - len(urls)))
        urls[n] = path.as_uri()
    write_desktop_images(lists)
    print(f"set {path.name} on desktop {n + 1} ({len(lists)} screen(s))")
    if keep:
        theme = current_theme()
        if theme:
            mem = load_memory()
            mem.setdefault(theme, {}).setdefault("desktops", {})[str(n)] = str(path)
            MEMORY.parent.mkdir(parents=True, exist_ok=True)
            MEMORY.write_text(json.dumps(mem, indent=1) + "\n")


def apply_theme_desktops(theme):
    """On a theme switch: that theme's per-desktop picks, or none."""
    picks = load_memory().get(theme, {}).get("desktops", {})
    picks = {int(k): Path(v).as_uri() for k, v in picks.items() if Path(v).is_file()}
    if not live_installed():
        return
    lists = desktop_images("all")
    if not picks and not any(lists.values()):
        return
    urls = [""] * (max(picks) + 1 if picks else 0)
    for k, u in picks.items():
        urls[k] = u
    write_desktop_images({s: list(urls) for s in lists})


LOCK_PLUGIN = "org.workshop.lockwall"


def lock_fallback():
    """The lock screen's picture for unlisted screens as it is now (the first screen's)."""
    r = subprocess.run(["kreadconfig6", "--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper",
                        "--group", "org.kde.image", "--group", "General", "--key", "Image"],
                       capture_output=True, text=True)
    from urllib.parse import unquote
    return unquote(r.stdout.strip().removeprefix("file://")) or \
        str((HOME / ".local" / "share" / "workshop" / "splash-wallpaper").resolve())


def screen_pictures():
    """{"x,y": image URL} of what each screen's desktop shows now (screens that are on)."""
    out = js("var r = {}; desktops().forEach(function (d) { if (d.screen < 0) return;"
             " var g = screenGeometry(d.screen), p = d.wallpaperPlugin;"
             " d.currentConfigGroup = ['Wallpaper', p, 'General'];"
             " var img = d.readConfig('Image'); if (img) r[g.x + ',' + g.y] = String(img); });"
             " print(JSON.stringify(r));")
    try:
        return json.loads(out or "{}")
    except ValueError:
        return {}


def sync_lockscreen(path):
    """The lock screen shows each screen's own desktop picture (Workshop Lock wallpaper; `path`,
    the first screen's, for any other screen), else, without the plugin, `path` everywhere.
    Its colours and fonts already follow the theme (the lock screen reads the same kdeglobals)."""
    uri = Path(path).as_uri()
    base = ["kwriteconfig6", "--file", "kscreenlockerrc", "--group", "Greeter"]
    # Plasma's own image plugin keeps `path` too: the fallback if Workshop Lock is ever missing
    subprocess.run(base + ["--group", "Wallpaper", "--group", "org.kde.image", "--group", "General",
                           "--key", "Image", uri], check=False)
    if (HOME / ".local" / "share" / "plasma" / "wallpapers" / LOCK_PLUGIN).is_dir():
        group = base + ["--group", "Wallpaper", "--group", LOCK_PLUGIN, "--group", "General"]
        subprocess.run(group + ["--key", "Image", uri], check=False)
        subprocess.run(group + ["--key", "Screens", json.dumps(screen_pictures())], check=False)
        subprocess.run(base + ["--key", "WallpaperPlugin", LOCK_PLUGIN], check=False)
    else:
        subprocess.run(base + ["--key", "WallpaperPlugin", "org.kde.image"], check=False)
    # and the Workshop splash (scripts/workshop-shell.py) shows it at the next login
    link = HOME / ".local" / "share" / "workshop" / "splash-wallpaper"
    link.parent.mkdir(parents=True, exist_ok=True)
    tmp = link.with_name(".splash-wallpaper.tmp")
    tmp.unlink(missing_ok=True)
    tmp.symlink_to(Path(path).resolve())
    tmp.replace(link)


SPAN_DIR = HOME / ".local" / "share" / "workshop" / "span"


def span_parts(image, screens):
    """Cut one picture into each screen's part: the picture covers the box around all screens
    (scaled to fill it, centred, never stretched out of shape), and each screen gets the piece
    where it sits. screens: [(screen, x, y, w, h)]. Returns [(screen, part path)]; parts are
    kept in ~/.local/share/workshop/span and reused while the picture and the screens stay the same."""
    import hashlib
    from PIL import Image
    src = Path(image).expanduser().resolve()
    x0, y0 = min(s[1] for s in screens), min(s[2] for s in screens)
    W = max(s[1] + s[3] for s in screens) - x0
    H = max(s[2] + s[4] for s in screens) - y0
    key = hashlib.sha1(f"{src}:{src.stat().st_mtime_ns}:{screens}".encode()).hexdigest()[:10]
    SPAN_DIR.mkdir(parents=True, exist_ok=True)
    out = [(n, SPAN_DIR / f"{src.stem}-{key}-{n}.jpg") for n, *_ in screens]
    if all(p.is_file() for _, p in out):
        return [(n, str(p)) for n, p in out]
    for old in SPAN_DIR.glob(f"{src.stem}-*.jpg"):   # parts for an older layout of this picture
        old.unlink(missing_ok=True)
    im = Image.open(src).convert("RGB")
    scale = max(W / im.width, H / im.height)
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    ox, oy = (im.width - W) // 2, (im.height - H) // 2
    for (n, x, y, w, h), (_, part) in zip(screens, out):
        im.crop((ox + x - x0, oy + y - y0, ox + x - x0 + w, oy + y - y0 + h)).save(part, quality=95)
    return [(n, str(p)) for n, p in out]


def span_wallpaper(image, keep=True, theme=None):
    """One picture across every screen that is on (see span_parts)."""
    if not Path(str(image).removeprefix("file://")).expanduser().is_file():
        sys.exit(f"no such image: {image}")
    screens = [(s["screen"], s["geometry"]["x"], s["geometry"]["y"], s["geometry"]["width"], s["geometry"]["height"])
               for s in status()["screens"] if s["screen"] >= 0 and s["geometry"]["width"] > 0]
    if len(screens) < 2:
        return set_wallpaper(image, "all", keep=keep, theme=theme)
    parts = span_parts(image, sorted(screens))
    for n, part in parts:
        set_wallpaper(part, n, keep=False, theme=theme)
    if keep:
        remember(current_theme(), "span", Path(image).expanduser().resolve())
    print(f"spanned {Path(image).name} across {len(parts)} screens")


def set_wallpaper(image, screen="all", keep=True, theme=None, skip=(), **_ignored):
    path = Path(image.removeprefix("file://")).expanduser().resolve()
    if not path.is_file():
        sys.exit(f"no such image: {path}")
    # skip: screens (with "all") that get a picture of their own right after, so they don't
    # load this one first
    cond = (f"{json.dumps([int(s) for s in skip])}.indexOf(d.screen) < 0" if screen == "all"
            else f"d.screen === {int(screen)}")
    if live_enabled():
        cfg = live_config(path, theme or current_theme())
        if SPAN_DIR in path.parents:   # a part of a spanned picture: the parts must stay lined up
            cfg["Drift"] = False
        writes = "".join(f" d.writeConfig({json.dumps(k)}, {json.dumps(v)});" for k, v in cfg.items())
        body = (f" d.wallpaperPlugin = '{LIVE_PLUGIN}';"
                f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General'];" + writes)
    else:
        body = (" d.wallpaperPlugin = 'org.kde.image';"
                " d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];"
                f" d.writeConfig('Image', {json.dumps(path.as_uri())});")
    # Every desktop Plasma has, not only those on a screen right now: a screen that is off or
    # asleep (a game on the other monitor, standby) has no on-screen desktop, and kept the old
    # theme's wallpaper when it came back. Off-screen desktops also drop per-desktop pictures,
    # which belonged to the old theme.
    off_screen = (f" if (d.screen < 0 && d.wallpaperPlugin === '{LIVE_PLUGIN}') {{"
                  f" d.currentConfigGroup = ['Wallpaper', '{LIVE_PLUGIN}', 'General']; d.writeConfig('DesktopImages', ''); }}"
                  if screen == "all" else "")
    out = js("var n = 0, off = 0; desktops().forEach(function (d) {"
             f" if (!({cond})) return;" + body + off_screen +
             " if (d.screen < 0) off++; else n++; }); print(n + ' ' + off);")
    shown, off = (out.split() + ["0", "0"])[:2]
    print(f"set {path.name} on {shown} screen(s)" + (f" (and {off} screen(s) that are off)" if off != "0" else ""))
    if (screen == "all" and "0" not in map(str, skip)) or str(screen) == "0":
        sync_lockscreen(path)   # the first screen's picture is also the splash's
    else:
        sync_lockscreen(lock_fallback())
    if keep:
        remember(current_theme(), screen, path)


def theme_pictures(theme):
    """[(screen, path)] a theme shows: the pictures last picked on it (one for all screens, plus
    any per-screen picks), else its default picture (or the folder's first) on all screens.
    Picks made for one screen only come after the default for all screens, so the other screens
    never keep the previous theme's picture."""
    saved = remembered(theme)
    if any(screen in ("all", "span") for screen, _ in saved):
        return saved
    try:
        t = json.loads((REPO / "presets" / "themes" / f"{theme}.json").read_text())
    except (OSError, ValueError):
        return saved
    folder = Path.home() / "Pictures" / "Wallpapers" / t.get("wallpapers", theme)
    imgs = sorted(f for f in folder.glob("*") if f.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}) \
        if folder.is_dir() else []
    first = folder / t["defaultWallpaper"] if t.get("defaultWallpaper") else None
    pick = first if first and first.is_file() else (imgs[0] if imgs else None)
    return ([("all", str(pick))] if pick else []) + saved


def apply_theme(theme):
    """Show a theme's wallpapers on every screen (also used when a screen comes back)."""
    pics = theme_pictures(theme)
    if not pics:
        print(f"wallpaper: no pictures for {theme}, keeping the current wallpaper")
        return
    own = [s for s, _ in pics if s not in ("all", "span")]
    for screen, path in pics:
        if screen == "span":
            span_wallpaper(path, keep=False, theme=theme)
        else:
            set_wallpaper(path, screen, keep=False, theme=theme, skip=own if screen == "all" else ())
    apply_theme_desktops(theme)


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "folders":
        print(json.dumps(folders()))
    elif a[0] == "status":
        result = status()
        if "--picker" in a:
            result["theme"] = current_theme()
        print(json.dumps(result, indent=2))
    elif a[0] == "theme":
        apply_theme(current_theme())
    elif a[0] == "live" and len(a) >= 2 and a[1] in ("on", "off"):
        # switch every screen between Workshop Live and the plain image plugin, same images
        LIVE_SWITCH.parent.mkdir(parents=True, exist_ok=True)
        LIVE_SWITCH.write_text(a[1] + "\n")
        for s in status()["screens"]:
            if s["image"]:
                set_wallpaper(s["image"], s["screen"], keep=False)
    elif a[0] == "set" and len(a) >= 2:
        screen = "all"
        if "--screen" in a:
            screen = a[a.index("--screen") + 1] if a.index("--screen") + 1 < len(a) else ""
            if screen != "all" and not screen.isdigit():
                sys.exit("--screen: a screen number (0, 1, ...) or all")
        if "--desktop" in a:
            set_desktop_wallpaper(a[1], a[a.index("--desktop") + 1], screen, keep="--no-remember" not in a)
        else:
            set_wallpaper(a[1], screen, keep="--no-remember" not in a)
    elif a[0] == "span" and len(a) >= 2:
        span_wallpaper(a[1], keep="--no-remember" not in a)
    elif a[0] == "desktops":
        if len(a) > 1 and a[1] == "clear":
            write_desktop_images({s: [] for s in desktop_images("all")})
            theme = current_theme()
            mem = load_memory()
            if theme in mem and "desktops" in mem[theme]:
                del mem[theme]["desktops"]
                MEMORY.write_text(json.dumps(mem, indent=1) + "\n")
            print("every desktop shows the same wallpaper again")
        else:
            desks, cur = kwin_desktops()
            print(json.dumps({"current": cur, "desktops": [{"position": p, "name": nm} for p, _, nm in desks],
                              "images": desktop_images("all")}, indent=1))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
