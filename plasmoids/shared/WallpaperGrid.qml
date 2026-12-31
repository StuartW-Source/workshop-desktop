// Rounded thumbnails of the current theme's wallpaper folder, ~/Pictures/Wallpapers/<theme>.
// Emits picked(path) when a thumbnail is clicked; the caller sets the wallpaper (without
// changing the theme or its colours). Shows how to add wallpapers when the folder is empty.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtCore
import Qt.labs.folderlistmodel
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: grid

    property string theme: ""
    property url current: ""          // highlighted thumbnail (the wallpaper in use), optional
    signal picked(string path)

    readonly property string home: StandardPaths.writableLocation(StandardPaths.HomeLocation).toString()
    // the theme's folder, whatever its capitalisation (the theme maker keeps your own folder name:
    // "Forever" for the theme forever)
    FolderListModel {
        id: folders
        folder: grid.home + "/Pictures/Wallpapers"
        showFiles: false
        showDirs: true
    }
    readonly property string folderName: {
        const want = grid.theme.toLowerCase();
        for (let i = 0; i < folders.count; i++) {
            const n = folders.get(i, "fileName");
            if (n && n.toLowerCase() === want)
                return n;
        }
        return grid.theme;
    }
    readonly property string folderUrl: theme ? home + "/Pictures/Wallpapers/" + folderName : ""

    FolderListModel {
        id: files
        folder: grid.folderUrl
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    GridView {
        id: view
        anchors.fill: parent
        clip: true
        visible: files.count > 0
        readonly property int cols: 2
        // A preloaded popup can be zero pixels wide before Plasma sizes
        // its window. GridView must always have positive cell dimensions.
        cellWidth: Math.max(1, Math.floor(width / cols))
        cellHeight: Math.round(cellWidth * 0.62)
        model: width >= cols && height > 0 ? files : null
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: cell
            required property url fileUrl
            required property string filePath
            width: view.cellWidth
            height: view.cellHeight
            Item {
                id: thumb
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing / 2
                Image {
                    id: img
                    anchors.fill: parent
                    source: cell.fileUrl
                    sourceSize.width: 360
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: false
                }
                Rectangle {
                    id: mask
                    anchors.fill: parent
                    radius: 12
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: img
                    maskEnabled: true
                    maskSource: mask
                    opacity: hover.containsMouse ? 1 : 0.92
                }
                Rectangle { // selection / hover ring
                    anchors.fill: parent
                    radius: 12
                    color: "transparent"
                    border.width: 2
                    border.color: cell.fileUrl === grid.current ? Kirigami.Theme.highlightColor
                                  : (hover.containsMouse ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.5) : "transparent")
                }
                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: grid.picked(cell.filePath)
                }
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width * 0.85
        visible: files.count === 0
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.large
            Layout.preferredHeight: Kirigami.Units.iconSizes.large
            source: "preferences-desktop-wallpaper"
            isMask: true
            color: Kirigami.Theme.textColor
            opacity: 0.4
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            opacity: 0.7
            text: i18n("No wallpapers for this theme yet. Add images to ~/Pictures/Wallpapers/%1", grid.folderName)
        }
        PlasmaComponents.Button {
            Layout.alignment: Qt.AlignHCenter
            icon.name: "folder-open"
            text: i18n("Open folder")
            enabled: grid.theme !== ""
            onClicked: Qt.openUrlExternally(grid.folderUrl)
        }
    }
}
