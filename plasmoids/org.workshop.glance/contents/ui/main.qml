// Glance card for the minimalist themes: one rounded card with a large clock and date, and thin
// ring meters for CPU, GPU, RAM and CPU temperature. Colours come from the Workshop palette, so
// it follows the theme. Sensors every 2 s; rings only animate when a value moves by 1 % or more.
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import "shared"

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    WorkshopPalette { id: pal }

    component S: Sensors.Sensor { updateRateLimit: 2000 }
    S { id: cpu; sensorId: "cpu/all/usage" }
    S { id: gpu; sensorId: "gpu/gpu0/usage" }
    S { id: ram; sensorId: "memory/physical/usedPercent" }
    S { id: temp; sensorId: "cpu/all/maximumTemperature" }

    property date now: new Date()
    Timer { // clock: just after each minute starts. Re-aimed every time (Qt's timers can fire a
            // little early; a fixed 60 s left the clock a minute behind until the next tick)
        interval: 1000 * (60 - new Date().getSeconds()) + 250
        running: true
        repeat: true
        onTriggered: {
            root.now = new Date();
            interval = 1000 * (60 - root.now.getSeconds()) + 250;
        }
    }

    // one thin ring meter
    component Ring: Item {
        id: ring
        property real value: 0          // 0-100
        property string label
        property string text
        property color tint: pal.accent
        property real shown: 0
        onValueChanged: if (Math.abs(value - shown) >= 1) shown = value
        Behavior on shown { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        // label size from the ring's own height (not the label's), so there's no binding loop
        readonly property real labelSize: Math.max(10, height * 0.11)
        readonly property real d: Math.max(10, Math.min(width, height - labelSize * 1.5 - 6))
        readonly property real stroke: Math.max(3, d * 0.075)
        implicitWidth: 90
        implicitHeight: 110

        Shape {
            id: shape
            width: ring.d
            height: ring.d
            anchors.horizontalCenter: parent.horizontalCenter
            preferredRendererType: Shape.CurveRenderer
            ShapePath { // track
                strokeColor: Qt.rgba(pal.ink.r, pal.ink.g, pal.ink.b, 0.10)
                strokeWidth: ring.stroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.d / 2; centerY: ring.d / 2
                    radiusX: (ring.d - ring.stroke) / 2; radiusY: radiusX
                    startAngle: 0; sweepAngle: 360
                }
            }
            ShapePath { // value
                strokeColor: ring.tint
                strokeWidth: ring.stroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.d / 2; centerY: ring.d / 2
                    radiusX: (ring.d - ring.stroke) / 2; radiusY: radiusX
                    startAngle: -90
                    sweepAngle: Math.max(0.5, Math.min(100, ring.shown)) * 3.6
                }
            }
        }
        Text {
            anchors.centerIn: shape
            text: ring.text
            color: pal.ink
            font.pixelSize: ring.d * 0.24
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
        Text {
            id: lbl
            anchors.top: shape.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.label
            color: pal.dim
            font.pixelSize: ring.labelSize
            font.letterSpacing: 1.5
            font.capitalization: Font.AllUppercase
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 30
        Layout.preferredHeight: Kirigami.Units.gridUnit * 16
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10

        Rectangle {
            id: card
            anchors.fill: parent
            radius: 26
            color: Qt.rgba(pal.face.r, pal.face.g, pal.face.b, 0.86)
            border.color: Qt.rgba(pal.ink.r, pal.ink.g, pal.ink.b, 0.08)
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: card.height * 0.1
                spacing: card.height * 0.06

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: Qt.formatTime(root.now, "HH:mm")
                        color: pal.ink
                        font.pixelSize: card.height * 0.24
                        font.weight: Font.Light
                        font.features: { "tnum": 1 }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        spacing: 0
                        Layout.alignment: Qt.AlignVCenter
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: Qt.formatDate(root.now, "dddd")
                            color: pal.ink
                            font.pixelSize: card.height * 0.075
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: Qt.formatDate(root.now, "d MMMM")
                            color: pal.dim
                            font.pixelSize: card.height * 0.065
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: card.width * 0.04
                    Ring { Layout.fillWidth: true; Layout.fillHeight: true; label: "CPU"; value: cpu.value || 0; text: Math.round(cpu.value || 0) + "%" }
                    Ring { Layout.fillWidth: true; Layout.fillHeight: true; label: "GPU"; value: gpu.value || 0; text: Math.round(gpu.value || 0) + "%"; tint: pal.second }
                    Ring { Layout.fillWidth: true; Layout.fillHeight: true; label: "RAM"; value: ram.value || 0; text: Math.round(ram.value || 0) + "%" }
                    Ring {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        label: "CPU °C"   // hottest CPU sensor (Tctl)
                        value: temp.value || 0
                        text: Math.round(temp.value || 0) + "°"
                        tint: (temp.value || 0) >= 90 ? pal.danger : ((temp.value || 0) >= 80 ? pal.warn : pal.accent)
                    }
                }
            }
        }
    }
}
