// XP theme: the "Turn off computer" dialog, in place of the Workshop power card while the XP
// theme is on. Drawn from scratch in the early-2000s style: the screen fades to grey, a small
// blue dialog offers Stand By, Turn Off and Restart as big rounded buttons, and Cancel. The
// button for what you asked (Turn Off, or Restart from the Pit Board) has the keyboard focus.
// Esc cancels; Left/Right move; Enter or Space chooses. Turn Off and Restart go through KDE, so
// apps are asked to close first; Stand By suspends.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

Window {
    id: win

    required property var backend

    property bool test: false
    property int focusIndex: 1
    readonly property var choices: [
        { action: "suspend", label: "Stand By", tile: "#e7a527", icon: "system-suspend" },
        { action: "shutdown", label: "Turn Off", tile: "#d8432b", icon: "system-shutdown" },
        { action: "reboot", label: "Restart", tile: "#3f9e33", icon: "system-reboot" },
    ]

    color: "transparent"
    visible: false
    title: "workshop-power-xp"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-power-xp"
    LayerShell.Window.wantsToBeOnActiveScreen: true

    function open(act, isTest) {
        test = isTest;
        focusIndex = act === "reboot" ? 2 : 1;
        visible = true;
        dialog.opacity = 0;
        showAnim.restart();
        keys.forceActiveFocus();
    }
    function cancel() {
        visible = false;
    }
    function choose(i) {
        visible = false;
        if (!test)
            backend.doPower(choices[i].action);
    }

    Connections {
        target: win.backend
        function onPowerRequested(act, isTest) {
            if (win.backend.launcherStyle() === "xp")
                win.open(act, isTest);
        }
    }

    // the screen behind fades to grey
    Rectangle {
        anchors.fill: parent
        color: "#3c3c3c"
        opacity: win.visible ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        MouseArea { anchors.fill: parent; onClicked: win.cancel() }
    }

    MultiEffect {
        source: dialog
        anchors.fill: dialog
        opacity: dialog.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: 0.5
        shadowBlur: 0.6
        shadowVerticalOffset: 4
    }
    Item {
        id: dialog
        anchors.centerIn: parent
        width: 440
        height: 260
        NumberAnimation { id: showAnim; target: dialog; property: "opacity"; to: 1; duration: 160 }
        MouseArea { anchors.fill: parent }

        // top band: title
        Rectangle {
            id: top
            width: parent.width
            height: 56
            topLeftRadius: 4
            topRightRadius: 4
            gradient: Gradient {
                GradientStop { position: 0; color: "#1f4ac2" }
                GradientStop { position: 1; color: "#0b2c9c" }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 16
                text: "Turn off computer"
                color: "#ffffff"
                font.family: "Tahoma"
                font.pixelSize: 20
                style: Text.Raised
                styleColor: "#061a66"
            }
        }
        // middle: the three choices
        Rectangle {
            id: mid
            anchors.top: top.bottom
            width: parent.width
            height: 148
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#5f86e0" }
                GradientStop { position: 0.5; color: "#8aaaf0" }
                GradientStop { position: 1; color: "#5f86e0" }
            }
            Rectangle { width: parent.width; height: 2; color: "#f2a33a"; opacity: 0.9 }   // orange edge
            Row {
                anchors.centerIn: parent
                spacing: 46
                Repeater {
                    model: win.choices
                    delegate: Column {
                        id: choice
                        required property var modelData
                        required property int index
                        readonly property bool lit: win.focusIndex === index || cMouse.containsMouse
                        spacing: 8
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 56; height: 56; radius: 10
                            border.color: choice.lit ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75)
                            border.width: choice.lit ? 3 : 2
                            gradient: Gradient {
                                GradientStop { position: 0; color: Qt.lighter(choice.modelData.tile, choice.lit ? 1.55 : 1.35) }
                                GradientStop { position: 0.55; color: choice.modelData.tile }
                                GradientStop { position: 1; color: Qt.darker(choice.modelData.tile, 1.25) }
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 32; height: 32
                                source: choice.modelData.icon
                                isMask: true
                                color: "#ffffff"
                            }
                            MouseArea {
                                id: cMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.focusIndex = choice.index
                                onClicked: win.choose(choice.index)
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: choice.modelData.label
                            color: "#ffffff"
                            font.family: "Tahoma"
                            font.pixelSize: 14
                            font.underline: choice.lit
                            style: Text.Raised
                            styleColor: "#2a4aa8"
                        }
                    }
                }
            }
        }
        // bottom band: Cancel
        Rectangle {
            anchors.top: mid.bottom
            width: parent.width
            height: parent.height - top.height - mid.height
            bottomLeftRadius: 4
            bottomRightRadius: 4
            gradient: Gradient {
                GradientStop { position: 0; color: "#0b2c9c" }
                GradientStop { position: 1; color: "#1f4ac2" }
            }
            Text {
                visible: win.test
                anchors.verticalCenter: parent.verticalCenter
                x: 16
                text: "Test mode: choices only close this"
                color: "#c9d6fa"
                font.family: "Tahoma"
                font.pixelSize: 11
            }
            // a beige XP push button
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 80; height: 26; radius: 3
                border.color: "#003c74"
                gradient: Gradient {
                    GradientStop { position: 0; color: cancelMouse.containsMouse ? "#fff7e6" : "#ffffff" }
                    GradientStop { position: 0.85; color: "#ece9d8" }
                    GradientStop { position: 1; color: "#d6d0bd" }
                }
                Text { anchors.centerIn: parent; text: "Cancel"; font.family: "Tahoma"; font.pixelSize: 12; color: "#000000" }
                MouseArea { id: cancelMouse; anchors.fill: parent; hoverEnabled: true; onClicked: win.cancel() }
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) win.cancel();
            else if (e.key === Qt.Key_Left) win.focusIndex = (win.focusIndex + 2) % 3;
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.focusIndex = (win.focusIndex + 1) % 3;
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.choose(win.focusIndex);
            else if (e.key === Qt.Key_S) win.choose(0);
            else if (e.key === Qt.Key_U) win.choose(1);
            else if (e.key === Qt.Key_R) win.choose(2);
            else return;
            e.accepted = true;
        }
    }
}
