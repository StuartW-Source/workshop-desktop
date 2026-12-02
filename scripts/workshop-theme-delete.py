#!/usr/bin/env python3
"""Delete a Workshop theme and what belongs only to it. Normally run as:

    workshop-theme delete <name> [--dry-run] [--json] [--keep-pictures] [--yes]

What a theme leaves on disk (all found from its file in presets/themes):
  - its theme file, generated colour scheme(s), Klassy preset, Konsole colours and profile,
    Ghostty theme, Plasma style, Panel Colorizer presets (the repo's and the installed ones)
  - its recoloured cursor theme, its XP window decoration, fonts it linked in
  - its wallpapers folder in ~/Pictures/Wallpapers (your pictures: moved to the Trash, so they
    can be put back, unless --keep-pictures) and the cut-up pieces of spanned pictures
  - what the wallpaper tool remembers for it, and its place in the day/night schedule

Anything another theme also uses (the same cursor theme, wallpapers folder, window decoration,
font file, or the same generated name) is left alone and listed as "shared". The theme in use
and the last remaining theme can't be deleted. Nothing outside the Workshop's own folders (and
the wallpapers folder) is ever touched.
"""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
THEMES = REPO / "presets" / "themes"
WORKSHOP = HOME / ".config" / "workshop"
WALLS = HOME / "Pictures" / "Wallpapers"
SHARE = HOME / ".local" / "share"
PICTURES = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".avif", ".jxl"}
NAME = re.compile(r"[a-z][a-z0-9-]{0,40}")
SAFE = re.compile(r"[A-Za-z0-9 ._-]+")      # a title that is safe to build a file name from

# folders a deletion may reach into (each target must be inside one of these, never one itself)
ROOTS = [REPO / "presets", HOME / ".config" / "panel-colorizer" / "presets", SHARE / "color-schemes",
         SHARE / "konsole", HOME / ".config" / "ghostty" / "themes", SHARE / "plasma" / "desktoptheme",
         SHARE / "icons", HOME / ".icons", SHARE / "aurorae" / "themes", SHARE / "fonts",
         SHARE / "workshop" / "span", WALLS]


def all_themes():
    out = {}
    for f in sorted(THEMES.glob("*.json")):
        try:
            out[f.stem] = json.loads(f.read_text())
        except (OSError, ValueError):
            pass
    return out


def tag(title):
    return "Workshop" + title.replace(" ", "")


def inside(path):
    """True when `path` is below one of the allowed folders (symlinks resolved)."""
    try:
        p = path.resolve(strict=False) if not path.is_symlink() else path.parent.resolve() / path.name
    except OSError:
        return False
    return any(r.resolve() != p and r.resolve() in p.parents for r in ROOTS)


def current_theme():
    try:
        return (WORKSHOP / "theme").read_text().strip()
    except OSError:
        return ""


def plan(name, keep_pictures=False):
    """{"theme", "title", "blocked": reason or "", "items": [{label, path, action, why}]}.
    action: remove | trash | shared (kept: another theme uses it) | missing is simply not listed."""
    themes = all_themes()
    res = {"theme": name, "title": name, "blocked": "", "items": []}
    if not NAME.fullmatch(name) or name not in themes:
        res["blocked"] = f"no theme called {name!r}"
        return res
    t = themes[name]
    others = {n: x for n, x in themes.items() if n != name}
    title = t.get("title", name)
    res["title"] = title
    if name == current_theme():
        res["blocked"] = "this is the theme in use: switch to another one first"
    elif not others:
        res["blocked"] = "this is the only theme"
    if not SAFE.fullmatch(title):
        res["blocked"] = res["blocked"] or "the theme's title has characters that can't be used in file names"
        return res

    def add(label, path, action="remove", why=""):
        path = Path(path)
        if path.exists() or path.is_symlink():
            res["items"].append({"label": label, "path": str(path), "action": action, "why": why})

    def used_by_others(pred):
        return sorted(n for n, x in others.items() if pred(x))

    same_name = used_by_others(lambda x: tag(x.get("title", "")) == tag(title))

    def generated(label, path):
        if same_name:
            add(label, path, "shared", "another theme has the same title: " + ", ".join(same_name))
        else:
            add(label, path)

    # theme file and everything generated from it
    add("theme file", THEMES / f"{name}.json")
    tg = tag(title)
    bars = [tg] + ([tg + "Bar"] if t.get("plasmaColors") else [])
    for b in bars:
        generated("colour scheme (repo copy)", THEMES / f"{b}.colors")
        generated("colour scheme", SHARE / "color-schemes" / f"{b}.colors")
    generated("Klassy preset", REPO / "presets" / "klassy" / f"{tg}.klpw")
    kn = f"Workshop-{title.replace(' ', '')}"
    generated("Konsole colours", SHARE / "konsole" / f"{kn}.colorscheme")
    generated("Konsole profile", SHARE / "konsole" / f"{kn}.profile")
    generated("Ghostty theme", HOME / ".config" / "ghostty" / "themes" / f"workshop-{name}")
    generated("Plasma style", SHARE / "plasma" / "desktoptheme" / f"workshop-{name}")
    for kind in ("Islands", "Taskbar"):
        pname = f"Workshop {title} {kind}"
        generated("bar colours (repo)", REPO / "presets" / "panel-colorizer" / pname)
        generated("bar colours", HOME / ".config" / "panel-colorizer" / "presets" / pname)

    # shared-by-reference things
    cursor = t.get("cursor", "")
    if cursor.startswith("Workshop-Cursor-") and SAFE.fullmatch(cursor):
        users = used_by_others(lambda x: x.get("cursor") == cursor)
        for base in (SHARE / "icons", HOME / ".icons"):
            if users:
                add("cursor theme", base / cursor, "shared", "also used by " + ", ".join(users))
            else:
                add("cursor theme", base / cursor)
    deco = t.get("decoration", {})
    dname = str(deco.get("theme", "")).removeprefix("__aurorae__svg__")
    if deco.get("library") == "org.kde.kwin.aurorae" and SAFE.fullmatch(dname or "!"):
        users = used_by_others(lambda x: x.get("decoration", {}).get("theme") == deco.get("theme"))
        for label, path in (("window decoration", SHARE / "aurorae" / "themes" / dname),
                            ("window decoration (repo)", REPO / "presets" / "aurorae" / dname)):
            add(label, path, "shared" if users else "remove", "also used by " + ", ".join(users) if users else "")
    for f in t.get("fontFiles", []):
        link = SHARE / "fonts" / Path(f).name
        if link.is_symlink():   # only the link Workshop made, never the font itself
            users = used_by_others(lambda x: f in x.get("fontFiles", []))
            add("font link", link, "shared" if users else "remove", "also used by " + ", ".join(users) if users else "")

    # wallpapers
    folder = t.get("wallpapers", name)
    pics = []
    if SAFE.fullmatch(str(folder)) and (WALLS / folder).is_dir():
        wf = WALLS / folder
        users = used_by_others(lambda x: str(x.get("wallpapers", "")).lower() == str(folder).lower())
        pics = [p for p in wf.iterdir() if p.suffix.lower() in PICTURES]
        if users:
            add("wallpapers folder", wf, "shared", "also used by " + ", ".join(users))
        elif keep_pictures:
            add("wallpapers folder", wf, "shared", "kept (--keep-pictures)")
        else:
            add("wallpapers folder", wf, "trash", f"{len(pics)} picture(s), moved to the Trash")
        if not users:   # cut-up pieces of spanned pictures from that folder
            for p in pics:
                for part in (SHARE / "workshop" / "span").glob(f"{p.stem}-*.jpg"):
                    add("spanned picture piece", part)
    return res


def forget(name, themes_left):
    """What other settings remember about the theme: wallpaper picks, the day/night schedule."""
    notes = []
    mem = WORKSHOP / "theme-wallpapers.json"
    try:
        data = json.loads(mem.read_text())
        if name in data:
            del data[name]
            mem.write_text(json.dumps(data, indent=1) + "\n")
            notes.append("forgot its wallpaper picks")
    except (OSError, ValueError):
        pass
    auto = WORKSHOP / "autotheme.json"
    try:
        cfg = json.loads(auto.read_text())
        changed = False
        for slot, fallback in (("day", "mist"), ("night", "graphite")):
            if cfg.get(slot) == name:
                cfg[slot] = fallback if fallback in themes_left else sorted(themes_left)[0]
                changed = True
        if changed:
            auto.write_text(json.dumps(cfg, indent=1) + "\n")
            notes.append("moved it out of the day/night schedule")
    except (OSError, ValueError):
        pass
    return notes


def trash(path):
    r = subprocess.run(["gio", "trash", str(path)], capture_output=True, text=True)
    return r.returncode == 0


def delete(name, keep_pictures=False):
    """Carry out plan(name). Returns (done [labels], kept [labels], problems [text], notes [text])."""
    p = plan(name, keep_pictures)
    if p["blocked"]:
        return [], [], [p["blocked"]], []
    done, kept, problems = [], [], []
    # the theme file goes last: if anything fails the theme is still listed and can be retried
    items = sorted(p["items"], key=lambda i: i["label"] == "theme file")
    for it in items:
        path = Path(it["path"])
        if it["action"] == "shared":
            kept.append(f"{it['label']}: {it['why']}")
            continue
        if not inside(path):
            problems.append(f"refused: {path} is outside Workshop's folders")
            continue
        try:
            if it["action"] == "trash":
                if not trash(path):
                    problems.append(f"couldn't move {path} to the Trash: left in place")
                    continue
            elif path.is_dir() and not path.is_symlink():
                shutil.rmtree(path)
            else:
                path.unlink()
            done.append(it["label"])
        except OSError as e:
            problems.append(f"{it['label']}: {e}")
    notes = [] if any("theme file" in x for x in problems) else forget(name, set(all_themes()) - {name})
    return done, kept, problems, notes


def report(name, keep_pictures=False, as_json=False):
    p = plan(name, keep_pictures)
    if as_json:
        print(json.dumps(p))
        return
    if p["blocked"]:
        print(f"can't delete {name}: {p['blocked']}")
        return
    print(f"deleting {p['title']} would:")
    for it in p["items"]:
        verb = {"remove": "delete", "trash": "move to Trash", "shared": "keep"}[it["action"]]
        print(f"  {verb:13} {it['label']}  ({it['path']})" + (f"  [{it['why']}]" if it["why"] else ""))


def main():
    a = sys.argv[1:]
    args = [x for x in a if not x.startswith("--")]
    if not args or "-h" in a or "--help" in a:
        sys.exit(__doc__)
    name = args[0]
    keep = "--keep-pictures" in a
    if "--dry-run" in a or "--json" in a:
        report(name, keep, as_json="--json" in a)
        return
    p = plan(name, keep)
    if p["blocked"]:
        sys.exit(f"can't delete {name}: {p['blocked']}")
    if "--yes" not in a:
        report(name, keep)
        if not sys.stdin.isatty() or input("delete these? [y/N] ").strip().lower() != "y":
            sys.exit("nothing deleted (pass --yes to confirm)")
    done, kept, problems, notes = delete(name, keep)
    print(f"deleted {p['title']}: {len(done)} item(s)")
    for k in kept:
        print(f"  kept {k}")
    for n in notes:
        print(f"  {n}")
    for x in problems:
        print(f"  problem: {x}", file=sys.stderr)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
