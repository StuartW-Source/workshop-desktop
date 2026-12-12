// GPU: on the bar a labelled readout (load, edge temperature, a thin load bar); click for
// the GPU card (load large, a one-minute graph, edge and junction temperatures, VRAM, power, clock, fan).
// Load polled at 1 s, VRAM and temperature at 2 s; the card's extra sensors only while it's open.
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
        sensorId: "gpu/gpu0/temperature" // edge: the temperature GPUs are normally monitored by
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: junctionTemp
        sensorId: "gpu/gpu0/temp2" // junction: runs 20-40 °C above the edge under load
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: vramUsed
        sensorId: "gpu/gpu0/usedVram"
        updateRateLimit: 2000
    }


    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: power
        sensorId: "gpu/gpu0/power1"   // package power (PPT)
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: clock
        sensorId: "gpu/gpu0/coreFrequency"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: fan
        sensorId: "gpu/gpu0/fan1"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: gpuName
        sensorId: "gpu/gpu0/name"
        updateRateLimit: 60000
    }

    // the last minute, for the card's graph (sampled only outside game mode)
    property var history: []
    Timer {
        interval: 1000
        repeat: true
        running: !workshopPalette.gameMode
        onTriggered: {
            const h = root.history.slice(-59);
            h.push(root.load);
            root.history = h;
        }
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
        tempWarn: 80
        tempDanger: 90    // the edge sensor; the card's junction line is allowed to run hotter
    }

    fullRepresentation: Item {
        Layout.preferredWidth: vitals.width + 28
        Layout.preferredHeight: vitals.implicitHeight + 28
        Layout.minimumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        VitalsCard {
            id: vitals
            x: 14
            y: 14
            width: 340
            pal: workshopPalette
            procMetric: "gpu"
            procActive: root.expanded
            label: "GPU"
            subtitle: (gpuName.value || "").replace(/^.*\[(.*)\].*$/, "$1")
            value: root.load
            secondText: Math.round(root.temp) + "°"
            secondColor: root.temp >= 90 ? workshopPalette.danger : root.temp >= 80 ? workshopPalette.warn : Kirigami.Theme.textColor
            history: root.history
            warnFrom: 80
            dangerFrom: root.boostLine
            stats: [
                { label: "EDGE", value: Math.round(root.temp) + " °C" },
                { label: "JUNCTION", value: Math.round(junctionTemp.value || 0) + " °C",
                  color: (junctionTemp.value || 0) >= 105 ? workshopPalette.danger : (junctionTemp.value || 0) >= 95 ? workshopPalette.warn : undefined },
                { label: "VRAM", value: (vramUsed.formattedValue || "–") + " · " + Math.round(root.vram) + "%" },
                { label: "POWER", value: power.formattedValue || "–" },
                { label: "CLOCK", value: clock.formattedValue || "–" },
                { label: "FAN", value: fan.formattedValue || "–" }
            ]
        }
    }
}
