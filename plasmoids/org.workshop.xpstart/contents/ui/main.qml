// XP theme: the green start button at the left end of the taskbar. Drawn here (no original
// artwork): a glossy green gradient, rounded on its right side, with "start" in white bold
// italic and a small glowing orb. Click (or Meta) opens the start menu: the Workshop launcher,
// which switches to its XP-style menu while the XP theme is on.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // always shown as the button itself (like a spacer), sized from the taskbar's height
    readonly property real barHeight: Math.max(height, 24)
    Layout.minimumWidth: Math.round(barHeight * 3.35)
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: Layout.minimumWidth
    Layout.fillHeight: true
    preferredRepresentation: fullRepresentation
    toolTipMainText: "start"
    toolTipSubText: i18n("Click here to begin")

    function run(cmd) {
        runner.connectSource(cmd + " #" + Date.now());
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source) => disconnectSource(source)
    }

    fullRepresentation: MouseArea {
        id: button
        readonly property real h: root.barHeight
        hoverEnabled: true
        onClicked: root.run("qdbus6 org.workshop.Launcher /Launcher org.workshop.Launcher.toggle || \"$HOME/.local/bin/workshop-launcher\" toggle")

        readonly property color c0: pressed ? "#2f7a27" : "#62b85a"
        readonly property color c1: pressed ? "#2b7524" : (containsMouse ? "#4cb742" : "#3ba636")
        readonly property color c2: pressed ? "#26691f" : (containsMouse ? "#3ba433" : "#2f922b")
        readonly property color c3: pressed ? "#25641e" : (containsMouse ? "#46b03c" : "#37a032")
        Gradient {
            id: green
            GradientStop { position: 0.00; color: button.c0 }
            GradientStop { position: 0.12; color: button.c1 }
            GradientStop { position: 0.55; color: button.c2 }
            GradientStop { position: 0.88; color: button.c3 }
            GradientStop { position: 1.00; color: "#1f5e1a" }
        }
        // dark edge on the right, like a raised button
        Rectangle {
            x: parent.width - parent.height * 1.3 + 1
            width: parent.height * 1.3; height: parent.height
            radius: parent.height * 0.5
            color: "#1c4f18"
        }
        Rectangle {   // the rounded right end
            x: parent.width - parent.height * 1.3
            width: parent.height * 1.3; height: parent.height
            radius: parent.height * 0.5
            gradient: green
        }
        Rectangle {   // the square left part (flush with the screen edge)
            width: parent.width - parent.height * 0.65
            height: parent.height
            gradient: green
        }
        Rectangle {   // top gloss
            x: 2; y: 1
            width: parent.width - parent.height * 0.6
            height: parent.height * 0.3
            radius: height / 2
            color: "#ffffff"
            opacity: button.pressed ? 0.05 : 0.18
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(button.h * 0.3)
            spacing: Math.round(button.h * 0.16)
            // a small glowing orb (deliberately not any company's logo)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(button.h * 0.58); height: width
                radius: width / 2
                border.color: "#1c5a17"
                border.width: 1
                gradient: Gradient {
                    GradientStop { position: 0; color: "#ffffff" }
                    GradientStop { position: 0.5; color: "#d9f7c9" }
                    GradientStop { position: 1; color: "#7fd16d" }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.42; height: width; radius: width / 2
                    color: "#2f922b"
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "start"
                color: "#ffffff"
                font.family: "Trebuchet MS"
                font.pixelSize: Math.round(button.h * 0.56)
                font.bold: true
                font.italic: true
                style: Text.Raised
                styleColor: "#1c4f18"
            }
        }
    }
}
