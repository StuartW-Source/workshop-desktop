// Workshop Dock Peek: an invisible widget at the end of the auto-hiding dock. While the Workshop
// launcher is open it sets "peek", and the widget asks for attention: Plasma then raises its
// panel exactly as when the pointer reaches the screen edge (same dock, no space reserved, no
// windows moved), and lets it hide again afterwards.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    Plasmoid.status: Plasmoid.configuration.peek ? PlasmaCore.Types.RequiresAttentionStatus
                                                 : PlasmaCore.Types.PassiveStatus
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
        Layout.maximumWidth: 0
    }
}
