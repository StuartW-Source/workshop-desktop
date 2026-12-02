// Theme switcher: a lamp per theme (Graphite, Mist, Midnight, Crimson, Forest, Lightning, Amethyst, XP).
// Runs `workshop-theme <name>`, which cross-fades the whole desktop into the new theme.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "shared"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: i18n("Theme: %1", titleOf(current))
    toolTipSubText: busy ? i18n("Switching…") : i18n("Click a lamp to switch theme")

    WorkshopPalette {   // in the tray: watch the theme files instead of waiting for a stamp
        id: workshopPalette
        watch: true
        onThemeFilesChanged: { root.run(root.readCmd); root.run(root.autoCmd); root.run(root.styleCmd); }
    }

    // every theme in presets/themes (workshop-theme list --json), so a new theme shows up by
    // itself; this built-in list only fills the moment before the first read
    readonly property string listCmd: "\"$HOME/.local/bin/workshop-theme\" list --json"
    property var themes: [
        { name: "graphite", title: "Graphite", color: "#2b2d31", ring: "#e6e7ea", base: "#141518", accent: "#d4d7dd" },
        { name: "mist", title: "Mist", color: "#eceef1", ring: "#5b5f66", base: "#eceef1", accent: "#2b2e34" },
        { name: "midnight", title: "Midnight", color: "#1f2d4a", ring: "#7aa2f7", base: "#0f1522", accent: "#7aa2f7" },
        { name: "crimson", title: "Crimson", color: "#5a0f1a", ring: "#ef3e55", base: "#22090d", accent: "#ef3e55" },
        { name: "forest", title: "Forest", color: "#1b3326", ring: "#5fbf8a", base: "#101814", accent: "#5fbf8a" },
        { name: "lightning", title: "Lightning", color: "#13243b", ring: "#f0a830", base: "#0a1626", accent: "#f0a830" },
        { name: "amethyst", title: "Amethyst", color: "#2a1440", ring: "#c45ce6", base: "#150a21", accent: "#c45ce6" },
        { name: "xp", title: "XP", color: "#2459d6", ring: "#5cbd47", base: "#2459d6", accent: "#5cbd47" },
    ]
    function titleOf(n) {
        const t = themes.find(t => t.name === n);
        return t ? t.title : n;
    }

    property string current: ""
    property bool busy: false

    readonly property string tool: "\"$HOME/.local/bin/workshop-theme\""
    readonly property string readCmd: "cat \"$HOME/.config/workshop/theme\" 2>/dev/null"

    // unique " #tag" per run: Plasma's executable engine is shared by all widgets
    function run(cmd) {
        runner.connectSource(cmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const src = source.replace(/ #\d+$/, "");
            if (src === root.listCmd) {
                try { const l = JSON.parse(data["stdout"]); if (l.length) root.themes = l; } catch (e) {}
            } else if (src === root.readCmd) {
                root.current = (data["stdout"] || "").trim();
            } else if (src === root.styleCmd) {
                root.style = (data["stdout"] || "").trim() || "theme";
            } else if (src === root.autoCmd) {
                try { root.auto = JSON.parse(data["stdout"]); } catch (e) {}
            } else if (src.indexOf(" delete ") >= 0) {   // a theme was deleted (or refused): show the list as it is now
                root.busy = false;
                root.deleting = "";
                root.run(root.listCmd);
                root.run(root.readCmd);
            } else if (src.indexOf(" auto ") >= 0) {
                root.run(root.autoCmd);
                root.run(root.readCmd);
            } else {
                root.busy = false;
                root.run(root.readCmd);
            }
        }
    }
    // A theme switch reaches this through workshopPalette.themeFilesChanged (see the top); the
    // day/night schedule is read at start and whenever the popup opens (no polling).
    Component.onCompleted: { root.run(root.listCmd); root.run(root.readCmd); root.run(root.autoCmd); root.run(root.styleCmd); }
    onExpandedChanged: () => { if (root.expanded) { root.run(root.listCmd); root.run(root.readCmd); root.run(root.autoCmd); root.run(root.styleCmd); } }

    // ---- look: each theme's own, or every theme in the classic or the Kissa style ----
    readonly property string styleCmd: tool + " style"
    property string style: "theme"
    readonly property var styles: [
        { key: "theme", label: i18n("Theme's own") },
        { key: "classic", label: i18n("Classic") },
        { key: "kissa", label: i18n("Kissa") },
    ]
    // never stuck: a switch that doesn't report back (killed, or Plasma restarted around it) frees
    // the switcher after a while
    Timer {
        id: busyGuard
        interval: 90000
        onTriggered: { root.busy = false; root.run(root.readCmd); }
    }
    onBusyChanged: busy ? busyGuard.restart() : busyGuard.stop()
    function setStyle(key) {
        if (busy || key === style)
            return;
        busy = true;
        style = key;
        run(tool + " style " + key);
    }

    // ---- day / night schedule (workshop-theme auto) ----
    readonly property string autoCmd: tool + " auto"
    property var auto: ({ enabled: false, day: "mist", night: "graphite", dayAt: "07:00", nightAt: "19:00" })
    function nextTheme(name, step) {
        const i = themes.findIndex(t => t.name === name);
        return themes[(i + step + themes.length) % themes.length].name;
    }
    function shiftTime(hm, mins) {
        const p = hm.split(":");
        let t = (parseInt(p[0]) * 60 + parseInt(p[1]) + mins + 1440) % 1440;
        return String(Math.floor(t / 60)).padStart(2, "0") + ":" + String(t % 60).padStart(2, "0");
    }
    // edits show at once; the schedule is saved (and applied) a moment after the last click
    function editAuto(change) {
        const a = Object.assign({}, auto, change);
        auto = a;
        autoSave.restart();
    }
    Timer {
        id: autoSave
        interval: 1200
        onTriggered: root.run(root.tool + (root.auto.enabled ? " auto on" : " auto off")
            + " --day " + root.auto.day + " --night " + root.auto.night
            + " --at " + root.auto.dayAt + " " + root.auto.nightAt)
    }

    // delete a theme: the × on its tile asks first (`deleting` is the theme being asked about)
    property string deleting: ""
    function deleteTheme(name) {
        if (busy)
            return;
        busy = true;
        run(tool + " delete " + name + " --yes");
    }

    function switchTo(name) {
        if (busy)   // (the current theme too: re-applying is harmless, and `current` may be stale)
            return;
        busy = true;
        current = name;
        run(tool + " " + name);
    }


    // tray icon: a single lamp in the current theme's colour
    component TrayLamp: MouseArea {
        // on the bar (not in the tray): the same width as the other icons in the pill
        Layout.minimumWidth: Math.round(Kirigami.Units.iconSizes.smallMedium * 1.35)
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        readonly property int glyph: Math.min(width, height, Kirigami.Units.iconSizes.smallMedium)
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        // monochrome "appearance" glyph, like the other tray icons
        Kirigami.Icon {   // XP theme: a full-colour icon like the rest of its tray
            visible: workshopPalette.colourIcons
            anchors.centerIn: parent
            width: parent.glyph
            height: width
            source: "preferences-desktop-theme-global"
        }
        ThemeSwatch {
            visible: !workshopPalette.colourIcons
            anchors.centerIn: parent
            width: Math.round(parent.glyph * 0.82)
            height: width
            glyph: true
            ink: workshopPalette.panelInk
            opacity: parent.containsMouse ? 1 : 0.9
            SequentialAnimation on opacity {
                running: root.busy
                loops: Animation.Infinite
                NumberAnimation { to: 0.3; duration: 300 }
                NumberAnimation { to: 1; duration: 300 }
            }
        }
    }

    // tray popup: theme tiles (two-tone swatch + name), top-aligned, same as the quick panel
    readonly property color ink: Kirigami.Theme.textColor
    component ThemeList: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        spacing: Kirigami.Units.smallSpacing
        // look: pills or [ brackets ], on whichever theme
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            Layout.bottomMargin: 0
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents.Label {
                text: i18n("Look")
                opacity: 0.7
                Layout.rightMargin: Kirigami.Units.smallSpacing
            }
            Repeater {
                model: root.styles
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: root.style === modelData.key
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
                    radius: workshopPalette.terminal ? 3 : height / 2
                    color: on ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22)
                              : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, chipMouse.containsMouse ? 0.12 : 0.06)
                    border.color: on ? Kirigami.Theme.highlightColor : "transparent"
                    border.width: 1
                    opacity: root.busy && !on ? 0.5 : 1
                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        font: Kirigami.Theme.smallFont
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setStyle(chip.modelData.key)
                    }
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            columns: 3
            columnSpacing: Kirigami.Units.smallSpacing
            rowSpacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.themes
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool current: root.current === modelData.name
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2 + (root.deleting === modelData.name ? Kirigami.Units.gridUnit * 2.6 : 0)
                    radius: 14
                    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, tileMouse.containsMouse || current ? 0.12 : 0.06)
                    border.color: current ? Kirigami.Theme.highlightColor : "transparent"
                    border.width: 2
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: Kirigami.Units.smallSpacing
                        ThemeSwatch {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                            Layout.preferredHeight: Layout.preferredWidth
                            base: tile.modelData.base
                            accent: tile.modelData.accent
                            selected: tile.current
                            opacity: root.busy && tile.current ? 0.5 : 1
                        }
                        PlasmaComponents.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: tile.modelData.title
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.switchTo(tile.modelData.name)
                    }
                    // delete: a small × when hovering a theme that isn't in use
                    Rectangle {
                        id: delBtn
                        visible: !tile.current && (tileMouse.containsMouse || delMouse.containsMouse) && root.deleting === ""
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 5
                        width: 20; height: 20; radius: 10
                        color: delMouse.containsMouse ? Qt.rgba(0.9, 0.25, 0.3, 0.9) : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: "window-close-symbolic"
                            isMask: true
                            color: delMouse.containsMouse ? "#ffffff" : root.ink
                        }
                        MouseArea {
                            id: delMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.deleting = tile.modelData.name
                            PlasmaComponents.ToolTip.text: i18n("Delete this theme")
                            PlasmaComponents.ToolTip.visible: containsMouse
                        }
                    }
                    // the question, over the tile
                    Rectangle {
                        visible: root.deleting === tile.modelData.name
                        anchors.fill: parent
                        radius: tile.radius
                        color: Qt.rgba(0.12, 0.05, 0.06, 0.96)
                        border.color: Qt.rgba(0.9, 0.25, 0.3, 0.8)
                        border.width: 1
                        MouseArea { anchors.fill: parent }   // swallows clicks on the tile behind
                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 10
                            spacing: 3
                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: i18n("Delete %1?", tile.modelData.title)
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                opacity: 0.75
                                text: i18n("Its own files go; its wallpapers move to the Trash. Anything other themes use stays.")
                                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 6
                                PlasmaComponents.Button {
                                    text: i18n("Keep")
                                    onClicked: root.deleting = ""
                                }
                                PlasmaComponents.Button {
                                    text: i18n("Delete")
                                    onClicked: root.deleteTheme(tile.modelData.name)
                                }
                            }
                        }
                    }
                }
            }
        }
        // day / night schedule
        Rectangle {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            Layout.topMargin: 0
            implicitHeight: autoCol.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: 14
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.06)
            ColumnLayout {
                id: autoCol
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 0
                        PlasmaComponents.Label { text: i18n("Day and night"); font.weight: Font.Medium }
                        PlasmaComponents.Label {
                            text: root.auto.enabled ? i18n("Switches theme at the times below")
                                                    : i18n("Off: switch automatically by time")
                            opacity: 0.6
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    Item { Layout.fillWidth: true }
                    // pill switch
                    Rectangle {
                        width: 44; height: 24; radius: 12
                        color: root.auto.enabled ? Kirigami.Theme.highlightColor
                                                 : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Rectangle {
                            width: 18; height: 18; radius: 9
                            y: 3
                            x: root.auto.enabled ? parent.width - width - 3 : 3
                            color: "white"
                            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.editAuto({ enabled: !root.auto.enabled })
                        }
                    }
                }
                Repeater {
                    model: [{ key: "day", at: "dayAt", label: i18n("Day"), icon: Qt.resolvedUrl("shared/wi-sun.svg") },
                            { key: "night", at: "nightAt", label: i18n("Night"), icon: Qt.resolvedUrl("shared/wi-moon.svg") }]
                    delegate: RowLayout {
                        id: slot
                        required property var modelData
                        Layout.fillWidth: true
                        opacity: root.auto.enabled ? 1 : 0.45
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.Icon {
                            source: slot.modelData.icon
                            isMask: true
                            color: root.ink
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Layout.preferredWidth
                        }
                        PlasmaComponents.Label { text: slot.modelData.label; Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5 }
                        // theme: click for the next one (right-click: previous)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Kirigami.Units.gridUnit * 1.6
                            radius: height / 2
                            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, themeMouse.containsMouse ? 0.14 : 0.08)
                            readonly property var t: root.themes.find(x => x.name === root.auto[slot.modelData.key]) || root.themes[0]
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: Kirigami.Units.smallSpacing
                                ThemeSwatch {
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: Layout.preferredWidth
                                    base: parent.parent.t.base
                                    accent: parent.parent.t.accent
                                }
                                PlasmaComponents.Label { text: parent.parent.t.title }
                            }
                            MouseArea {
                                id: themeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (m) => {
                                    const c = {};
                                    c[slot.modelData.key] = root.nextTheme(root.auto[slot.modelData.key], m.button === Qt.RightButton ? -1 : 1);
                                    root.editAuto(c);
                                }
                            }
                        }
                        // time: − / + in half hours
                        PlasmaComponents.ToolButton {
                            icon.name: "list-remove"
                            onClicked: { const c = {}; c[slot.modelData.at] = root.shiftTime(root.auto[slot.modelData.at], -30); root.editAuto(c); }
                        }
                        PlasmaComponents.Label {
                            text: root.auto[slot.modelData.at]
                            font.family: "monospace"
                            horizontalAlignment: Text.AlignHCenter
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6
                        }
                        PlasmaComponents.ToolButton {
                            icon.name: "list-add"
                            onClicked: { const c = {}; c[slot.modelData.at] = root.shiftTime(root.auto[slot.modelData.at], 30); root.editAuto(c); }
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    compactRepresentation: TrayLamp {}
    fullRepresentation: ThemeList {}
}
