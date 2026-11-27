// Virtual desktops as dots. Click a dot to switch, scroll anywhere on it to step.
// Placeholder for the gear-position switcher (Phase 3).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: i18n("Virtual desktops")
    toolTipSubText: vdi.desktopNames[currentIndex] ?? ""

    readonly property int dot: Math.round(Kirigami.Units.gridUnit * 0.45)
    readonly property int pill: dot * 3
    readonly property int currentIndex: vdi.desktopIds.indexOf(vdi.currentDesktop)

    TaskManager.VirtualDesktopInfo {
        id: vdi
    }

    function step(delta) {
        const n = vdi.numberOfDesktops;
        let i = currentIndex + delta;
        if (vdi.navigationWrappingAround)
            i = (i + n) % n;
        else
            i = Math.max(0, Math.min(n - 1, i));
        if (i !== currentIndex)
            vdi.requestActivate(vdi.desktopIds[i]);
    }

    fullRepresentation: Item {
        Layout.minimumWidth: row.implicitWidth + Kirigami.Units.smallSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        Layout.fillHeight: true

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real acc: 0
            onWheel: event => {
                acc += event.angleDelta.y || -event.angleDelta.x;
                if (Math.abs(acc) >= 120) {
                    root.step(acc > 0 ? -1 : 1);
                    acc = 0;
                }
            }
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Math.round(root.dot * 0.8)

            Repeater {
                model: vdi.desktopIds

                delegate: Rectangle {
                    id: d
                    required property var modelData
                    required property int index
                    readonly property bool active: modelData === vdi.currentDesktop

                    width: active ? root.pill : root.dot
                    height: root.dot
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: active ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    opacity: active ? 1 : (mouse.containsMouse ? 0.75 : 0.35)

                    Behavior on width {
                        NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Kirigami.Units.shortDuration }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: vdi.desktopNames[index] ?? ""

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        anchors.margins: -Math.round(root.dot * 0.4) // bigger hit area
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: vdi.requestActivate(d.modelData)
                    }
                }
            }
        }
    }
}
