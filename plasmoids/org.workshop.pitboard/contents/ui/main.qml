// Pit board: the tray's quick panel.
//
// Tray icon: a mouse with a battery bar beside it (green / amber below 30 % / red below 15 %).
// Popup (rounded, in the theme's colours):
//   - your most-used apps (from the launcher's usage, `workshop-launcher top`)
//   - shortcuts: Settings, Files, Terminal, All apps, Theme, Wallpaper, Screenshot, Lock
//   - Theme: switch theme in place;  Wallpaper: pick from the current theme's folder
//   - Power: Restart / Shut down, each confirmed on a centred card (workshop-launcher power)
//   - Bar blur slider (workshop-theme blur 0-15)
// While closed it only reads the mouse battery, every 5 minutes.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import "shared"

PlasmoidItem {
    id: root

    WorkshopPalette { id: workshopPalette }

    // ---- mouse battery -----------------------------------------------------------------------
    property string mouseName: ""
    property int mouseBattery: -1      // -1 = unknown / no wireless mouse
    property bool mouseCharging: false
    readonly property color batteryColor: mouseBattery < 0 ? workshopPalette.dim
        : mouseBattery < 15 ? workshopPalette.danger
        : mouseBattery < 30 ? workshopPalette.warn : workshopPalette.ok

    toolTipMainText: i18n("Quick panel")
    toolTipSubText: mouseBattery >= 0
        ? i18n("%1: %2 %%3", mouseName, mouseBattery, mouseCharging ? " ⚡" : "")
        : i18n("Apps, settings, theme and wallpaper")
    Plasmoid.status: mouseBattery >= 0 && mouseBattery < 15 ? PlasmaCore.Types.NeedsAttentionStatus
                                                             : PlasmaCore.Types.ActiveStatus

    // ---- helper commands -------------------------------------------------------------------
    readonly property string bin: "\"$HOME/.local/bin/"
    readonly property string batteryCmd: bin + "mouseforge\" battery 2>/dev/null"
    readonly property string topCmd: bin + "workshop-launcher\" top 8"
    readonly property string themeCmd: "cat \"$HOME/.config/workshop/theme\" 2>/dev/null"
    readonly property string blurCmd: "cat \"$HOME/.config/workshop/bar-blur\" 2>/dev/null"
    property int barBlur: 0

    property var topApps: []
    property string theme: ""
    property string page: "main"      // main | themes | wallpapers
    property bool busy: false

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

    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }
    // Plasma's executable engine is shared by every widget: each run gets a unique " #tag".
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
            const src = source.replace(/ #\d+$/, "");
            if (src === root.batteryCmd) {
                // "Glorious Model D 2 PRO: 62%" or "...: 62% (charging)"
                const m = out.match(/^(.*):\s*(\d+)%( \(charging\))?/m);
                if (m) {
                    root.mouseName = m[1].replace(/ - .*$/, "");
                    root.mouseBattery = parseInt(m[2]);
                    root.mouseCharging = !!m[3];
                } else {
                    root.mouseBattery = -1;
                }
            } else if (src === root.topCmd) {
                try { root.topApps = JSON.parse(out); } catch (e) { root.topApps = []; }
            } else if (src === root.themeCmd) {
                root.theme = out;
            } else if (src === root.blurCmd) {
                root.barBlur = parseInt(out) || 0;
            } else if (src.indexOf("workshop-theme\" ") >= 0) {
                root.busy = false;
                root.run(root.themeCmd);
            }
        }
    }
    Timer { // mouse battery: every 5 minutes
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.batteryCmd)
    }
    onExpandedChanged: {
        if (!root.expanded)
            return;
        root.page = "main";
        root.run(root.topCmd);
        root.run(root.themeCmd);
        root.run(root.blurCmd);
        root.run(root.batteryCmd);
    }

    function launchApp(id) {
        run(bin + "workshop-launcher\" launch " + shq(id));
        root.expanded = false;
    }
    function runAndClose(cmd) {
        run(cmd);
        root.expanded = false;
    }

    // ---- tray icon -------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        // the mouse glyph is narrow, so it takes the full icon size and the battery bar sits in
        // the empty space on its right
        Kirigami.Icon {
            id: mouseIcon
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.mouseBattery >= 0 ? -Math.round(width * 0.22) : 0
            width: Math.min(parent.width, parent.height)
            height: width
            source: "input-mouse"
            isMask: true
            color: root.mouseBattery >= 0 && root.mouseBattery < 30 ? root.batteryColor : workshopPalette.panelInk
            active: parent.containsMouse
        }
        Rectangle { // battery
            visible: root.mouseBattery >= 0
            anchors.verticalCenter: parent.verticalCenter
            // wide enough to read the level at a glance
            x: Math.round(mouseIcon.x + mouseIcon.width * 0.74)
            width: Math.max(8, Math.round(mouseIcon.width * 0.4))
            height: Math.round(mouseIcon.height * 0.8)
            radius: 2
            color: "transparent"
            border.color: workshopPalette.panelInk
            border.width: 1
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 2
                width: parent.width - 4
                height: Math.max(1, (parent.height - 4) * root.mouseBattery / 100)
                radius: 1
                color: root.batteryColor
            }
        }
    }

    // ---- popup pieces --------------------------------------------------------------------------
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color tileBg: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color tileHover: Qt.rgba(ink.r, ink.g, ink.b, 0.12)

    // a rounded tile: icon over a label
    component Tile: Rectangle {
        id: tile
        property string icon
        property string label
        property bool mask: false
        property bool themeGlyph: false   // the appearance glyph (as in the tray) instead of an icon
        signal clicked
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2
        radius: 14
        color: tileMouse.containsMouse ? root.tileHover : root.tileBg
        Behavior on color { ColorAnimation { duration: 90 } }
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 12
            spacing: Kirigami.Units.smallSpacing
            ThemeSwatch {
                visible: tile.themeGlyph
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Layout.preferredWidth
                Layout.topMargin: (Kirigami.Units.iconSizes.medium - Kirigami.Units.iconSizes.smallMedium) / 2
                Layout.bottomMargin: Layout.topMargin
                glyph: true
                ink: root.ink
            }
            Kirigami.Icon {
                visible: !tile.themeGlyph
                Layout.alignment: Qt.AlignHCenter
                // line icons at small-medium size (the theme's larger icons are full-colour discs)
                Layout.preferredWidth: tile.mask ? Kirigami.Units.iconSizes.smallMedium : Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Layout.preferredWidth
                Layout.topMargin: tile.mask ? (Kirigami.Units.iconSizes.medium - Kirigami.Units.iconSizes.smallMedium) / 2 : 0
                Layout.bottomMargin: Layout.topMargin
                source: tile.icon
                isMask: tile.mask
                color: root.ink
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.label
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
            }
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }
    component Heading: RowLayout {
        property alias text: lbl.text
        property bool back: false
        Layout.fillWidth: true
        PlasmaComponents.ToolButton {
            visible: parent.back
            icon.name: "go-previous"
            onClicked: root.page = "main"
        }
        PlasmaComponents.Label {
            id: lbl
            Layout.fillWidth: true
            opacity: 0.65
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.2
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 30.5
        Layout.minimumWidth: Kirigami.Units.gridUnit * 20
        Layout.minimumHeight: Kirigami.Units.gridUnit * 28

        // ---- main page ----
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            visible: root.page === "main"
            spacing: Kirigami.Units.smallSpacing

            Heading { text: i18n("Most used") }
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: root.topApps
                    delegate: Tile {
                        required property var modelData
                        icon: modelData.icon
                        label: modelData.name
                        onClicked: root.launchApp(modelData.id)
                    }
                }
            }

            Heading { text: i18n("Shortcuts"); Layout.topMargin: Kirigami.Units.smallSpacing }
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Tile { icon: "configure"; mask: true; label: i18n("Settings"); onClicked: root.launchApp("systemsettings.desktop") }
                Tile { icon: "folder"; mask: true; label: i18n("Files"); onClicked: root.launchApp("org.kde.dolphin.desktop") }
                Tile { icon: "utilities-terminal"; mask: true; label: i18n("Terminal"); onClicked: root.launchApp("com.mitchellh.ghostty.desktop") }
                Tile { icon: "view-list-icons"; mask: true; label: i18n("All apps"); onClicked: root.runAndClose(root.bin + "workshop-launcher\" toggle") }
                Tile { themeGlyph: true; mask: true; label: i18n("Theme"); onClicked: root.page = "themes" }
                Tile { icon: "photo"; mask: true; label: i18n("Wallpaper"); onClicked: root.page = "wallpapers" }
                Tile { icon: "camera-photo"; mask: true; label: i18n("Screenshot"); onClicked: root.runAndClose("spectacle -r") }
                Tile { icon: "system-lock-screen"; mask: true; label: i18n("Lock"); onClicked: root.runAndClose("loginctl lock-session") }
            }

            // power: each opens a centred confirmation card (workshop-launcher power ...)
            Heading { text: i18n("Power"); Layout.topMargin: Kirigami.Units.smallSpacing }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: [
                        { action: "reboot", label: i18n("Restart"), icon: "system-reboot" },
                        { action: "shutdown", label: i18n("Shut down"), icon: "system-shutdown" },
                    ]
                    delegate: Rectangle {
                        id: pw
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.8
                        radius: height / 2
                        color: pwMouse.containsMouse ? root.tileHover : root.tileBg
                        Behavior on color { ColorAnimation { duration: 90 } }
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: pw.modelData.icon
                                isMask: true
                                color: pwMouse.containsMouse ? workshopPalette.danger : root.ink
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Layout.preferredWidth
                            }
                            PlasmaComponents.Label { text: pw.modelData.label }
                        }
                        MouseArea {
                            id: pwMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runAndClose(root.bin + "workshop-launcher\" power " + pw.modelData.action)
                        }
                    }
                }
            }

            // bar blur: 0 = solid pills, up to 15 = strong blur behind see-through pills
            Heading { text: i18n("Bar"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.2
                radius: 14
                color: root.tileBg
                RowLayout {
                    id: blurRow
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "blurfx"
                        fallback: "kstars_stars"
                        isMask: true
                        color: root.ink
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    PlasmaComponents.Label { text: i18n("Bar blur") }
                    PlasmaComponents.Slider {
                        id: blurSlider
                        Layout.fillWidth: true
                        from: 0
                        to: 15
                        stepSize: 1
                        snapMode: PlasmaComponents.Slider.SnapAlways
                        value: root.barBlur
                        onMoved: blurApply.restart()
                    }
                    PlasmaComponents.Label {
                        text: blurSlider.value === 0 ? i18n("Off") : Math.round(blurSlider.value)
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.6
                        horizontalAlignment: Text.AlignRight
                        opacity: 0.7
                    }
                    Timer { // apply shortly after the slider stops moving
                        id: blurApply
                        interval: 180
                        onTriggered: {
                            root.barBlur = Math.round(blurSlider.value);
                            root.run(root.bin + "workshop-theme\" blur " + root.barBlur);
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- themes page ----
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            visible: root.page === "themes"
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("Theme"); back: true }
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: root.themes
                    delegate: Rectangle {
                        id: th
                        required property var modelData
                        readonly property bool current: root.theme === modelData.name
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 4.2
                        radius: 14
                        color: thMouse.containsMouse || current ? root.tileHover : root.tileBg
                        border.color: current ? Kirigami.Theme.highlightColor : "transparent"
                        border.width: 2
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            ThemeSwatch {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                                base: th.modelData.base
                                accent: th.modelData.accent
                                selected: th.current
                                opacity: root.busy && th.current ? 0.5 : 1
                            }
                            PlasmaComponents.Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: th.modelData.title
                                font: Kirigami.Theme.smallFont
                            }
                        }
                        MouseArea {
                            id: thMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.busy || th.current)
                                    return;
                                root.busy = true;
                                root.theme = th.modelData.name;
                                root.run(root.bin + "workshop-theme\" " + th.modelData.name);
                            }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- wallpapers page: the current theme's folder ----
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            visible: root.page === "wallpapers"
            spacing: Kirigami.Units.smallSpacing
            Heading { text: i18n("%1 wallpapers", root.titleOf(root.theme)); back: true }
            WallpaperGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                theme: root.theme
                onPicked: (path) => root.runAndClose(root.bin + "workshop-wallpaper\" set " + root.shq(path) + " --screen all --no-palette")
            }
        }
    }
}
