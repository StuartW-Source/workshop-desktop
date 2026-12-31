"""Default newly registered application icons to Plasma's tray popup, once per ID."""
import json
from pathlib import Path
import subprocess
import sys

WATCHER = "org.kde.StatusNotifierWatcher"
SHELL = "org.kde.plasmashell"
STATE = Path.home() / ".local/state/workshop/tray-ids.json"
UNIT = "workshop-tray.service"


def tray_script(ids):
    # Read each panel's live preferences at write time. Plasma scripting returns
    # StringList entries as comma-separated strings, but writeConfig needs an
    # array or the running tray treats all the IDs as a single hidden item.
    return "const incoming = " + json.dumps(sorted(ids)) + ";\n" + """
let count = 0;
panels().forEach(panel => panel.widgets("org.kde.plasma.systemtray").forEach(tray => {
    tray.currentConfigGroup = ["General"];
    const hidden = String(tray.readConfig("hiddenItems", "")).split(",").filter(Boolean);
    const shown = String(tray.readConfig("shownItems", "")).split(",");
    const add = incoming.filter(id => !hidden.includes(id) && !shown.includes(id));
    if (add.length)
        tray.writeConfig("hiddenItems", hidden.concat(add));
    count++;
}));
print(count);
"""


def apply(ids, evaluate, state=STATE):
    # Remember even explicitly shown icons. If the user later chooses Automatic
    # (neither list), the next login must leave that choice alone.
    seen = set(json.loads(state.read_text())) if state.exists() else set()
    new = {i for i in ids if i.strip() and not any(c in i for c in ",\\\r\n\0")} - seen
    if not new:
        return True
    if int(evaluate(tray_script(new))) == 0:
        return False  # Plasma has started but the panels aren't ready yet
    state.parent.mkdir(parents=True, exist_ok=True)
    tmp = state.with_suffix(".tmp")
    tmp.write_text(json.dumps(sorted(seen | new)) + "\n")
    tmp.replace(state)
    return True


def watch():
    import dbus
    from dbus.mainloop.glib import DBusGMainLoop
    from gi.repository import GLib

    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    shell = bus.get_object(SHELL, "/PlasmaShell", introspect=False, follow_name_owner_changes=True)
    evaluate = dbus.Interface(shell, "org.kde.PlasmaShell").evaluateScript

    def get(service, path, interface, key):
        obj = bus.get_object(service, path, introspect=False)
        return obj.Get(interface, key, dbus_interface="org.freedesktop.DBus.Properties", timeout=2)

    def refresh(item=None, attempt=0):
        try:
            items = [item] if item else get(WATCHER, "/StatusNotifierWatcher", WATCHER,
                                            "RegisteredStatusNotifierItems")
            ids = set()
            retry = False
            for entry in items:
                name, _, path = entry.partition("/")
                try:
                    icon = get(name, "/" + path, "org.kde.StatusNotifierItem", "Id")
                    if icon:
                        ids.add(str(icon))
                    else:
                        retry = True
                except dbus.DBusException:
                    retry = True  # still starting, or already closed
            if apply(ids, evaluate) and not retry:
                return False
        except (dbus.DBusException, ValueError, OSError) as error:
            if attempt == 5:
                print(error, file=sys.stderr)
        if attempt < 5:
            GLib.timeout_add_seconds(1 << attempt, refresh, item, attempt + 1)
        return False

    def owner_changed(name, old, new):
        if new:
            GLib.timeout_add_seconds(1, refresh)

    bus.add_signal_receiver(refresh, "StatusNotifierItemRegistered", WATCHER,
                            bus_name=WATCHER, path="/StatusNotifierWatcher")
    for service in (SHELL, WATCHER):
        bus.add_signal_receiver(owner_changed, "NameOwnerChanged", "org.freedesktop.DBus",
                                bus_name="org.freedesktop.DBus", arg0=service)
    refresh()
    GLib.MainLoop().run()


def install():
    unit = Path.home() / ".config/systemd/user" / UNIT
    unit.parent.mkdir(parents=True, exist_ok=True)
    unit.write_text(f"""[Unit]
Description=Workshop tray defaults for new applications
After=plasma-plasmashell.service
PartOf=graphical-session.target

[Service]
ExecStart=/usr/bin/python3 "{Path(__file__).resolve()}"
Restart=on-failure
RestartSec=5

[Install]
WantedBy=graphical-session.target
""")
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "--user", "enable", "--now", UNIT], check=True)


if __name__ == "__main__":
    if sys.argv[1:] == ["--install"]:
        install()
    else:
        watch()
