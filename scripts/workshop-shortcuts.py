#!/usr/bin/env python3
"""Global shortcuts for the Workshop desktop, applied live through kglobalaccel.

- Desktop cube:          Meta+Shift+C   (Meta+C is already your "close window")
- Toggle wobbly windows: Meta+Shift+W   (runs a small .desktop command)

Kando registers its own shortcut (set in Kando's settings), so it isn't handled here.
Safe to re-run.
"""
from pathlib import Path

import dbus

META, SHIFT, CTRL, ALT = 0x10000000, 0x02000000, 0x04000000, 0x08000000
APPS = Path.home() / ".local" / "share" / "applications"

COMMANDS = {
    # desktop file id: (name, command, keys)
    "workshop-toggle-wobbly.desktop": (
        "Workshop: toggle wobbly windows",
        "qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.toggleEffect wobblywindows",
        META | SHIFT | ord("W"),
    ),
}

KWIN_ACTIONS = {
    # action id: (friendly name, keys)
    "Cube": ("Toggle Cube", META | SHIFT | ord("C")),
}


def kga():
    return dbus.Interface(dbus.SessionBus().get_object("org.kde.kglobalaccel", "/kglobalaccel"),
                          "org.kde.KGlobalAccel")


def keys(k):
    # a(ai): list of key sequences, each up to 4 key combos
    return dbus.Array([dbus.Struct([dbus.Array([dbus.Int32(k), 0, 0, 0], signature="i")])],
                      signature="(ai)")


def describe(acc, action_id):
    seqs = acc.shortcutKeys(action_id)
    return [hex(int(s[0][0])) for s in seqs]


def main():
    acc = kga()
    for action, (friendly, k) in KWIN_ACTIONS.items():
        aid = ["kwin", action, "KWin", friendly]
        acc.setForeignShortcutKeys(aid, keys(k))
        print(f"kwin/{action}:", describe(acc, aid))

    APPS.mkdir(parents=True, exist_ok=True)
    for fname, (name, cmd, k) in COMMANDS.items():
        (APPS / fname).write_text(
            "[Desktop Entry]\nType=Application\n"
            f"Name={name}\nExec={cmd}\nIcon=preferences-desktop-effects\n"
            "NoDisplay=true\nX-KDE-GlobalAccel-CommandShortcut=true\n"
        )
        aid = [fname, "_launch", name, name]
        acc.doRegister(aid)
        acc.setShortcutKeys(aid, keys(k), dbus.UInt32(0x2))  # 0x2 = NoAutoloading: set, don't load old
        print(f"{fname}:", describe(acc, aid))


if __name__ == "__main__":
    main()
