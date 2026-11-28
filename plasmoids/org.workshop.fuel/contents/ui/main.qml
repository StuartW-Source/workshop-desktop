// RAM: on the bar a labelled readout (memory in use, a thin bar); click for the memory card
// (use large, a one-minute graph, what's in use, applications, cache, free, swap).
// Polled every 2 s; the card's extra sensors only while it's open.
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

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: appMem
        sensorId: "memory/physical/application"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: cacheMem
        sensorId: "memory/physical/cache"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: freeMem
        sensorId: "memory/physical/free"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: swapUsed
        sensorId: "memory/swap/used"
        updateRateLimit: 2000
    }

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode && root.expanded   // only while the card is open
        id: swapTotal
        sensorId: "memory/swap/total"
        updateRateLimit: 60000
    }

    // the last minute, for the card's graph (sampled only outside game mode)
    property var history: []
    Timer {
        interval: 2000
        repeat: true
        running: !workshopPalette.gameMode
        onTriggered: {
            const h = root.history.slice(-29);
            h.push(root.usedPct);
            root.history = h;
        }
    }

    compactRepresentation: CompactReadout {
        pal: workshopPalette
        plasmoidItem: root
        label: "RAM"
        value: root.usedPct
        warnFrom: 80
        dangerFrom: root.highUse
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
            label: "RAM"
            subtitle: (usedSensor.formattedValue || "–") + " of " + (totalSensor.formattedValue || "–") + " in use"
            value: root.usedPct
            history: root.history
            historyLength: 30   // one sample every 2 s
            warnFrom: 80
            dangerFrom: root.highUse
            stats: [
                { label: "APPLICATIONS", value: appMem.formattedValue || "–" },
                { label: "CACHE", value: cacheMem.formattedValue || "–" },
                { label: "FREE", value: freeMem.formattedValue || "–" },
                { label: "SWAP", value: (swapUsed.formattedValue || "–") + " · " + Math.round(100 * (swapUsed.value || 0) / Math.max(1, swapTotal.value || 1)) + "%" }
            ]
        }
    }
}
