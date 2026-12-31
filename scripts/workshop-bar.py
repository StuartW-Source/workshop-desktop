#!/usr/bin/env python3
"""Build the Workshop panels on every screen: a top bar of islands, anchored to the top
edge and always visible, and an auto-hiding bottom dock.

Removes ALL existing panels and recreates them. Settings of widgets that existed
before (clock format, system monitor sensors, tray item choices, task manager
launchers) are carried over from the panel that was on the same screen.

Backs up the Plasma config to backups/<timestamp>/ first, and restarts plasmashell
at the end.

Usage: workshop-bar.py [--dry-run]   (--dry-run prints the generated script)
"""
import configparser
import json
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
APPLETSRC = HOME / ".config" / "plasma-org.kde.plasma.desktop-appletsrc"

BAR_HEIGHT = 40
DOCK_HEIGHT = 52
# Spacer length between neighbouring islands. Island ends are widened by ISLAND_PAD (see
# workshop-colorizer-presets.py), so the visible gap is about ISLAND_GAP - 8 px.
ISLAND_GAP = 18
# The active theme (workshop-theme) writes its own overrides and islands preset here.
THEME_OVERRIDES = HOME / ".config" / "workshop" / "island-overrides.json"
THEME_PRESET = HOME / ".config" / "workshop" / "islands-preset"
ISLAND_OVERRIDES = THEME_OVERRIDES if THEME_OVERRIDES.exists() else REPO / "presets" / "panel-colorizer" / "island-overrides.json"
ISLANDS_PRESET = THEME_PRESET.read_text().strip() if THEME_PRESET.exists() else str(HOME / ".config" / "panel-colorizer" / "presets" / "Workshop Islands")

# The tray, per layout:
#   always   enabled in the tray
#   shown    on the bar, in this order; everything else goes in the ⌄ overflow
#   removed  never in the tray
# Workshop: the right pill is theme switcher, wallpapers, quick panel (Pit Board), then the tray,
# which shows only its ⌄ arrow; volume, network and every app icon are inside it. The two
# switchers and the Pit Board are on the bar on their own (their buttons are fixed at the tray's
# icon width). On its own the Pit Board is also the top level of its popup: inside the tray its
# popup got the tray's header, whose back arrow led out to the tray's list.
# XP: a classic notification area: theme and wallpaper icons in the tray, then the Pit
# Board and the clock.
# Applets the tray must always keep enabled (hidden in its overflow): Plasma's clipboard applet is
# Klipper (the clipboard history, Meta+V, only exists while it is loaded) and the notifications
# applet shows every notification popup.
TRAY_REQUIRED = ["org.kde.plasma.clipboard", "org.kde.plasma.notifications"]
TRAYS = {
    "workshop": {"always": ["org.kde.plasma.volume", "org.kde.plasma.networkmanagement"] + TRAY_REQUIRED,
                 "shown": [],
                 "removed": ["org.workshop.pitboard", "org.workshop.themeswitcher", "org.workshop.wallpapers"]},
    "xp": {"always": TRAY_REQUIRED + ["org.kde.plasma.volume", "org.kde.plasma.networkmanagement",
                      "org.workshop.themeswitcher", "org.workshop.wallpapers"],
           "shown": ["org.workshop.themeswitcher", "org.workshop.wallpapers"],
           "removed": ["org.workshop.pitboard"]},
}
# Known items forced into the overflow (apps' own tray icons show unless listed here).
TRAY_HIDDEN = ["org.kde.plasma.networkmanagement", "Claude_status_icon_1", "MouseForge", "MicForge", "Nextcloud", "Cachy-Update",
               "Arch-Update", "kando_status_icon_1", "xdg-desktop-portal-kde", "plasmashell_microphone",
               "org.kde.kscreen", "org.kde.plasma.devicenotifier", "org.kde.kdeconnect",
               "org.kde.plasma.keyboardlayout", "org.kde.plasma.manage-inputmethod",
               "org.kde.plasma.weather", "org.kde.plasma.bluetooth", "org.kde.plasma.clipboard",
               "org.kde.plasma.notifications", "steam", "vesktop", "discord_status_icon_1",
               "chrome_status_icon_1", "Goose_status_icon_1"]

# Fallback system monitor readouts if a screen had none before.
DEFAULT_MONITORS = [
    ("CPU Usage", "cpu/all/usage"),
    ("CPU Temperature", "cpu/all/maximumTemperature"),
    ("GPU Usage", "gpu/gpu0/usage"),
    ("GPU Temperature", "gpu/gpu0/temperature"),
    ("Ram Usage", "memory/physical/usedPercent"),
]

# Top bar, left to right. "|" = island separator (fixed gap), "<>" = expanding spacer
# (also an island separator). Colorizer itself is hidden.
BAR_LAYOUT = [
    "luisbocanegra.panel.colorizer",
    # left
    "org.workshop.desktopdots",      # four dots, current one a pill in the theme accent
    "org.kde.windowtitle",
    "<>",
    # centre
    "org.kde.plasma.digitalclock",
    "|",
    "org.workshop.media",            # now playing: hover card, click for the player
    "luisbocanegra.audio.visualizer",
    "<>",
    # right: dash island (lit warning lamps, then the gauges), then the tray island
    "org.workshop.warninglights",    # TEMP / DISK / UPD / SYS lamps, only while lit
    "org.workshop.tachometer",       # CPU: load and temperature; click for the full gauge
    "org.workshop.gpu",              # GPU: load and temperature
    "org.workshop.fuel",             # RAM
    "|",
    "org.workshop.themeswitcher",      # theme switcher
    "org.workshop.wallpapers",         # wallpaper switcher
    "org.workshop.pitboard",           # quick panel
    "org.kde.plasma.systemtray",       # tray: only its ⌄ arrow; volume, network and the rest inside (TRAYS)
]


# Settings forced on top of whatever is carried over from the old panels.
WIDGET_OVERRIDES = {
    "org.kde.plasma.digitalclock": {("Appearance",): {"showDate": "false"}},  # time only
    # Fixed widths, so the islands don't shift when the focused window or track changes.
    # Window title: as wide as the text, up to 360 px, then ends in "…" (lengthKind 2 = maximum).
    "org.kde.windowtitle": {("Appearance",): {"lengthKind": "2", "fixedLength": "360", "elidePos": "3"}},
    # Bars (style 0; the default is a wave line), growing from the middle so they sit centred
    # in the island. Hidden after 2 s of silence; lighter noise reduction so the bars fall to
    # zero (and the idle timer starts) sooner after a player stops.
    "luisbocanegra.audio.visualizer": {("General",): {
        "visualizerStyle": "0", "hideWhenIdle": "true", "idleTimer": "2", "noiseReduction": "55",
        "framerate": "30",   # 60 by default; half the redraws, the bars still look smooth
        "centeredBars": "true", "roundedBars": "true", "fillPanel": "false", "length": "140",
        "barWidth": "3", "barGap": "3", "barCount": "24"}},
}

# Widgets that hide themselves (no media / silence). An island containing one gives every
# widget full padding on both sides, so whichever is left showing still sits inside it.
# (the warning lamps never hide: with nothing lit they are an empty start of the pill, so Panel
# Colorizer always has the same first widget to round)
SELF_HIDING = {"org.workshop.media", "luisbocanegra.audio.visualizer"}


def read_old_panels(path=None):
    """Return {screen: [(plugin, {group_path_tuple: {key: value}}), ...]} in panel order."""
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(path or APPLETSRC)
    panels = {}
    for s in c.sections():
        m = re.fullmatch(r"Containments\]\[(\d+)", s)
        if not m or c[s].get("plugin") != "org.kde.panel":
            continue
        cid = m.group(1)
        screen = int(c[s].get("lastScreen", "0"))
        order_sec = f"Containments][{cid}][General"
        order = c[order_sec].get("AppletOrder", "").split(";") if c.has_section(order_sec) else []
        applets = {}
        for s2 in c.sections():
            m2 = re.fullmatch(rf"Containments\]\[{cid}\]\[Applets\]\[(\d+)(.*)", s2)
            if not m2:
                continue
            aid, rest = m2.groups()
            a = applets.setdefault(aid, {"plugin": None, "groups": {}})
            if rest == "":
                a["plugin"] = c[s2].get("plugin")
                continue
            path = tuple(re.findall(r"\]\[([^\]]+)", "]" + rest))
            # Skip nested tray children and dialog sizes.
            if path[0] == "Applets" or "ConfigDialog" in path:
                continue
            if path[0] == "Configuration":
                path = path[1:]  # applet.writeConfig is relative to [Configuration]
            if path:
                a["groups"][path] = dict(c[s2])
        ids = [i for i in order if i in applets] + [i for i in applets if i not in order]
        panels.setdefault(screen, []).extend((applets[i]["plugin"], applets[i]["groups"]) for i in ids)
    return panels


def js_str(v):
    return json.dumps(v)


def widget_js(var, plugin, groups):
    out = [f'var {var} = p.addWidget({js_str(plugin)});']
    for path, kv in groups.items():
        if not kv:
            continue
        out.append(f"{var}.currentConfigGroup = {js_str(list(path))};")
        for k, v in kv.items():
            # Plasma's live tray expects lists even though the file stores CSV.
            if plugin == "org.kde.plasma.systemtray" and k in (
                    "hiddenItems", "shownItems", "knownItems", "extraItems"):
                v = [item for item in v.split(",") if item]
            out.append(f"{var}.writeConfig({js_str(k)}, {js_str(v)});")
    return out


# Workshop spacer: like Plasma's, but counts Colorizer's island margins so the clock island is
# truly centred. Colorizer is told to use it as the island separator (see colorizer setup).
SPACER = "org.workshop.spacer"


def spacer_js(var, expanding):
    groups = {("General",): {"expanding": "true" if expanding else "false",
                             **({} if expanding else {"length": str(ISLAND_GAP)})}}
    return widget_js(var, SPACER, groups)


def take(old, plugin):
    for i, (p, g) in enumerate(old):
        if p == plugin:
            return old.pop(i)[1]
    return {}


def tray_config(old, layout="workshop"):
    t = TRAYS[layout]
    g = take(old, "org.kde.plasma.systemtray")
    gen = dict(g.get(("General",), {}))
    for key in ("extraItems", "knownItems"):
        items = [x for x in gen.get(key, "").split(",") if x and x not in t["removed"]]
        gen[key] = ",".join(items + [a for a in t["always"] if a not in items])
    hidden = [x for x in gen.get("hiddenItems", "").split(",")
              if x and x not in t["shown"] and x not in t["removed"]]
    hidden += [x for x in TRAY_HIDDEN + t["always"] if x not in hidden and x not in t["shown"]]
    gen["hiddenItems"] = ",".join(hidden)
    gen["shownItems"] = ",".join(t["shown"])
    g[("General",)] = gen
    return g


# ---- XP layout: one bottom taskbar per screen ------------------------------------------------
XP_HEIGHT = 30
# start button, window buttons (left-aligned, fixed width), a spacer, then the notification
# area: tray, Pit Board, clock
XP_LAYOUT = ["luisbocanegra.panel.colorizer", "org.workshop.xpstart", "org.kde.plasma.taskmanager",
             "org.kde.plasma.panelspacer", "org.kde.plasma.systemtray", "org.workshop.pitboard",
             "org.workshop.xpclock"]
XP_OVERRIDES = {
    # every window from every screen, like one taskbar; no pinned launchers (XP had none here);
    # fixed-width buttons from the left, grouped only when the bar is full
    "org.kde.plasma.taskmanager": {("General",): {
        "showOnlyCurrentScreen": "false", "launchers": "", "fill": "false", "taskMaxWidth": "0", "maxTextLines": "1",
        "maxStripes": "1", "groupingStrategy": "1", "onlyGroupWhenFull": "true", "middleClickAction": "2"}},
    "org.kde.plasma.panelspacer": {("General",): {"expanding": "true"}},
}
XP_TRAY_AREA = ["org.kde.plasma.systemtray", "org.workshop.pitboard", "org.workshop.xpclock"]   # xpclock: "4:24 PM"


def xp_bar_js(screen, old):
    old = list(old)
    lines = [
        "var p = new Panel('org.kde.panel');",
        f"p.screen = {screen};",
        "p.location = 'bottom';",
        f"p.height = {XP_HEIGHT};",
        "p.lengthMode = 'fill';",
        "p.floating = false;",
        "p.opacity = 'opaque';",
        "p.hiding = 'none';",
    ]
    assoc = []
    for n, item in enumerate(XP_LAYOUT, 1):
        var = f"x{n}"
        if item == "luisbocanegra.panel.colorizer":
            lines += widget_js(var, item, {("General",): {
                "hideWidget": "true", "islandsEnabled": "false",
                "presetAutoloading": json.dumps({"enabled": True, "normal": ISLANDS_PRESET}),
            }})
        elif item == "org.kde.plasma.systemtray":
            lines += widget_js(var, item, tray_config(old, "xp"))
        else:
            g = take(old, item)
            for path, kv in XP_OVERRIDES.get(item, {}).items():
                g[path] = {**g.get(path, {}), **kv}
            lines += widget_js(var, item, g)
        if item in XP_TRAY_AREA:
            kind = "XP tray start" if item == XP_TRAY_AREA[0] else "XP tray"
            assoc.append(f"{{id: {var}.id, name: {js_str(item)}, presets: [{js_str(kind)}]}}")
    overrides = json.loads(ISLAND_OVERRIDES.read_text())
    lines += [
        "x1.currentConfigGroup = ['General'];",
        f"x1.writeConfig('configurationOverrides', JSON.stringify({{overrides: {json.dumps(overrides)}, "
        f"associations: [{', '.join(assoc)}]}}));",
    ]
    return lines


def bar_js(screen, old):
    old = list(old)
    lines = [
        "var p = new Panel('org.kde.panel');",
        f"p.screen = {screen};",
        "p.location = 'top';",
        f"p.height = {BAR_HEIGHT};",
        "p.lengthMode = 'fill';",
        "p.floating = false;",  # anchored to the top edge; the islands float inside it
        "p.opacity = 'translucent';",  # adaptive goes opaque (no blur) when a window is maximised
        "p.hiding = 'none';",
    ]
    n = 0
    islands = [[]]  # [(var, plugin), ...] per island, for the edge overrides
    for item in BAR_LAYOUT:
        n += 1
        var = f"w{n}"
        if item in ("|", "<>"):
            lines += spacer_js(var, item == "<>")
            islands.append([])
        elif item == "org.kde.plasma.systemmonitor*":
            mons = [g for (p, g) in old if p == "org.kde.plasma.systemmonitor"]
            if not mons:
                mons = [{("Appearance",): {"chartFace": "org.kde.ksysguard.piechart", "title": t},
                         ("Sensors",): {k: json.dumps([s]) for k in
                                        ("highPrioritySensorIds", "lowPrioritySensorIds", "totalSensors")}}
                        for t, s in DEFAULT_MONITORS]
            for j, g in enumerate(mons):
                lines += widget_js(f"{var}_{j}", "org.kde.plasma.systemmonitor", g)
                islands[-1].append((f"{var}_{j}", "org.kde.plasma.systemmonitor"))
        elif item == "org.kde.plasma.systemtray":
            lines += widget_js(var, item, tray_config(old))
            islands[-1].append((var, item))
        elif item == "luisbocanegra.panel.colorizer":
            auto = {
                "enabled": True,
                "normal": ISLANDS_PRESET,  # islands all the time (theme-specific)
            }
            lines += widget_js(var, item, {("General",): {
                "hideWidget": "true",
                "islandsEnabled": "true",
                "islandSeparatorWidget": SPACER,
                "blacklistIslandSeparator": "true",
                "presetAutoloading": json.dumps(auto),
            }})
        else:
            g = take(old, item)
            for path, kv in WIDGET_OVERRIDES.get(item, {}).items():
                g[path] = {**g.get(path, {}), **kv}
            lines += widget_js(var, item, g)
            islands[-1].append((var, item))
    lines += island_overrides_js("w1", islands)
    return lines


def island_overrides_js(colorizer_var, islands):
    """Give each island's first/last widget an override that widens its background."""
    overrides = json.loads(ISLAND_OVERRIDES.read_text())
    lines = ["var assoc = [];"]
    for isl in filter(None, islands):
        if any(plugin in SELF_HIDING for _, plugin in isl):
            # self-hiding widgets pad both sides, except one at the very start or end next to a
            # fixed widget: that one gets no island padding at all (it pads its own outer side,
            # and only while it shows; the fixed widget next to it carries the island's edge), so
            # it sits close to its neighbour and leaves no gap when it hides; of the fixed
            # widgets, the outermost pad the outer side
            def kind(i, w):
                if i == 0 and len(isl) > 1 and isl[1][1] not in SELF_HIDING:
                    return None
                if i == len(isl) - 1 and len(isl) > 1 and isl[-2][1] not in SELF_HIDING:
                    return None
                return "solo"
            ends = [(w, kind(i, w)) for i, w in enumerate(isl) if w[1] in SELF_HIDING and kind(i, w)]
            fixed = [w for w in isl if w[1] not in SELF_HIDING]
            if len(fixed) == 1:
                ends.append((fixed[0], "solo"))
            elif fixed:
                ends += [(fixed[0], "start"), (fixed[-1], "end")]
        else:
            ends = [(isl[0], "solo")] if len(isl) == 1 else [(isl[0], "start"), (isl[-1], "end")]
        for (var, plugin), kind in ends:
            lines.append(f"assoc.push({{id: {var}.id, name: {js_str(plugin)}, "
                         f"presets: [{js_str('Workshop island ' + kind)}]}});")
    lines += [
        f"{colorizer_var}.currentConfigGroup = ['General'];",
        f"{colorizer_var}.writeConfig('configurationOverrides', "
        f"JSON.stringify({{overrides: {json.dumps(overrides)}, associations: assoc}}));",
    ]
    return lines


def dock_js(screen, old):
    g = take(list(old), "org.kde.plasma.icontasks")
    gen = dict(g.get(("General",), {}))
    gen["showOnlyCurrentScreen"] = "false"  # every open app, whichever screen it is on
    g[("General",)] = gen
    return [
        "var p = new Panel('org.kde.panel');",
        f"p.screen = {screen};",
        "p.location = 'bottom';",
        f"p.height = {DOCK_HEIGHT};",
        "p.lengthMode = 'fit';",
        "p.alignment = 'center';",
        "p.floating = true;",
        "p.hiding = 'autohide';",
        *widget_js("d1", "org.kde.plasma.icontasks", g),
        "p.addWidget('org.workshop.dockpeek');",   # invisible: raises the dock with the launcher
    ]


LAYOUT_FILE = HOME / ".config" / "workshop" / "bar-layout"          # "workshop" or "xp"
SNAPSHOT = HOME / ".config" / "workshop" / "bar-snapshot.appletsrc"   # the Workshop bar, kept while XP is on


def current_layout():
    return LAYOUT_FILE.read_text().strip() if LAYOUT_FILE.exists() else "workshop"


def build_script(layout="workshop"):
    if layout == "xp" and current_layout() != "xp":
        # keep the Workshop bar's widget settings (gauges, visualizer, tray...) for the way back
        SNAPSHOT.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(APPLETSRC, SNAPSHOT)
    if layout == "workshop" and current_layout() == "xp" and SNAPSHOT.exists():
        old = read_old_panels(SNAPSHOT)
    else:
        old = read_old_panels()
    screens = int(subprocess.run(
        ["qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript",
         "print(screenCount)"], capture_output=True, text=True, check=True).stdout.strip())
    js = ["panels().forEach(function (p) { p.remove(); });"]
    for s in range(screens):
        js.append("(function () {")
        js += (xp_bar_js if layout == "xp" else bar_js)(s, old.get(s, []))
        js.append("})();")
        if layout != "xp":   # XP has no dock: its taskbar holds the window buttons
            js.append("(function () {")
            js += dock_js(s, old.get(s, []))
            js.append("})();")
    js.append("print('ok');")
    return "\n".join(js)


KEEP_BACKUPS = 10   # the newest bar backups kept; older ones are removed


def backup():
    d = REPO / "backups" / time.strftime("%Y%m%d-%H%M%S")
    d.mkdir(parents=True)
    for f in ("plasma-org.kde.plasma.desktop-appletsrc", "plasmashellrc"):
        shutil.copy2(HOME / ".config" / f, d / f)
    prune_backups()
    return d


def prune_backups(keep=KEEP_BACKUPS):
    """Keep the newest `keep` bar backups (the YYYYMMDD-HHMMSS folders); anything else in
    backups/ (bundles, other saved files) is left alone."""
    dirs = sorted(x for x in (REPO / "backups").glob("*") if x.is_dir() and re.fullmatch(r"\d{8}-\d{6}", x.name))
    for old in dirs[:-keep] if keep else dirs:
        shutil.rmtree(old, ignore_errors=True)


# The tray remembers one popup size (popupWidth/Height on the tray applet, written when
# plasmashell exits). Make sure it's big enough for the quick panel (bar blur slider included);
# a bigger size you set by resizing is kept.
TRAY_POPUP_SIZE = (480, 560)   # the tray's popups: theme switcher, wallpapers (the Pit Board has its own)


def restart_shell():
    subprocess.run(["systemctl", "--user", "stop", "plasma-plasmashell"], check=True)
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(APPLETSRC)
    for sec in c.sections():
        if c.get(sec, "plugin", fallback="") != "org.kde.plasma.systemtray":
            continue
        groups = [g for g in sec.split("][")]
        for key, want in zip(("popupWidth", "popupHeight"), TRAY_POPUP_SIZE):
            have = c.getint(sec, key, fallback=0)
            if have != want:
                args = ["kwriteconfig6", "--file", str(APPLETSRC)]
                for g in groups:
                    args += ["--group", g]
                subprocess.run(args + ["--key", key, str(want)], check=True)
    # several restarts close together (an install, a theme switch to or from XP) can trip
    # systemd's start limit and leave Plasma stopped: clear it first
    subprocess.run(["systemctl", "--user", "reset-failed", "plasma-plasmashell"], check=False)
    subprocess.run(["systemctl", "--user", "start", "plasma-plasmashell"], check=True)


def tray_fix_script(layout=None):
    """Re-apply our tray entries and shown/hidden lists to every system tray. Plasma drops a tray
    applet from the tray's config when its package is updated while plasmashell runs."""
    t = TRAYS[layout or current_layout()]
    lists = {"extraItems": t["always"], "knownItems": t["always"], "shownItems": t["shown"],
             "hiddenItems": TRAY_HIDDEN + [x for x in t["always"] if x not in t["shown"]]}
    removed = json.dumps(t["removed"])
    return ("var n = 0; panels().forEach(function (p) { p.widgets('org.kde.plasma.systemtray').forEach(function (t) {"
            " t.currentConfigGroup = ['General'];"
            f" var want = {json.dumps(lists)};"
            " Object.keys(want).forEach(function (k) {"
            f"  var cur = (t.readConfig(k) || '').toString().split(',').filter(function (x) {{ return x && {removed}.indexOf(x) < 0; }});"
            "  want[k].forEach(function (x) { if (cur.indexOf(x) < 0) cur.push(x); });"
            # shown = exactly the layout's shown list (so items moved to the overflow leave it); hidden never
            # holds a shown item
            "  if (k === 'shownItems') cur = cur.filter(function (x) { return want.shownItems.indexOf(x) >= 0; });"
            "  if (k === 'hiddenItems') cur = cur.filter(function (x) { return want.shownItems.indexOf(x) < 0; });"
            "  t.writeConfig(k, cur); });"
            " n++; }); }); print(n + ' trays');")


def detach():
    """Rebuilding restarts plasmashell: if a widget started this, run it outside plasmashell."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("wp", Path(__file__).resolve().parent / "workshop-common.py")
    wp = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(wp)
    wp.detach_from_plasmashell()


def main():
    if "--dry-run" not in sys.argv:
        detach()
    if "--tray-fix" in sys.argv:
        r = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                            "org.kde.PlasmaShell.evaluateScript", tray_fix_script()],
                           capture_output=True, text=True)
        print("tray fix:", r.stdout.strip(), r.stderr.strip())
        time.sleep(2)
        restart_shell()
        return
    layout = sys.argv[sys.argv.index("--layout") + 1] if "--layout" in sys.argv else current_layout()
    if layout not in ("workshop", "xp"):
        sys.exit("--layout: workshop or xp")
    script = build_script(layout)
    if "--dry-run" in sys.argv:
        print(script)
        return
    print("backed up to", backup())
    r = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                        "org.kde.PlasmaShell.evaluateScript", script],
                       capture_output=True, text=True)
    print(r.stdout.strip(), r.stderr.strip())
    if r.returncode != 0 or "ok" not in r.stdout:
        sys.exit("layout script failed; restore with the backup above or `konsave -a stock`")
    LAYOUT_FILE.parent.mkdir(parents=True, exist_ok=True)
    LAYOUT_FILE.write_text(layout + "\n")
    time.sleep(3)  # let plasmashell flush its config
    restart_shell()


if __name__ == "__main__":
    main()
