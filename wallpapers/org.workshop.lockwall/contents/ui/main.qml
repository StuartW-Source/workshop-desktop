// Workshop Lock: the lock screen's wallpaper. Plasma's lock screen has one wallpaper setting
// for every screen; this one picks each screen's own picture (the one its desktop shows) by the
// screen's position, from the Screens map that workshop-wallpaper keeps up to date. A still
// image: the lock screen stays light.
import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    readonly property var screens: {
        try { return JSON.parse(root.configuration.Screens || "{}"); } catch (e) { return {}; }
    }
    readonly property string key: root.Screen.virtualX + "," + root.Screen.virtualY

    Rectangle { anchors.fill: parent; color: "black" }
    Image {
        anchors.fill: parent
        source: root.screens[root.key] || root.configuration.Image || ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: Math.round(root.width * 1.15)   // close to screen size, not the 4K original
        smooth: true
    }
}
