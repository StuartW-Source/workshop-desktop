// CPU: on the bar a labelled readout (load, hottest core temperature, a thin load bar); click
// for the CPU card (load large, a one-minute graph, temperatures, clocks, user/system split).
// Load polled at 1 s, temperature at 2 s; the card's extra sensors only while it's open.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.plasma5support as P5Support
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

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: avgTemp
        sensorId: "cpu/all/averageTemperature"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: avgFreq
        sensorId: "cpu/all/averageFrequency"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: maxFreq
        sensorId: "cpu/all/maximumFrequency"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: userUse
        sensorId: "cpu/all/user"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: sysUse
        sensorId: "cpu/all/system"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: cores
        sensorId: "cpu/all/coreCount"   // logical cores (threads)
        updateRateLimit: 60000
    }

    // the processor's model name, read once (the sensor only says "All")
    property string model: ""
    P5Support.DataSource {
        engine: "executable"
        connectedSources: root.expanded && root.model === "" ? ["sed -n 's/^model name[^:]*: //p;T;q' /proc/cpuinfo #workshop-cpu-model"] : []
        onNewData: (source, data) => { root.model = (data["stdout"] || "").trim().replace(/ \d+-Core Processor$/, ""); }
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
            procMetric: "cpu"
            procActive: root.expanded
            label: "CPU"
            subtitle: root.model
            value: root.load
            secondText: Math.round(root.temp) + "°"
            secondColor: root.temp >= 90 ? workshopPalette.danger : root.temp >= 80 ? workshopPalette.warn : Kirigami.Theme.textColor
            history: root.history
            warnFrom: 70
            dangerFrom: root.redLine
            stats: [
                { label: "HOTTEST", value: Math.round(root.temp) + " °C" },
                { label: "AVERAGE", value: Math.round(avgTemp.value || 0) + " °C" },
                { label: "CLOCK", value: avgFreq.formattedValue || "–" },
                { label: "PEAK CLOCK", value: maxFreq.formattedValue || "–" },
                { label: "USER · SYSTEM", value: Math.round(userUse.value || 0) + "% · " + Math.round(sysUse.value || 0) + "%" },
                { label: "THREADS", value: String(cores.value || "–") }
            ]
        }
    }
}
