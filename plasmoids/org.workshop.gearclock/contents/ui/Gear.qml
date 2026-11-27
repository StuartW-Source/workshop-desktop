// A spur gear centred on (cx, cy). `rotation` (degrees, clockwise) turns it about its centre.
// Tooth 0 points along +x at rotation 0, so meshing maths in main.qml lines up.
import QtQuick
import QtQuick.Shapes

Item {
    id: gear

    required property int teeth
    required property real module_     // tooth size: pitch radius = module * teeth / 2
    property real cx: 0
    property real cy: 0
    property color color: "#b08a3e"
    property color edge: Qt.darker(color, 1.6)
    property int spokes: teeth >= 30 ? 6 : (teeth >= 18 ? 4 : 0)
    property bool outline: false   // blueprint line art: stroked, not filled

    readonly property real pitchR: module_ * teeth / 2
    readonly property real tipR: pitchR + module_
    readonly property real rootR: pitchR - module_ * 1.25

    width: tipR * 2
    height: tipR * 2
    x: cx - tipR
    y: cy - tipR

    function toothPath() {
        const pts = [];
        const p = 2 * Math.PI / teeth;
        const c = tipR;
        function pt(r, a) { return Qt.point(c + r * Math.cos(a), c + r * Math.sin(a)); }
        for (let k = 0; k < teeth; k++) {
            const a = k * p;
            pts.push(pt(rootR, a - p * 0.5));
            pts.push(pt(rootR, a - p * 0.27));
            pts.push(pt(tipR, a - p * 0.14));
            pts.push(pt(tipR, a + p * 0.14));
            pts.push(pt(rootR, a + p * 0.27));
        }
        pts.push(pts[0]);
        return pts;
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: gear.outline ? "transparent" : gear.color
            strokeColor: gear.outline ? gear.color : gear.edge
            strokeWidth: gear.outline ? 1.5 : 1
            joinStyle: ShapePath.MiterJoin
            PathPolyline { path: gear.toothPath() }
        }
    }

    // rim / web: a darker disc inside the teeth makes the rim read as a separate ring
    Rectangle {
        visible: gear.spokes > 0
        anchors.centerIn: parent
        width: gear.rootR * 1.62
        border.color: gear.color
        border.width: gear.outline ? 1 : 0
        height: width
        radius: width / 2
        color: gear.outline ? "transparent" : Qt.darker(gear.color, 1.9)
    }
    Repeater {
        model: gear.spokes
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: gear.rootR * 1.66
            height: gear.outline ? 1.5 : Math.max(2, gear.rootR * 0.16)
            radius: height / 2
            color: gear.color
            rotation: index * 180 / gear.spokes
            antialiasing: true
        }
    }
    // hub and arbor
    Rectangle {
        anchors.centerIn: parent
        width: Math.max(6, gear.rootR * 0.42)
        height: width
        radius: width / 2
        color: gear.outline ? "transparent" : gear.color
        border.color: gear.outline ? gear.color : gear.edge
        border.width: gear.outline ? 1.5 : 1
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.42
            height: width
            radius: width / 2
            color: gear.outline ? gear.color : Qt.darker(gear.color, 2.4)
        }
    }
}
