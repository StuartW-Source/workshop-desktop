// Coolant gauge: CPU temperature (main needle) and GPU junction temperature (thin
// needle), 30-110 °C, with a TEMP warning light. Sensors polled at 2 s.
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
    toolTipMainText: i18n("Temperatures")
    toolTipSubText: "CPU " + Math.round(cpuT) + " °C · GPU " + Math.round(gpuT) + " °C"

    // Warning thresholds. The 9800X3D throttles near 95 °C; RX 9070 junction near 110 °C.
    readonly property real cpuWarn: 90
    readonly property real gpuWarn: 100
    readonly property real cpuT: cpu.value || 0
    readonly property real gpuT: gpu.value || 0
    readonly property bool hot: cpuT >= cpuWarn || gpuT >= gpuWarn

    WorkshopPalette { id: workshopPalette }
    // game mode: hidden on the bar (and its sensors stopped)
    Plasmoid.status: workshopPalette.gameMode ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.ActiveStatus

    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: cpu
        sensorId: "cpu/all/maximumTemperature"
        updateRateLimit: 2000
    }
    Sensors.Sensor {
        enabled: !workshopPalette.gameMode   // game mode: no sampling
        id: gpu
        sensorId: "gpu/gpu0/temp2" // junction
        updateRateLimit: 2000
    }

    compactRepresentation: CompactGauge {
        pal: workshopPalette
        plasmoidItem: root
        text: fmt(root.cpuT, "°")
        widestText: "88°"
        textColor: workshopPalette.needle   // CPU = main needle
        text2: fmt(root.gpuT, "°")  // GPU = second needle, in its colour
        widestText2: "88°"
        dial.from: 30
        dial.to: 110
        dial.startAngle: -90
        dial.sweep: 180
        dial.majorCount: 4
        dial.value: root.cpuT
        dial.secondValue: root.gpuT
        dial.zoneFrom: root.cpuWarn
        dial.lightOn: root.hot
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
            from: 30
            to: 110
            startAngle: -90
            sweep: 180
            majorCount: 8
            labels: ["C", "40", "50", "60", "70", "80", "90", "100", "H"]
            value: root.cpuT
            secondValue: root.gpuT
            zoneFrom: root.cpuWarn
            zone2From: 80
            zone2To: root.cpuWarn
            title: "COOLANT"
            // values coloured like their needles: CPU = main needle, GPU = second needle
            readout: "<font color='" + workshopPalette.needle + "'>CPU " + Math.round(root.cpuT) + "°</font>  "
                     + "<font color='" + workshopPalette.second + "'>GPU " + Math.round(root.gpuT) + "°</font>"
            lightText: "TEMP"
            lightOn: root.hot
        }
    }
}
