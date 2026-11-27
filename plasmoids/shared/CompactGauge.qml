// Panel form of a gauge: a mini dial plus a fixed-width readout, so the island never
// changes width as the value changes. Click to open the full gauge as a popup.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: cg

    required property var pal
    required property var plasmoidItem     // the PlasmoidItem, for expanded
    property alias dial: d
    property string text: ""
    // Readouts are sized for two digits and a unit ("88%"); three-digit values drop the unit
    // ("100"), so they fit the same width. Use fmt() to build the text.
    property string widestText: "88%"      // sizes the readout so it never changes width
    property color textColor: pal.panelInk
    // optional second readout (e.g. GPU temp), drawn in the second needle's colour
    property string text2: ""
    property string widestText2: widestText
    function fmt(v, unit) {
        const n = Math.round(v || 0);
        return n >= 100 ? String(n) : n + unit;
    }

    Layout.minimumWidth: row.implicitWidth
    Layout.preferredWidth: row.implicitWidth
    Layout.maximumWidth: row.implicitWidth
    Layout.fillHeight: true

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Math.round(Kirigami.Units.smallSpacing * 0.75)

        Dial {
            id: d
            pal: cg.pal
            compact: true
            Layout.preferredWidth: Math.round(cg.height * 0.82)
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
        }

        // Left-aligned next to the dial; the fixed width (widest possible text) sits on the
        // right, so the readout stays close to its dial and the island never changes width.
        Text {
            text: cg.text
            color: cg.textColor
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignLeft
            Layout.preferredWidth: metrics.advanceWidth + 1
            Layout.alignment: Qt.AlignVCenter
            TextMetrics {
                id: metrics
                text: cg.widestText
            }
        }
        Text {
            visible: cg.text2 !== ""
            text: cg.text2
            color: cg.dial.secondColor
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignLeft
            Layout.preferredWidth: metrics2.advanceWidth + 1
            Layout.alignment: Qt.AlignVCenter
            TextMetrics {
                id: metrics2
                text: cg.widestText2
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: cg.plasmoidItem.expanded = !cg.plasmoidItem.expanded
    }
}
