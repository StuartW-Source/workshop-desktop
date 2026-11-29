// Virtual desktops as dots. Click a dot to switch, scroll anywhere on it to step.
// The current desktop is a short pill in the theme's accent; the others are faint dots in the
// bar's text colour (colours from the Workshop palette, so they follow the theme). In the
// palette's terminal style (Kissa) they are numbers instead: the current one in the accent.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasma5support as P5Support
import "shared"

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: i18n("Virtual desktops")
    toolTipSubText: vdi.desktopNames[currentIndex] ?? ""

    WorkshopPalette { id: workshopPalette }

    readonly property int dot: Math.round(Kirigami.Units.gridUnit * 0.5)
    readonly property int pill: Math.round(dot * 2.6)
    readonly property int currentIndex: vdi.desktopIds.indexOf(vdi.currentDesktop)

    TaskManager.VirtualDesktopInfo {
        id: vdi
    }

    // Switch through KWin's D-Bus API. (VirtualDesktopInfo.requestActivate throws in this
    // Plasma version, which silently aborted the click handler.)
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source) => disconnectSource(source)
    }
    function activate(i) {
        const id = vdi.desktopIds[i];
        if (id === undefined || id === vdi.currentDesktop)
            return;
        runner.connectSource("qdbus6 org.kde.KWin /VirtualDesktopManager org.freedesktop.DBus.Properties.Set "
                             + "org.kde.KWin.VirtualDesktopManager current " + id + " #" + Date.now());
    }

    function step(delta) {
        const n = vdi.numberOfDesktops;
        let i = currentIndex + delta;
        if (vdi.navigationWrappingAround)
            i = (i + n) % n;
        else
            i = Math.max(0, Math.min(n - 1, i));
        if (i !== currentIndex)
            root.activate(i);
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

        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            property int index: -1
            function nearest(px) {
                let best = -1, bestD = 1e9;
                for (let i = 0; i < dots.count; i++) {
                    const it = dots.itemAt(i);
                    const c = it.mapToItem(hover, it.width / 2, 0).x;
                    const dist = Math.abs(px - c);
                    if (dist < bestD) { bestD = dist; best = i; }
                }
                return best;
            }
            onPositionChanged: (m) => index = nearest(m.x)
            onExited: index = -1
            onClicked: (m) => root.activate(nearest(m.x))
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Math.round(root.dot * 0.8)

            Repeater {
                id: dots
                model: vdi.desktopIds

                delegate: Rectangle {
                    id: d
                    required property var modelData
                    required property int index
                    readonly property bool active: modelData === vdi.currentDesktop
                    readonly property bool numbers: workshopPalette.terminal

                    width: numbers ? num.implicitWidth : active ? root.pill : root.dot
                    height: numbers ? num.implicitHeight : root.dot
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: numbers ? "transparent" : active ? workshopPalette.accent : workshopPalette.panelInk
                    Text {
                        id: num
                        visible: d.numbers
                        anchors.centerIn: parent
                        text: d.index + 1
                        font.family: Kirigami.Theme.fixedWidthFont.family
                        font.bold: d.active
                        color: d.active ? workshopPalette.accent : workshopPalette.panelInk
                    }
                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                    opacity: active ? 1 : (hovered ? 0.75 : 0.35)

                    Behavior on width {
                        NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Kirigami.Units.shortDuration }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: vdi.desktopNames[index] ?? ""

                    readonly property bool hovered: hover.containsMouse && hover.index === index
                }
            }
        }
    }
}
