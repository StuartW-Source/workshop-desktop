// Only called for unhandled key presses in the desktop Folder View.
// No global keyboard shortcut or shell command is involved.
import QtQuick
import org.kde.plasma.workspace.dbus as DBus

DBus.DBusServiceWatcher {
    id: service
    busType: DBus.BusType.Session
    watchedService: "org.workshop.Launcher"

    function accept(event) {
        if (!registered || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            return false;
        const text = event.text;
        if (!text || !text.trim() || /[\x00-\x1f\x7f-\x9f]/.test(text))
            return false;
        DBus.SessionBus.asyncCall({
            service: service.watchedService,
            path: "/Launcher",
            iface: "org.workshop.Launcher",
            member: "desktopText",
            arguments: [text]
        }, () => {}, () => console.warn("Workshop desktop search unavailable"));
        return true;
    }
}
