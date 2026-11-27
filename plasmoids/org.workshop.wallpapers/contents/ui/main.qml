// Wallpaper switcher. Opens a thumbnail grid of one wallpaper folder per tab
// (~/Pictures/Wallpapers/<theme>/ plus ~/Pictures/Wallpaper). Click to apply it to this
// screen, or to all screens. The palette is then derived from the image and pushed to the
// accent colour, the bar, the widgets and Konsole (workshop-wallpaper / workshop-palette).
import QtQuick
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
    toolTipSubText: i18n("Pick a wallpaper; colours follow it")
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
            } else if (source.indexOf(" set ") >= 0) {
                root.busy = false;
                root.refresh();
            }
        }
    }

    function refresh() {
        run(tool + " folders");
        run(tool + " status");
        run("cat \"$HOME/.config/workshop/wallpaper-palette.json\" 2>/dev/null");
    }
    function apply(path) {
        if (busy)
            return;
        busy = true;
        run(tool + " set " + shq(path) + " --screen " + (allScreens ? "all" : screen));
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
            source: Plasmoid.icon
            active: parent.containsMouse
        }
    }

    // ---- popup -------------------------------------------------------------------------------------
    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 34
        Layout.preferredHeight: Kirigami.Units.gridUnit * 24
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.TabBar {
                id: tabs
                Layout.fillWidth: true
                currentIndex: root.tab
                onCurrentIndexChanged: root.tab = currentIndex
                Repeater {
                    model: root.folders
                    PlasmaComponents.TabButton {
                        required property var modelData
                        text: modelData.name + (modelData.count ? "  " + modelData.count : "")
                    }
                }
            }
            PlasmaComponents.Switch {
                text: i18n("All screens")
                checked: root.allScreens
                onToggled: root.allScreens = checked
            }
        }

        // thumbnails
        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            GridView {
                id: grid
                readonly property var folder: root.folders[root.tab]
                cellWidth: Math.floor(width / 4)
                cellHeight: Math.round(cellWidth * 0.62)
                clip: true
                model: FolderListModel {
                    folder: grid.folder ? "file://" + grid.folder.path : ""
                    nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.avif", "*.jxl",
                                  "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
                    showDirs: false
                    sortField: FolderListModel.Name
                }
                delegate: Item {
                    required property string filePath
                    required property url fileUrl
                    readonly property bool isCurrent: Object.values(root.current).indexOf(fileUrl.toString()) >= 0
                    width: grid.cellWidth
                    height: grid.cellHeight
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        radius: Kirigami.Units.smallSpacing * 2
                        color: "#0c0d0f"
                        border.width: parent.isCurrent || hover.hovered ? 2 : 1
                        border.color: parent.isCurrent ? workshopPalette.accent
                                      : hover.hovered ? Qt.lighter(workshopPalette.bezel, 1.6) : workshopPalette.bezel
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: parent.border.width
                            source: parent.parent.fileUrl
                            sourceSize.width: 320   // thumbnails only; decoded small, cached
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }
                        HoverHandler { id: hover }
                        TapHandler { onTapped: root.apply(parent.parent.filePath) }
                    }
                }
                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    width: parent.width * 0.8
                    visible: grid.count === 0 && !!grid.folder
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: grid.folder ? i18n("No images yet in %1", grid.folder.path) : ""
                }
            }
        }

        // footer: palette swatches, Wallpaper Engine status, open folder
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents.Label {
                text: i18n("Palette")
                opacity: 0.7
                visible: root.swatches.length > 0
            }
            Repeater {
                model: root.swatches
                Rectangle {
                    required property var modelData
                    width: Kirigami.Units.gridUnit
                    height: width
                    radius: width / 2
                    color: modelData
                    border.color: workshopPalette.bezel
                }
            }
            PlasmaComponents.BusyIndicator {
                running: root.busy
                visible: root.busy
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.4
                Layout.preferredWidth: Layout.preferredHeight
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Label {
                text: root.weInstalled ? i18n("Wallpaper Engine detected") : ""
                opacity: 0.7
            }
            PlasmaComponents.ToolButton {
                icon.name: "folder-open"
                text: i18n("Open folder")
                enabled: !!grid.folder
                onClicked: Qt.openUrlExternally("file://" + grid.folder.path)
            }
        }
    }
}
