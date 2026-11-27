// Carbon-fibre panel with rounded corners (radius = width/2 for a round face) and a soft
// top-lit vignette. The texture is a 16 px tile, masked on the GPU. It's static, so it
// renders once and is cached.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: cf
    property real radius: width / 2
    property real tileScale: 1.0
    property bool vignette: true

    Image {
        id: tex
        anchors.fill: parent
        source: "carbon.png"
        fillMode: Image.Tile
        smooth: false
        visible: false
        sourceSize: Qt.size(16 * cf.tileScale, 16 * cf.tileScale)
    }
    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle {
            anchors.fill: parent
            radius: cf.radius
            antialiasing: true
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: tex
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    // top-lit sheen and darker edges, like clear-coated carbon
    Rectangle {
        visible: cf.vignette
        anchors.fill: parent
        radius: cf.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.45) }
        }
    }
}
