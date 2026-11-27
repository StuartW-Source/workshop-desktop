// A theme swatch: a disc split down the middle, the theme's background on the left and its
// accent on the right, with a hairline rim. With `glyph: true` it becomes the monochrome
// "appearance" icon used in the tray: left half filled, right half open, in one colour.
import QtQuick
import QtQuick.Shapes

Item {
    id: sw

    property color base: "#141518"     // theme background
    property color accent: "#d4d7dd"   // theme accent
    property bool glyph: false         // monochrome tray glyph (uses `ink`)
    property color ink: "#e6e7ea"
    property bool selected: false      // outer ring in the accent colour
    property color ringColor: accent

    implicitWidth: 24
    implicitHeight: 24

    readonly property real d: Math.min(width, height) - (selected ? 6 : 0)
    readonly property real r: d / 2
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real hair: Math.max(1, d * 0.07)

    // selection ring, just outside the disc
    Rectangle {
        visible: sw.selected
        anchors.centerIn: parent
        width: Math.min(sw.width, sw.height)
        height: width
        radius: width / 2
        color: "transparent"
        border.width: Math.max(1.5, width * 0.06)
        border.color: sw.ringColor
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        // left half
        ShapePath {
            strokeWidth: -1
            fillColor: sw.glyph ? sw.ink : sw.base
            startX: sw.cx; startY: sw.cy - sw.r
            PathArc { x: sw.cx; y: sw.cy + sw.r; radiusX: sw.r; radiusY: sw.r; direction: PathArc.Counterclockwise }
            PathLine { x: sw.cx; y: sw.cy - sw.r }
        }
        // right half
        ShapePath {
            strokeWidth: -1
            fillColor: sw.glyph ? "transparent" : sw.accent
            startX: sw.cx; startY: sw.cy - sw.r
            PathArc { x: sw.cx; y: sw.cy + sw.r; radiusX: sw.r; radiusY: sw.r; direction: PathArc.Clockwise }
            PathLine { x: sw.cx; y: sw.cy - sw.r }
        }
        // hairline rim
        ShapePath {
            fillColor: "transparent"
            strokeColor: sw.glyph ? sw.ink : Qt.rgba(0.5, 0.5, 0.5, 0.45)
            strokeWidth: sw.glyph ? Math.max(1.5, sw.d * 0.09) : sw.hair
            PathAngleArc {
                centerX: sw.cx; centerY: sw.cy
                radiusX: sw.r - (sw.glyph ? Math.max(1.5, sw.d * 0.09) : sw.hair) / 2
                radiusY: radiusX
                startAngle: 0; sweepAngle: 360
            }
        }
    }
}
