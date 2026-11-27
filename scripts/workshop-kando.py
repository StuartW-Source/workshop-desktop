#!/usr/bin/env python3
"""Set up Kando for the Workshop desktop.

- Installs the "workshop-dial" menu theme from presets/kando/ and selects it.
- Turns Kando's example menu into the Workshop menu: adapted to this system's commands,
  Web Links replaced by Screenshot, KWin actions called directly instead of simulated keys.
- Autostarts Kando at login and binds the menu to Meta+Space (KDE owns the key on Wayland;
  Kando only registers a shortcut ID).

Kando is stopped while its files are edited, then restarted. Safe to re-run.
"""
import copy
import json
import shutil
import subprocess
import time
from pathlib import Path

import dbus

REPO = Path(__file__).resolve().parent.parent
KCONF = Path.home() / ".config" / "kando"
THEME = "workshop-dial"
SHORTCUT_ID = "workshop-menu"
META, SPACE = 0x10000000, 0x20

KWIN = "qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut"


def button(name, icon, command, key=""):
    return {
        "type": "button", "name": name, "icon": icon, "iconTheme": "material-symbols-rounded",
        "selectWorkflow": {"quickSelectKey": key, "actions": [
            {"type": "execute-command", "command": command, "detached": True, "isolated": False},
            {"type": "close-menu"}]},
    }


def kwin_button(name, icon, action, key=""):
    return button(name, icon, f'{KWIN} "{action}"', key)


def submenu(name, icon, children, key=""):
    return {
        "type": "submenu", "name": name, "icon": icon, "iconTheme": "material-symbols-rounded",
        "openWorkflow": {"quickSelectKey": key, "actions": []},
        "activateWorkflow": {"quickSelectKey": "Backspace", "actions": [{"type": "close-submenu"}]},
        "children": children,
    }


def by_name(node, name):
    return next(c for c in node["children"] if c["name"] == name)


def build_menu(example):
    root = copy.deepcopy(example["root"])
    root["name"] = "Workshop"

    apps = by_name(root, "Apps")
    apps["children"] = [
        button("Web Browser", "globe", 'gtk-launch "$(xdg-settings get default-web-browser)"', "W"),
        button("Files", "folder", "dolphin", "F"),
        button("Terminal", "terminal", "ghostty", "T"),
        button("System Settings", "settings", "systemsettings", "S"),
        button("System Monitor", "monitoring", "plasma-systemmonitor", "M"),
    ]

    shots = submenu("Screenshot", "screenshot_region", [
        button("Region", "crop_free", "spectacle -r", "R"),
        button("Window", "web_asset", "spectacle -a", "W"),
        button("Monitor", "desktop_windows", "spectacle -m", "M"),
        button("Everything", "fullscreen", "spectacle -f", "E"),
    ], "S")

    win = by_name(root, "Windows")
    win["children"] = [
        kwin_button("Toggle Maximise", "open_in_full", "Window Maximize", "M"),
        kwin_button("Tile Right", "align_horizontal_right", "Window Quick Tile Right", "R"),
        kwin_button("Close Window", "close", "Window Close", "C"),
        kwin_button("Tile Left", "align_horizontal_left", "Window Quick Tile Left", "L"),
    ]

    children = []
    for c in root["children"]:
        if c["name"] == "Web Links":
            children.append(shots)
        elif c["name"] == "Next Workspace":
            children.append(kwin_button("Next Desktop", "arrow_forward", "Switch to Next Desktop", "N"))
        elif c["name"] == "Previous Workspace":
            children.append(kwin_button("Previous Desktop", "arrow_back", "Switch to Previous Desktop", "P"))
        else:
            children.append(c)
    root["children"] = children

    menu = copy.deepcopy(example)
    menu.update({"root": root, "shortcut": "", "shortcutID": SHORTCUT_ID})
    return menu


KANDO_PROC = r"^/usr/lib/electron[0-9]*/electron .*kando"  # `kando` is a wrapper; the process is Electron


def kando_running():
    return subprocess.run(["pgrep", "-f", KANDO_PROC], capture_output=True).returncode == 0


def main():
    if kando_running():
        subprocess.run(["pkill", "-f", KANDO_PROC])
        for _ in range(20):
            if not kando_running():
                break
            time.sleep(0.25)

    # theme
    dst = KCONF / "menu-themes" / THEME
    shutil.copytree(REPO / "presets" / "kando" / THEME, dst, dirs_exist_ok=True)

    # config
    cfg_path = KCONF / "config.json"
    cfg = json.loads(cfg_path.read_text())
    cfg.update({"menuTheme": THEME, "darkMenuTheme": THEME, "showIntroductionDialog": False,
                "enableAchievementNotifications": False})
    cfg_path.write_text(json.dumps(cfg, indent=2) + "\n")

    # menus: rebuild the Workshop menu from Kando's example each time (idempotent)
    menus_path = KCONF / "menus.json"
    menus = json.loads(menus_path.read_text())
    backup = KCONF / "menus.example.json"
    if not backup.exists():
        backup.write_text(menus_path.read_text())
    example = json.loads(backup.read_text())["menus"][0]
    others = [m for m in menus["menus"] if m.get("shortcutID") not in (SHORTCUT_ID, "example-menu")]
    menus["menus"] = [build_menu(example)] + others
    menus_path.write_text(json.dumps(menus, indent=2) + "\n")

    # autostart
    autostart = Path.home() / ".config" / "autostart" / "menu.kando.Kando.desktop"
    autostart.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy("/usr/share/applications/menu.kando.Kando.desktop", autostart)

    subprocess.Popen(["setsid", "kando"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(6)  # let Kando register its shortcut ID

    acc = dbus.Interface(dbus.SessionBus().get_object("org.kde.kglobalaccel", "/kglobalaccel"),
                         "org.kde.KGlobalAccel")
    aid = ["menu.kando.Kando", SHORTCUT_ID, "Kando", SHORTCUT_ID]
    seq = dbus.Array([dbus.Struct([dbus.Array([dbus.Int32(META | SPACE), 0, 0, 0], signature="i")])],
                     signature="(ai)")
    acc.setForeignShortcutKeys(aid, seq)
    print("kando shortcut:", [hex(int(s[0][0])) for s in acc.shortcutKeys(aid)])
    print("theme:", cfg["menuTheme"], "| menu:", [c["name"] for c in menus["menus"][0]["root"]["children"]])


if __name__ == "__main__":
    main()
