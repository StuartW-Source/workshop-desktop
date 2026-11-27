// Tachometer: total CPU load as a rev counter (0-10 x1000 r/min = 0-100 %),
// red line above 85 %. Sensor polled at 1 s.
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
    toolTipMainText: i18n("CPU load")
    toolTipSubText: Math.round(load) + " %"

    readonly property real redLine: 85
    readonly property real load: cpu.value || 0

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor {
        id: cpu
        sensorId: "cpu/all/usage"
        updateRateLimit: 1000
    }

    compactRepresentation: CompactGauge {
        pal: workshopPalette
        plasmoidItem: root
        text: Math.round(root.load) + "%"
        widestText: "100%"
        dial.value: root.load
        dial.zoneFrom: root.redLine
        dial.lightOn: root.load >= root.redLine
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 15
        Layout.preferredHeight: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
        Layout.minimumHeight: Kirigami.Units.gridUnit * 8

        Dial {
            anchors.fill: parent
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
