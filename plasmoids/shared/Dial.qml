// Analogue dial used by the tachometer, coolant and fuel gauges.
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

    function angleFor(v) {
        if (isNaN(v))
            return startAngle;
        const f = Math.max(0, Math.min(1, (v - from) / (to - from)));
        return startAngle + f * sweep;
    }

    // ---- face ----------------------------------------------------------------------
    Rectangle {
        id: face
        anchors.centerIn: parent
        width: dial.r * 2
        height: width
        radius: width / 2
        color: dial.pal.face
        gradient: dial.pal.outline ? null : faceGradient
        border.color: dial.pal.neon ? dial.pal.glow : dial.pal.bezel
        border.width: Math.max(1, dial.r * (dial.compact ? 0.08 : 0.045))
        antialiasing: true

        Gradient {
            id: faceGradient
            GradientStop { position: 0.0; color: dial.pal.faceHi }
            GradientStop { position: 0.55; color: dial.pal.face }
            GradientStop { position: 1.0; color: Qt.darker(dial.pal.face, 1.3) }
        }
    }

    // ---- coloured zones ---------------------------------------------------------------
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: !isNaN(dial.zoneFrom)
        ShapePath {
            strokeColor: dial.zoneColor
            strokeWidth: dial.r * (dial.compact ? 0.14 : 0.07)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: dial.cx
                centerY: dial.cy
                radiusX: dial.r * (dial.compact ? 0.74 : 0.8)
                radiusY: radiusX
                startAngle: dial.angleFor(dial.zoneFrom) - 90
                sweepAngle: dial.angleFor(dial.zoneTo) - dial.angleFor(dial.zoneFrom)
            }
        }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: !isNaN(dial.zone2From) && !dial.compact
        ShapePath {
            strokeColor: dial.zone2Color
            strokeWidth: dial.r * 0.07
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: dial.cx
                centerY: dial.cy
                radiusX: dial.r * 0.8
                radiusY: radiusX
                startAngle: dial.angleFor(dial.zone2From) - 90
                sweepAngle: dial.angleFor(dial.zone2To) - dial.angleFor(dial.zone2From)
            }
        }
    }

    // ---- ticks -------------------------------------------------------------------------
    Repeater {
        model: dial.majorCount * dial.minorPerMajor + 1
        delegate: Item {
            required property int index
            readonly property bool major: index % dial.minorPerMajor === 0
            width: dial.width
            height: dial.height
            visible: major || !dial.compact
            rotation: dial.startAngle + index / (dial.majorCount * dial.minorPerMajor) * dial.sweep
            Rectangle {
                width: Math.max(1, dial.r * (parent.major ? (dial.compact ? 0.07 : 0.035) : 0.015))
                height: dial.r * (parent.major ? (dial.compact ? 0.22 : 0.15) : 0.08)
                x: dial.cx - width / 2
                y: dial.cy - dial.r * (dial.compact ? 0.88 : 0.92)
                color: parent.major ? dial.pal.ink : dial.pal.dim
                antialiasing: true
            }
        }
    }

    // ---- labels --------------------------------------------------------------------------
    Repeater {
        model: dial.compact ? 0 : dial.labels.length
        delegate: Text {
            required property int index
            readonly property real a: (dial.startAngle + index / dial.majorCount * dial.sweep - 90) * Math.PI / 180
            text: dial.labels[index]
            color: dial.pal.ink
            font.pixelSize: Math.max(8, dial.r * 0.13)
            font.bold: true
            font.features: { "tnum": 1 }
            x: dial.cx + Math.cos(a) * dial.r * 0.62 - width / 2
            y: dial.cy + Math.sin(a) * dial.r * 0.62 - height / 2
        }
    }

    Text {
        visible: !dial.compact && dial.title !== ""
        text: dial.title
        color: dial.pal.dim
        font.pixelSize: Math.max(8, dial.r * 0.1)
        font.letterSpacing: 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: dial.cy - dial.r * 0.38
    }

    Text {
        visible: !dial.compact && dial.readout !== ""
        text: dial.readout
        color: dial.pal.ink
        font.pixelSize: Math.max(9, dial.r * 0.14)
        font.bold: true
        font.features: { "tnum": 1 }
        anchors.horizontalCenter: parent.horizontalCenter
        y: dial.cy + dial.r * 0.3
    }

    // ---- warning light ----------------------------------------------------------------------
    Item {
        visible: !dial.compact && dial.lightText !== ""
        width: dial.r * 0.5
        height: dial.r * 0.22
        x: dial.cx - width / 2
        y: dial.cy + dial.r * 0.55
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 1.25
            height: parent.height * 1.6
            radius: height / 2
            color: dial.lightColor
            opacity: dial.lightOn ? 0.25 : 0
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: dial.lightOn ? dial.lightColor : Qt.darker(dial.lightColor, 4)
            border.color: dial.pal.bezel
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: dial.lightText
                color: dial.lightOn ? "black" : Qt.alpha(dial.pal.ink, 0.35)
                font.pixelSize: Math.max(7, parent.height * 0.6)
                font.bold: true
            }
        }
    }
    // compact: the warning shows as a lit dot on the hub
    readonly property bool hubLit: dial.compact && dial.lightOn

    // ---- needles ---------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: !isNaN(dial.secondValue)
        rotation: dial.angleFor(dial.secondValue)
        Behavior on rotation {
            SpringAnimation { spring: 2.5; damping: 0.32; epsilon: 0.05 }
        }
        Rectangle {
            width: Math.max(1, dial.r * 0.03)
            height: dial.r * 0.74
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy - dial.r * 0.66
            color: dial.secondColor
            antialiasing: true
        }
    }

    Item {
        anchors.fill: parent
        rotation: dial.angleFor(dial.value)
        Behavior on rotation {
            SpringAnimation { spring: 2.5; damping: 0.32; epsilon: 0.05 }
        }
        Rectangle {
            width: Math.max(2, dial.r * (dial.compact ? 0.1 : 0.05))
            height: dial.r * (dial.compact ? 0.86 : 0.84)
            radius: width / 2
            x: dial.cx - width / 2
            y: dial.cy - dial.r * (dial.compact ? 0.76 : 0.74)
            color: dial.pal.needle
            antialiasing: true
        }
    }

    // hub cap
    Rectangle {
        width: dial.r * (dial.compact ? 0.3 : 0.16)
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: dial.hubLit ? dial.lightColor : dial.pal.bezel
        border.color: Qt.darker(dial.pal.bezel, 1.4)
        border.width: 1
    }
}
