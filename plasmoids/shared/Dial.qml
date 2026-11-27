// Analogue dial used by the tachometer, coolant and fuel gauges. Carbon-racing styling:
// gunmetal bezel, carbon-fibre face, thin white italic numerals, glowing orange needle.
//
// Angles: needle rotation in degrees, 0 = pointing up (12 o'clock), clockwise positive.
// The needle follows `value` through a SpringAnimation, so it swings and settles like a
// damped mechanical needle. The animation only runs while the needle is moving.
import QtQuick
import QtQuick.Shapes

Item {
    id: dial

    required property var pal

    property real value: 0
    property real from: 0
    property real to: 100
    property real startAngle: -135
    property real sweep: 270

    property int majorCount: 10      // major intervals; labels has majorCount + 1 entries
    property int minorPerMajor: 5
    property var labels: []

    // Coloured arc segments in value units, e.g. the red line.
    property real zoneFrom: NaN
    property real zoneTo: to
    property color zoneColor: pal.danger
    property real zone2From: NaN
    property real zone2To: to
    property color zone2Color: pal.warn

    property real secondValue: NaN   // optional thin second needle
    property color secondColor: pal.second

    property string title: ""
    property string readout: ""
    property bool lightOn: false
    property color lightColor: pal.danger
    property string lightText: ""

    property bool compact: false     // panel mini-dial: major ticks and needle only

    readonly property real r: Math.min(width, height) / 2
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real bezelW: r * (compact ? 0.12 : 0.07)
    readonly property real fr: r - bezelW       // face radius

    // Deadband: sensors jitter a little every update, which would keep the spring animation
    // (and a 144 Hz repaint) running almost non-stop. Needles only move when the value has
    // changed by more than `deadband` of the scale.
    property real deadband: 0.01
    property real shownValue: value
    property real shownSecond: secondValue
    function settle(cur, next) {
        if (isNaN(next) || isNaN(cur) || Math.abs(next - cur) > Math.abs(to - from) * deadband)
            return next;
        return cur;
    }
    onValueChanged: shownValue = settle(shownValue, value)
    onSecondValueChanged: shownSecond = settle(shownSecond, secondValue)

    function angleFor(v) {
        if (isNaN(v))
            return startAngle;
        const f = Math.max(0, Math.min(1, (v - from) / (to - from)));
        return startAngle + f * sweep;
    }

    // ---- bezel: machined gunmetal ring, lit from above ------------------------------------
    Rectangle {
        anchors.centerIn: parent
        width: dial.r * 2
        height: width
        radius: width / 2
        antialiasing: true
        visible: !dial.pal.outline && !dial.pal.minimal
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.lighter(dial.pal.bezel, 1.7) }
            GradientStop { position: 0.5; color: dial.pal.bezel }
            GradientStop { position: 1.0; color: Qt.darker(dial.pal.bezel, 2.2) }
        }
    }

    // ---- face -------------------------------------------------------------------------------
    CarbonFace {
        visible: dial.pal.carbon
        anchors.centerIn: parent
        width: dial.fr * 2
        height: width
    }
    Rectangle {
        visible: !dial.pal.carbon
        anchors.centerIn: parent
        width: dial.fr * 2
        height: width
        radius: width / 2
        color: dial.pal.face
        border.color: dial.pal.neon ? dial.pal.glow : (dial.pal.outline ? dial.pal.ink
                      : (dial.pal.minimal ? Qt.rgba(dial.pal.ink.r, dial.pal.ink.g, dial.pal.ink.b, 0.16) : "transparent"))
        border.width: dial.pal.outline || dial.pal.neon ? Math.max(1, dial.r * 0.03)
                      : (dial.pal.minimal ? Math.max(1, dial.r * 0.012) : 0)
        gradient: dial.pal.outline || dial.pal.minimal ? null : faceGradient
        Gradient {
            id: faceGradient
            GradientStop { position: 0.0; color: dial.pal.faceHi }
            GradientStop { position: 1.0; color: Qt.darker(dial.pal.face, 1.3) }
        }
    }
    // thin dark lip where face meets bezel
    Rectangle {
        visible: !dial.pal.minimal
        anchors.centerIn: parent
        width: dial.fr * 2 + 2
        height: width
        radius: width / 2
        color: "transparent"
        border.color: Qt.rgba(0, 0, 0, 0.7)
        border.width: Math.max(1, dial.r * 0.012)
    }

    // ---- coloured zones (thin band at the edge of the face) -----------------------------------
    component Zone: Shape {
        id: zoneShape
        property real zFrom: NaN
        property real zTo: dial.to
        property color zColor: dial.pal.danger
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: !isNaN(zFrom)
        ShapePath {
            strokeColor: zoneShape.zColor
            strokeWidth: dial.r * (dial.compact ? 0.12 : 0.045)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: dial.cx
                centerY: dial.cy
                radiusX: dial.fr * (dial.compact ? 0.86 : 0.93)
                radiusY: radiusX
                startAngle: dial.angleFor(zoneShape.zFrom) - 90
                sweepAngle: dial.angleFor(zoneShape.zTo) - dial.angleFor(zoneShape.zFrom)
            }
        }
    }
    Zone { zFrom: dial.zone2From; zTo: dial.zone2To; zColor: dial.zone2Color; visible: !isNaN(dial.zone2From) && !dial.compact }
    Zone { zFrom: dial.zoneFrom; zTo: dial.zoneTo; zColor: dial.zoneColor }

    // ---- ticks ---------------------------------------------------------------------------------
    Repeater {
        model: dial.majorCount * dial.minorPerMajor + 1
        delegate: Item {
            required property int index
            readonly property bool major: index % dial.minorPerMajor === 0
            readonly property real v: dial.from + index / (dial.majorCount * dial.minorPerMajor) * (dial.to - dial.from)
            readonly property bool inZone: !isNaN(dial.zoneFrom) && v >= dial.zoneFrom && v <= dial.zoneTo
            width: dial.width
            height: dial.height
            visible: major || !dial.compact
            rotation: dial.startAngle + index / (dial.majorCount * dial.minorPerMajor) * dial.sweep
            Rectangle {
                width: Math.max(1, dial.r * (parent.major ? (dial.compact ? 0.07 : 0.022) : 0.01))
                height: dial.r * (parent.major ? (dial.compact ? 0.2 : 0.13) : 0.065)
                x: dial.cx - width / 2
                y: dial.cy - dial.fr * (dial.compact ? 0.9 : 0.97)
                color: parent.inZone && !dial.compact ? dial.pal.danger : (parent.major ? dial.pal.ink : dial.pal.dim)
                antialiasing: true
            }
        }
    }

    // ---- numerals --------------------------------------------------------------------------------
    Repeater {
        model: dial.compact ? 0 : dial.labels.length
        delegate: Text {
            required property int index
            readonly property real a: (dial.startAngle + index / dial.majorCount * dial.sweep - 90) * Math.PI / 180
            readonly property real v: dial.from + index / dial.majorCount * (dial.to - dial.from)
            text: dial.labels[index]
            color: !isNaN(dial.zoneFrom) && v >= dial.zoneFrom && v <= dial.zoneTo ? dial.pal.danger : dial.pal.ink
            font.pixelSize: Math.max(8, dial.r * 0.15)
            font.weight: Font.Light
            font.italic: !dial.pal.minimal
            font.features: { "tnum": 1 }
            x: dial.cx + Math.cos(a) * dial.fr * 0.68 - width / 2
            y: dial.cy + Math.sin(a) * dial.fr * 0.68 - height / 2
        }
    }

    Text {
        visible: !dial.compact && dial.title !== ""
        text: dial.title
        textFormat: Text.StyledText   // a title can carry a colour legend for dual needles
        color: dial.pal.dim
        font.pixelSize: Math.max(7, dial.r * 0.085)
        font.letterSpacing: dial.r * 0.02
        font.capitalization: Font.AllUppercase
        anchors.horizontalCenter: parent.horizontalCenter
        y: dial.cy - dial.r * 0.4
    }

    // digital readout, like a dash LCD
    Text {
        visible: !dial.compact && dial.readout !== ""
        text: dial.readout
        textFormat: Text.StyledText   // lets a readout colour each value like its needle
        color: dial.pal.ink
        font.pixelSize: Math.max(9, dial.r * 0.15)
        font.weight: dial.pal.minimal ? Font.Medium : Font.Bold
        font.italic: !dial.pal.minimal
        font.features: { "tnum": 1 }
        anchors.horizontalCenter: parent.horizontalCenter
        y: dial.cy + dial.r * 0.28
    }

    // ---- warning LED --------------------------------------------------------------------------------
    Item {
        visible: !dial.compact && dial.lightText !== ""
        width: dial.r * 0.46
        height: dial.r * 0.17
        x: dial.cx - width / 2
        y: dial.cy + dial.r * 0.56
        Rectangle { // glow
            anchors.centerIn: parent
            width: parent.width * 1.35
            height: parent.height * 2
            radius: height / 2
            color: dial.lightColor
            opacity: dial.lightOn ? 0.3 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
        Rectangle {
            anchors.fill: parent
            radius: dial.pal.minimal ? height / 2 : height * 0.3
            color: dial.lightOn ? dial.lightColor : (dial.pal.minimal ? dial.pal.well : "#101113")
            border.color: dial.lightOn ? Qt.lighter(dial.lightColor, 1.3) : (dial.pal.minimal ? dial.pal.wellEdge : "#2a2d33")
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: dial.lightText
                color: dial.lightOn ? "#111" : dial.pal.wellInk
                font.pixelSize: Math.max(7, parent.height * 0.62)
                font.bold: true
                font.letterSpacing: 1
            }
        }
    }
    readonly property bool hubLit: dial.compact && dial.lightOn

    // ---- needles ------------------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: !isNaN(dial.secondValue)
        rotation: dial.angleFor(dial.shownSecond)
        Behavior on rotation {
            SpringAnimation { spring: 2.5; damping: 0.32; epsilon: 0.25 }
        }
        Rectangle {
            width: dial.compact ? Math.max(2, dial.r * 0.09) : Math.max(2, dial.r * 0.035)
            height: dial.fr * (dial.compact ? 0.78 : 0.82)
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy - dial.fr * (dial.compact ? 0.78 : 0.72)
            color: dial.secondColor
            antialiasing: true
        }
    }

    Item {
        anchors.fill: parent
        rotation: dial.angleFor(dial.shownValue)
        Behavior on rotation {
            SpringAnimation { spring: 2.5; damping: 0.32; epsilon: 0.25 }
        }
        readonly property real nw: Math.max(2, dial.r * (dial.compact ? 0.1 : 0.04))
        readonly property real nlen: dial.fr * (dial.compact ? 0.86 : 0.9)
        // glow: a soft, wider copy under the needle (cheaper than a blur effect)
        Rectangle {
            visible: !dial.compact && !dial.pal.minimal
            width: parent.nw * 3.2
            height: parent.nlen * 0.92
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy - parent.nlen
            color: dial.pal.glow
            opacity: 0.22
        }
        Rectangle { // needle
            width: parent.nw
            height: parent.nlen
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy - parent.nlen + (dial.compact ? 0 : dial.r * 0.02)
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(dial.pal.needle, 1.35) }
                GradientStop { position: 1.0; color: dial.pal.needle }
            }
        }
        Rectangle { // counterweight tail
            visible: !dial.compact && !dial.pal.minimal
            width: parent.nw * 1.8
            height: dial.r * 0.2
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy
            color: "#1d1f23"
            antialiasing: true
        }
    }

    // hub cap: dark centre with an orange ring
    Rectangle {
        width: dial.r * (dial.compact ? 0.3 : 0.15)
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: dial.hubLit ? dial.lightColor : (dial.pal.minimal ? dial.pal.needle : "#1d1f23")
        border.color: dial.pal.needle
        border.width: dial.pal.minimal ? 0 : Math.max(1, width * 0.14)
    }
}
