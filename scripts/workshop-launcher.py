#!/usr/bin/env python3
"""Workshop launcher: a centred, keyboard-first application launcher.

    workshop-launcher            run the launcher (stays resident, hidden until toggled)
    workshop-launcher toggle     show/hide it (starts it first if needed)
    workshop-launcher reindex    rebuild the app list now
    workshop-launcher power shutdown|reboot [--test]   ask to confirm, then shut down / restart
    workshop-launcher top [N]    print the N most-used apps as JSON (id, name, icon)
    workshop-launcher launch ID  bring the app forward if it's open, else start it (counts as used)
    workshop-launcher clipboard  show/hide the clipboard history card (Meta+V)

The resident process owns the D-Bus service org.workshop.Launcher (/Launcher, method
toggle), which KWin calls when Meta is pressed on its own (kwinrc [ModifierOnlyShortcuts]).
The window is a wlr-layer-shell overlay (LayerShellQt), so it sits above panels and gets the
keyboard while open. Apps come from the XDG .desktop files; launches go through
`gtk-launch`, an app that's already open is brought forward instead of started again, and
usage is remembered so the apps you open most come first.
"""
import configparser
import ctypes
import gc
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
HERE = Path(__file__).resolve().parent
QML = HERE / "workshop-launcher.qml"
USAGE = HOME / ".local" / "share" / "workshop" / "launcher-usage.json"
PALETTE = HOME / ".config" / "workshop" / "palette.json"
SERVICE, PATH, IFACE = "org.workshop.Launcher", "/Launcher", "org.workshop.Launcher"
MAX_RESULTS = 40   # the list scrolls; about seven rows are visible
RECENT = 12

# Folders, in display order: (key, name, icon). Apps are filed by their first matching
# freedesktop main category (see CATEGORY_RULES); anything else goes in Utilities.
FOLDERS = [  # icons are monochrome action icons, drawn as glyphs on the chips
    ("recent", "Recent", "document-open-recent"),
    ("all", "All", "view-list-icons"),
    ("files", "Files", "document-multiple"),
    ("internet", "Internet", "globe"),
    ("development", "Development", "code-context"),
    ("games", "Games", "input-gamepad"),
    ("graphics", "Graphics", "draw-brush"),
    ("multimedia", "Multimedia", "media-playback-start"),
    ("office", "Office", "document-edit"),
    ("education", "Education", "applications-education-symbolic"),
    ("system", "System", "cpu"),
    ("settings", "Settings", "configure"),
    ("utilities", "Utilities", "tools"),
]
CATEGORY_RULES = [
    ("games", {"Game"}),
    ("development", {"Development"}),
    ("graphics", {"Graphics"}),
    ("multimedia", {"AudioVideo", "Audio", "Video"}),
    ("office", {"Office"}),
    ("education", {"Education", "Science"}),
    ("internet", {"Network", "WebBrowser", "Email", "Chat", "InstantMessaging"}),
    ("settings", {"Settings"}),
    ("system", {"System", "TerminalEmulator", "Monitor"}),
    ("utilities", {"Utility"}),
]


def folder_of(categories):
    cats = set(filter(None, categories.split(";")))
    for key, wanted in CATEGORY_RULES:
        if cats & wanted:
            return key
    return "utilities"


def dbus_call(method):
    return subprocess.run(["qdbus6", SERVICE, PATH, f"{IFACE}.{method}"],
                          capture_output=True, text=True).returncode == 0


# ---- app index -----------------------------------------------------------------------------
def app_dirs():
    data_home = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local" / "share"))
    dirs = [data_home] + [Path(d) for d in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if d]
    out = []
    for d in dirs:
        a = d / "applications"
        if a.is_dir() and a not in out:
            out.append(a)
    return out


def localised(entry, key):
    lang = os.environ.get("LANG", "").split(".")[0]  # e.g. en_GB
    for k in (f"{key}[{lang}]", f"{key}[{lang.split('_')[0]}]", key):
        if k in entry:
            return entry[k]
    return ""


def read_desktop(path):
    entry, section = {}, None
    try:
        for line in path.read_text(errors="replace").splitlines():
            line = line.strip()
            if line.startswith("["):
                section = line
                continue
            if section == "[Desktop Entry]" and "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                entry[k.strip()] = v.strip()
    except OSError:
        return None
    return entry


def index_apps():
    apps, seen = [], set()
    desktop = set(os.environ.get("XDG_CURRENT_DESKTOP", "KDE").split(":"))
    for base in app_dirs():  # user dir first, so it overrides system entries
        for f in sorted(base.rglob("*.desktop")):
            did = str(f.relative_to(base)).replace("/", "-")
            if did in seen:
                continue
            seen.add(did)
            e = read_desktop(f)
            if not e or e.get("Type") != "Application":
                continue
            if e.get("NoDisplay") == "true" or e.get("Hidden") == "true":
                continue
            only = set(filter(None, e.get("OnlyShowIn", "").split(";")))
            if only and not only & desktop:
                continue
            if set(filter(None, e.get("NotShowIn", "").split(";"))) & desktop:
                continue
            if e.get("TryExec") and not shutil.which(e["TryExec"]):
                continue
            name = localised(e, "Name")
            if not name:
                continue
            exe = os.path.basename((e.get("Exec", "").split() or [""])[0])
            icon = e.get("Icon", "")
            if icon.startswith("/"):
                icon = "file://" + icon
            apps.append({
                "id": did,
                "name": name,
                "folder": folder_of(e.get("Categories", "")),
                "generic": localised(e, "GenericName"),
                "comment": localised(e, "Comment"),
                "icon": icon or "application-x-executable",
                "terms": " ".join([localised(e, "GenericName"), localised(e, "Keywords").replace(";", " "),
                                   e.get("Categories", "").replace(";", " "), exe]).lower(),
                # how its windows identify themselves (to bring an open app forward)
                "match": sorted({x.lower() for x in (did.removesuffix(".desktop"), exe,
                                                    e.get("StartupWMClass", "")) if x}),
            })
    return apps


# ---- usage ----------------------------------------------------------------------------------
def load_usage():
    try:
        return json.loads(USAGE.read_text())
    except (OSError, ValueError):
        return {}


def save_usage(u):
    USAGE.parent.mkdir(parents=True, exist_ok=True)
    USAGE.write_text(json.dumps(u, indent=1))


def frecency(u, did, now):
    r = u.get(did)
    if not r:
        return 0.0
    days = (now - r.get("last", now)) / 86400
    return r.get("count", 0) * 0.5 ** (days / 30)  # halves every 30 days unused


def default_ids():
    """Seeds for an empty history: browser, terminal, files, settings, editor."""
    ids = []
    r = subprocess.run(["xdg-settings", "get", "default-web-browser"], capture_output=True, text=True)
    if r.stdout.strip():
        ids.append(r.stdout.strip())
    return ids + ["com.mitchellh.ghostty.desktop", "org.kde.konsole.desktop", "org.kde.dolphin.desktop",
                  "systemsettings.desktop", "code.desktop", "spotify.desktop", "steam.desktop"]


# ---- search ---------------------------------------------------------------------------------
def subsequence_gap(q, s):
    """Total gap if q's letters appear in order in s, else None."""
    pos, gap = -1, 0
    for ch in q:
        i = s.find(ch, pos + 1)
        if i < 0:
            return None
        gap += i - pos - 1
        pos = i
    return gap


def score(app, q):
    """Higher is better; None = no match. Also matches what an app does (generic name,
    description, keywords), so "photo editor" or "torrent" finds apps whose name you forgot."""
    name = app["name"].lower()
    if name.startswith(q):
        return 100 - len(name) * 0.1
    words = re.split(r"[\s\-_.]+", name)
    if any(w.startswith(q) for w in words):
        return 80
    if q in name:
        return 60
    if q in app["terms"]:
        return 40
    comment = app["comment"].lower()
    if q in comment:
        return 32
    words = q.split()
    if len(words) > 1:
        hay = " ".join((name, app["terms"], comment))
        if all(w in hay for w in words):
            return 26
    g = subsequence_gap(q, name)
    if g is not None and g <= len(name):
        return 20 - min(g, 15)
    return None


def folders(apps):
    counts = {}
    for a in apps:
        counts[a["folder"]] = counts.get(a["folder"], 0) + 1
    return [{"key": k, "name": n, "icon": i, "count": len(apps) if k == "all" else counts.get(k, 0)}
            for k, n, i in FOLDERS if k in ("recent", "all", "files") or counts.get(k)]


_ORIG_SHELL_INTEGRATION = None  # the value before run_daemon() set layer-shell


def start_app(did):
    """Start an app from its .desktop file. gtk-launch hands it to the session and exits
    (kstart --application waited for a window forever, and never opened some apps such as
    Dolphin while its daemon ran). Run through a detached shell so no zombie is left behind."""
    subprocess.run(["sh", "-c", 'gtk-launch "$1" >/dev/null 2>&1 &', "sh", did.removesuffix(".desktop")],
                   env=app_env())


def app_env():
    """The session environment for apps we start, without the launcher's own layer-shell setting
    (a Qt app that inherits it becomes a panel-style surface with no title bar)."""
    env = dict(os.environ)
    if _ORIG_SHELL_INTEGRATION is None:
        env.pop("QT_WAYLAND_SHELL_INTEGRATION", None)
    else:
        env["QT_WAYLAND_SHELL_INTEGRATION"] = _ORIG_SHELL_INTEGRATION
    return env


# KWin script: bring the app's most recent window forward (un-minimise, switch to its desktop,
# focus); if it has no window, ask the launcher to start it (launchNew).
ACTIVATE_JS = """
const keys = %(keys)s;
let best = null;
for (const w of workspace.stackingOrder) {
    if (!w.normalWindow || w.skipTaskbar) continue;
    const ids = [w.desktopFileName, w.resourceClass, w.resourceName].map(x => (x || "").toLowerCase());
    if (ids.some(x => x && keys.indexOf(x) >= 0)) best = w;   // stacking order: last = most recent
}
if (best) {
    if (best.minimized) best.minimized = false;
    if (!best.onAllDesktops && best.desktops.length && best.desktops.indexOf(workspace.currentDesktop) < 0)
        workspace.currentDesktop = best.desktops[0];
    workspace.activeWindow = best;
} else {
    callDBus("org.workshop.Launcher", "/Launcher", "org.workshop.Launcher", "launchNew", %(did)s);
}
"""


def run_kwin_js(code, tag):
    """Run a one-shot KWin script. False if KWin scripting isn't available."""
    run = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / f"workshop-{tag}.js"
    run.write_text(code)
    name = f"workshop-{tag}-{time.time_ns()}"
    r = subprocess.run(["qdbus6", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting.loadScript",
                        str(run), name], capture_output=True, text=True)
    sid = r.stdout.strip()
    if r.returncode != 0 or not sid.lstrip("-").isdigit() or int(sid) < 0:
        return False
    subprocess.run(["qdbus6", "org.kde.KWin", f"/Scripting/Script{sid}", "org.kde.kwin.Script.run"],
                   capture_output=True)
    # unload a moment later: unloading straight away can cancel the script's D-Bus callback
    subprocess.Popen(["sh", "-c", f"sleep 2; qdbus6 org.kde.KWin /Scripting "
                      f"org.kde.kwin.Scripting.unloadScript {name}"],
                     start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return True


def activate_or_launch(did, keys):
    """Bring an already-open app forward, or start it. Runs a one-shot KWin script."""
    if not run_kwin_js(ACTIVATE_JS % {"keys": json.dumps(keys), "did": json.dumps(did)}, "activate"):
        start_app(did)  # KWin scripting unavailable: just start it


# Snap layouts (workshop-snap.qml): move a window into a space; focus one.
SNAP_PLACE_JS = """
const m = %(move)s;
for (const w of workspace.windowList()) {
    if (String(w.internalId) !== m.id) continue;
    if (m.focus) { if (w.minimized) w.minimized = false; workspace.activeWindow = w; break; }
    if (w.minimized) w.minimized = false;
    if (w.maximizable) w.setMaximize(false, false);
    w.frameGeometry = {x: m.x, y: m.y, width: m.width, height: m.height};
    break;
}
"""


def count_use(did):
    usage = load_usage()
    r = usage.setdefault(did, {"count": 0})
    r["count"] = r.get("count", 0) + 1
    r["last"] = time.time()
    save_usage(usage)
    return usage


def launch_app(did):
    """Without the resident launcher (no KWin callback target): count it and start it."""
    start_app(did)
    return count_use(did)


def search(apps, usage, text, folder="recent"):
    q = text.strip().lower()
    now = time.time()
    if folder not in ("recent", "all"):
        apps = [a for a in apps if a["folder"] == folder]
        if not q:
            return sorted(apps, key=lambda a: a["name"].lower())
    elif folder == "all" and not q:
        return sorted(apps, key=lambda a: a["name"].lower())
    if not q:
        ranked = sorted((a for a in apps if usage.get(a["id"])), key=lambda a: -frecency(usage, a["id"], now))
        have = {a["id"] for a in ranked}
        by_id = {a["id"]: a for a in apps}
        for did in default_ids():
            if len(ranked) >= RECENT:
                break
            if did in by_id and did not in have:
                ranked.append(by_id[did])
                have.add(did)
        return ranked[:RECENT]
    hits = []
    for a in apps:
        s = score(a, q)
        if s is not None:
            hits.append((s + min(20, frecency(usage, a["id"], now) * 2), a))
    hits.sort(key=lambda h: (-h[0], h[1]["name"].lower()))
    return [a for _, a in hits[:MAX_RESULTS]]


# ---- extras: calculator, commands, recent files ---------------------------------------------
import ast
import math
import xml.etree.ElementTree as ET
from urllib.parse import unquote, urlparse

RECENT_XBEL = HOME / ".local" / "share" / "recently-used.xbel"
SKIP_PREFIXES = ("/tmp/", "/run/", "/proc/", "/dev/")   # temporary files aren't worth showing
CALC_NAMES = {k: getattr(math, k) for k in ("pi", "e", "tau", "sqrt", "sin", "cos", "tan", "asin",
                                            "acos", "atan", "log10", "log2", "exp", "floor", "ceil",
                                            "factorial", "radians", "degrees", "hypot")}
CALC_NAMES.update({"ln": math.log, "log": math.log10, "abs": abs, "round": round, "min": min, "max": max})
CALC_OPS = {ast.Add: lambda a, b: a + b, ast.Sub: lambda a, b: a - b, ast.Mult: lambda a, b: a * b,
            ast.Div: lambda a, b: a / b, ast.FloorDiv: lambda a, b: a // b, ast.Mod: lambda a, b: a % b,
            ast.Pow: lambda a, b: a ** b}
LOOKS_LIKE_MATHS = re.compile(r"^[\d\s.()+\-*/%^x×÷]+$")


def calc(expr):
    """Evaluate arithmetic safely (numbers, + - * / // % ^ **, maths functions and constants).
    Returns the result as text, or None if it isn't a sum."""
    expr = expr.strip().replace("^", "**").replace("×", "*").replace("÷", "/").replace(",", "")
    expr = re.sub(r"(?<=\d)\s*x\s*(?=[\d(])", "*", expr)   # 3x4 / 3 x 4
    if not expr:
        return None

    def ev(n):
        if isinstance(n, ast.Expression):
            return ev(n.body)
        if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)) and not isinstance(n.value, bool):
            return n.value
        if isinstance(n, ast.BinOp) and type(n.op) in CALC_OPS:
            a, b = ev(n.left), ev(n.right)
            if isinstance(n.op, ast.Pow) and abs(b) > 1000:
                raise ValueError("too big")
            return CALC_OPS[type(n.op)](a, b)
        if isinstance(n, ast.UnaryOp) and isinstance(n.op, (ast.USub, ast.UAdd)):
            v = ev(n.operand)
            return -v if isinstance(n.op, ast.USub) else v
        if isinstance(n, ast.Name) and n.id in CALC_NAMES and not callable(CALC_NAMES[n.id]):
            return CALC_NAMES[n.id]
        if (isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and callable(CALC_NAMES.get(n.func.id))
                and not n.keywords and len(n.args) <= 4):
            args = [ev(a) for a in n.args]
            if n.func.id == "factorial" and args and args[0] > 1000:
                raise ValueError("too big")
            return CALC_NAMES[n.func.id](*args)
        raise ValueError("not maths")

    try:
        v = ev(ast.parse(expr, mode="eval"))
    except (SyntaxError, ValueError, TypeError, ZeroDivisionError, OverflowError, RecursionError):
        return None
    if isinstance(v, float):
        if v != v or v in (float("inf"), float("-inf")):
            return None
        if v.is_integer() and abs(v) < 1e15:
            v = int(v)
        else:
            return f"{v:.10g}"
    return str(v)


_recent_cache = (0.0, [])


def recent_files():
    """Recently opened files and folders (the freedesktop recently-used.xbel that KDE and GTK
    apps write), newest first, existing local paths only. Cached until the file changes."""
    global _recent_cache
    try:
        mtime = RECENT_XBEL.stat().st_mtime
    except OSError:
        return []
    if mtime == _recent_cache[0]:
        return _recent_cache[1]
    out = []
    try:
        for b in ET.parse(RECENT_XBEL).getroot().iter("bookmark"):
            href = b.get("href", "")
            if not href.startswith("file://"):
                continue
            path = unquote(urlparse(href).path).rstrip("/") or "/"
            out.append((b.get("visited") or b.get("modified") or "", path))
    except (ET.ParseError, OSError):
        return _recent_cache[1]
    out.sort(reverse=True)
    seen, files = set(), []
    for _, path in out:
        if (path in seen or path.startswith(SKIP_PREFIXES)
                or not os.path.exists(path)):
            continue
        seen.add(path)
        isdir = os.path.isdir(path)
        home = str(HOME)
        where = os.path.dirname(path)
        where = "~" + where[len(home):] if where.startswith(home) else where
        files.append({"kind": "file", "id": path, "path": path, "dir": isdir,
                      "name": os.path.basename(path) or path, "comment": where or "/"})
    _recent_cache = (mtime, files)
    return files


def file_hits(q, limit):
    files = recent_files()
    if not q:
        return files[:limit]
    hits = []
    for f in files:
        n = f["name"].lower()
        if n.startswith(q):
            hits.append((0, f))
        elif q in n:
            hits.append((1, f))
        elif q in f["path"].lower():
            hits.append((2, f))
    hits.sort(key=lambda h: h[0])   # stable: newest first within a rank
    return [f for _, f in hits[:limit]]


def terminal_cmd(cmd):
    """Run a shell command in a terminal that stays open afterwards."""
    if shutil.which("ghostty"):
        return ["ghostty", "--wait-after-command=true", "-e", "sh", "-c", cmd]
    if shutil.which("konsole"):
        return ["konsole", "--hold", "-e", "sh", "-c", cmd]
    return ["xterm", "-hold", "-e", "sh", "-c", cmd]


def search_all(apps, usage, text, folder="recent"):
    """Apps plus the extras: `=sum` (or plain arithmetic) calculates, `>cmd` runs a command,
    and recent files and folders appear under the apps (and in the Files folder)."""
    t = text.strip()
    if t.startswith(">"):
        cmd = t[1:].strip()
        if not cmd:
            return [{"kind": "hint", "id": "", "name": "Type a command to run",
                     "comment": "↵ runs it in the background, the second row in a terminal",
                     "icon": "wi:terminal"}]
        return [{"kind": "cmd", "id": cmd, "name": cmd, "comment": "run", "icon": "wi:run"},
                {"kind": "term", "id": cmd, "name": cmd, "comment": "run in a terminal",
                 "icon": "wi:terminal"}]
    if t.startswith("="):
        r = calc(t[1:])
        if r is None:
            return [{"kind": "hint", "id": "", "name": "= …" if not t[1:].strip() else "…",
                     "comment": "sums: + − × ÷ ^ %, sqrt(), sin(), ln(), pi",
                     "icon": "wi:calculator"}]
        return [{"kind": "calc", "id": r, "name": "= " + r, "comment": "↵ copy", "icon": "wi:calculator"}]
    if folder == "files":
        return file_hits(t.lower(), MAX_RESULTS)
    out = []
    if t and LOOKS_LIKE_MATHS.match(t) and re.search(r"\d\s*[-+*/%^x×÷]", t):
        r = calc(t)   # plain arithmetic works without the =
        if r is not None:
            out.append({"kind": "calc", "id": r, "name": "= " + r, "comment": "↵ copy",
                        "icon": "wi:calculator"})
    out += search(apps, usage, text, folder)
    if t and folder in ("recent", "all"):
        out += file_hits(t.lower(), 6)
    return out


# ---- colours --------------------------------------------------------------------------------
def kde_colour(group, key, fallback):
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(HOME / ".config" / "kdeglobals")
    try:
        r, g, b = (int(x) for x in c.get(group, key).split(",")[:3])
        return "#%02x%02x%02x" % (r, g, b)
    except (configparser.Error, ValueError):
        return fallback


def mono_font():
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(HOME / ".config" / "kdeglobals")
    try:
        return c.get("General", "fixed").split(",")[0]
    except configparser.Error:
        return "monospace"


def theme():
    try:
        pal = json.loads(PALETTE.read_text())
    except (OSError, ValueError):
        pal = {}
    return {
        "bg": kde_colour("Colors:View", "BackgroundNormal", "#1b1e24"),
        "fg": kde_colour("Colors:View", "ForegroundNormal", "#e6e6e6"),
        "accent": pal.get("accent") or kde_colour("Colors:Selection", "BackgroundNormal", "#3daee9"),
        "danger": pal.get("danger") or kde_colour("Colors:View", "ForegroundNegative", "#e5484d"),
        "font": mono_font(),
    }


def _malloc_trim():
    try:
        ctypes.CDLL("libc.so.6").malloc_trim(0)
    except (OSError, AttributeError):
        pass


# ---- app ------------------------------------------------------------------------------------
def run_daemon():
    global _ORIG_SHELL_INTEGRATION
    _ORIG_SHELL_INTEGRATION = os.environ.get("QT_WAYLAND_SHELL_INTEGRATION")
    os.environ["QT_WAYLAND_SHELL_INTEGRATION"] = "layer-shell"  # overlay layer, above panels (not passed to apps)
    from PyQt6.QtCore import (QObject, QFileSystemWatcher, QTimer, QUrl, pyqtClassInfo, pyqtProperty,
                              pyqtSignal, pyqtSlot)
    from PyQt6.QtDBus import QDBusAbstractAdaptor, QDBusConnection
    from PyQt6.QtCore import QMimeDatabase
    from PyQt6.QtGui import QGuiApplication
    from PyQt6.QtQml import QQmlApplicationEngine

    app = QGuiApplication(sys.argv)
    app.setApplicationName("workshop-launcher")
    app.setDesktopFileName("workshop-launcher")
    app.setQuitOnLastWindowClosed(False)

    mimes = QMimeDatabase()

    class Backend(QObject):
        toggled = pyqtSignal()
        themeChanged = pyqtSignal()
        powerRequested = pyqtSignal(str, bool)   # action, test mode
        clipboardToggled = pyqtSignal()
        snapOpen = pyqtSignal("QVariantMap")    # Meta+Z (workshop-snap.js)
        snapDrag = pyqtSignal("QVariantMap")    # a window dragged to the top of the screen
        snapDrop = pyqtSignal("QVariantMap")
        veilIn = pyqtSignal(str, str)           # theme switch: picture, colour (workshop-veil.qml)
        veilOut = pyqtSignal()
        veilStateChanged = pyqtSignal()

        def __init__(self):
            super().__init__()
            self.apps = index_apps()
            self.usage = load_usage()
            self._theme = theme()

        @pyqtProperty("QVariantMap", notify=themeChanged)
        def colours(self):
            return self._theme

        # the veil's state, written by workshop-veil.qml: hidden | in | shown | out
        _veil = "hidden"

        def _get_veil(self):
            return self._veil

        def _set_veil(self, v):
            if v != self._veil:
                self._veil = v
                self.veilStateChanged.emit()

        veilState = pyqtProperty(str, fget=_get_veil, fset=_set_veil, notify=veilStateChanged)

        # the screens as QScreen objects, which layer-shell needs to place a surface on a given
        # screen (QML's own Qt.application.screens are a different, wrapped type)
        screensChanged = pyqtSignal()

        @pyqtProperty("QVariantList", notify=screensChanged)
        def screens(self):
            return list(QGuiApplication.screens())

        @pyqtProperty(str, constant=True)
        def iconDir(self):   # Workshop line icons (scripts/workshop-icons.py)
            return QUrl.fromLocalFile(str(HERE.parent / "plasmoids" / "shared")).toString()

        @pyqtSlot(str, str, result="QVariantList")
        def search(self, text, folder):
            res = search_all(self.apps, self.usage, text, folder)
            for r in res:   # file icons from their type
                if r.get("kind") == "file" and "icon" not in r:
                    r["icon"] = "folder" if r["dir"] else mimes.mimeTypeForFile(r["path"]).iconName()
            return res

        @pyqtSlot(str, str)
        def runCommand(self, cmd, how):   # how: "bg" (detached) or "term"
            argv = terminal_cmd(cmd) if how == "term" else ["sh", "-c", cmd]
            subprocess.Popen(argv, start_new_session=True, env=app_env(), cwd=str(HOME),
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        @pyqtSlot(result="QVariantList")
        def clipHistory(self):
            # Klipper's history, newest first (text items)
            try:
                import dbus
                k = dbus.Interface(dbus.SessionBus().get_object("org.kde.klipper", "/klipper"),
                                   "org.kde.klipper.klipper")
                hist = [str(x) for x in k.getClipboardHistoryMenu()]
            except Exception:
                return []
            out = []
            for i, t in enumerate(hist):
                if not t.strip():
                    continue
                out.append({"i": i, "text": t[:4000], "lines": t.count("\n") + 1,
                            "preview": " ".join(t[:400].split())})
            return out

        @pyqtSlot(int)
        def pickClip(self, i):
            try:
                import dbus
                k = dbus.Interface(dbus.SessionBus().get_object("org.kde.klipper", "/klipper"),
                                   "org.kde.klipper.klipper")
                k.setClipboardContents(k.getClipboardHistoryItem(i))
            except Exception:
                pass

        @pyqtSlot(str)
        def openPath(self, path):
            subprocess.Popen(["xdg-open", path], start_new_session=True, env=app_env(),
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        @pyqtSlot(str)
        def copyText(self, text):
            # through Klipper so it stays on the clipboard (and in its history) after we close
            r = subprocess.run(["qdbus6", "org.kde.klipper", "/klipper",
                                "org.kde.klipper.klipper.setClipboardContents", text], capture_output=True)
            if r.returncode != 0:
                QGuiApplication.clipboard().setText(text)

        @pyqtSlot(result=str)
        def launcherStyle(self):   # "xp" while the XP theme is on: the start-menu look
            try:
                return "xp" if (HOME / ".config/workshop/theme").read_text().strip() == "xp" else "workshop"
            except OSError:
                return "workshop"

        @pyqtSlot(result="QVariantMap")
        def userInfo(self):        # name and picture for the XP start menu's header
            import pwd
            pw = pwd.getpwuid(os.getuid())
            name = pw.pw_gecos.split(",")[0] or pw.pw_name
            avatar = ""
            for f in (HOME / ".face.icon", HOME / ".face", Path("/var/lib/AccountsService/icons") / pw.pw_name):
                if f.is_file():
                    avatar = QUrl.fromLocalFile(str(f)).toString()
                    break
            return {"name": name, "avatar": avatar}

        @pyqtSlot(result="QVariantList")
        def pinnedApps(self):      # XP start menu, top left: the web browser and the mail app
            by_id = {a["id"]: a for a in self.apps}
            out = []
            web = subprocess.run(["xdg-settings", "get", "default-web-browser"], capture_output=True, text=True).stdout.strip()
            mail = subprocess.run(["xdg-mime", "query", "default", "x-scheme-handler/mailto"],
                                  capture_output=True, text=True).stdout.strip()
            if web in by_id:
                out.append({**by_id[web], "title": "Internet"})
            if mail in by_id and mail != web and "email" in by_id[mail].get("terms", ""):   # a real mail app
                out.append({**by_id[mail], "title": "E-mail"})
            elif "org.kde.dolphin.desktop" in by_id:
                out.append({**by_id["org.kde.dolphin.desktop"], "title": "Files"})
            return out

        @pyqtSlot()
        def logOff(self):          # KDE's own log-out confirmation
            subprocess.Popen(["qdbus6", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt.promptLogout"],
                             start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        @pyqtSlot(result=str)
        def homeDir(self):
            return str(HOME)

        @pyqtSlot(str)
        def askPower(self, action):   # the start menu's Turn Off Computer
            self.powerRequested.emit(action, False)

        @pyqtSlot(result=str)
        def defaultFolder(self):   # workshop-settings launcherFolder
            try:
                return json.loads((HOME / ".config/workshop/launcher.json").read_text()).get("defaultFolder", "recent")
            except (OSError, ValueError):
                return "recent"

        @pyqtSlot(result="QVariantList")
        def folders(self):
            return folders(self.apps)

        @pyqtSlot(str)
        def launch(self, did):
            self.activateOrLaunch(did)

        def activateOrLaunch(self, did):
            app = next((a for a in self.apps if a["id"] == did), None)
            keys = app["match"] if app else [did.removesuffix(".desktop").lower()]
            self.usage = count_use(did)
            activate_or_launch(did, keys)

        @pyqtSlot(str)
        def searchEverything(self, text):  # hand the query to KRunner
            subprocess.Popen(["qdbus6", "org.kde.krunner", "/App", "org.kde.krunner.App.query", text],
                             start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        @pyqtSlot(str)
        def doPower(self, action):
            # KDE's own logout-and-shutdown / reboot: apps are asked to close (and save) first;
            # no countdown, the card was the confirmation
            if action == "suspend":   # XP's Stand By
                subprocess.Popen(["systemctl", "suspend"], start_new_session=True,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return
            method = {"shutdown": "logoutAndShutdown", "reboot": "logoutAndReboot"}.get(action)
            if method:
                subprocess.Popen(["qdbus6", "org.kde.Shutdown", "/Shutdown", f"org.kde.Shutdown.{method}"],
                                 start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        def snap_info(self, text):
            """workshop-snap.js's JSON, with an icon for each window offered in snap assist."""
            info = json.loads(text)
            for o in info.get("others", []):
                key = (o.get("app") or "").lower().removesuffix(".desktop")
                app = next((a for a in self.apps if key and (key in a["match"] or a["id"].lower() == key + ".desktop")), None)
                o["icon"] = app["icon"] if app else (key or "application-x-executable")
            return info

        @pyqtSlot(str, int, int, int, int)
        def snapPlace(self, wid, x, y, w, h):
            run_kwin_js(SNAP_PLACE_JS % {"move": json.dumps({"id": wid, "x": x, "y": y, "width": w, "height": h})}, "snap")

        @pyqtSlot(str)
        def snapFocus(self, wid):
            run_kwin_js(SNAP_PLACE_JS % {"move": json.dumps({"id": wid, "focus": True})}, "snap")

        @pyqtSlot()
        def trimMemory(self):
            """After a big temporary allocation (the veil's windows): hand freed memory back."""
            QTimer.singleShot(300, lambda: (gc.collect(), _malloc_trim()))

        @pyqtSlot()
        def reloadUsage(self):
            self.usage = load_usage()

        @pyqtSlot()
        def refreshTheme(self):
            t = theme()
            if t != self._theme:
                self._theme = t
                self.themeChanged.emit()

        def reindex(self):
            self.apps = index_apps()

    backend = Backend()

    @pyqtClassInfo("D-Bus Interface", IFACE)
    class Adaptor(QDBusAbstractAdaptor):
        @pyqtSlot()
        def toggle(self):
            ensure_xp()
            backend.toggled.emit()

        @pyqtSlot()
        def reindex(self):
            backend.reindex()

        @pyqtSlot(str)
        def activateOrLaunch(self, did):   # bring an open app forward, or start it
            backend.activateOrLaunch(did)

        @pyqtSlot(str, bool)
        def confirmPower(self, action, test):   # show the power confirmation card
            if action in ("shutdown", "reboot"):
                ensure_xp()
                backend.powerRequested.emit(action, test)

        @pyqtSlot(str)
        def launchNew(self, did):          # called back by the KWin script: no open window
            start_app(did)

        @pyqtSlot(int, bool)
        def gameWindow(self, pid, started):   # from the game mode watcher (workshop-gamewatch.js)
            subprocess.Popen([sys.executable, str(HERE / "workshop-gamemode.py"),
                              "game-started" if started else "game-ended", str(pid)],
                             start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        @pyqtSlot()
        def clipboard(self):               # show/hide the clipboard history card
            backend.clipboardToggled.emit()

        @pyqtSlot(str)
        def runInTerminal(self, cmd):      # from widgets (e.g. the warning lamps' card): a terminal
            backend.runCommand(cmd, "term")   # window of its own, outside plasmashell

        @pyqtSlot(str, str)
        def veilIn(self, image, colour):   # workshop-theme: cover the screens for a switch
            backend.veilIn.emit(image, colour)

        @pyqtSlot()
        def veilOut(self):
            backend.veilOut.emit()

        @pyqtSlot(result=str)
        def veilState(self):
            return backend.veilState

        @pyqtSlot(str)
        def snapOpen(self, info):          # from workshop-snap.js: Meta+Z
            backend.snapOpen.emit(backend.snap_info(info))

        @pyqtSlot(str)
        def snapDrag(self, info):          # a window is being dragged near the top of the screen
            backend.snapDrag.emit(backend.snap_info(info))

        @pyqtSlot(str)
        def snapDrop(self, info):
            backend.snapDrop.emit(backend.snap_info(info))

    xp_loaded = []

    def ensure_xp():
        """The XP start menu and turn-off dialog: loaded the first time the XP theme needs them,
        so the other themes don't carry them in memory."""
        if xp_loaded or backend.launcherStyle() != "xp":
            return
        engine.load(QUrl.fromLocalFile(str(HERE / "workshop-launcher-xp.qml")))
        engine.load(QUrl.fromLocalFile(str(HERE / "workshop-power-xp.qml")))
        xp_loaded.append(True)

    holder = QObject()
    Adaptor(holder)
    bus = QDBusConnection.sessionBus()
    if not bus.registerService(SERVICE):
        sys.exit("workshop-launcher: already running")
    bus.registerObject(PATH, holder)

    # re-read the app list when .desktop files change (debounced)
    watcher = QFileSystemWatcher([str(d) for d in app_dirs()])
    debounce = QTimer(singleShot=True, interval=2000)
    debounce.timeout.connect(backend.reindex)
    watcher.directoryChanged.connect(lambda _: debounce.start())

    app.screenAdded.connect(lambda _s: backend.screensChanged.emit())
    # A screen coming back (powered on, woken from a standby that disconnects it, re-plugged)
    # gets the current theme's wallpapers again: if the theme changed while it was away, its
    # desktop would otherwise still show the old theme's picture.
    rewall = QTimer(singleShot=True, interval=4000)
    rewall.timeout.connect(lambda: subprocess.Popen(
        [sys.executable, str(HERE / "workshop-wallpaper.py"), "theme"], start_new_session=True,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    app.screenAdded.connect(lambda _s: rewall.start())
    app.screenRemoved.connect(lambda _s: backend.screensChanged.emit())
    engine = QQmlApplicationEngine()
    engine.setInitialProperties({"backend": backend})
    engine.load(QUrl.fromLocalFile(str(QML)))
    engine.load(QUrl.fromLocalFile(str(HERE / "workshop-power.qml")))
    engine.load(QUrl.fromLocalFile(str(HERE / "workshop-clipboard.qml")))
    engine.load(QUrl.fromLocalFile(str(HERE / "workshop-snap.qml")))
    engine.load(QUrl.fromLocalFile(str(HERE / "workshop-veil.qml")))
    if len(engine.rootObjects()) < 5:
        sys.exit("workshop-launcher: failed to load the QML")
    ensure_xp()
    load_kwin_script("workshop-gamewatch")
    load_kwin_script("workshop-snap")
    if "--show" in sys.argv:
        QTimer.singleShot(200, backend.toggled.emit)
    sys.exit(app.exec())


def load_kwin_script(name):
    """Load one of the launcher's KWin scripts (the game mode watcher, snap layouts) into KWin,
    replacing an older copy, for as long as KWin runs."""
    q = ["qdbus6", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting."]
    subprocess.run(q[:3] + [q[3] + "unloadScript", name], capture_output=True)
    r = subprocess.run(q[:3] + [q[3] + "loadScript", str(HERE / f"{name}.js"), name],
                       capture_output=True, text=True)
    sid = r.stdout.strip()
    if sid.lstrip("-").isdigit() and int(sid) >= 0:
        subprocess.run(["qdbus6", "org.kde.KWin", f"/Scripting/Script{sid}", "org.kde.kwin.Script.run"],
                       capture_output=True)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else "run"
    if cmd == "toggle":
        if not dbus_call("toggle"):
            subprocess.Popen([sys.executable, str(Path(__file__).resolve()), "--show"],
                             start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif cmd == "power" and len(sys.argv) > 2 and sys.argv[2] in ("shutdown", "reboot"):
        # ask first: the resident launcher shows the confirmation card
        test = "true" if "--test" in sys.argv else "false"
        r = subprocess.run(["qdbus6", SERVICE, PATH, f"{IFACE}.confirmPower", sys.argv[2], test],
                           capture_output=True)
        if r.returncode != 0:
            sys.exit("workshop-launcher isn't running; start it first (workshop-launcher &)")
    elif cmd == "clipboard":
        if not dbus_call("clipboard"):
            sys.exit("workshop-launcher isn't running; start it first (workshop-launcher &)")
    elif cmd == "reindex":
        dbus_call("reindex")
    elif cmd == "launch" and len(sys.argv) > 2:
        # through the resident launcher (brings an open app forward); else just start it
        r = subprocess.run(["qdbus6", SERVICE, PATH, f"{IFACE}.activateOrLaunch", sys.argv[2]],
                           capture_output=True)
        if r.returncode != 0:
            launch_app(sys.argv[2])
    elif cmd == "top":
        n = int(sys.argv[2]) if len(sys.argv) > 2 else 8
        top = search(index_apps(), load_usage(), "", "recent")[:n]
        print(json.dumps([{k: a[k] for k in ("id", "name", "icon")} for a in top]))
    elif cmd == "run":
        run_daemon()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
