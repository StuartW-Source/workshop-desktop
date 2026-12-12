#!/usr/bin/env python3
"""Game mode: the desktop steps back while you play.

    workshop-gamemode on | off | toggle      by hand
    workshop-gamemode status                 JSON: on, auto, byAuto, game
    workshop-gamemode auto on|off            turn on by itself for fullscreen Steam games
    workshop-gamemode gauges hide|show       hide the bar's gauges while on (default), or keep them
    workshop-gamemode games                  JSON: the games seen so far and their own settings
    workshop-gamemode game ID default|gauges|skip   one game's way: "gauges" keeps the bar's readouts
                                             for it, "skip" leaves game mode off for it
    workshop-gamemode game-started PID       (called by the launcher's KWin watcher)
    workshop-gamemode game-ended PID

While on:
- power profile: performance (power-profiles-daemon);
- animated wallpapers off (still images), blur effect unloaded;
- Do Not Disturb on;
- the bar's readouts (CPU, GPU, RAM) hide and stop sampling, unless you keep
  them (`gauges show`: to watch temperatures and load while playing);
- a detected game is registered with Feral GameMode (gamemoded) for its CPU / IO tweaks.
Everything is put back exactly as it was when game mode ends: each setting's previous state is
saved in ~/.config/workshop/gamemode.json. Started automatically, it ends when the game's last
window closes; started by hand, it stays until you turn it off.
"""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
SCRIPTS = Path(__file__).resolve().parent
STATE = HOME / ".config" / "workshop" / "gamemode.json"
PALETTE = HOME / ".config" / "workshop" / "palette.json"
DEFAULT = {"on": False, "auto": True, "hideGauges": True, "byAuto": False, "game": 0, "saved": {},
           "games": {}}   # app id -> {"name", "way": "default"|"gauges"|"skip"}


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired) as e:
        return subprocess.CompletedProcess(cmd, 1, "", str(e))


def load():
    try:
        return {**DEFAULT, **json.loads(STATE.read_text())}
    except (OSError, ValueError):
        return dict(DEFAULT)


def save(st):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(st, indent=1) + "\n")


def tool(name):
    return str(HOME / ".local" / "bin" / name)


def set_palette_flag(on):
    """The bar's gauges read palette.json (through their WorkshopPalette) and hide while
    "gameMode" is set; workshop-theme keeps the flag when it rewrites the palette."""
    try:
        pal = json.loads(PALETTE.read_text())
    except (OSError, ValueError):
        pal = {}
    if on:
        pal["gameMode"] = True
    else:
        pal.pop("gameMode", None)
    PALETTE.write_text(json.dumps(pal, indent=2) + "\n")
    sys.path.insert(0, str(SCRIPTS))
    import importlib.util
    spec = importlib.util.spec_from_file_location("wp", SCRIPTS / "workshop-common.py")
    wp = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(wp)
    wp.notify_widgets(["org.workshop.tachometer", "org.workshop.gpu", "org.workshop.fuel"])


def effect(method, name):
    run("qdbus6", "org.kde.KWin", "/Effects", f"org.kde.kwin.Effects.{method}", name)


def gamemoded(method, pid):
    """Register / unregister a game with Feral GameMode, if it's installed."""
    if pid:
        run("qdbus6", "com.feralinteractive.GameMode", "/com/feralinteractive/GameMode",
            f"com.feralinteractive.GameMode.{method}", str(os.getpid()), str(pid))


def turn_on(by_auto=False, game=0, way="default"):
    st = load()
    if st["on"]:
        if game and not st["game"]:
            st["game"] = game
            gamemoded("RegisterGameByPID", game)
            save(st)
        return st
    saved = {
        "profile": run("powerprofilesctl", "get").stdout.strip(),
        "live": json.loads(run(sys.executable, str(SCRIPTS / "workshop-settings.py")).stdout or "{}").get("live", True),
        "dnd": json.loads(run(tool("workshop-controls"), "state").stdout or "{}").get("dnd", False),
        "blur": run("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.isEffectLoaded",
                    "better_blur_dx").stdout.strip() == "true",
    }
    hide = st["hideGauges"] and way != "gauges"
    st.update(on=True, byAuto=by_auto, game=game, saved=saved, since=time.time(), hidden=hide)
    save(st)   # first, so an interrupted switch can still be undone
    run("powerprofilesctl", "set", "performance")
    if saved["live"]:
        run(sys.executable, str(SCRIPTS / "workshop-wallpaper.py"), "live", "off")
    if saved["blur"]:
        effect("unloadEffect", "better_blur_dx")
    if not saved["dnd"]:
        run(tool("workshop-controls"), "dnd", "on")
    if hide:
        set_palette_flag(True)
    gamemoded("RegisterGameByPID", game)
    return st


def turn_off():
    st = load()
    if not st["on"]:
        return st
    saved = st.get("saved", {})
    gamemoded("UnregisterGameByPID", st.get("game", 0))
    if saved.get("profile") and saved["profile"] != "performance":
        run("powerprofilesctl", "set", saved["profile"])
    if saved.get("live", True):
        run(sys.executable, str(SCRIPTS / "workshop-wallpaper.py"), "live", "on")
    if saved.get("blur", True):
        effect("loadEffect", "better_blur_dx")
    if not saved.get("dnd", False):
        run(tool("workshop-controls"), "dnd", "off")
    set_palette_flag(False)
    st.update(on=False, byAuto=False, game=0, saved={})
    save(st)
    return st


def game_id(pid):
    """A Steam game's app id (native or Proton): its process, or a parent, carries it. "" if none."""
    for _ in range(6):   # walk up a few parents: launchers, wine wrappers
        try:
            env = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
            for var in env:
                if var.startswith((b"SteamAppId=", b"STEAM_COMPAT_APP_ID=", b"SteamGameId=")):
                    val = var.split(b"=", 1)[1]
                    if val and val != b"0" and val != b"769":   # 769: Steam's own Big Picture
                        return val.decode(errors="replace")
            ppid = int(Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return ""
        if ppid <= 1:
            return ""
        pid = ppid
    return ""


def is_game(pid):
    return bool(game_id(pid))


def game_name(appid):
    """The game's name from Steam's own manifest, else "Game <id>"."""
    import re
    if not re.fullmatch(r"\d{1,10}", appid):
        return f"Game {appid}"[:40]
    for root in (HOME / ".local/share/Steam", HOME / ".steam/steam", HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        try:
            for lib in [root] + [Path(p) for p in re.findall(r'"path"\s+"([^"]+)"', (root / "steamapps/libraryfolders.vdf").read_text())]:
                m = re.search(r'"name"\s+"([^"]+)"', (lib / f"steamapps/appmanifest_{appid}.acf").read_text())
                if m:
                    return m.group(1)[:60]
        except OSError:
            continue
    return f"Game {appid}"


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    cmd = a[0]
    if cmd == "status":
        st = load()
        print(json.dumps({k: st[k] for k in ("on", "auto", "hideGauges", "byAuto", "game")}))
    elif cmd == "games":
        print(json.dumps([{"id": k, **v} for k, v in sorted(load()["games"].items(), key=lambda kv: kv[1].get("name", ""))]))
    elif cmd == "game" and len(a) > 2 and a[2] in ("default", "gauges", "skip"):
        st = load()
        if a[1] not in st["games"]:
            sys.exit(f"unknown game {a[1]} (a game appears after it has run once)")
        st["games"][a[1]]["way"] = a[2]
        save(st)
    elif cmd == "on":
        turn_on()
    elif cmd == "off":
        turn_off()
    elif cmd == "toggle":
        turn_off() if load()["on"] else turn_on()
    elif cmd == "auto" and len(a) > 1 and a[1] in ("on", "off"):
        st = load()
        st["auto"] = a[1] == "on"
        save(st)
    elif cmd == "gauges" and len(a) > 1 and a[1] in ("hide", "show"):
        st = load()
        st["hideGauges"] = a[1] == "hide"
        save(st)
        if st["on"]:   # takes effect now if game mode is on
            set_palette_flag(st["hideGauges"])
    elif cmd == "game-started" and len(a) > 1:
        st = load()
        pid = int(a[1])
        appid = game_id(pid) if st["auto"] else ""
        if appid:
            entry = st["games"].setdefault(appid, {"name": game_name(appid), "way": "default"})
            save(st)
            if entry.get("way") != "skip":
                turn_on(by_auto=True, game=pid, way=entry.get("way", "default"))
    elif cmd == "game-ended":
        st = load()
        if st["on"] and st["byAuto"]:   # never undo a game mode you turned on yourself
            turn_off()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
