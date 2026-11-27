// Theme switcher: a lamp per theme (Graphite, Mist, Midnight, Crimson, Forest).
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

    // In the system tray: one lamp (current theme) as the icon, the full switcher as its popup.
    // Directly in a panel: the row of lamps.
    readonly property bool inTray: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentDrawsPlasmoidHeading) !== 0
    preferredRepresentation: inTray ? null : compactRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: i18n("Theme: %1", titleOf(current))
    toolTipSubText: busy ? i18n("Switching…") : i18n("Click a lamp to switch theme")

    WorkshopPalette { id: workshopPalette }

    readonly property var themes: [
        { name: "graphite", title: "Graphite", color: "#2b2d31", ring: "#e6e7ea", base: "#141518", accent: "#d4d7dd" },
        { name: "mist", title: "Mist", color: "#eceef1", ring: "#5b5f66", base: "#eceef1", accent: "#2b2e34" },
        { name: "midnight", title: "Midnight", color: "#1f2d4a", ring: "#7aa2f7", base: "#0f1522", accent: "#7aa2f7" },
        { name: "crimson", title: "Crimson", color: "#5a0f1a", ring: "#ef3e55", base: "#22090d", accent: "#ef3e55" },
        { name: "forest", title: "Forest", color: "#1b3326", ring: "#5fbf8a", base: "#101814", accent: "#5fbf8a" },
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
            if (src === root.readCmd) {
                root.current = (data["stdout"] || "").trim();
            } else {
                root.busy = false;
                root.run(root.readCmd);
            }
        }
    }
    // bumped by workshop-theme through Plasma scripting after every switch
    readonly property string stamp: Plasmoid.configuration.workshopStamp || ""
    onStampChanged: run(readCmd)
    Timer { // fallback: pick up switches if a stamp was missed
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.readCmd)
    }

    function switchTo(name) {
        if (busy || name === current)
            return;
        busy = true;
        current = name;
        run(tool + " " + name);
    }

    component LampRow: Item {
        Layout.minimumWidth: row.implicitWidth
        Layout.preferredWidth: row.implicitWidth
        Layout.fillHeight: true

        readonly property real lamp: Math.round(height * 0.5)

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Math.round(parent.lamp * 0.45)

            Repeater {
                model: root.themes
                Item {
                    required property var modelData
                    readonly property bool active: root.current === modelData.name
                    width: row.parent.lamp
                    height: width
                    scale: tap.pressed ? 0.85 : (hover.hovered ? 1.12 : 1)
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                    Rectangle { // glow when active
                        anchors.centerIn: parent
                        width: parent.width * 1.9
                        height: width
                        radius: width / 2
                        color: parent.modelData.color
                        opacity: parent.active ? 0.28 : 0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: parent.active ? parent.modelData.color : Qt.darker(parent.modelData.color, 2.6)
                        border.color: parent.active ? parent.modelData.ring : Qt.darker(parent.modelData.color, 1.4)
                        border.width: Math.max(1, width * 0.12)
                        Behavior on color { ColorAnimation { duration: 250 } }
                    }
                    // spinner arc while this theme is being applied
                    Rectangle {
                        visible: root.busy && parent.active
                        anchors.centerIn: parent
                        width: parent.width * 0.4
                        height: width
                        radius: width / 2
                        color: "white"
                        SequentialAnimation on opacity {
                            running: root.busy
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 300 }
                            NumberAnimation { to: 1; duration: 300 }
                        }
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: tap; onTapped: root.switchTo(parent.modelData.name) }
                    PlasmaCore.ToolTipArea {
                        anchors.fill: parent
                        mainText: parent.modelData.title
                        subText: parent.active ? i18n("Current theme") : i18n("Switch to %1", parent.modelData.title)
                    }
                }
            }

        }
    }

    readonly property color currentColor: {
        const t = themes.find(t => t.name === current);
        return t ? t.color : workshopPalette.panelInk;
    }
    readonly property color currentRing: {
        const t = themes.find(t => t.name === current);
        return t ? t.ring : workshopPalette.panelInk;
    }

    // tray icon: a single lamp in the current theme's colour
    component TrayLamp: MouseArea {
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        // monochrome "appearance" glyph, like the other tray icons
        ThemeSwatch {
            anchors.centerIn: parent
            width: Math.round(Math.min(parent.width, parent.height) * 0.72)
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
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2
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
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    compactRepresentation: inTray ? trayLamp : lampRow
    fullRepresentation: inTray ? themeList : lampRow
    Component { id: trayLamp; TrayLamp {} }
    Component { id: lampRow; LampRow {} }
    Component { id: themeList; ThemeList {} }
}
