// Workshop XP splash: a lookalike of the classic start-up screen, drawn here: black, a
// "Workshop xp" wordmark, and three blue blocks sliding through a rounded progress box.
// No original artwork.
import QtQuick

Rectangle {
    id: root
    property int stage
    color: "#000000"

    onStageChanged: if (stage >= 2) intro.start()

    Item {
        id: content
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -30
        width: 420
        height: 200
        opacity: 0

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Text {
                text: "Workshop"
                color: "#ffffff"
                font.family: "Tahoma"
                font.pixelSize: 52
                font.bold: true
            }
            Text {
                text: "xp"
                color: "#ff8a1c"
                font.family: "Tahoma"
                font.pixelSize: 34
                font.bold: true
                font.italic: true
            }
        }

        // the progress box: a rounded grey frame with three blue blocks moving through it
        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            y: 130
            width: 156
            height: 20
            radius: 5
            color: "#000000"
            border.color: "#b8b8b8"
            border.width: 2
            clip: true

            Row {
                id: blocks
                y: 4
                spacing: 2
                Repeater {
                    model: 3
                    Rectangle {
                        width: 9; height: 12; radius: 1
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#9ac0ff" }
                            GradientStop { position: 0.45; color: "#3a6ff0" }
                            GradientStop { position: 1.0; color: "#1c3fb8" }
                        }
                    }
                }
                NumberAnimation on x {
                    from: -32
                    to: 156
                    duration: 1900
                    loops: Animation.Infinite
                }
            }
        }
    }

    NumberAnimation {
        id: intro
        target: content
        property: "opacity"
        to: 1
        duration: 300
    }
}
