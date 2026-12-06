// Panel form of a system readout, in the Workshop pill style: a small dim label ("CPU"), the
// value in the theme's monospace font, an optional temperature, and a thin accent bar underneath
// that fills with the value. The bar and the temperature turn to the theme's warning colour, then
// its danger colour, when busy or hot. Fixed width, so the island never changes size.
// Click to open the full gauge as a popup. In the palette's terminal style (Kissa) it reads as
// text: "CPU:12% 45°", the tag in its own colour, no bar; the number turns to the warning and
// danger colours instead.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: cr

    required property var pal
    required property var plasmoidItem      // the PlasmoidItem, for expanded
    property string label: ""
    property real value: 0                  // 0-100: the bar and the main number
    property real warnFrom: 80              // bar turns to the warning colour
    property real dangerFrom: 95            // ... and to the danger colour
    property bool showTemp: false
    property real temp: 0
    property real tempWarn: 80
    property real tempDanger: 90

    readonly property string mono: Kirigami.Theme.fixedWidthFont.family
    readonly property color ink: pal.panelInk
    readonly property color barColor: value >= dangerFrom ? pal.danger : value >= warnFrom ? pal.warn : pal.accent
    readonly property color tempColor: temp >= tempDanger ? pal.danger : temp >= tempWarn ? pal.warn
                                       : Qt.rgba(ink.r, ink.g, ink.b, 0.72)

    function pct(v) {
        return Math.round(v || 0) + "%";
    }

    // the space between readouts sits mostly on the right, so whatever comes before the first
    // one (the warning lamps) stays close to it
    readonly property int padLeft: 1
    readonly property int padRight: Math.round(Kirigami.Units.smallSpacing * 2)
    Layout.minimumWidth: row.implicitWidth + padLeft + padRight
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: Layout.minimumWidth
    Layout.fillHeight: true

    RowLayout {
        id: row
        x: cr.padLeft
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: cr.pal.terminal ? 0 : -1
        spacing: Math.round(Kirigami.Units.smallSpacing * 0.9)

        Text {
            text: cr.pal.terminal ? cr.label + ":" : cr.label
            color: cr.pal.terminal ? cr.pal.tagColor(cr.label) : Qt.rgba(cr.ink.r, cr.ink.g, cr.ink.b, 0.5)
            font.family: cr.mono
            font.pixelSize: cr.pal.terminal ? Kirigami.Theme.defaultFont.pixelSize
                                             : Math.round(Kirigami.Theme.defaultFont.pixelSize * 0.78) || 10
            font.weight: cr.pal.terminal ? Font.Normal : Font.DemiBold
            font.letterSpacing: cr.pal.terminal ? 0 : 0.6
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: cr.pal.terminal ? -Math.round(Kirigami.Units.smallSpacing * 0.9) : 0
        }
        Text {
            text: cr.pct(cr.value)
            color: cr.pal.terminal && cr.value >= cr.warnFrom ? cr.barColor : cr.ink
            font.family: cr.mono
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: wide.advanceWidth + 1   // fixed width: the island never shifts
            Layout.alignment: Qt.AlignVCenter
            TextMetrics { id: wide; text: "100%"; font.family: cr.mono }   // room for all three digits
        }
        Text {
            visible: cr.showTemp
            text: Math.round(cr.temp || 0) + "°"
            color: cr.tempColor
            font.family: cr.mono
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: wideT.advanceWidth + 1
            Layout.alignment: Qt.AlignVCenter
            TextMetrics { id: wideT; text: "88°"; font.family: cr.mono }
            Behavior on color { ColorAnimation { duration: 300 } }
        }
    }

    // the thin usage bar under the readout
    Rectangle {
        id: track
        visible: !cr.pal.terminal
        anchors.left: row.left
        anchors.right: row.right
        anchors.top: row.bottom
        anchors.topMargin: 2
        height: 2
        radius: 1
        color: Qt.rgba(cr.ink.r, cr.ink.g, cr.ink.b, 0.12)
        Rectangle {
            height: parent.height
            radius: parent.radius
            width: Math.max(parent.height, parent.width * Math.min(1, Math.max(0, cr.value / 100)))
            color: cr.barColor
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 300 } }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: cr.plasmoidItem.expanded = !cr.plasmoidItem.expanded
    }
}
