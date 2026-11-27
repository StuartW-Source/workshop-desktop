// Gear shift: virtual desktops as positions in a 5-speed H gate.
//   1   3   5
//   |-N-|---|
//   2   4  (6)
// Desktop 1 = N, desktops 2-6 = gears 1-5, a 7th desktop = gear 6. Switching desktops moves
// the knob through the gate (down/up to neutral, across, into gear) in about 300 ms.
// Click a gear to switch; scroll to shift up/down.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import "shared"

PlasmoidItem {
    id: root

    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                    || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: i18n("Gear %1", gearName(currentIndex))
    toolTipSubText: i18n("Scroll to shift, click a gear to select it")

    WorkshopPalette { id: workshopPalette }
    TaskManager.VirtualDesktopInfo { id: vdi }

    readonly property int currentIndex: vdi.desktopIds.indexOf(vdi.currentDesktop)
    readonly property int count: Math.min(vdi.numberOfDesktops, 7)

    // gate position (column 0-2, row -1 top / 0 neutral / 1 bottom) for desktop index i
    function slot(i) {
        if (i <= 0)
            return { col: 0.5, row: 0 };   // N sits on the neutral line between 1-2 and 3-4
        const g = i - 1;                  // gear 1 -> 0
        return { col: Math.floor(g / 2), row: g % 2 === 0 ? -1 : 1 };
    }
    function gearName(i) {
        const n = vdi.desktopNames[i];
        return n && n.length <= 2 ? n : (i === 0 ? "N" : String(i));
    }
    function select(i) {
        if (i >= 0 && i < vdi.numberOfDesktops)
            vdi.requestActivate(vdi.desktopIds[i]);
    }
    function step(delta) {
        select(Math.max(0, Math.min(vdi.numberOfDesktops - 1, currentIndex + delta)));
    }

    component Gate: Item {
        id: gate
        property bool showLabels: true
        readonly property real colW: width / 3
        readonly property real rowH: height / 2.6
        property bool compact: false
        readonly property real line: Math.max(2, Math.min(width, height) * (compact ? 0.09 : 0.06))
        function px(col) { return colW * (col + 0.5); }
        function py(row) { return height / 2 + row * rowH; }

        // knob position, animated through the gate
        property real kx: px(root.slot(root.currentIndex).col)
        property real ky: py(root.slot(root.currentIndex).row)
        property int shown: root.currentIndex
        function place() {
            if (shift.running)
                return;
            kx = px(root.slot(shown).col);
            ky = py(root.slot(shown).row);
        }
        // the gate is sized after creation, so re-place the knob whenever the size changes
        onWidthChanged: place()
        onHeightChanged: place()
        Component.onCompleted: place()
        Connections {
            target: root
            function onCurrentIndexChanged() { gate.shiftTo(root.currentIndex); }
        }
        function shiftTo(i) {
            const to = root.slot(i);
            shift.stop();
            toNeutral.to = py(0);
            across.to = px(to.col);
            intoGear.to = py(to.row);
            shown = i;
            shift.start();
        }
        SequentialAnimation {
            id: shift
            NumberAnimation { id: toNeutral; target: gate; property: "ky"; duration: 90; easing.type: Easing.InQuad }
            NumberAnimation { id: across; target: gate; property: "kx"; duration: 110; easing.type: Easing.InOutQuad }
            NumberAnimation { id: intoGear; target: gate; property: "ky"; duration: 120; easing.type: Easing.OutBack }
        }

        // slots
        Rectangle { // neutral line
            x: gate.px(0) - gate.line / 2
            y: gate.py(0) - gate.line / 2
            width: gate.px(root.count > 5 ? 2 : (root.count > 3 ? 1 : 0)) - gate.px(0) + gate.line
            height: gate.line
            radius: gate.line / 2
            color: workshopPalette.bezel
        }
        Repeater {
            model: 3
            Rectangle {
                required property int index
                // gear 5 has no lower slot unless a 7th desktop exists
                readonly property bool lower: index < 2 || root.count > 6
                readonly property bool exists: root.count > 1 + index * 2
                visible: exists
                x: gate.px(index) - gate.line / 2
                y: gate.py(-1) - gate.line / 2
                width: gate.line
                height: (lower ? gate.py(1) : gate.py(0)) - gate.py(-1) + gate.line
                radius: gate.line / 2
                color: workshopPalette.bezel
            }
        }
        // gear labels and click targets
        Repeater {
            model: root.count
            Item {
                required property int index
                readonly property var s: root.slot(index)
                readonly property bool active: index === root.currentIndex
                x: gate.px(s.col) - width / 2
                y: gate.py(s.row) + (s.row < 0 ? -height * 0.9 : (s.row > 0 ? -height * 0.1 : -height * 1.05)) - (index === 0 ? 0 : 0)
                width: gate.colW
                height: Math.max(10, gate.rowH * 0.7)
                Text {
                    visible: gate.showLabels
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.s.row > 0 ? undefined : parent.top
                    anchors.bottom: parent.s.row > 0 ? parent.bottom : undefined
                    anchors.verticalCenter: parent.s.row === 0 ? parent.verticalCenter : undefined
                    text: root.gearName(parent.index)
                    color: parent.active ? workshopPalette.needle : workshopPalette.dim
                    font.pixelSize: parent.height * 0.7
                    font.bold: true
                }
                MouseArea {
                    x: 0; y: 0; width: parent.width; height: parent.height
                    anchors.centerIn: undefined
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.select(parent.index)
                }
            }
        }
        // the knob
        Rectangle {
            width: gate.line * (gate.compact ? 4.2 : 3.4)
            height: width
            radius: width / 2
            x: gate.kx - width / 2
            y: gate.ky - height / 2
            color: workshopPalette.needle
            border.color: Qt.darker(workshopPalette.needle, 1.6)
            border.width: 1
            Rectangle { // highlight
                width: parent.width * 0.4; height: width; radius: width / 2
                x: parent.width * 0.18; y: parent.height * 0.16
                color: Qt.rgba(1, 1, 1, 0.45)
            }
        }
        WheelHandler {
            property real acc: 0
            onWheel: event => {
                acc += event.angleDelta.y || -event.angleDelta.x;
                if (Math.abs(acc) >= 120) {
                    root.step(acc > 0 ? -1 : 1);
                    acc = 0;
                }
            }
        }
    }

    compactRepresentation: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.fillHeight: true
        Gate {
            showLabels: false
            compact: true
            Layout.fillHeight: true
            Layout.preferredWidth: Math.round(parent.height * 1.6)
            Layout.preferredHeight: parent.height
        }
        Text {
            text: root.gearName(root.currentIndex)
            color: workshopPalette.needle
            font.bold: true
            font.pixelSize: parent.height * 0.55
            horizontalAlignment: Text.AlignHCenter
            Layout.preferredWidth: metrics.advanceWidth
            TextMetrics { id: metrics; text: "N"; font.bold: true; font.pixelSize: parent.height * 0.55 }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9
        Rectangle {
            anchors.fill: parent
            radius: Kirigami.Units.gridUnit
            color: workshopPalette.outline ? "transparent" : workshopPalette.bezel
            border.color: workshopPalette.ink
            border.width: workshopPalette.outline ? 1 : 0
            visible: !root.inPanel
            CarbonFace {
                anchors.fill: parent
                anchors.margins: 3
                radius: parent.radius - 3
                visible: workshopPalette.carbon
            }
        }
        Gate {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit
        }
    }
}
