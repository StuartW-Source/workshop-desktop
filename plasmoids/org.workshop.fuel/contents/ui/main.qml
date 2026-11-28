// Fuel gauge, now for memory: RAM in use as a 120° sweep (0-100 %), red zone and an amber RAM
// light from 90 %. Polled every 2 s. (Disk space is still watched by the DISK warning lamp.)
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
    toolTipMainText: i18n("Memory")
    toolTipSubText: usedSensor.formattedValue + " / " + totalSensor.formattedValue + " (" + Math.round(usedPct) + " %)"

    readonly property real highUse: 90
    readonly property real usedPct: usedPctSensor.value || 0
    // status Ready = real data; before that the value reads 0
    readonly property bool high: usedPctSensor.status === 2 /* Sensor.Status.Ready */ && usedPct >= highUse

    WorkshopPalette { id: workshopPalette }
    // game mode: hidden on the bar (and its sensors stopped)
    Plasmoid.status: workshopPalette.gameMode ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.ActiveStatus

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: usedPctSensor
        sensorId: "memory/physical/usedPercent"
        updateRateLimit: 2000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: usedSensor
        sensorId: "memory/physical/used"
        updateRateLimit: 2000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: totalSensor
        sensorId: "memory/physical/total"
        updateRateLimit: 60000
    }

    compactRepresentation: CompactGauge {
        pal: workshopPalette
        plasmoidItem: root
        text: fmt(root.usedPct, "%")
        dial.startAngle: -60
        dial.sweep: 120
        dial.majorCount: 2
        dial.value: root.usedPct
        dial.zoneFrom: root.highUse
        dial.lightOn: root.high
        dial.lightColor: workshopPalette.warn
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
        Layout.preferredHeight: Kirigami.Units.gridUnit * 12
        Layout.minimumWidth: Kirigami.Units.gridUnit * 7
        Layout.minimumHeight: Kirigami.Units.gridUnit * 7

        Dial {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            pal: workshopPalette
            startAngle: -60
            sweep: 120
            majorCount: 4
            minorPerMajor: 2
            labels: ["0", "", "50", "", "100"]
            value: root.usedPct
            zoneFrom: root.highUse
            zone2From: 75
            zone2To: root.highUse
            title: "RAM %"
            readout: usedSensor.formattedValue + " / " + totalSensor.formattedValue
            lightText: "RAM"
            lightOn: root.high
            lightColor: workshopPalette.warn
        }
    }
}
