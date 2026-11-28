// Workshop splash (shown while Plasma starts after login): the theme's wallpaper, softly
// blurred and darkened, with "workshop" in the theme's monospace font and a slim accent bar
// that fills as Plasma starts. Colours and fonts come from the colour scheme; the wallpaper
// from ~/.local/share/workshop/splash-wallpaper (a link kept by workshop-wallpaper).
import QtQuick
import QtQuick.Effects
import QtCore
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    property int stage

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    color: Kirigami.Theme.backgroundColor

    onStageChanged: if (stage >= 2) intro.start()

    Image {
        id: wall
        anchors.fill: parent
        source: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/workshop/splash-wallpaper"
        sourceSize.width: 1280   // blurred anyway: a small decode is quick
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        visible: wall.status === Image.Ready
        blurEnabled: true
        blur: 0.8
        blurMax: 48
        brightness: -0.35
        saturation: 0.1
    }

    Item {
        id: content
        anchors.centerIn: parent
        width: 320
        height: 120
        opacity: 0

        Text {
            id: word
            anchors.horizontalCenter: parent.horizontalCenter
            text: "workshop"
            color: "#ffffff"
            font.family: Kirigami.Theme.fixedWidthFont.family
            font.pixelSize: 46
            font.weight: Font.Medium
            font.letterSpacing: 2
        }
        Rectangle {   // accent dot, like the bar's desktop dots
            anchors.left: word.right
            anchors.leftMargin: 4
            anchors.baseline: word.baseline
            width: 10; height: 10; radius: 5
            color: root.accent
        }

        Rectangle {
            id: track
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: word.bottom
            anchors.topMargin: 28
            width: 240
            height: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.16)
            Rectangle {
                height: parent.height
                radius: parent.radius
                color: root.accent
                width: parent.width * Math.min(1, Math.max(0.08, root.stage / 6))
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }
    }

    NumberAnimation {
        id: intro
        target: content
        property: "opacity"
        to: 1
        duration: 450
        easing.type: Easing.OutCubic
    }
}
