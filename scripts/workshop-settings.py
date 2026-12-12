#!/usr/bin/env python3
"""Workshop settings in one place (the quick panel's Settings page uses this).

    workshop-settings                    all settings as JSON
    workshop-settings <key> <value>      change one; applies live

Keys:
    barBlur            0-15        blur between the bar's pills (0 = off)
    style              theme|classic|kissa   the look on any theme (re-applies the theme)
    live               on|off      animated wallpapers (Workshop Live) or still images
    liveStrength       0-150       wallpaper effect strength, % of the theme's own
    pauseOnMaximized   on|off      stop wallpaper effects while a maximised window covers them
    liveMusic          on|off      wallpaper effects pulse with the music that's playing
    launcherFolder     recent|all|files   the folder the launcher opens on
    popupAnimations    on|off      Workshop scale-and-fade for popups (off = Plasma's own)
    autoTheme          on|off      day/night theme schedule (times in the theme switcher)
    loginCheck         on|off      health check at login (a notification only if needed)
    cornerTL/TR/BL/BR  none|overview|desktop|launcher|clipboard|keys|lock   a hot corner's action
    gameWay            ID=default|gauges|skip   one game's way with game mode (games listed in the settings)
    potd               on|off      wallpaper of the day (Commons) with a matching theme, daily at 08:00
    focusMinutes       5-180       the length of a focus session (the quick menu's Focus)
    gameModeAuto       on|off      game mode by itself for fullscreen Steam games
    gameModeGauges     on|off      keep the bar's gauges visible during game mode
"""
import importlib.util
import json
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
SCRIPTS = Path(__file__).resolve().parent
WORKSHOP = HOME / ".config" / "workshop"
LAUNCHER = WORKSHOP / "launcher.json"
AUTOSTART_CHECK = HOME / ".config" / "autostart" / "workshop-check.desktop"
FOLDERS = ("recent", "all", "files")


def module(name, file):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / file)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def read_json(path, default):
    try:
        return {**default, **json.loads(path.read_text())}
    except (OSError, ValueError):
        return dict(default)


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=1) + "\n")


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def kread(file, group, key):
    return run("kreadconfig6", "--file", file, "--group", group, "--key", key).stdout.strip()


def flag(v):
    if v in ("on", "true", "1", "yes"):
        return True
    if v in ("off", "false", "0", "no"):
        return False
    sys.exit(f"expected on or off, got {v!r}")


def get():
    wl = module("wl", "workshop-wallpaper.py")
    live = wl.live_settings()
    blur = (WORKSHOP / "bar-blur").read_text().strip() if (WORKSHOP / "bar-blur").exists() else "0"
    auto = read_json(WORKSHOP / "autotheme.json", {"enabled": False})
    return {
        "barBlur": int(blur or 0),
        "style": (WORKSHOP / "style").read_text().strip() if (WORKSHOP / "style").exists() else "theme",
        "live": wl.live_enabled(),
        "liveStrength": live["strength"],
        "pauseOnMaximized": live["pauseOnMaximized"],
        "liveMusic": live["music"],
        "launcherFolder": read_json(LAUNCHER, {"defaultFolder": "recent"})["defaultFolder"],
        "popupAnimations": kread("kwinrc", "Plugins", "workshoppopupsEnabled") == "true",
        "autoTheme": bool(auto.get("enabled")),
        "loginCheck": AUTOSTART_CHECK.exists(),
        "games": [{"id": k, **v} for k, v in sorted(read_json(WORKSHOP / "gamemode.json", {}).get("games", {}).items(), key=lambda kv: kv[1].get("name", ""))],
        "potd": bool(read_json(WORKSHOP / "potd.json", {}).get("on")),
        "potdTitle": read_json(WORKSHOP / "potd.json", {}).get("title", ""),
        "corners": read_json(WORKSHOP / "corners.json", {}),
        "focusMinutes": read_json(WORKSHOP / "focus.json", {"minutes": 25}).get("minutes", 25),
        "gameModeAuto": bool(read_json(WORKSHOP / "gamemode.json", {"auto": True}).get("auto", True)),
        "gameModeGauges": not read_json(WORKSHOP / "gamemode.json", {"hideGauges": True}).get("hideGauges", True),
    }


def set_popups(on):
    kw = lambda k, v: run("kwriteconfig6", "--file", "kwinrc", "--group", "Plugins", "--key", k, v)
    fx = lambda m, name: run("qdbus6", "org.kde.KWin", "/Effects", f"org.kde.kwin.Effects.{m}", name)
    kw("workshoppopupsEnabled", "true" if on else "false")
    kw("slidingpopupsEnabled", "false" if on else "true")
    kw("fadingpopupsEnabled", "false" if on else "true")
    for name in ("workshoppopups", "slidingpopups", "fadingpopups"):
        fx("unloadEffect", name)
    for name in (("workshoppopups",) if on else ("slidingpopups", "fadingpopups")):
        fx("loadEffect", name)


def number(key, value, low, high):
    """A whole number from the command line, or a clean error (not a traceback)."""
    try:
        return max(low, min(high, int(value)))
    except (TypeError, ValueError):
        sys.exit(f"{key}: a whole number from {low} to {high}, got {value!r}")


def set_value(key, value):
    if key == "barBlur":
        module("wt", "workshop-theme.py").set_bar_blur(number(key, value, 0, 15))
    elif key in ("cornerTL", "cornerTR", "cornerBL", "cornerBR"):
        if value not in ("none", "overview", "desktop", "launcher", "clipboard", "keys", "lock"):
            sys.exit(f"{key}: none, overview, desktop, launcher, clipboard, keys or lock")
        f = WORKSHOP / "corners.json"
        cur = read_json(f, {})
        cur[key[6:].lower()] = value
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(json.dumps(cur) + "\n")
    elif key == "gameWay":   # value: <steam app id>=default|gauges|skip
        gid, _, way = str(value).partition("=")
        run(sys.executable, str(SCRIPTS / "workshop-gamemode.py"), "game", gid, way)
    elif key == "potd":
        run(sys.executable, str(SCRIPTS / "workshop-potd.py"), "on" if flag(value) else "off")
    elif key == "focusMinutes":
        run(sys.executable, str(SCRIPTS / "workshop-focus.py"), "length", str(number(key, value, 5, 180)))
    elif key == "style":
        if value not in ("theme", "classic", "kissa"):
            sys.exit("style: one of theme, classic, kissa")
        run(str(HOME / ".local/bin/workshop-theme"), "style", value)
    elif key == "live":
        run(sys.executable, str(SCRIPTS / "workshop-wallpaper.py"), "live", "on" if flag(value) else "off")
    elif key == "liveStrength":
        wl = module("wl", "workshop-wallpaper.py")
        wl.save_live_settings(strength=number(key, value, 0, 150))
    elif key == "pauseOnMaximized":
        wl = module("wl", "workshop-wallpaper.py")
        wl.save_live_settings(pauseOnMaximized=flag(value))
    elif key == "liveMusic":
        wl = module("wl", "workshop-wallpaper.py")
        wl.save_live_settings(music=flag(value))
    elif key == "launcherFolder":
        if value not in FOLDERS:
            sys.exit(f"launcherFolder: one of {', '.join(FOLDERS)}")
        write_json(LAUNCHER, {**read_json(LAUNCHER, {}), "defaultFolder": value})
    elif key == "popupAnimations":
        set_popups(flag(value))
    elif key == "autoTheme":
        run(str(HOME / ".local/bin/workshop-theme"), "auto", "on" if flag(value) else "off")
    elif key == "gameModeAuto":
        run(sys.executable, str(SCRIPTS / "workshop-gamemode.py"), "auto", "on" if flag(value) else "off")
    elif key == "gameModeGauges":
        run(sys.executable, str(SCRIPTS / "workshop-gamemode.py"), "gauges", "show" if flag(value) else "hide")
    elif key == "loginCheck":
        if flag(value):
            run(sys.executable, str(SCRIPTS / "workshop-check.py"), "--install-autostart")
        else:
            AUTOSTART_CHECK.unlink(missing_ok=True)
    else:
        sys.exit(__doc__)


def main():
    a = sys.argv[1:]
    if not a:
        print(json.dumps(get()))
    elif a[0] in ("-h", "--help") or len(a) != 2:
        sys.exit(__doc__)
    else:
        set_value(a[0], a[1])


if __name__ == "__main__":
    main()
