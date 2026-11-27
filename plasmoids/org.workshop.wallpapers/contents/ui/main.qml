// Wallpaper picker for the current theme: rounded thumbnails of ~/Pictures/Wallpapers/<theme>.
// Click one to set it on this screen (or all screens). Only the wallpaper changes: the theme and
// its colours stay as they are (--no-palette).
import QtQuick
import QtCore
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import Qt.labs.folderlistmodel
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import "shared"

PlasmoidItem {
    id: root

    Plasmoid.icon: "preferences-desktop-wallpaper"
    toolTipMainText: i18n("Wallpapers")
    toolTipSubText: i18n("Wallpapers for the current theme")
    switchWidth: Kirigami.Units.gridUnit * 30
    switchHeight: Kirigami.Units.gridUnit * 22

    WorkshopPalette { id: workshopPalette }

    readonly property string tool: "\"$HOME/.local/bin/workshop-wallpaper\""
    // Which Plasma screen this widget is on. In the system tray Plasmoid.containment is the
    // tray's own containment, so instead match our window's screen position against the
    // screen geometries `workshop-wallpaper status` reports.
    property int screen: Plasmoid.containment && Plasmoid.containment.screen >= 0 ? Plasmoid.containment.screen : 0
    function screenFrom(list) {
        const x = root.Screen.virtualX + 1, y = root.Screen.virtualY + 1;
        const hit = list.find(s => s.geometry && x >= s.geometry.x && x < s.geometry.x + s.geometry.width
                                  && y >= s.geometry.y && y < s.geometry.y + s.geometry.height);
        return hit ? hit.screen : screen;
    }

    property var folders: []
    property var current: ({})        // screen -> image url
    property var swatches: []
    property bool weInstalled: false
    property bool busy: false
    property bool allScreens: false
    property int tab: 0

    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    // ---- helper commands ------------------------------------------------------------------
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
            source = source.replace(/ #\d+$/, "");
            if (source.endsWith(" folders")) {
                try {
                    root.folders = JSON.parse(out);
                    // open on the first folder that has images
                    const i = root.folders.findIndex(f => f.count > 0);
                    if (root.tab >= root.folders.length || root.folders[root.tab].count === 0)
                        root.tab = Math.max(0, i);
                } catch (e) {
                    console.warn("workshop wallpapers: bad folders output", out);
                }
            } else if (source.endsWith(" status")) {
                try {
                    const st = JSON.parse(out);
                    const cur = {};
                    st.screens.forEach(s => cur[s.screen] = s.image);
                    root.screen = root.screenFrom(st.screens);
                    root.current = cur;
                    root.weInstalled = st.wallpaperEngine.installed;
                } catch (e) {
                    console.warn("workshop wallpapers: bad status output", out);
                }
            } else if (source.indexOf("wallpaper-palette.json") >= 0) {
                try {
                    const p = JSON.parse(out);
                    root.swatches = [p.bg, p.accent, p.accent2, p.fg];
                } catch (e) {
                    root.swatches = [];
                }
            } else if (source === root.themeCmd) {
                root.theme = out;
            } else if (source.indexOf(" set ") >= 0) {
                root.busy = false;
                root.refresh();
            }
        }
    }

    property string theme: ""
    readonly property string themeTitle: theme ? theme.charAt(0).toUpperCase() + theme.slice(1) : ""
    readonly property string home: StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace("file://", "")
    readonly property string themeCmd: "cat \"$HOME/.config/workshop/theme\" 2>/dev/null"

    function refresh() {
        run(themeCmd);
        run(tool + " folders");
        run(tool + " status");
        run("cat \"$HOME/.config/workshop/wallpaper-palette.json\" 2>/dev/null");
    }
    function apply(path) {
        if (busy)
            return;
        busy = true;
        run(tool + " set " + shq(path) + " --screen " + (allScreens ? "all" : screen) + " --no-palette");
    }

    onExpandedChanged: () => { if (expanded) refresh(); }
    Component.onCompleted: refresh()

    // ---- bar button ------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth
        onClicked: root.expanded = !root.expanded
        Kirigami.Icon {
            // tray-icon size, so it matches the tray it sits next to
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            // a monochrome line icon in the bar's text colour, like the rest of the tray
            source: "photo"
            isMask: true
            color: workshopPalette.panelInk
            active: parent.containsMouse
        }
    }

    // ---- popup: the current theme's wallpapers --------------------------------------------------
    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 26
        Layout.preferredHeight: Kirigami.Units.gridUnit * 22
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18n("%1 wallpapers", root.themeTitle)
                opacity: 0.65
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.2
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            }
            PlasmaComponents.BusyIndicator {
                running: root.busy
                visible: root.busy
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.4
                Layout.preferredWidth: Layout.preferredHeight
            }
            PlasmaComponents.Switch {
                text: i18n("All screens")
                checked: root.allScreens
                onToggled: root.allScreens = checked
            }
            PlasmaComponents.ToolButton {
                icon.name: "folder-open"
                display: PlasmaComponents.AbstractButton.IconOnly
                text: i18n("Open folder")
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                onClicked: Qt.openUrlExternally("file://" + root.home + "/Pictures/Wallpapers/" + root.theme)
            }
        }
        WallpaperGrid {
            Layout.fillWidth: true
            Layout.fillHeight: true
            theme: root.theme
            current: root.current[root.screen] || ""
            onPicked: (path) => root.apply(path)
        }
    }
}
