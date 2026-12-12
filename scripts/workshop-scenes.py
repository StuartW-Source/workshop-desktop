#!/usr/bin/env python3
"""Scenes: save the apps you have open (and where they sit) and bring them back later.

    workshop-scenes save NAME       remember the open windows: app, desktop, screen position
    workshop-scenes restore NAME    start the apps that aren't running, then put every window back
    workshop-scenes list            JSON: [{name, apps: [...]}]
    workshop-scenes delete NAME

Scenes are plain JSON in ~/.config/workshop/scenes/. Restoring only starts apps that aren't
already open and moves windows; nothing is closed. Windows are matched by app, so two windows
of one app go back in the order they were saved.
"""
import json
import re
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
DIR = HOME / ".config" / "workshop" / "scenes"
CACHE = HOME / ".cache" / "workshop"
KWIN = ["qdbus6", "org.kde.KWin", "/Scripting"]
APP_RE = re.compile(r"^[A-Za-z0-9._-]+$")

DUMP_JS = """
var out = [];
workspace.windowList().forEach(function (w) {
    if (!w.normalWindow || !w.desktopFileName) return;
    out.push({app: String(w.desktopFileName), desktops: w.desktops.map(function (d) { return d.x11DesktopNumber; }),
              x: Math.round(w.frameGeometry.x), y: Math.round(w.frameGeometry.y),
              w: Math.round(w.frameGeometry.width), h: Math.round(w.frameGeometry.height)});
});
print("WSCENE " + JSON.stringify(out));
"""

PLACE_JS = """
var entries = %s;
function place(w) {
    if (!w || !w.normalWindow || w.workshopPlaced) return;
    for (var i = 0; i < entries.length; i++) {
        var e = entries[i];
        if (e.used || e.app !== String(w.desktopFileName)) continue;
        e.used = true;
        w.workshopPlaced = true;
        var ds = e.desktops.map(function (n) { return workspace.desktops[n - 1]; }).filter(function (d) { return d; });
        if (ds.length) w.desktops = ds;
        w.frameGeometry = Qt.rect(e.x, e.y, e.w, e.h);
        return;
    }
}
workspace.windowList().forEach(place);
workspace.windowAdded.connect(function (w) { w.windowShown.connect(function () { place(w); }); place(w); });
"""


def script(name, code, run=True):
    """Load a KWin script from text; returns its id (or None)."""
    subprocess.run(KWIN + ["org.kde.kwin.Scripting.unloadScript", name], capture_output=True)
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / f"{name}.js"          # KWin reads it when the script runs, so it stays put
    path.write_text(code)
    sid = subprocess.run(KWIN + ["org.kde.kwin.Scripting.loadScript", str(path), name], capture_output=True, text=True).stdout.strip()
    if not sid.lstrip("-").isdigit() or int(sid) < 0:
        return None
    if run:
        subprocess.run(["qdbus6", "org.kde.KWin", f"/Scripting/Script{sid}", "org.kde.kwin.Script.run"], capture_output=True)
    return sid


def open_windows():
    since = time.strftime("%Y-%m-%d %H:%M:%S")
    time.sleep(0.2)
    if script("workshop-scene-dump", DUMP_JS) is None:
        return None
    time.sleep(1.0)
    subprocess.run(KWIN + ["org.kde.kwin.Scripting.unloadScript", "workshop-scene-dump"], capture_output=True)
    out = subprocess.run(["journalctl", "--user", "--since", since, "--no-pager", "-o", "cat"],
                         capture_output=True, text=True).stdout
    found = [l for l in out.splitlines() if l.startswith("WSCENE ")]
    try:
        return json.loads(found[-1][7:]) if found else None
    except ValueError:
        return None


def clean(name):
    name = re.sub(r"[^A-Za-z0-9 _-]", "", name).strip()[:40]
    if not name:
        sys.exit("a scene needs a name (letters, numbers, spaces, - and _)")
    return name


def save(name):
    name = clean(name)
    wins = open_windows()
    if not wins:
        sys.exit("couldn't read the open windows (is KWin running?)")
    wins = [w for w in wins if APP_RE.match(w["app"])]
    DIR.mkdir(parents=True, exist_ok=True)
    (DIR / f"{name}.json").write_text(json.dumps({"windows": wins}, indent=1) + "\n")
    print(f"saved '{name}': {len(wins)} windows")


def load(name):
    f = DIR / f"{clean(name)}.json"
    try:
        return json.loads(f.read_text()).get("windows", [])
    except (OSError, ValueError):
        sys.exit(f"no scene called '{name}'")


def restore(name):
    wins = [w for w in load(name) if APP_RE.match(str(w.get("app", "")))]
    running = {w["app"] for w in (open_windows() or [])}
    for app in dict.fromkeys(w["app"] for w in wins):
        if app not in running:
            subprocess.Popen(["gtk-launch", app], start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    script("workshop-scene-place", PLACE_JS % json.dumps(wins))
    # let it watch for the slow starters for a minute, then take it away
    subprocess.run(["systemd-run", "--user", "--quiet", "--collect", "--on-active=60",
                    "--unit=workshop-scene-end-" + str(int(time.time())), *KWIN,
                    "org.kde.kwin.Scripting.unloadScript", "workshop-scene-place"], capture_output=True)
    print(f"restoring '{name}': {len(wins)} windows")


def listing():
    out = []
    for f in sorted(DIR.glob("*.json")):
        try:
            apps = sorted({w["app"] for w in json.loads(f.read_text()).get("windows", [])})
        except (OSError, ValueError, KeyError):
            continue
        out.append({"name": f.stem, "apps": apps})
    return out


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "save" and len(a) > 1:
        save(" ".join(a[1:]))
    elif a[0] == "restore" and len(a) > 1:
        restore(" ".join(a[1:]))
    elif a[0] == "delete" and len(a) > 1:
        (DIR / f"{clean(' '.join(a[1:]))}.json").unlink(missing_ok=True)
    elif a[0] == "list":
        print(json.dumps(listing()))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
