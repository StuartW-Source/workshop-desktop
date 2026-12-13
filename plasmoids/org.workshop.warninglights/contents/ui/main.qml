// Dashboard warning lights.
//   TEMP  red    CPU >= 90 °C or GPU edge >= 90 °C            (sensors, 2 s)
//   DISK  amber  less than 10 % free disk space                (sensor, 30 s)
//   UPD   amber  pending updates (`checkupdates`)               (every 30 min)
//   SYS   red    failed systemd units, system or user          (every minute)
// In the bar only lit lamps are shown (with none lit, one dim unlit lamp: the widget is never
// hidden, see below). Clicking it opens a card listing all four: DISK opens a Storage
// page (disk use and what's taking space, with clean-ups), UPD an Updates page (what's pending,
// and Update now: the CachyOS updater), SYS the failed-units overview; commands run in a
// terminal opened by the launcher (workshop-storage, workshop-failed-units, cachy-update).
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
    // the warnings, then every drive
    toolTipSubText: lamps.filter(l => l.on && l.key !== "DISK").map(l => l.detail).concat(fx.stale.length ? [i18n("%1 not loading: rebuild needed", fx.stale.map(x => x.name).join(", "))] : []).concat(diskLines).join("\n")

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor { id: cpuT; sensorId: "cpu/all/maximumTemperature"; updateRateLimit: 2000 }
    Sensors.Sensor { id: gpuT; sensorId: "gpu/gpu0/temperature"; updateRateLimit: 2000 }   // edge

    // every mounted drive (workshop-storage disks: quick), read at start, each minute and on hover
    property var disks: []
    readonly property string disksCmd: "\"$HOME/.local/bin/workshop-storage\" disks"
    readonly property var fullDisks: disks.filter(d => !d.removable && d.percent > 90)
    readonly property var diskLines: disks.map(d => i18n("%1: %2 free of %3 (%4 % used)", d.name, size(d.size - d.used), size(d.size), d.percent))
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.run(root.disksCmd) }

    property int updates: 0
    property int failedUnits: 0
    property string failedList: ""

    readonly property var lamps: [
        { key: "TEMP", icon: Qt.resolvedUrl("shared/lamp-coolant.svg"), color: workshopPalette.danger,
          on: (cpuT.value || 0) >= 90 || (gpuT.value || 0) >= 90,
          detail: i18n("Temperature: CPU %1 °C, GPU edge %2 °C", Math.round(cpuT.value || 0), Math.round(gpuT.value || 0)) },
        { key: "DISK", icon: Qt.resolvedUrl("shared/lamp-fuel.svg"), color: workshopPalette.warn,
          on: fullDisks.length > 0,   // a fixed drive over 90 % full (not USB sticks)
          detail: disks.length ? disks.map(d => i18n("%1 %2 % free", d.name, 100 - d.percent)).join(" · ") : i18n("Reading the drives…"),
          action: i18n("Storage"), page: "storage" },
        { key: "UPD", icon: Qt.resolvedUrl("shared/lamp-service.svg"), color: workshopPalette.warn,
          on: updates > 0,
          detail: updates > 0 ? i18np("%1 update pending", "%1 updates pending", updates) : i18n("Up to date"),
          action: i18n("Review"), page: "updates" },
        { key: "SYS", icon: Qt.resolvedUrl("shared/lamp-engine.svg"), color: workshopPalette.danger,
          on: failedUnits > 0,
          detail: failedUnits > 0 ? i18n("Failed units: %1", failedList) : i18n("No failed units"),
          action: i18n("Details"), command: "workshop-failed-units" },
    ]
    readonly property int litCount: lamps.filter(l => l.on).length

    // The widget never leaves the bar: with nothing lit it shows one dim, unlit lamp at the
    // start of its pill. Hiding it made Panel Colorizer lose track of which widget starts the pill (its
    // end went square, or a gap was left), and hiding it as its card closed crashed Plasma.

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
            } else if (source.startsWith(root.fxCmd + " #")) {
                try { root.fx = JSON.parse(out); } catch (e) {}
            } else if (source.startsWith(root.disksCmd + " #")) {
                try { root.disks = JSON.parse(out).disks || []; } catch (e) {}
            } else if (source.startsWith(root.storageCmd + " #")) {
                try { root.storage = JSON.parse(out); } catch (e) { root.storage = { disks: [], items: [] }; }
            } else if (source.startsWith(root.snapCmd + " #")) {
                try { root.snaps = JSON.parse(out); } catch (e) {}
            } else if (source.startsWith(root.updatesListCmd + " #")) {
                try { const d = JSON.parse(out); root.updateList = d.updates; root.updateGuard = d.guard || null; } catch (e) { root.updateList = []; root.updateGuard = null; }
                root.updates = root.updateList.filter(u => u.source === "repo").length;
            }
        }
    }
    // A command from the card, run by the Workshop launcher (outside plasmashell): in a terminal
    // (anything that may ask for your password), or as an app. Refresh the lamps a little later.
    function runCommand(cmd, gui) {
        root.run("qdbus6 org.workshop.Launcher /Launcher org.workshop.Launcher."
                 + (gui ? "runDetached " : "runInTerminal ") + "'" + cmd.replace(/'/g, "") + "'");
        recheck.restart();
        Qt.callLater(() => { root.expanded = false; });   // after the click has been handled
    }
    function openAction(lamp) {
        if (lamp.page) {   // a page of the card: storage or updates
            root.page = lamp.page;
            if (lamp.page === "storage") { root.storage = null; root.run(root.storageCmd); }
            else { root.updateList = null; root.run(root.updatesListCmd); root.run(root.snapCmd); }
        } else {
            root.runCommand(lamp.command, false);
        }
    }
    // the card's pages, and what they show (measured only when a page opens)
    property string page: "main"
    property var storage: null
    property var updateList: null
    property var updateGuard: null          // set when this update brings a new KWin: the effects need rebuilding
    // KWin effects that are on but not loading (an update built them for an older KWin)
    property var fx: ({ stale: [], command: "" })
    readonly property string fxCmd: "\"$HOME/.local/bin/workshop-storage\" effects"
    readonly property string storageCmd: "\"$HOME/.local/bin/workshop-storage\" storage"
    property var snaps: ({ snapshots: [], error: "" })
    readonly property string snapCmd: "\"$HOME/.local/bin/workshop-snapshots\" list 3"
    readonly property string updatesListCmd: "\"$HOME/.local/bin/workshop-storage\" updates"
    function size(b) {
        return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GiB"
             : b >= 1048576 ? Math.round(b / 1048576) + " MiB" : b > 0 ? Math.round(b / 1024) + " KiB" : "–";
    }
    // opening the card re-reads the failed units, so a fixed unit doesn't linger (cheap);
    // closing it goes back to its first page
    onExpandedChanged: () => {
        if (root.expanded)
            root.run(root.failedCmd);
        else
            root.page = "main";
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
    Timer {   // failed services: once a minute (two quick systemctl calls), so every bar agrees soon
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { root.run(root.failedCmd); root.run(root.fxCmd); }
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
        // The first widget of its pill, always (Panel Colorizer rounds the pill's end on it and
        // gives it the edge padding): lit lamps sit in it with a little space on their right
        // before the CPU readout; with nothing lit, one unlit lamp, dim, so the card (updates,
        // storage, services) is always one easy click away.
        readonly property int pad: Math.round(Kirigami.Units.smallSpacing * 1.5)
        Layout.minimumWidth: lampRow.implicitWidth + pad + 3
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        Layout.fillHeight: true
        Row {
            id: lampRow
            x: 3   // off the pill's rounded edge (the lamps' glow is wider than the lamp)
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
            Lamp {   // all clear: an unlit lamp, brighter on hover or while the card is open
                visible: root.litCount === 0
                info: ({ key: "OK", icon: Qt.resolvedUrl("shared/lamp-engine.svg"), color: workshopPalette.ok, on: false })
                size: Math.round(lampRow.parent.height * 0.55)
                opacity: lampMouse.containsMouse || root.expanded ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }
        MouseArea {
            id: lampMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.run(root.disksCmd)   // fresh figures for the tooltip
            onClicked: root.expanded = !root.expanded
        }
    }

    // ---- the card --------------------------------------------------------------------------
    // main: one tile per lamp (Storage and Review open pages, Details the failed-units overview)
    // storage: disk use and what's taking space, each with its clean-up
    // updates: what's waiting to update, and Update now
    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 21
        Layout.minimumWidth: Kirigami.Units.gridUnit * 17
        // the popup follows each page's height (minimum and preferred both, or Plasma keeps the
        // size the popup opened with)
        readonly property real pageHeight: Math.min(pages.item ? pages.item.implicitHeight : Kirigami.Units.gridUnit * 10,
                                                    Kirigami.Units.gridUnit * 34)
        Layout.minimumHeight: pageHeight
        Layout.preferredHeight: pageHeight
        Layout.maximumHeight: pageHeight

        Loader {
            id: pages
            anchors.fill: parent
            sourceComponent: root.page === "storage" ? storagePage : root.page === "updates" ? updatesPage : mainPage
        }

        // a tile's soft background, a page header, a pill button
        component Tile: Rectangle {
            property bool hot: false
            radius: 14
            color: hot ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12) : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        component Header: RowLayout {
            property string title
            property string sub: ""
            signal refresh()
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                width: 30; height: 30; radius: 15
                color: backMouse.containsMouse ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12) : "transparent"
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    source: Qt.resolvedUrl("shared/wi-back.svg")
                    isMask: true
                    color: Kirigami.Theme.textColor
                }
                MouseArea { id: backMouse; anchors.fill: parent; hoverEnabled: true; onClicked: root.page = "main" }
            }
            Text {
                text: parent.title
                color: Kirigami.Theme.textColor
                font.family: Kirigami.Theme.fixedWidthFont.family
                font.pixelSize: 16
                font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                text: parent.sub
                color: workshopPalette.dim
                font.family: Kirigami.Theme.fixedWidthFont.family
                font.pixelSize: 12
                elide: Text.ElideRight
            }
            Text {
                text: "↻"
                color: refreshMouse.containsMouse ? workshopPalette.accent : workshopPalette.dim
                font.pixelSize: 18
                MouseArea { id: refreshMouse; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: parent.parent.refresh() }
            }
        }
        component Pill: Rectangle {
            property string text
            property bool strong: false
            signal clicked()
            implicitWidth: pillText.implicitWidth + 24
            implicitHeight: 28
            radius: 14
            color: strong ? (pillMouse.containsMouse ? Qt.lighter(workshopPalette.accent, 1.12) : workshopPalette.accent)
                          : (pillMouse.containsMouse ? Qt.rgba(workshopPalette.accent.r, workshopPalette.accent.g, workshopPalette.accent.b, 0.25)
                                                     : Qt.rgba(workshopPalette.accent.r, workshopPalette.accent.g, workshopPalette.accent.b, 0.14))
            Text {
                id: pillText
                anchors.centerIn: parent
                text: parent.text
                color: parent.strong ? "#ffffff" : Kirigami.Theme.textColor
                font.family: Kirigami.Theme.fixedWidthFont.family
                font.pixelSize: 12
            }
            MouseArea { id: pillMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
        }

        // a notice across the card: text, and optionally a button (the update guard, the rebuild prompt)
        component Notice: Tile {
            id: notice
            property string title
            property string text
            property string command: ""
            property string button: ""
            signal act()
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            implicitHeight: noticeCol.implicitHeight + Kirigami.Units.largeSpacing * 1.6
            border.color: Qt.rgba(workshopPalette.warn.r, workshopPalette.warn.g, workshopPalette.warn.b, 0.7)
            border.width: 1
            ColumnLayout {
                id: noticeCol
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: 4
                Text { text: notice.title; color: workshopPalette.warn; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap }
                Text { text: notice.text; color: Kirigami.Theme.textColor; Layout.fillWidth: true; wrapMode: Text.Wrap; font.pixelSize: 12; opacity: 0.85 }
                Text {
                    visible: notice.command !== ""
                    text: notice.command
                    color: workshopPalette.dim
                    font.family: Kirigami.Theme.fixedWidthFont.family
                    font.pixelSize: 11
                    Layout.fillWidth: true
                    wrapMode: Text.WrapAnywhere
                }
                Pill { visible: notice.button !== ""; text: notice.button; strong: true; onClicked: notice.act() }
            }
        }

        // ---- main: the four lamps ----
        Component {
            id: mainPage
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Item { Layout.preferredHeight: 2 }
                Notice {   // after a KWin update: Better Blur and Rounded Corners have to be rebuilt
                    visible: root.fx.stale.length > 0
                    title: i18n("%1 not loading", root.fx.stale.map(x => x.name).join(" and "))
                    text: i18n("A KWin update leaves effects built for the old one switched off. Rebuild them (it asks for your password), then log out and in.")
                    command: root.fx.command
                    button: i18n("Rebuild now")
                    onAct: root.runCommand(root.fx.command, false)
                }
                Repeater {
                    model: 4   // fixed: the tiles update in place instead of being rebuilt with each sensor reading
                    delegate: Tile {
                        id: tile
                        required property int index
                        readonly property var modelData: root.lamps[index]
                        readonly property bool actionable: !!(modelData.command || modelData.page)
                        hot: actionable && tileMouse.containsMouse
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 1.4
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
                            Text {   // "Storage ›", "Review ›", "Details ›"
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

        // ---- storage ----
        Component {
            id: storagePage
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Header {
                    title: "Storage"
                    sub: root.storage ? "" : "measuring…"
                    onRefresh: { root.storage = null; root.run(root.storageCmd); }
                }
                Repeater {   // the disk(s): use as a bar
                    model: root.storage ? root.storage.disks : []
                    delegate: Tile {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        implicitHeight: 58
                        Text {
                            x: 14; y: 10
                            text: modelData.name + "  " + modelData.percent + "% used"
                            color: Kirigami.Theme.textColor
                            font.family: Kirigami.Theme.fixedWidthFont.family
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 14; y: 10
                            text: root.size(modelData.size - modelData.used) + " free"
                            color: workshopPalette.dim
                            font.family: Kirigami.Theme.fixedWidthFont.family
                            font.pixelSize: 12
                        }
                        Rectangle {
                            x: 14; y: 36
                            width: parent.width - 28; height: 6; radius: 3
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                            Rectangle {
                                height: parent.height; radius: parent.radius
                                width: parent.width * Math.min(1, modelData.percent / 100)
                                color: modelData.percent >= 90 ? workshopPalette.danger : modelData.percent >= 80 ? workshopPalette.warn : workshopPalette.accent
                            }
                        }
                    }
                }
                Repeater {   // what's taking space, each with its clean-up
                    model: root.storage ? root.storage.items : []
                    delegate: Tile {
                        id: item
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        implicitHeight: itemRow.implicitHeight + 18
                        RowLayout {
                            id: itemRow
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 10
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: item.modelData.label
                                    color: Kirigami.Theme.textColor
                                    font.pixelSize: 13
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: item.modelData.detail
                                    color: workshopPalette.dim
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                text: item.modelData.bytes > 0 ? root.size(item.modelData.bytes) : (item.modelData.count ? String(item.modelData.count) : "")
                                color: Kirigami.Theme.textColor
                                font.family: Kirigami.Theme.fixedWidthFont.family
                                font.pixelSize: 13
                            }
                            Pill {
                                visible: !!item.modelData.command
                                text: item.modelData.action
                                onClicked: root.runCommand(item.modelData.command, !!item.modelData.gui)
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    visible: !!root.storage
                    text: "Clean-ups run in a terminal; those that need your password ask there."
                    color: workshopPalette.dim
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }
        }

        // ---- updates ----
        Component {
            id: updatesPage
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Header {
                    title: "Updates"
                    sub: root.updateList === null ? "checking…" : root.updateList.length + " pending"
                    onRefresh: { root.updateList = null; root.run(root.updatesListCmd); }
                }
                Notice {   // this update brings a new KWin
                    visible: !!root.updateGuard
                    title: i18n("This update includes %1", root.updateGuard ? root.updateGuard.because.join(", ") : "")
                    text: i18n("%1 were built for the current KWin: after updating they stop loading until rebuilt (blur and corners switch off). This card will offer to rebuild them.", root.updateGuard ? root.updateGuard.effects.join(" and ") : "")
                }
                Tile {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    Layout.preferredHeight: Math.min(list.contentHeight + 16, Kirigami.Units.gridUnit * 18)
                    visible: !!root.updateList && root.updateList.length > 0
                    ListView {
                        id: list
                        anchors.fill: parent
                        anchors.margins: 8
                        clip: true
                        model: root.updateList || []
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: RowLayout {
                            required property var modelData
                            width: list.width
                            height: 24
                            spacing: 8
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: Kirigami.Theme.textColor
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: modelData.source === "aur"
                                text: "AUR"
                                color: workshopPalette.accent
                                font.family: Kirigami.Theme.fixedWidthFont.family
                                font.pixelSize: 10
                            }
                            Text {
                                text: modelData.from + " → " + modelData.to
                                color: workshopPalette.dim
                                font.family: Kirigami.Theme.fixedWidthFont.family
                                font.pixelSize: 11
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    visible: !!root.updateList && root.updateList.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    text: "Everything is up to date."
                    color: workshopPalette.dim
                    font.family: Kirigami.Theme.fixedWidthFont.family
                    font.pixelSize: 13
                }
                Notice {   // snapper won't let this user read snapshots yet
                    visible: root.snaps.error === "permission"
                    title: i18n("Snapshots are hidden from you")
                    text: i18n("CachyOS takes a snapshot before and after every update. To list them here, allow your user in snapper (it asks for your password).")
                    command: root.snaps.fix || ""
                    button: i18n("Allow")
                    onAct: root.runCommand(root.snaps.fix, false)
                }
                Tile {   // the newest snapshots: if an update goes wrong, this is what you roll back to
                    visible: root.snaps.error === "" && root.snaps.snapshots.length > 0
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    Layout.preferredHeight: snapCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                    ColumnLayout {
                        id: snapCol
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        spacing: 2
                        Text { text: i18n("Latest snapshots (roll back from Btrfs Assistant or snapper)"); color: workshopPalette.dim; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                        Repeater {
                            model: root.snaps.snapshots
                            delegate: Text {
                                required property var modelData
                                Layout.fillWidth: true
                                text: (modelData.type === "pre" ? i18n("Before") : modelData.type === "post" ? i18n("After") : i18n("Snapshot"))
                                      + " · " + modelData.date.slice(5, 16).replace("-", "/").replace(" ", "  ")
                                      + (modelData.description ? "  ·  " + modelData.description : "")
                                color: Kirigami.Theme.textColor
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    Text {
                        Layout.fillWidth: true
                        text: "The updater shows the news first and asks before installing."
                        color: workshopPalette.dim
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                    Pill {
                        visible: !!root.updateList && root.updateList.length > 0
                        text: "Update now"
                        strong: true
                        onClicked: root.runCommand("cachy-update", false)
                    }
                }
            }
        }
    }
}
