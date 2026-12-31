#!/usr/bin/env python3
"""Set up the Workshop launcher and put it on the Meta key.

    workshop-launcher-setup.py          install
    workshop-launcher-setup.py --desktop-only  refresh Folder View (add --undo to restore KDE)
    workshop-launcher-setup.py --undo   Meta back to Plasma's launcher, autostart removed

In Plasma 6 the Meta key on its own is an ordinary global shortcut (kglobalaccel), owned by
plasmashell's "Activate Application Launcher" (Meta, Alt+F1). This moves Meta to a command
shortcut that toggles the Workshop launcher over D-Bus, along with Alt+F1 (Kickoff is no
longer on the bar). Meta+V moves the same way from Plasma's clipboard popup to the Workshop
clipboard history card.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

import dbus

HOME = Path.home()
HERE = Path(__file__).resolve().parent
APPS = HOME / ".local" / "share" / "applications"
AUTOSTART = HOME / ".config" / "autostart"
BIN = HOME / ".local" / "bin" / "workshop-launcher"

KEY_META = 0x01000022            # Meta pressed and released on its own
KEY_ALT_F1 = 0x08000000 | 0x01000030
KEY_META_V = 0x10000000 | 0x56
KEY_META_SLASH = 0x10000000 | 0x2F

PLASMA_LAUNCHER = ["plasmashell", "activate application launcher", "Plasma", "Activate Application Launcher"]
TOGGLE_FILE = "workshop-launcher-toggle.desktop"
TOGGLE_ID = [TOGGLE_FILE, "_launch", "Workshop Launcher", "Workshop Launcher"]
# fast path through D-Bus; starts the launcher if it isn't running
TOGGLE_CMD = (f"sh -c 'qdbus6 org.workshop.Launcher /Launcher org.workshop.Launcher.toggle "
              f"|| {BIN} toggle'")

PLASMA_CLIP = ["plasmashell", "show-on-mouse-pos", "Plasma", "Show Clipboard Items at Mouse Position"]
CLIP_FILE = "workshop-clipboard-toggle.desktop"
CLIP_ID = [CLIP_FILE, "_launch", "Workshop Clipboard", "Workshop Clipboard"]
CLIP_CMD = f"{BIN} clipboard"
KEYS_FILE = "workshop-keys-toggle.desktop"
KEYS_ID = [KEYS_FILE, "_launch", "Workshop Shortcuts", "Workshop Shortcuts"]
KEYS_CMD = f"{BIN} keys"


def kga():
    return dbus.Interface(dbus.SessionBus().get_object("org.kde.kglobalaccel", "/kglobalaccel"),
                          "org.kde.KGlobalAccel")


def keys(*ks):
    return dbus.Array([dbus.Struct([dbus.Array([dbus.Int32(k), 0, 0, 0], signature="i")]) for k in ks],
                      signature="(ai)")


def entry(name, exec_, extra=""):
    return ("[Desktop Entry]\nType=Application\n"
            f"Name={name}\nExec={exec_}\nIcon=search\nNoDisplay=true\nX-KDE-StartupNotify=false\n{extra}")


# Plasma normally uses the shared desktop containment for Folder View. Build
# a user-local Folder View from the installed version and leave KDE's files alone.
SYSTEM = Path("/usr/share/plasma/plasmoids")
FOLDER = "org.kde.plasma.folder"
LOCAL = HOME / ".local/share/plasma/plasmoids" / FOLDER
MARKER = ".workshop-desktop-search"


def desktop_search(undo=False):
    if LOCAL.exists() and not (LOCAL / MARKER).exists():
        raise SystemExit(f"Existing custom Folder View left untouched: {LOCAL}")
    if undo:
        if LOCAL.exists():
            shutil.rmtree(LOCAL)
        return
    metadata = json.loads((SYSTEM / FOLDER / "metadata.json").read_text())
    if metadata.pop("X-Plasma-RootPath", None) != "org.kde.desktopcontainment":
        raise SystemExit("KDE's Folder View package changed. Check its desktop search handler.")
    source = SYSTEM / "org.kde.desktopcontainment/contents"
    main = (source / "ui/main.qml").read_text()
    anchor = "ContainmentItem {\n    id: root\n"
    if main.count(anchor) != 1 or "Keys.onPressed:" in main:
        raise SystemExit("KDE's desktop key handler changed. Check the Folder View patch.")
    main = main.replace(anchor, anchor + """
    DesktopSearch { id: workshopSearch }
    Keys.onPressed: event => {
        event.accepted = root.isContainment && !Plasmoid.containment.corona.editMode
            && !Plasmoid.configuration.useTypeAhead && workshopSearch.accept(event);
    }
""")
    LOCAL.mkdir(parents=True, exist_ok=True)
    (LOCAL / MARKER).touch()
    shutil.copytree(source, LOCAL / "contents", dirs_exist_ok=True)
    shutil.copyfile(HERE / "DesktopSearch.qml", LOCAL / "contents/ui/DesktopSearch.qml")
    (LOCAL / "contents/ui/main.qml").write_text(main)
    (LOCAL / "metadata.json").write_text(json.dumps(metadata, ensure_ascii=False, indent=4))
    print("Desktop typing opens Workshop after Plasma reloads")


def install():
    desktop_search()
    BIN.parent.mkdir(parents=True, exist_ok=True)
    if BIN.is_symlink() or BIN.exists():
        BIN.unlink()
    BIN.symlink_to(HERE / "workshop-launcher.py")
    APPS.mkdir(parents=True, exist_ok=True)
    AUTOSTART.mkdir(parents=True, exist_ok=True)
    (APPS / "workshop-launcher.desktop").write_text(entry("Workshop Launcher", BIN))
    (AUTOSTART / "workshop-launcher.desktop").write_text(entry("Workshop Launcher", BIN))
    (APPS / TOGGLE_FILE).write_text(entry("Workshop Launcher", TOGGLE_CMD,
                                          "X-KDE-GlobalAccel-CommandShortcut=true\n"))
    # the old KWin modifier-only route (not used by Plasma 6 for Meta): clear it
    subprocess.run(["kwriteconfig6", "--file", "kwinrc", "--group", "ModifierOnlyShortcuts",
                    "--key", "Meta", "--delete"])
    acc = kga()
    acc.setForeignShortcutKeys(PLASMA_LAUNCHER, keys())
    acc.doRegister(TOGGLE_ID)
    acc.setShortcutKeys(TOGGLE_ID, keys(KEY_META), dbus.UInt32(0x2))
    # a second key only sticks through setForeignShortcutKeys
    acc.setForeignShortcutKeys(TOGGLE_ID, keys(KEY_META, KEY_ALT_F1))
    # Meta+V: clipboard history card instead of Plasma's popup at the mouse
    (APPS / CLIP_FILE).write_text(entry("Workshop Clipboard", CLIP_CMD,
                                        "X-KDE-GlobalAccel-CommandShortcut=true\n"))
    acc.setForeignShortcutKeys(PLASMA_CLIP, keys())
    acc.doRegister(CLIP_ID)
    acc.setShortcutKeys(CLIP_ID, keys(KEY_META_V), dbus.UInt32(0x2))
    # Meta+/: the shortcut cheat sheet
    (APPS / KEYS_FILE).write_text(entry("Workshop Shortcuts", KEYS_CMD, "X-KDE-GlobalAccel-CommandShortcut=true\n"))
    acc.doRegister(KEYS_ID)
    acc.setShortcutKeys(KEYS_ID, keys(KEY_META_SLASH), dbus.UInt32(0x2))
    # restart a running launcher so it picks up QML/script changes
    subprocess.run(["pkill", "-f", r"^python3 .*workshop-launcher( |$)"])
    # in its own systemd unit, so it outlives the terminal this ran from (and its KWin scripts,
    # snap layouts and the game mode watcher, stay loaded)
    run = ["systemd-run", "--user", "--collect", "--quiet", str(BIN)] if shutil.which("systemd-run") else [str(BIN)]
    subprocess.Popen(run, start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    got = [hex(int(s[0][0])) for s in acc.shortcutKeys(TOGGLE_ID)]
    clip = [hex(int(s[0][0])) for s in acc.shortcutKeys(CLIP_ID)]
    print("Meta and Alt+F1 open the Workshop launcher", got, "; Meta+V the clipboard history", clip)


def undo():
    desktop_search(undo=True)
    acc = kga()
    acc.setForeignShortcutKeys(PLASMA_LAUNCHER, keys(KEY_META, KEY_ALT_F1))
    for sid in (TOGGLE_ID, CLIP_ID, KEYS_ID):
        try:
            acc.setShortcutKeys(sid, keys(), dbus.UInt32(0x2))
            acc.unregister(sid[0], sid[1])
        except dbus.DBusException:
            pass
    acc.setForeignShortcutKeys(PLASMA_CLIP, keys(KEY_META_V))
    for f in (AUTOSTART / "workshop-launcher.desktop", APPS / TOGGLE_FILE, APPS / CLIP_FILE, APPS / KEYS_FILE):
        f.unlink(missing_ok=True)
    print("Meta and Meta+V are Plasma's again; the Workshop launcher no longer autostarts")


if __name__ == "__main__":
    if "--desktop-only" in sys.argv:
        desktop_search(undo="--undo" in sys.argv)
    else:
        undo() if "--undo" in sys.argv else install()
