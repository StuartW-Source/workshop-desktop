// Odometer: rolling-digit counters for uptime (DDD HH MM) and network data used since
// boot (GiB, down + up). Digits roll only when they change: no idle animation.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import "shared"

PlasmoidItem {
    id: root

    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                    || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: i18n("Odometer")
    toolTipSubText: i18n("Up %1 · %2 GiB used since boot", uptimeText, netGiB.toFixed(2))

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor { id: uptime; sensorId: "os/system/uptime"; updateRateLimit: 10000 }
    Sensors.Sensor { id: down; sensorId: "network/all/totalDownload"; updateRateLimit: 2000 }
    Sensors.Sensor { id: up; sensorId: "network/all/totalUpload"; updateRateLimit: 2000 }

    readonly property int upSecs: uptime.value || 0
    readonly property real netGiB: ((down.value || 0) + (up.value || 0)) / 1073741824
    function pad(n, w) {
        let s = String(Math.floor(n));
        while (s.length < w)
            s = "0" + s;
        return s;
    }
    readonly property string uptimeText: pad(upSecs / 86400, 3) + pad((upSecs % 86400) / 3600, 2) + pad((upSecs % 3600) / 60, 2)
    // 0000.00 GiB -> six digits, last two after the point
    readonly property string netText: pad(Math.min(netGiB * 100, 999999), 6)

    // One counter: a strip of rolling digit drums in a bezel.
    component Counter: Rectangle {
        id: counter
        property string digits: "000"
        property var tenths: []           // indexes drawn in the "tenths" colour (after a point)
        property var gaps: []             // indexes followed by a separator gap
        property real drum: Kirigami.Units.gridUnit * 1.4
        implicitWidth: row.implicitWidth + drum * 0.3
        implicitHeight: drum * 1.35
        radius: drum * 0.18
        color: workshopPalette.outline ? "transparent" : "#0c0d0f"
        border.color: workshopPalette.outline ? workshopPalette.ink : workshopPalette.bezel
        border.width: Math.max(1, drum * 0.06)
        CarbonFace {
            anchors.fill: parent
            anchors.margins: parent.border.width
            radius: parent.radius
            visible: workshopPalette.carbon
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: counter.drum * 0.08
            Repeater {
                model: counter.digits.length
                delegate: Item {
                    required property int index
                    width: counter.drum * 0.78 + (counter.gaps.indexOf(index) >= 0 ? counter.drum * 0.25 : 0)
                    height: counter.drum
                    Rectangle {
                        // the drum window
                        id: drumWindow
                        width: counter.drum * 0.78
                        height: parent.height
                        radius: width * 0.12
                        clip: true
                        color: counter.tenths.indexOf(parent.index) >= 0 ? Qt.darker(workshopPalette.needle, 1.9)
                               : (workshopPalette.carbon ? "#1b1c20" : (workshopPalette.outline ? "transparent" : workshopPalette.face))
                        Column {
                            id: strip
                            readonly property int d: Number(counter.digits.charAt(drumWindow.parent.index)) || 0
                            y: -d * counter.drum
                            Behavior on y {
                                NumberAnimation { duration: 450; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                            }
                            Repeater {
                                model: 10
                                Text {
                                    required property int index
                                    width: counter.drum * 0.78
                                    height: counter.drum
                                    text: index
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: workshopPalette.ink
                                    font.pixelSize: counter.drum * 0.72
                                    font.bold: true
                                    font.italic: true
                                    font.family: "monospace"
                                }
                            }
                        }
                        Rectangle {
                            // curvature shading on top of the digits
                            anchors.fill: parent
                            radius: parent.radius
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.6) }
                                GradientStop { position: 0.28; color: "transparent" }
                                GradientStop { position: 0.72; color: "transparent" }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.6) }
                            }
                        }
                    }
                }
            }
        }
    }

    compactRepresentation: Item {
        Layout.preferredWidth: compactCounter.implicitWidth
        Layout.minimumWidth: compactCounter.implicitWidth
        Layout.fillHeight: true
        Counter {
            id: compactCounter
            anchors.centerIn: parent
            drum: parent.height * 0.62
            digits: root.uptimeText
            gaps: [2, 4]
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: col.implicitWidth + Kirigami.Units.largeSpacing * 2
        Layout.preferredHeight: col.implicitHeight + Kirigami.Units.largeSpacing * 2

        GridLayout {
            id: col
            anchors.centerIn: parent
            columns: 2
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing

            Text { text: "UPTIME"; color: workshopPalette.dim; font.letterSpacing: 1.5; font.bold: true }
            Counter { digits: root.uptimeText; gaps: [2, 4] }
            Text { text: ""; Layout.columnSpan: 1 }
            Text {
                text: "DAYS     HRS   MIN"
                color: workshopPalette.dim
                font.pixelSize: Kirigami.Units.gridUnit * 0.5
                font.family: "monospace"
            }
            Text { text: "DATA"; color: workshopPalette.dim; font.letterSpacing: 1.5; font.bold: true }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Counter { digits: root.netText; tenths: [4, 5]; gaps: [3] }
                Text { text: "GiB"; color: workshopPalette.dim; font.bold: true }
            }
        }
    }
}
