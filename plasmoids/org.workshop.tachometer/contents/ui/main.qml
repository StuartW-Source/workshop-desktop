// CPU: on the bar a labelled readout (load, hottest core temperature, a thin load bar); click
// for the full tachometer (0-10 x1000 r/min = 0-100 %, red line above 85 %).
// Load polled at 1 s, temperature at 2 s.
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
    toolTipMainText: i18n("CPU")
    toolTipSubText: i18n("Load %1 % · %2 °C", Math.round(load), Math.round(temp))

    readonly property real redLine: 85
    readonly property real load: cpu.value || 0
    readonly property real temp: cpuTemp.value || 0

    WorkshopPalette { id: workshopPalette }
    // game mode: hidden on the bar (and its sensors stopped)
    Plasmoid.status: workshopPalette.gameMode ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.ActiveStatus

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: cpu
        sensorId: "cpu/all/usage"
        updateRateLimit: 1000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: cpuTemp
        sensorId: "cpu/all/maximumTemperature"
        updateRateLimit: 2000
    }

    compactRepresentation: CompactReadout {
        pal: workshopPalette
        plasmoidItem: root
        label: "CPU"
        value: root.load
        warnFrom: 70
        dangerFrom: root.redLine
        showTemp: true
        temp: root.temp
        tempWarn: 80
        tempDanger: 90   // the 9800X3D throttles near 95 °C
    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth: Kirigami.Units.gridUnit * 15
        Layout.preferredHeight: Kirigami.Units.gridUnit * 16.5
        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
        Layout.minimumHeight: Kirigami.Units.gridUnit * 9

        // ---- LED shift lights: 10 LEDs from 50 % to 95 %, green -> amber -> red ------------
        readonly property real ledSize: Math.min(width / 14, Kirigami.Units.gridUnit * 0.9)
        property bool flashOn: true
        Timer { // all LEDs flash together past the red line; idle otherwise
            interval: 110
            repeat: true
            running: root.load >= root.redLine
            onRunningChanged: full.flashOn = true
            onTriggered: full.flashOn = !full.flashOn
        }
        Rectangle {
            id: ledBar
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: leds.implicitWidth + full.ledSize * 0.8
            height: full.ledSize * 1.6
            radius: height / 2
            color: workshopPalette.well
            border.color: workshopPalette.wellEdge
            border.width: 1
            Row {
                id: leds
                anchors.centerIn: parent
                spacing: full.ledSize * 0.35
                Repeater {
                    model: 10
                    Item {
                        required property int index
                        readonly property real threshold: 50 + index * 5
                        readonly property color c: index < 4 ? workshopPalette.ok : (index < 7 ? workshopPalette.warn : workshopPalette.danger)
                        readonly property bool lit: root.load >= threshold && full.flashOn
                        width: full.ledSize
                        height: full.ledSize
                        Rectangle { // glow
                            anchors.centerIn: parent
                            width: parent.width * 1.9; height: width; radius: width / 2
                            color: parent.c
                            opacity: parent.lit ? 0.3 : 0
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: parent.lit ? parent.c : Qt.darker(parent.c, 5)
                            border.color: Qt.rgba(0, 0, 0, 0.6)
                            border.width: 1
                        }
                    }
                }
            }
        }

        Dial {
            anchors.top: ledBar.bottom
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Kirigami.Units.smallSpacing
            pal: workshopPalette
            value: root.load
            labels: ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]
            zoneFrom: root.redLine
            zone2From: 70
            zone2To: root.redLine
            title: "×1000 r/min"
            readout: "CPU " + Math.round(root.load) + " %"
            lightText: "REV"
            lightOn: root.load >= root.redLine
        }
    }
}
