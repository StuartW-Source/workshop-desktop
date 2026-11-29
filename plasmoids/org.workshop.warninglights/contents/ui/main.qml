// Dashboard warning lights.
//   TEMP  red    CPU >= 90 °C or GPU junction >= 100 °C      (sensors, 2 s)
//   DISK  amber  less than 10 % free disk space                (sensor, 30 s)
//   UPD   amber  pending updates (`checkupdates`)               (every 30 min)
//   SYS   red    failed systemd units, system or user          (every 5 min)
// In the bar only lit lamps are shown, and the widget hides itself when all is clear. Clicking a
// lamp opens a card listing all four; UPD opens the CachyOS updater (cachy-update) and SYS an
// overview of the failed units (workshop-failed-units), each in a terminal opened by the
// launcher. On the desktop all lamps show.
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
          detail: updates > 0 ? i18np("%1 update pending", "%1 updates pending", updates) : i18n("Up to date"),
          action: i18n("Update"), command: "cachy-update" },
        { key: "SYS", icon: Qt.resolvedUrl("shared/lamp-engine.svg"), color: workshopPalette.danger,
          on: failedUnits > 0,
          detail: failedUnits > 0 ? i18n("Failed units: %1", failedList) : i18n("No failed units"),
          action: i18n("Details"), command: "workshop-failed-units" },
    ]
    readonly property int litCount: lamps.filter(l => l.on).length

    // bar: hidden while nothing is lit (Plasma panels skip HiddenStatus widgets)
    // (`pinned`, not `expanded`: hiding the widget in the same moment its card closes made Plasma
    // lay out a widget it was removing, and crash)
    Plasmoid.status: inPanel && litCount === 0 && !pinned ? PlasmaCore.Types.HiddenStatus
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
    // a lamp's action, in a terminal window opened by the Workshop launcher (outside
    // plasmashell, in the user's terminal); refresh the lamps a little later
    function openAction(lamp) {
        root.run("qdbus6 org.workshop.Launcher /Launcher org.workshop.Launcher.runInTerminal "
                 + "'" + lamp.command.replace(/'/g, "") + "'");
        recheck.restart();
        Qt.callLater(() => { root.expanded = false; });   // after the click has been handled
    }
    // opening the card re-reads the failed units, so a fixed unit doesn't linger (cheap)
    // kept on the bar while its card is open and for a moment after it closes
    property bool pinned: false
    onExpandedChanged: () => {
        if (root.expanded) {
            unpin.stop();
            pinned = true;
            root.run(root.failedCmd);
        } else {
            unpin.restart();
        }
    }
    Timer {
        id: unpin
        interval: 800
        onTriggered: root.pinned = false
    }
    Timer {
        id: recheck
        interval: 120000   // after the update or a fix, look again
        onTriggered: { root.run(root.updatesCmd); root.run(root.failedCmd); }
    }

    // After any install or update (pacman closes its log when it finishes, whoever ran it: the
    // updater, paru, Discover...), check again at once, so the UPD lamp goes out on every bar.
    // A sleeping inotify watcher (workshop-wait-change), no polling.
    readonly property string pacmanWatchCmd: "\"$HOME/.local/bin/workshop-wait-change\" /var/log/pacman.log"
    P5Support.DataSource {
        id: pacmanWatch
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            afterPacman.restart();
        }
        Component.onCompleted: watchPacman()
        function watchPacman() {
            connectSource(root.pacmanWatchCmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
        }
    }
    Timer {   // let pacman's hooks finish, then look again and go back to watching
        id: afterPacman
        interval: 3000
        onTriggered: {
            root.run(root.updatesCmd);
            root.run(root.failedCmd);
            pacmanWatch.watchPacman();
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
    Timer {   // failed services: every 5 minutes is plenty for a warning lamp
        interval: 5 * 60 * 1000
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
            radius: width / 2
            color: lamp.info.on ? Qt.darker(lamp.info.color, 1.35) : workshopPalette.well
            border.color: lamp.info.on ? Qt.lighter(lamp.info.color, 1.2) : workshopPalette.wellEdge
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
        // the lamps pad their own outer (left) side, so when they all go out nothing is left
        // behind in the pill (the island edge padding belongs to the CPU readout next to them)
        readonly property int pad: root.litCount > 0 ? Math.round(Kirigami.Units.smallSpacing * 2.5) : 0
        Layout.minimumWidth: root.litCount > 0 ? lampRow.implicitWidth + pad : 0
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        Layout.fillHeight: true
        Row {
            id: lampRow
            x: parent.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(Kirigami.Units.smallSpacing * 0.75)
            // a fixed set of four (only the lit ones show): rebuilding the list every time a sensor
            // updates would recreate the lamps every 2 s
            Repeater {
                model: 4
                Lamp {
                    required property int index
                    info: root.lamps[index]
                    visible: info.on
                    size: Math.round(lampRow.parent.height * 0.55)
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // the card: one tile per lamp; updates and failed units open their tool when clicked
    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 19
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        spacing: Kirigami.Units.smallSpacing
        Item { Layout.preferredHeight: 2 }
        readonly property color ink: Kirigami.Theme.textColor
        Repeater {
            model: 4   // fixed: the tiles update in place instead of being rebuilt with each sensor reading
            delegate: Rectangle {
                id: tile
                required property int index
                readonly property var modelData: root.lamps[index]
                readonly property bool actionable: !!modelData.command
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.smallSpacing
                Layout.topMargin: 0
                Layout.bottomMargin: 0
                implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 1.4
                radius: 14
                color: actionable && tileMouse.containsMouse ? Qt.rgba(parent.ink.r, parent.ink.g, parent.ink.b, 0.12)
                                                             : Qt.rgba(parent.ink.r, parent.ink.g, parent.ink.b, 0.05)
                Behavior on color { ColorAnimation { duration: 100 } }
                RowLayout {
                    id: row
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing
                    Lamp {
                        info: tile.modelData
                        size: Kirigami.Units.iconSizes.medium
                        Layout.alignment: Qt.AlignVCenter
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: tile.modelData.key
                            color: workshopPalette.dim
                            font.family: Kirigami.Theme.fixedWidthFont.family
                            font.pixelSize: 11
                            font.letterSpacing: 0.6
                        }
                        Text {
                            Layout.fillWidth: true
                            text: tile.modelData.detail
                            color: tile.modelData.on ? Kirigami.Theme.textColor : workshopPalette.dim
                            wrapMode: Text.Wrap
                        }
                    }
                    Text {   // "Update ›", "Details ›"
                        visible: tile.actionable
                        text: tile.modelData.action + "  ›"
                        color: tileMouse.containsMouse ? workshopPalette.accent : workshopPalette.dim
                        font.family: Kirigami.Theme.fixedWidthFont.family
                        font.pixelSize: 12
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    enabled: tile.actionable
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openAction(tile.modelData)
                }
            }
        }
        Item { Layout.preferredHeight: Kirigami.Units.smallSpacing }
    }
}
