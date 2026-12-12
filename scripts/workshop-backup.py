#!/usr/bin/env python3
"""Back up and restore your Workshop setup: one file to keep, or to carry to another PC.

    workshop-backup save [FILE] [--no-wallpapers]   default ~/workshop-backup-<date>.tar.gz
    workshop-backup show FILE                       what's in a backup
    workshop-backup restore FILE [--no-apply]       put it back (and apply its theme)

A backup holds your choices, not what Workshop rebuilds by itself:
  - settings: the current theme and look, day/night schedule, bar blur, animated wallpaper on/off and
    strength, launcher folder, game mode options, each theme's wallpaper picks
  - the launcher's most-used apps
  - your wallpaper folders (~/Pictures/Wallpapers), unless --no-wallpapers
  - themes you made with workshop-theme-maker (and every other theme file, for reference)
Restoring keeps a copy of what it replaces (~/.config/workshop.before-restore-<date>), fixes
paths if your home folder is different, adds wallpapers and themes you don't have, then applies
the theme. On a new PC: install first (./install.sh --restore FILE does both).
"""
import io
import json
import re
import shutil
import subprocess
import sys
import tarfile
import time
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
CONFIG = HOME / ".config" / "workshop"
DATA = HOME / ".local" / "share" / "workshop"
WALLS = HOME / "Pictures" / "Wallpapers"
THEMES = REPO / "presets" / "themes"
# your choices (everything else in ~/.config/workshop is rebuilt by Workshop)
SETTINGS = ["theme", "style", "autotheme.json", "bar-blur", "live.json", "live-wallpaper", "launcher.json",
            "gamemode.json", "theme-wallpapers.json", "focus.json", "corners.json", "potd.json"]
DATA_FILES = ["launcher-usage.json"]
FORMAT = 1


def save(dest, wallpapers=True):
    dest = Path(dest).expanduser()
    manifest = {"format": FORMAT, "created": time.strftime("%Y-%m-%d %H:%M"), "home": str(HOME),
                "theme": (CONFIG / "theme").read_text().strip() if (CONFIG / "theme").exists() else "",
                "settings": [], "wallpapers": 0, "themes": []}
    with tarfile.open(dest, "w:gz") as tar:
        for name in SETTINGS:
            if (CONFIG / name).is_file():
                tar.add(CONFIG / name, f"settings/{name}")
                manifest["settings"].append(name)
        for name in DATA_FILES:
            if (DATA / name).is_file():
                tar.add(DATA / name, f"data/{name}")
        for f in sorted(THEMES.glob("*.json")):
            tar.add(f, f"themes/{f.name}")
            manifest["themes"].append(f.stem)
        if wallpapers and WALLS.is_dir():
            for f in sorted(WALLS.rglob("*")):
                if f.is_file() and not f.is_symlink():
                    tar.add(f, "wallpapers/" + str(f.relative_to(WALLS)))
                    manifest["wallpapers"] += 1
        blob = json.dumps(manifest, indent=1).encode()
        info = tarfile.TarInfo("manifest.json")
        info.size = len(blob)
        info.mtime = int(time.time())
        tar.addfile(info, io.BytesIO(blob))
    size = dest.stat().st_size / 1048576
    print(f"saved {dest} ({size:.1f} MiB): {len(manifest['settings'])} settings, "
          f"{manifest['wallpapers']} wallpapers, {len(manifest['themes'])} themes")
    return manifest


def open_backup(src):
    """The archive, or a clean error (a missing file, or something that isn't a Workshop backup)."""
    path = Path(src).expanduser()
    try:
        return tarfile.open(path, "r:gz")
    except FileNotFoundError:
        sys.exit(f"no such file: {path}")
    except (tarfile.TarError, OSError, EOFError):
        sys.exit(f"{path.name} isn't a Workshop backup (not a readable .tar.gz)")


def read_manifest(tar):
    try:
        return json.loads(tar.extractfile("manifest.json").read())
    except (KeyError, AttributeError, ValueError):
        sys.exit("not a Workshop backup (no manifest.json)")


def show(src):
    with open_backup(src) as tar:
        m = read_manifest(tar)
    print(f"Workshop backup from {m['created']}: theme {m['theme'] or '-'}")
    print(f"  settings: {', '.join(m['settings']) or '-'}")
    print(f"  wallpapers: {m['wallpapers']}   themes: {', '.join(m['themes'])}")


def _safe_members(tar, prefix):
    for m in tar.getmembers():
        p = Path(m.name)
        if m.name.startswith(prefix) and m.isfile() and not p.is_absolute() and ".." not in p.parts:
            yield m


def restore(src, apply=True):
    src = Path(src).expanduser()
    with open_backup(src) as tar:
        m = read_manifest(tar)
        if m.get("format", 1) > FORMAT:
            sys.exit("this backup is from a newer Workshop: update first (git pull)")
        # keep what is replaced
        if CONFIG.is_dir():
            keep = CONFIG.with_name("workshop.before-restore-" + time.strftime("%Y%m%d-%H%M%S"))
            shutil.copytree(CONFIG, keep)
            print(f"kept your current settings in {keep}")
        CONFIG.mkdir(parents=True, exist_ok=True)
        DATA.mkdir(parents=True, exist_ok=True)
        old_home = m.get("home", str(HOME))
        n_set = n_wall = 0
        added_themes = []
        for mem in _safe_members(tar, "settings/"):
            if Path(mem.name).name not in SETTINGS:
                continue   # only the files a backup holds: nothing else in the folder is overwritten
            data = tar.extractfile(mem).read()
            if old_home != str(HOME):   # wallpaper picks are full paths
                data = data.replace(old_home.encode(), str(HOME).encode())
            (CONFIG / Path(mem.name).name).write_bytes(data)
            n_set += 1
        for mem in _safe_members(tar, "data/"):
            if Path(mem.name).name not in DATA_FILES:
                continue
            (DATA / Path(mem.name).name).write_bytes(tar.extractfile(mem).read())
        for mem in _safe_members(tar, "themes/"):
            if not re.fullmatch(r"[a-z][a-z0-9-]*\.json", Path(mem.name).name):
                continue
            dest = THEMES / Path(mem.name).name
            if not dest.exists():   # a theme you made; the built-in ones come with Workshop
                dest.write_bytes(tar.extractfile(mem).read())
                added_themes.append(dest.stem)
        for mem in _safe_members(tar, "wallpapers/"):
            dest = WALLS / Path(*Path(mem.name).parts[1:])
            if not dest.exists():
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(tar.extractfile(mem).read())
                n_wall += 1
    print(f"restored {n_set} settings, {n_wall} new wallpapers"
          + (f", themes {', '.join(added_themes)}" if added_themes else ""))
    if apply and m.get("theme"):
        tools = HOME / ".local" / "bin"
        subprocess.run([str(tools / "workshop-theme"), m["theme"]], check=False)
        try:   # the day/night schedule runs from a user timer: switch it back on if it was on
            if json.loads((CONFIG / "autotheme.json").read_text()).get("enabled"):
                subprocess.run([str(tools / "workshop-theme"), "auto", "on"], check=False)
        except (OSError, ValueError):
            pass
    return m


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    files = [x for x in a[1:] if not x.startswith("--")]
    if a[0] == "save":
        save(files[0] if files else HOME / time.strftime("workshop-backup-%Y%m%d.tar.gz"),
             wallpapers="--no-wallpapers" not in a)
    elif a[0] == "show" and files:
        show(files[0])
    elif a[0] == "restore" and files:
        restore(files[0], apply="--no-apply" not in a)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
