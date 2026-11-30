// Wallpaper picker for the current theme: rounded thumbnails of ~/Pictures/Wallpapers/<theme>.
// Click one to set it on this screen (or all screens, or spanned across them). Only the wallpaper changes: the theme and
// its colours stay as they are. Nothing runs until the popup opens.
import QtQuick
import QtCore
import QtQuick.Window
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import "shared"

PlasmoidItem {
    id: root

    Plasmoid.icon: "preferences-desktop-wallpaper"
    toolTipMainText: i18n("Wallpapers")
    toolTipSubText: i18n("Wallpapers for the current theme")
    switchWidth: Kirigami.Units.gridUnit * 30
    switchHeight: Kirigami.Units.gridUnit * 22

    WorkshopPalette { id: workshopPalette; watch: true }   // in the tray: watch the theme files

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

    property var current: ({})        // screen -> image url
    property bool busy: false
    property bool allScreens: false
    property bool span: false            // one picture across every screen (made for two monitors)
    property int screenCount: 1
    property bool thisDesktop: false     // only for the current virtual desktop
    TaskManager.VirtualDesktopInfo { id: vdi }
    readonly property bool manyDesktops: vdi.numberOfDesktops > 1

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
            if (source.endsWith(" status")) {
                try {
                    const st = JSON.parse(out);
                    const cur = {};
                    st.screens.forEach(s => cur[s.screen] = s.image);
                    root.screen = root.screenFrom(st.screens);
                    root.screenCount = st.screens.filter(s => s.screen >= 0).length;
                    root.current = cur;
                } catch (e) {
                    console.warn("workshop wallpapers: bad status output", out);
                }
            } else if (source === root.themeCmd) {
                root.theme = out;
            } else {   // a set or a span finished (whatever it printed)
                root.busy = false;
                busyGuard.stop();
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
        run(tool + " status");
    }
    // never stuck: if a change doesn't report back, the picker works again after a while
    Timer {
        id: busyGuard
        interval: 30000
        onTriggered: { root.busy = false; root.refresh(); }
    }
    function apply(path) {
        if (busy)
            return;
        busy = true;
        busyGuard.restart();
        if (span && screenCount > 1)
            run(tool + " span " + shq(path));
        else
            run(tool + " set " + shq(path) + " --screen " + (allScreens ? "all" : screen)
                + (thisDesktop && manyDesktops ? " --desktop current" : ""));
    }

    onExpandedChanged: () => { if (root.expanded) root.refresh(); }

    // ---- bar button ------------------------------------------------------------------------------
    compactRepresentation: MouseArea {
        // the same width as the other icons in the pill
        Layout.minimumWidth: Math.round(Kirigami.Units.iconSizes.smallMedium * 1.35)
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        Kirigami.Icon {
            // tray-icon size, so it matches the tray it sits next to
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            // a monochrome line icon in the bar's text colour, like the rest of the tray
            source: workshopPalette.colourIcons ? "preferences-desktop-wallpaper" : Qt.resolvedUrl("shared/wi-image.svg")
            isMask: !workshopPalette.colourIcons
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
                visible: root.manyDesktops
                text: i18n("This desktop")
                checked: root.thisDesktop
                onToggled: root.thisDesktop = checked
            }
            PlasmaComponents.Switch {
                visible: !root.span || root.screenCount < 2
                text: i18n("All screens")
                checked: root.allScreens
                onToggled: root.allScreens = checked
            }
            PlasmaComponents.Switch {   // one wide picture across the screens, each showing its part
                visible: root.screenCount > 1
                text: i18n("Span")
                checked: root.span
                onToggled: root.span = checked
                PlasmaComponents.ToolTip.text: i18n("Stretch one picture across all screens (for pictures made for two monitors)")
                PlasmaComponents.ToolTip.visible: hovered
            }
            PlasmaComponents.ToolButton {
                icon.name: "folder-open"
                display: PlasmaComponents.AbstractButton.IconOnly
                text: i18n("Open folder")
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                onClicked: Qt.openUrlExternally("file://" + root.home + "/Pictures/Wallpapers/" + grid.folderName)
            }
        }
        WallpaperGrid {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            theme: root.theme
            current: root.current[root.screen] || ""
            onPicked: (path) => root.apply(path)
        }
    }
}
