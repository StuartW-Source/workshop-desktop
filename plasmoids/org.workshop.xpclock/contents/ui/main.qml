// XP theme: the taskbar clock. 12-hour time with no leading zero ("4:24 PM") in white Tahoma,
// like the original; Plasma's clock can only show "04:24 PM" in a 24-hour locale. Hover shows
// the full date, a click opens the date and time settings. Updates on the minute.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    property date now: new Date()
    toolTipMainText: Qt.formatDate(now, "dddd, d MMMM yyyy")
    toolTipSubText: ""
    readonly property string timeText: Qt.formatTime(now, "h:mm AP")
    TextMetrics { id: metrics; font.family: "Tahoma"; font.pixelSize: 12; text: root.timeText }
    Layout.minimumWidth: Math.ceil(metrics.width) + 18
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: Layout.minimumWidth
    Layout.fillHeight: true

    Timer {   // tick on the minute
        interval: (60 - root.now.getSeconds()) * 1000 + 50
        running: true
        repeat: true
        onTriggered: { root.now = new Date(); interval = (60 - root.now.getSeconds()) * 1000 + 50; }
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source) => disconnectSource(source)
    }

    fullRepresentation: MouseArea {
        hoverEnabled: true
        onClicked: runner.connectSource("systemsettings kcm_clock #" + Date.now())
        Text {
            id: label
            anchors.centerIn: parent
            text: root.timeText
            color: "#ffffff"
            font.family: "Tahoma"
            font.pixelSize: 12
        }
    }
}
