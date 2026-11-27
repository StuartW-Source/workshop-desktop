// Dashboard warning lights.
//   TEMP  red    CPU >= 90 °C or GPU junction >= 100 °C      (sensors, 2 s)
//   DISK  amber  less than 10 % free disk space                (sensor, 30 s)
//   UPD   amber  pending updates (`checkupdates`)               (every 30 min)
//   SYS   red    failed systemd units, system or user          (every 60 s)
// Unlit lamps stay faintly visible, like a real cluster. Click for details.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import "shared"

PlasmoidItem {
    id: root

    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                    || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: litCount === 0 ? i18n("All clear") : i18np("%1 warning", "%1 warnings", litCount)
    toolTipSubText: lamps.filter(l => l.on).map(l => l.detail).join("\n")

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor { id: cpuT; sensorId: "cpu/all/maximumTemperature"; updateRateLimit: 2000 }
    Sensors.Sensor { id: gpuT; sensorId: "gpu/gpu0/temp2"; updateRateLimit: 2000 }
    Sensors.Sensor { id: diskFree; sensorId: "disk/all/freePercent"; updateRateLimit: 30000 }

    property int updates: 0
    property int failedUnits: 0
    property string failedList: ""

    readonly property var lamps: [
        { key: "TEMP", icon: Qt.resolvedUrl("shared/lamp-coolant.svg"), color: workshopPalette.danger,
          on: (cpuT.value || 0) >= 90 || (gpuT.value || 0) >= 100,
          detail: i18n("Temperature: CPU %1 °C, GPU %2 °C", Math.round(cpuT.value || 0), Math.round(gpuT.value || 0)) },
        { key: "DISK", icon: Qt.resolvedUrl("shared/lamp-fuel.svg"), color: workshopPalette.warn,
          on: diskFree.value !== undefined && diskFree.value < 10,
          detail: i18n("Disk: %1 % free", Math.round(diskFree.value || 0)) },
        { key: "UPD", icon: Qt.resolvedUrl("shared/lamp-service.svg"), color: workshopPalette.warn,
          on: updates > 0,
          detail: i18np("%1 update pending", "%1 updates pending", updates) },
        { key: "SYS", icon: Qt.resolvedUrl("shared/lamp-engine.svg"), color: workshopPalette.danger,
          on: failedUnits > 0,
          detail: failedUnits > 0 ? i18n("Failed units: %1", failedList) : i18n("No failed units") },
    ]
    readonly property int litCount: lamps.filter(l => l.on).length

    // ---- helper commands -------------------------------------------------------------------
    readonly property string updatesCmd: "checkupdates 2>/dev/null | wc -l"
    readonly property string failedCmd: "{ systemctl --failed --no-legend --plain; systemctl --user --failed --no-legend --plain; } 2>/dev/null | awk '{print $1}'"

    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const out = (data["stdout"] || "").trim();
            if (source === root.updatesCmd) {
                root.updates = parseInt(out) || 0;
            } else if (source === root.failedCmd) {
                const units = out ? out.split("\n") : [];
                root.failedUnits = units.length;
                root.failedList = units.join(", ");
            }
        }
    }
    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: runner.connectSource(root.updatesCmd)
    }
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: runner.connectSource(root.failedCmd)
    }

    // ---- one lamp -----------------------------------------------------------------------------
    component Lamp: Item {
        id: lamp
        required property var info
        property real size: Kirigami.Units.iconSizes.medium
        implicitWidth: size
        implicitHeight: size
        Rectangle { // glow
            anchors.centerIn: parent
            width: parent.width * 1.5
            height: width
            radius: width / 2
            color: lamp.info.color
            opacity: lamp.info.on ? 0.22 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
        Rectangle {
            anchors.fill: parent
            radius: width * 0.22
            color: lamp.info.on ? Qt.darker(lamp.info.color, 1.35) : "#0e0f11"
            border.color: lamp.info.on ? Qt.lighter(lamp.info.color, 1.2) : "#2a2d33"
            border.width: 1
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: parent.width * 0.62
            height: width
            source: lamp.info.icon
            isMask: true
            color: lamp.info.on ? "#ffffff" : "#3b3f47"
        }
    }

    compactRepresentation: Item {
        Layout.minimumWidth: lampRow.implicitWidth
        Layout.preferredWidth: lampRow.implicitWidth
        Layout.fillHeight: true
        Row {
            id: lampRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.lamps
                Lamp {
                    required property var modelData
                    info: modelData
                    size: Math.round(lampRow.parent.height * 0.62)
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.preferredHeight: grid.implicitHeight + Kirigami.Units.largeSpacing * 2
        GridLayout {
            id: grid
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
            columns: 2
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.largeSpacing
            Repeater {
                model: root.lamps
                delegate: Lamp {
                    required property var modelData
                    info: modelData
                    Layout.row: index
                    required property int index
                }
            }
            Repeater {
                model: root.lamps
                delegate: Text {
                    required property var modelData
                    required property int index
                    Layout.row: index
                    Layout.column: 1
                    Layout.fillWidth: true
                    text: modelData.detail
                    color: modelData.on ? workshopPalette.ink : workshopPalette.dim
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
