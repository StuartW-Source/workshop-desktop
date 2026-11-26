#!/usr/bin/env python3
"""Build the Workshop panels on every screen: a floating top bar of islands and an
auto-hiding bottom dock.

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
PRESETS = HOME / ".config" / "panel-colorizer" / "presets"

BAR_HEIGHT = 40
DOCK_HEIGHT = 52
ISLAND_GAP = 8  # px of empty space between neighbouring islands

# Moved out of the tray into their own island.
STATUS_APPLETS = ["org.kde.plasma.volume", "org.kde.plasma.networkmanagement"]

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
    "org.kde.plasma.kickoff",
    "org.kde.plasma.pager",          # replaced by the gear switcher in Phase 3
    "org.kde.windowtitle",
    "<>",
    # centre
    "org.kde.plasma.digitalclock",
    "|",
    "plasmusic-toolbar",
    "luisbocanegra.audio.visualizer",
    "<>",
    # right (warning lights go here in Phase 3)
    "org.kde.plasma.systemmonitor*",  # all of the screen's existing readouts
    "|",
    *STATUS_APPLETS,
    "|",
    "org.kde.plasma.systemtray",
]


def read_old_panels():
    """Return {screen: [(plugin, {group_path_tuple: {key: value}}), ...]} in panel order."""
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    c.optionxform = str
    c.read(APPLETSRC)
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
            out.append(f"{var}.writeConfig({js_str(k)}, {js_str(v)});")
    return out


def spacer_js(var, expanding):
    groups = {("General",): {"expanding": "true" if expanding else "false",
                             **({} if expanding else {"length": str(ISLAND_GAP)})}}
    return widget_js(var, "org.kde.plasma.panelspacer", groups)


def take(old, plugin):
    for i, (p, g) in enumerate(old):
        if p == plugin:
            return old.pop(i)[1]
    return {}


def bar_js(screen, old):
    old = list(old)
    lines = [
        "var p = new Panel('org.kde.panel');",
        f"p.screen = {screen};",
        "p.location = 'top';",
        f"p.height = {BAR_HEIGHT};",
        "p.lengthMode = 'fill';",
        "p.floating = true;",
        "p.hiding = 'none';",
    ]
    n = 0
    for item in BAR_LAYOUT:
        n += 1
        var = f"w{n}"
        if item in ("|", "<>"):
            lines += spacer_js(var, item == "<>")
        elif item == "org.kde.plasma.systemmonitor*":
            mons = [g for (p, g) in old if p == "org.kde.plasma.systemmonitor"]
            if not mons:
                mons = [{("Appearance",): {"chartFace": "org.kde.ksysguard.piechart", "title": t},
                         ("Sensors",): {k: json.dumps([s]) for k in
                                        ("highPrioritySensorIds", "lowPrioritySensorIds", "totalSensors")}}
                        for t, s in DEFAULT_MONITORS]
            for j, g in enumerate(mons):
                lines += widget_js(f"{var}_{j}", "org.kde.plasma.systemmonitor", g)
        elif item == "org.kde.plasma.systemtray":
            g = take(old, item)
            gen = dict(g.get(("General",), {}))
            for key in ("extraItems",):  # keep knownItems, or the tray re-enables them as "new"
                if key in gen:
                    gen[key] = ",".join(x for x in gen[key].split(",") if x not in STATUS_APPLETS)
            if gen:
                g[("General",)] = gen
            lines += widget_js(var, item, g)
        elif item == "luisbocanegra.panel.colorizer":
            auto = {
                "enabled": True,
                "normal": str(PRESETS / "Workshop Islands"),
                "maximized": str(PRESETS / "Workshop Solid"),
                "fullscreenWindow": str(PRESETS / "Workshop Solid"),
                "filterByScreen": True,
            }
            lines += widget_js(var, item, {("General",): {
                "hideWidget": "true",
                "islandsEnabled": "true",
                "islandSeparatorWidget": "org.kde.plasma.panelspacer",
                "blacklistIslandSeparator": "true",
                "presetAutoloading": json.dumps(auto),
            }})
        else:
            lines += widget_js(var, item, take(old, item))
    return lines


def dock_js(screen, old):
    g = take(list(old), "org.kde.plasma.icontasks")
    gen = dict(g.get(("General",), {}))
    gen["showOnlyCurrentScreen"] = "true"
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
    ]


def build_script():
    old = read_old_panels()
    screens = int(subprocess.run(
        ["qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript",
         "print(screenCount)"], capture_output=True, text=True, check=True).stdout.strip())
    js = ["panels().forEach(function (p) { p.remove(); });"]
    for s in range(screens):
        js.append("(function () {")
        js += bar_js(s, old.get(s, []))
        js.append("})();")
        js.append("(function () {")
        js += dock_js(s, old.get(s, []))
        js.append("})();")
    js.append("print('ok');")
    return "\n".join(js)


def backup():
    d = REPO / "backups" / time.strftime("%Y%m%d-%H%M%S")
    d.mkdir(parents=True)
    for f in ("plasma-org.kde.plasma.desktop-appletsrc", "plasmashellrc"):
        shutil.copy2(HOME / ".config" / f, d / f)
    return d


def prune_tray_children():
    """Delete tray child applets for STATUS_APPLETS from the config file.

    The tray creates its default children the moment it is added, before the
    script can change extraItems, so they have to be removed afterwards.
    plasmashell must be stopped while this runs.
    """
    text = APPLETSRC.read_text()
    blocks = re.split(r"(?m)^(?=\[)", text)
    head = re.compile(r"^\[Containments\]\[(\d+)\]\[Applets\]\[(\d+)\]\[Applets\]\[(\d+)\]")
    doomed = set()
    for b in blocks:
        m = head.match(b)
        if m and b.split("\n", 1)[0].endswith(f"[{m.group(3)}]") and \
                any(f"plugin={a}\n" in b for a in STATUS_APPLETS):
            doomed.add(m.groups())
    kept = [b for b in blocks if not ((m := head.match(b)) and m.groups() in doomed)]
    APPLETSRC.write_text("".join(kept))
    return len(doomed)


def restart_shell():
    subprocess.run(["systemctl", "--user", "stop", "plasma-plasmashell"], check=True)
    time.sleep(2)
    print("removed", prune_tray_children(), "duplicate tray items")
    subprocess.run(["systemctl", "--user", "start", "plasma-plasmashell"], check=True)


def main():
    script = build_script()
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
    time.sleep(3)  # let plasmashell flush its config
    restart_shell()


if __name__ == "__main__":
    main()
