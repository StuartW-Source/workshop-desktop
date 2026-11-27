// Fuel gauge: free disk space as an E-F sweep (full tank = lots of free space), with a
// FUEL light below 10 % free. Disk usage changes slowly, so the sensor is polled every 30 s.
// This machine has no battery; a battery mode can be added later for laptops.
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
    toolTipMainText: i18n("Disk space")
    toolTipSubText: freeSensor.formattedValue + " " + i18n("free") + " (" + Math.round(freePct) + " %)"

    readonly property real lowFuel: 10
    readonly property real freePct: freePctSensor.value || 0
    // status Ready = real data; before that value reads 0, which would light FUEL falsely
    readonly property bool low: freePctSensor.status === 2 /* Sensor.Status.Ready */ && freePct < lowFuel

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor {
        id: freePctSensor
        sensorId: "disk/all/freePercent"
        updateRateLimit: 30000
    }
    Sensors.Sensor {
        id: freeSensor
        sensorId: "disk/all/free"
        updateRateLimit: 30000
    }

    compactRepresentation: CompactGauge {
        pal: workshopPalette
        plasmoidItem: root
        text: Math.round(root.freePct) + "%"
        widestText: "100%"
        dial.startAngle: -60
        dial.sweep: 120
        dial.majorCount: 2
        dial.value: root.freePct
        dial.zoneFrom: 0
        dial.zoneTo: root.lowFuel
        dial.lightOn: root.low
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
            labels: ["E", "", "½", "", "F"]
            value: root.freePct
            zoneFrom: 0
            zoneTo: root.lowFuel
            title: "FUEL"
            readout: freeSensor.formattedValue
            lightText: "FUEL"
            lightOn: root.low
            lightColor: workshopPalette.warn
        }
    }
}
