// Dashboard warning lights.
//   TEMP  red    CPU >= 90 °C or GPU junction >= 100 °C      (sensors, 2 s)
//   DISK  amber  less than 10 % free disk space                (sensor, 30 s)
//   UPD   amber  pending updates (`checkupdates`)               (every 30 min)
//   SYS   red    failed systemd units, system or user          (every 60 s)
// In the bar only lit lamps are shown, and the widget hides itself when all is clear (the
// popup, opened by clicking a lamp, still lists all four). On the desktop all lamps show.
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
          on: diskFree.status === 2 /* Sensor.Status.Ready */ && diskFree.value < 10,
          detail: i18n("Disk: %1 % free", Math.round(diskFree.value || 0)) },
        { key: "UPD", icon: Qt.resolvedUrl("shared/lamp-service.svg"), color: workshopPalette.warn,
          on: updates > 0,
          detail: i18np("%1 update pending", "%1 updates pending", updates) },
        { key: "SYS", icon: Qt.resolvedUrl("shared/lamp-engine.svg"), color: workshopPalette.danger,
          on: failedUnits > 0,
          detail: failedUnits > 0 ? i18n("Failed units: %1", failedList) : i18n("No failed units") },
    ]
    readonly property int litCount: lamps.filter(l => l.on).length
    readonly property var litLamps: lamps.filter(l => l.on)

    // bar: hidden while nothing is lit (Plasma panels skip HiddenStatus widgets)
    Plasmoid.status: inPanel && litCount === 0 && !expanded ? PlasmaCore.Types.HiddenStatus
                                                             : PlasmaCore.Types.ActiveStatus

    // ---- helper commands -------------------------------------------------------------------
    // prints the exit code, then the count. checkupdates exits 0 = updates, 2 = none, 1 = error
    // (e.g. another instance holds its lock); on error the previous count is kept.
    readonly property string updatesCmd: "out=$(checkupdates 2>/dev/null); echo $?; printf '%s\\n' \"$out\" | grep -c ."
    readonly property string failedCmd: "{ systemctl --failed --no-legend --plain; systemctl --user --failed --no-legend --plain; } 2>/dev/null | awk '{print $1}'"

    // Plasma's executable engine is shared by every widget in plasmashell: identical command
    // strings share one result, which only the first widget to disconnect receives. Each run
    // gets a unique " #tag" so every widget gets its own result.
    function run(cmd) {
        runner.connectSource(cmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const out = (data["stdout"] || "").trim();
            if (source.startsWith(root.updatesCmd + " #")) {
                const [rc, n] = out.split("\n").map(x => parseInt(x));
                if (rc === 0 || rc === 2)
                    root.updates = rc === 2 ? 0 : (n || 0);
            } else if (source.startsWith(root.failedCmd + " #")) {
                const units = out ? out.split("\n") : [];
                root.failedUnits = units.length;
                root.failedList = units.join(", ");
            }
        }
    }
    // Each bar (one per screen) has its own instance; a random start offset keeps them from
    // running checkupdates at the same moment.
    Timer {
        id: updatesTimer
        interval: 2000 + Math.random() * 20000
        running: true
        repeat: true
        onTriggered: {
            interval = 30 * 60 * 1000;
            root.run(root.updatesCmd);
        }
    }
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.failedCmd)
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
            radius: workshopPalette.minimal ? width / 2 : width * 0.22
            color: lamp.info.on ? Qt.darker(lamp.info.color, 1.35) : workshopPalette.well
            border.color: lamp.info.on ? Qt.lighter(lamp.info.color, 1.2) : (workshopPalette.minimal ? workshopPalette.wellEdge : "#2a2d33")
            border.width: 1
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: parent.width * 0.62
            height: width
            source: lamp.info.icon
            isMask: true
            color: lamp.info.on ? "#ffffff" : workshopPalette.wellInk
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
                model: root.litLamps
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
