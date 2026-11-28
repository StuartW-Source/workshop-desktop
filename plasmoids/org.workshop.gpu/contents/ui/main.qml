// GPU: on the bar a labelled readout (load, junction temperature, a thin load bar); click for
// the full boost gauge (load on the main needle, VRAM on the second, BOOST light at 95 %).
// Load polled at 1 s, VRAM and temperature at 2 s.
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
    toolTipMainText: i18n("GPU")
    toolTipSubText: i18n("Load %1 % · VRAM %2 % · %3 °C", Math.round(load), Math.round(vram), Math.round(temp))

    readonly property real boostLine: 95
    readonly property real load: gpu.value || 0
    readonly property real vram: mem.value || 0
    readonly property real temp: gpuTemp.value || 0

    WorkshopPalette { id: workshopPalette }
    // game mode: hidden on the bar (and its sensors stopped)
    Plasmoid.status: workshopPalette.gameMode ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.ActiveStatus

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: gpu
        sensorId: "gpu/gpu0/usage"
        updateRateLimit: 1000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: mem
        sensorId: "gpu/all/usedPercent" // VRAM used
        updateRateLimit: 2000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: gpuTemp
        sensorId: "gpu/gpu0/temp2" // junction
        updateRateLimit: 2000
    }

    compactRepresentation: CompactReadout {
        pal: workshopPalette
        plasmoidItem: root
        label: "GPU"
        value: root.load
        warnFrom: 80
        dangerFrom: root.boostLine
        showTemp: true
        temp: root.temp
        tempWarn: 90
        tempDanger: 100   // the RX 9070's junction throttles near 110 °C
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
            majorCount: 5
            minorPerMajor: 4
            labels: ["0", "20", "40", "60", "80", "100"]
            value: root.load
            secondValue: root.vram
            zoneFrom: root.boostLine
            zone2From: 80
            zone2To: root.boostLine
            title: "<font color='" + workshopPalette.needle + "'>GPU</font> · <font color='" + workshopPalette.second + "'>VRAM</font>"
            // coloured like the needles: load = main needle, VRAM = second needle
            readout: "<font color='" + workshopPalette.needle + "'>" + Math.round(root.load) + "%</font>  "
                     + "<font color='" + workshopPalette.second + "'>" + Math.round(root.vram) + "%</font>"
            lightText: "BOOST"
            lightOn: root.load >= root.boostLine
        }
    }
}
