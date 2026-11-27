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
    property string widestText: "100%"     // sizes the readout so it never changes width

    Layout.minimumWidth: row.implicitWidth
    Layout.preferredWidth: row.implicitWidth
    Layout.maximumWidth: row.implicitWidth
    Layout.fillHeight: true

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Dial {
            id: d
            pal: cg.pal
            compact: true
            Layout.preferredWidth: Math.round(cg.height * 0.82)
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: cg.text
            color: cg.pal.panelInk
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: metrics.advanceWidth + 2
            Layout.alignment: Qt.AlignVCenter
            TextMetrics {
                id: metrics
                text: cg.widestText
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: cg.plasmoidItem.expanded = !cg.plasmoidItem.expanded
    }
}
