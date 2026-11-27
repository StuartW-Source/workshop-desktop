#!/usr/bin/env python3
"""Switch the whole desktop between the Workshop themes.

    workshop-theme graphite|mist|midnight|crimson|forest [--no-fade] [--no-wallpaper]
    workshop-theme blur [0-15]        bar blur (no number: print it)
    workshop-theme stock            # restore the `stock` konsave snapshot (original desktop)
    workshop-theme current | list
    workshop-theme build            # only (re)generate theme files, apply nothing
    workshop-theme snapshot         # apply each theme in turn and save it as konsave profile
                                    # workshop-<name>, then return to the current theme

A theme (presets/themes/<name>.json) sets: colour scheme, Plasma style, icons, cursor, fonts,
Klassy decoration preset, blur strength, Panel Colorizer island preset, widget palette,
Kando dial colours, Konsole profile, and the wallpaper (first image of its folder, if any).
Everything applies live: no logout. Already-open apps pick up fonts/icons when restarted.
"""
import copy
import importlib.util
import json
from concurrent.futures import ThreadPoolExecutor
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
THEMES = REPO / "presets" / "themes"
WORKSHOP = HOME / ".config" / "workshop"
COLORIZER_PRESETS = HOME / ".config" / "panel-colorizer" / "presets"
KLASSY_BASE = Path("/usr/lib/qt6/plugins/org.kde.kdecoration3.kcm/klassydecoration/presets/Klassy.klpw")


def load_module(name, file):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cz = load_module("cz", "workshop-colorizer-presets.py")
wp = load_module("wp", "workshop-palette.py")


def sh(*cmd, check=False, quiet=True):
    r = subprocess.run(cmd, capture_output=quiet, text=True)
    if check and r.returncode != 0:
        sys.exit(f"failed: {' '.join(cmd)}\n{r.stderr}")
    return r


def js(script):
    return sh("qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript",
              script).stdout


def kw(file, group, key, value):
    sh("kwriteconfig6", "--file", file, "--group", group, "--key", key, str(value))


def load(name):
    f = THEMES / f"{name}.json"
    if not f.exists():
        sys.exit(f"unknown theme {name!r}; have: {', '.join(p.stem for p in sorted(THEMES.glob('*.json')))}")
    return json.loads(f.read_text())


def tag(t):
    return "Workshop" + t["title"].replace(" ", "")


# ---- generators ----------------------------------------------------------------------------
def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def rgbs(h):
    return ",".join(str(c) for c in hex_to_rgb(h))


def build_colorscheme(t):
    """Breeze Dark's structure with the theme's colours."""
    c = t["colors"]
    text = Path("/usr/share/color-schemes/BreezeDark.colors").read_text()
    groups = {
        "Colors:Window": (c["window"], c["alt"]),
        "Colors:View": (c["view"], c["alt"]),
        "Colors:Button": (c["button"], c["alt"]),
        "Colors:Header": (c["header"], c["alt"]),
        "Colors:Header][Inactive": (c["window"], c["alt"]),
        "Colors:Tooltip": (c["window"], c["alt"]),
        "Colors:Complementary": (c["view"], c["alt"]),
        "Colors:Selection": (c["accent"], c["accent"]),
    }
    out, group = [], None
    for line in text.splitlines():
        m = re.match(r"^\[(.+)\]$", line)
        if m:
            group = m.group(1)
            out.append(line)
            continue
        if "=" in line and group in groups:
            key = line.split("=", 1)[0]
            bg, alt = groups[group]
            sel = group == "Colors:Selection"
            fg = c["selectionFg"] if sel else c["fg"]
            val = {
                "BackgroundNormal": bg, "BackgroundAlternate": alt,
                "ForegroundNormal": fg, "ForegroundInactive": fg if sel else c["fgInactive"],
                "ForegroundActive": fg if sel else c["accent"], "ForegroundLink": fg if sel else c["accent"],
                "ForegroundVisited": fg if sel else c["accent2"],
                "ForegroundNegative": c["negative"], "ForegroundNeutral": c["neutral"],
                "ForegroundPositive": c["positive"],
                "DecorationFocus": c["accent"], "DecorationHover": c["accent"],
            }.get(key)
            if val:
                line = f"{key}={rgbs(val)}"
        elif "=" in line and group == "General":
            key = line.split("=", 1)[0]
            if key == "ColorScheme":
                line = f"ColorScheme={tag(t)}"
            elif key == "Name":
                line = f"Name=Workshop {t['title']}"
        elif "=" in line and group == "WM":
            key = line.split("=", 1)[0]
            val = {"activeBackground": c["header"], "activeBlend": c["header"], "activeForeground": c["fg"],
                   "inactiveBackground": c["window"], "inactiveBlend": c["window"],
                   "inactiveForeground": c["fgInactive"]}.get(key)
            if val:
                line = f"{key}={rgbs(val)}"
        out.append(line)
    dst = HOME / ".local" / "share" / "color-schemes" / f"{tag(t)}.colors"
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text("\n".join(out) + "\n")
    shutil.copy(dst, REPO / "presets" / "themes" / f"{tag(t)}.colors")
    return tag(t)


def build_klassy(t):
    text = KLASSY_BASE.read_text().replace("[Windeco Preset Klassy]", f"[Windeco Preset {tag(t)}]")
    for k, v in t["klassy"].items():
        text, n = re.subn(rf"(?m)^{k}=.*$", f"{k}={v}", text)
        if not n:
            sys.exit(f"Klassy key {k} not in {KLASSY_BASE}")
    dst = REPO / "presets" / "klassy" / f"{tag(t)}.klpw"
    dst.write_text(text)
    return dst


BLUR_FILE = WORKSHOP / "bar-blur"   # 0-15, set from the quick panel's slider


def bar_blur():
    try:
        return max(0, min(15, int(BLUR_FILE.read_text().strip())))
    except (OSError, ValueError):
        return 0


def colorizer_widget(t):
    i = t["islands"]
    blur = bar_blur()
    # With bar blur on, the pills blur what's behind them (Colorizer then masks the blur to the
    # islands, which is what pills want) and get more see-through as the blur goes up.
    alpha = i["bgAlpha"] * (1 - 0.45 * blur / 15) if blur else i["bgAlpha"]
    return {
        "enabled": True,
        "blurBehind": blur > 0,
        "backgroundColor": cz.color(custom=i["bg"], alpha=round(alpha, 3)),
        "foregroundColor": cz.color("textColor", "Window", enabled=False),
        "radius": cz.corners(i["radius"]),
        "margin": cz.sides(top=i.get("vMargin", 4), bottom=i.get("vMargin", 4)),
        "spacing": 3,
        "border": cz.border(1, cz.color(custom=i["border"], alpha=i["borderAlpha"])),
        "shadow": {
            "background": {"enabled": i["shadowAlpha"] > 0, "color": cz.color(custom=i["shadow"], alpha=i["shadowAlpha"]),
                           "size": i["shadowSize"], "xOffset": 0, "yOffset": 1},
            "foreground": {"enabled": False, "color": cz.color(custom="#000000"), "size": 4, "xOffset": 0, "yOffset": 0},
        },
    }


def build_colorizer(t):
    i = t["islands"]
    preset = {
        "panel": {"normal": {
            # pill themes: no frosted band, just the islands on the wallpaper
            "enabled": True, "blurBehind": i.get("panelBlur", True),
            "backgroundColor": cz.color(custom=t["colors"]["window"], alpha=i["panelAlpha"]),
            "foregroundColor": cz.color("textColor", "Window", enabled=False),
            "radius": cz.corners(0), "border": cz.border(0, cz.color("highlightColor", "View")),
            "shadow": cz.shadow(0, 0),
            "padding": cz.sides(left=cz.ISLAND_PAD + 4, right=cz.ISLAND_PAD + 4),
        }},
        "widgets": {"normal": colorizer_widget(t)},
        "trayWidgets": {"normal": {"enabled": False}},
        "nativePanel": {"background": {"enabled": True, "opacity": 0, "shadow": False},
                        "floatingDialogs": True, "floatingDialogsAllowOverride": True, "fillAreaOnDeFloat": True},
    }
    name = f"Workshop {t['title']} Islands"
    d = REPO / "presets" / "panel-colorizer" / name
    d.mkdir(parents=True, exist_ok=True)
    (d / "settings.json").write_text(json.dumps({"globalSettings": preset}, indent=1) + "\n")
    shutil.copytree(d, COLORIZER_PRESETS / name, dirs_exist_ok=True)

    base = cz.deep_merge(cz.colorizer_default_widget(), colorizer_widget(t))
    overrides = {}
    for kind, (left, right) in {"start": (cz.ISLAND_PAD, 0), "end": (0, cz.ISLAND_PAD),
                                "solo": (cz.ISLAND_PAD, cz.ISLAND_PAD)}.items():
        normal = copy.deepcopy(base)
        normal["margin"] = cz.sides(top=i.get("vMargin", 4), bottom=i.get("vMargin", 4), left=left, right=right)
        overrides[f"Workshop island {kind}"] = {"disabledFallback": True, "normal": normal}
    return COLORIZER_PRESETS / name, overrides


def build_konsole(t):
    c = t["colors"]
    p = {"accent": c["accent"], "accent2": c["accent2"], "bg": c["view"], "fg": c["fg"]}
    bg, fg, normal, bright = wp.terminal_colours(p)
    rgb = lambda col: ",".join(str(round(x)) for x in col)
    name = f"Workshop-{t['title'].replace(' ', '')}"
    lines = ["[General]", f"Description=Workshop {t['title']}", "Opacity=1", "",
             "[Background]", f"Color={rgb(bg)}", "", "[BackgroundIntense]", f"Color={rgb(bg)}", "",
             "[Foreground]", f"Color={rgb(fg)}", "", "[ForegroundIntense]", f"Color={rgb(fg)}", ""]
    for i, (n, b) in enumerate(zip(normal, bright)):
        lines += [f"[Color{i}]", f"Color={rgb(n)}", "", f"[Color{i}Intense]", f"Color={rgb(b)}", ""]
    kdir = HOME / ".local" / "share" / "konsole"
    kdir.mkdir(parents=True, exist_ok=True)
    (kdir / f"{name}.colorscheme").write_text("\n".join(lines))
    (kdir / f"{name}.profile").write_text(
        f"[Appearance]\nColorScheme={name}\nFont={t['mono']},{t['monoSize']},-1,5,400,0,0,0,0,0,0,0,0,0,0,1\n\n"
        f"[General]\nName={name}\nParent=FALLBACK/\n")
    return f"{name}.profile"


GHOSTTY = HOME / ".config" / "ghostty"


def build_ghostty(t):
    """Ghostty theme file `workshop-<name>` (colours only; opacity/blur stay in the config)."""
    c = t["colors"]
    p = {"accent": c["accent"], "accent2": c["accent2"], "bg": c["view"], "fg": c["fg"]}
    bg, fg, normal, bright = wp.terminal_colours(p)
    lines = [f"# Workshop {t['title']} (generated by workshop-theme)"]
    lines += [f"palette = {i}={wp.hex_(col)}" for i, col in enumerate(normal + bright)]
    lines += [f"background = {wp.hex_(bg)}", f"foreground = {wp.hex_(fg)}",
              f"cursor-color = {c['accent']}",
              f"selection-background = {wp.hex_(wp.mix(bg, wp.hex_to_rgb(c['accent']), 0.35))}",
              f"selection-foreground = {wp.hex_(fg)}"]
    name = f"workshop-{t['name']}"
    (GHOSTTY / "themes").mkdir(parents=True, exist_ok=True)
    (GHOSTTY / "themes" / name).write_text("\n".join(lines) + "\n")
    return name


def ghostty_set_theme(theme):
    """Point Ghostty's `theme =` line at `theme`, then ask running Ghostty to reload (SIGUSR2).
    The first time, the user's own theme is saved so `stock` can put it back."""
    cfg = GHOSTTY / "config.ghostty"
    if not cfg.exists():
        cfg = GHOSTTY / "config"
    if not cfg.exists():
        return
    lines = cfg.read_text().splitlines()
    idx = next((i for i, l in enumerate(lines) if l.split("=")[0].strip() == "theme"), None)
    orig = WORKSHOP / "ghostty-theme.orig"
    if idx is not None and not orig.exists():
        cur = lines[idx].split("=", 1)[1].strip()
        if not cur.startswith("workshop"):
            WORKSHOP.mkdir(parents=True, exist_ok=True)
            orig.write_text(cur + "\n")
    if theme is None:  # stock: back to the saved theme
        if not orig.exists():
            return
        theme = orig.read_text().strip()
    new = f"theme = {theme}"
    if idx is None:
        lines.append(new)
    else:
        lines[idx] = new
    cfg.write_text("\n".join(lines) + "\n")
    sh("pkill", "-USR2", "-x", "ghostty")


ps = load_module("ps", "workshop-plasma-style.py")


def build_plasma_style(t):
    """`plasmaStyle: "workshop"` = generate rounded popups (workshop-<name>); with
    `plasmaColors`, the bar and its popups get their own colours (Mist: light bar, dark apps)."""
    if t["plasmaStyle"] != "workshop":
        return t["plasmaStyle"]
    colors = None
    if t.get("plasmaColors"):
        bar = dict(t, colors=t["plasmaColors"], title=t["title"] + " Bar")
        colors = HOME / ".local" / "share" / "color-schemes" / (build_colorscheme(bar) + ".colors")
    return ps.build(t["name"], t["title"], colors)


def build(t):
    return {
        "plasmaStyle": build_plasma_style(t),
        "ghostty": build_ghostty(t),
        "scheme": build_colorscheme(t),
        "klassy": build_klassy(t),
        "colorizer": build_colorizer(t),
        "konsole": build_konsole(t),
    }


# ---- appliers ------------------------------------------------------------------------------
def qfont(family, size):
    return f"{family},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1"


def apply_fonts(t):
    ui, mono = qfont(t["font"], t["fontSize"]), qfont(t["mono"], t["monoSize"])
    for key, val in (("font", ui), ("menuFont", ui), ("toolBarFont", ui), ("fixed", mono),
                     ("smallestReadableFont", qfont(t["font"], max(8, t["fontSize"] - 2)))):
        kw("kdeglobals", "General", key, val)
    kw("kdeglobals", "WM", "activeFont", qfont(t["font"], t["fontSize"]))
    # tell running Qt/KDE apps to reload fonts
    sh("dbus-send", "--session", "--type=signal", "/KDEPlatformTheme", "org.kde.KDEPlatformTheme.refreshFonts")
    # GTK apps: same fonts (their colours already follow the scheme through Breeze GTK)
    gtk_font = f"{t['font']} {t['fontSize']}"
    sh("gsettings", "set", "org.gnome.desktop.interface", "font-name", gtk_font)
    sh("gsettings", "set", "org.gnome.desktop.interface", "monospace-font-name", f"{t['mono']} {t['monoSize']}")
    for ver in ("gtk-3.0", "gtk-4.0"):
        ini = HOME / ".config" / ver / "settings.ini"
        if ini.exists():
            sh("kwriteconfig6", "--file", str(ini), "--group", "Settings", "--key", "gtk-font-name", gtk_font)


def clear_app_schemes():
    """KDE apps can pin their own colour scheme (Settings > Window Color Scheme), e.g. Dolphin
    shipped with CachyOS's EmeraldDark. Clear those so every app follows the theme. Takes
    effect when the app is next opened."""
    for rc in (HOME / ".config").glob("*rc"):
        try:
            text = rc.read_text(errors="ignore")
        except OSError:
            continue
        if "[UiSettings]" in text and "\nColorScheme=" in text:
            r = sh("kreadconfig6", "--file", rc.name, "--group", "UiSettings", "--key", "ColorScheme")
            if r.stdout.strip():
                kw(rc.name, "UiSettings", "ColorScheme", "")
                sh("kwriteconfig6", "--file", rc.name, "--group", "UiSettings", "--key", "ColorScheme", "--delete")


def ensure_workshop_bar():
    """After `stock` the Workshop bar is gone; rebuild it before applying a theme."""
    out = js("var n = 0; panels().forEach(function (p) { p.widgets().forEach(function (w) {"
             " if (w.type === 'org.workshop.desktopdots') n++; }); }); print(n);")
    if out.strip() in ("", "0"):
        print("Workshop bar missing: rebuilding it")
        sh(sys.executable, str(SCRIPTS / "workshop-bar.py"), quiet=False)
        time.sleep(10)
        (WORKSHOP / "desktop-layout").unlink(missing_ok=True)  # apply places the theme's layout


def apply_desktop(t):
    """Desktop widgets for the theme: "glance" card or "dashboard"; only redone on a change."""
    want = t.get("desktop", "glance")
    f = WORKSHOP / "desktop-layout"
    if f.exists() and f.read_text().strip() == want:
        return
    sh(sys.executable, str(SCRIPTS / "workshop-desktop-widgets.py"), "--layout", want, quiet=False)
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    f.write_text(want + "\n")


def apply_colorizer(preset_dir, overrides):
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    (WORKSHOP / "island-overrides.json").write_text(json.dumps(overrides) + "\n")
    (WORKSHOP / "islands-preset").write_text(str(preset_dir) + "\n")
    # swap the override contents (associations stay) and the autoload preset, live
    auto = json.dumps({"enabled": True, "normal": str(preset_dir)})
    js("panels().forEach(function (p) { p.widgets().forEach(function (w) {"
       " if (w.type !== 'luisbocanegra.panel.colorizer') return;"
       " w.currentConfigGroup = ['General'];"
       " var cur = {}; try { cur = JSON.parse(w.readConfig('configurationOverrides')); } catch (e) {}"
       f" cur.overrides = {json.dumps(overrides)};"
       " if (!cur.associations) cur.associations = [];"
       " w.writeConfig('configurationOverrides', JSON.stringify(cur));"
       f" w.writeConfig('presetAutoloading', {json.dumps(auto)});"
       " w.writeConfig('lastPreset', '');"  # Colorizer skips reloading a preset it thinks is current
       " }); });")
    services = [s for s in sh("qdbus6").stdout.split() if s.startswith("luisbocanegra.panel.colorizer.")]
    for s in services:
        sh("qdbus6", s, "/preset", "preset", str(preset_dir))


def apply_widgets_palette(t):
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    (WORKSHOP / "palette.json").write_text(json.dumps(t["widgets"], indent=2) + "\n")


def apply_kando(t):
    cfg = HOME / ".config" / "kando" / "config.json"
    if not cfg.exists():
        return
    data = json.loads(cfg.read_text())
    for key in ("menuThemeColors", "darkMenuThemeColors"):
        colors = data.get(key) or {}
        colors["workshop-dial"] = t["kando"]
        data[key] = colors
    cfg.write_text(json.dumps(data, indent=2) + "\n")  # Kando watches its config and reloads


wl = load_module("wl", "workshop-wallpaper.py")


def apply_wallpaper(t):
    """The wallpaper last picked on this theme (per screen), else the folder's first image."""
    saved = wl.remembered(t["name"])
    if saved:
        for screen, path in saved:
            wl.set_wallpaper(path, screen, palette=False, keep=False)
        return
    folder = HOME / "Pictures" / "Wallpapers" / t["wallpapers"]
    imgs = sorted(f for f in folder.glob("*") if f.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}) \
        if folder.is_dir() else []
    if not imgs:
        print(f"wallpaper: {folder} is empty, keeping the current wallpaper")
        return
    wl.set_wallpaper(str(imgs[0]), "all", palette=False, keep=False)


def apply(name, fade=True, wallpaper=True):
    t = load(name)
    fader = start_fade() if fade else None
    try:
        ensure_workshop_bar()
        b = build(t)
        # Config writes that share a file stay in one sequence; independent ones run side by
        # side. kwinrc keys are written first, before Klassy and KWin reload.
        kw("kwinrc", "org.kde.kdecoration2", "library", "org.kde.klassy")  # `stock` puts Breeze back
        kw("kwinrc", "org.kde.kdecoration2", "theme", "Klassy")
        kw("kwinrc", "Effect-better-blur-dx", "BlurStrength", bar_blur() or t["blurStrength"])

        def kdeglobals():  # colour scheme, icons and fonts all write kdeglobals
            sh("plasma-apply-colorscheme", b["scheme"])
            sh("/usr/lib/plasma-changeicons", t["icons"])
            apply_fonts(t)
            clear_app_schemes()

        def kwin():
            sh("klassy-settings", "-i", str(b["klassy"]))
            sh("klassy-settings", "-w", tag(t))
            sh("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")
            sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.reconfigureEffect", "better_blur_dx")

        def plasmashell():  # these all go through plasmashell's scripting, one after another
            apply_colorizer(*b["colorizer"])
            apply_widgets_palette(t)
            apply_desktop(t)
            if wallpaper:
                apply_wallpaper(t)

        jobs = [kdeglobals, kwin, plasmashell,
                lambda: sh("plasma-apply-desktoptheme", b["plasmaStyle"]),
                lambda: sh("plasma-apply-cursortheme", t["cursor"])]
        with ThreadPoolExecutor(len(jobs)) as pool:
            futures = [pool.submit(j) for j in jobs]
            apply_kando(t)
            kw("konsolerc", "Desktop Entry", "DefaultProfile", b["konsole"])
            ghostty_set_theme(b["ghostty"])
            for f in futures:
                f.result()
        (WORKSHOP / "theme").write_text(name + "\n")
        wp.notify_widgets()  # widgets re-read palette.json and the theme now
        print(f"theme: {t['title']}")
    finally:
        if fader:
            end_fade(fader)


def set_bar_blur(level):
    """Quick-panel slider: blur behind the bar's pills, 0 (off, solid pills) to 15. Remembered
    across theme switches. Also sets Better Blur DX's strength, which popups and the dock share."""
    level = max(0, min(15, int(level)))
    WORKSHOP.mkdir(parents=True, exist_ok=True)
    BLUR_FILE.write_text(f"{level}\n")
    name = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else "graphite"
    if name == "stock":
        return
    t = load(name)
    apply_colorizer(*build_colorizer(t))
    kw("kwinrc", "Effect-better-blur-dx", "BlurStrength", level or t["blurStrength"])
    sh("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.reconfigureEffect", "better_blur_dx")
    print(f"bar blur: {level}")


def stock():
    fader = start_fade()
    try:
        r = sh("konsave", "-a", "stock")
        if r.returncode != 0:
            sys.exit("konsave -a stock failed: " + r.stderr)
        rd = lambda f, g, k: sh("kreadconfig6", "--file", f, "--group", g, "--key", k).stdout.strip()
        if s := rd("kdeglobals", "General", "ColorScheme"):
            sh("plasma-apply-colorscheme", s)
        if s := rd("plasmarc", "Theme", "name"):
            sh("plasma-apply-desktoptheme", s)
        if s := rd("kcminputrc", "Mouse", "cursorTheme"):
            sh("plasma-apply-cursortheme", s)
        sh("/usr/lib/plasma-changeicons", rd("kdeglobals", "Icons", "Theme") or "breeze-dark")
        sh("dbus-send", "--session", "--type=signal", "/KDEPlatformTheme", "org.kde.KDEPlatformTheme.refreshFonts")
        sh("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")
        ghostty_set_theme(None)  # the user's own Ghostty theme
        sh("systemctl", "--user", "restart", "plasma-plasmashell")
        WORKSHOP.mkdir(parents=True, exist_ok=True)
        (WORKSHOP / "theme").write_text("stock\n")
        print("theme: stock (original desktop restored)")
    finally:
        time.sleep(4)
        end_fade(fader)


# ---- cross-fade ------------------------------------------------------------------------------
# Screenshot all screens, cover them with it, apply the theme underneath, then fade the
# screenshot out. A sentinel file tells the overlay when to fade.
FADE_QML = SCRIPTS / "workshop-fade.qml"


def start_fade():
    if not FADE_QML.exists() or not shutil.which("qml6"):
        return None
    run = Path(f"/run/user/{subprocess.run(['id', '-u'], capture_output=True, text=True).stdout.strip()}") / "workshop-fade"
    run.mkdir(parents=True, exist_ok=True)
    shot, done = run / "shot.png", run / "done"
    ready = run / "done.ready"
    done.unlink(missing_ok=True)
    ready.unlink(missing_ok=True)
    shot.unlink(missing_ok=True)
    sh("spectacle", "-b", "-n", "-f", "-o", str(shot))
    for _ in range(40):
        if shot.exists() and shot.stat().st_size > 0:
            break
        time.sleep(0.1)
    if not shot.exists():
        return None
    env = dict(__import__("os").environ, QML_XHR_ALLOW_FILE_READ="1", QML_XHR_ALLOW_FILE_WRITE="1",  # this process only
               QT_WAYLAND_SHELL_INTEGRATION="layer-shell")  # overlay layer: above the panels
    proc = subprocess.Popen(["qml6", str(FADE_QML), "--", str(shot), str(done)], env=env,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # start as soon as the overlay is on screen (it writes `ready` after its first frame)
    for _ in range(40):
        if ready.exists():
            break
        time.sleep(0.025)
    return proc, done


def end_fade(fader):
    if not fader:
        return
    proc, done = fader
    time.sleep(0.35)  # let plasmashell/KWin repaint with the new theme before fading
    done.write_text("1")
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()


# ---- main -------------------------------------------------------------------------------------
def main():
    a = sys.argv[1:]
    flags = {x for x in a if x.startswith("--")}
    args = [x for x in a if not x.startswith("--")]
    if not args or args[0] in ("-h", "help"):
        sys.exit(__doc__)
    cmd = args[0]
    if cmd == "list":
        for f in sorted(THEMES.glob("*.json")):
            t = json.loads(f.read_text())
            print(f"{t['name']:10} {t['title']:12} {t['description']}")
    elif cmd == "current":
        f = WORKSHOP / "theme"
        print(f.read_text().strip() if f.exists() else "none")
    elif cmd == "build":
        for f in sorted(THEMES.glob("*.json")):
            build(json.loads(f.read_text()))
            print("built", f.stem)
    elif cmd == "stock":
        stock()
    elif cmd == "blur":
        if len(args) > 1:
            set_bar_blur(args[1])
        else:
            print(bar_blur())
    elif cmd == "snapshot":
        cur = (WORKSHOP / "theme").read_text().strip() if (WORKSHOP / "theme").exists() else "graphite"
        for f in sorted(THEMES.glob("*.json")):
            apply(f.stem, fade=False)
            time.sleep(2)
            sh("konsave", "-s", f"workshop-{f.stem}", "-f", quiet=False)
        if cur != "stock":
            apply(cur, fade=False)
    else:
        apply(cmd, fade="--no-fade" not in flags, wallpaper="--no-wallpaper" not in flags)


if __name__ == "__main__":
    main()
