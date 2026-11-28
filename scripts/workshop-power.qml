// Power confirmation: a centred card over a soft dim, in the theme's colours.
// "Shut down PC?" / "Restart PC?" with No (focused, the default) and Yes (in the theme's
// warning colour). No timers. Esc, N or a click outside cancels; Y or clicking Yes confirms.
// Loaded by workshop-launcher.py next to the launcher, so it opens instantly.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

Window {
    id: win

    required property var backend

    readonly property var c: backend.colours
    readonly property color base: c.bg
    readonly property color ink: c.fg
    readonly property color accent: c.accent
    readonly property color danger: c.danger
    readonly property bool lightTheme: base.hslLightness > 0.5
    readonly property color cardSolid: lightTheme ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property color dim: Qt.rgba(ink.r, ink.g, ink.b, 0.6)

    property string action: ""      // "shutdown" | "reboot"
    property bool test: false       // test mode: Yes only closes
    readonly property string headline: action === "reboot" ? "Restart PC?" : "Shut down PC?"
    readonly property string yesText: action === "reboot" ? "Yes, restart" : "Yes, shut down"
    readonly property string icon: backend.iconDir + (action === "reboot" ? "/wi-reboot.svg" : "/wi-shutdown.svg")

    color: "transparent"
    visible: false
    title: "workshop-power"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-power"
    LayerShell.Window.wantsToBeOnActiveScreen: true

    function open(act, isTest) {
        backend.refreshTheme();
        action = act;
        test = isTest;
        visible = true;
        card.opacity = 0;
        card.scale = 0.96;
        showAnim.restart();
        noButton.forceActiveFocus();
    }
    function cancel() {
        visible = false;
    }
    function confirm() {
        visible = false;
        if (!test)
            backend.doPower(action);
    }

    Connections {
        target: win.backend
        function onPowerRequested(act, isTest) {
            if (win.backend.launcherStyle() !== "xp")   // XP theme: workshop-power-xp.qml instead
                win.open(act, isTest);
        }
    }

    // soft dim behind the card; a click anywhere outside the card cancels
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: win.visible ? 0.35 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        MouseArea { anchors.fill: parent; onClicked: win.cancel() }
    }

    MultiEffect {
        source: card
        anchors.fill: card
        scale: card.scale
        opacity: card.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: win.lightTheme ? 0.2 : 0.5
        shadowBlur: 1.0
        shadowVerticalOffset: 12
        blurMax: 48
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 520
        height: col.implicitHeight + 64
        radius: 26
        color: Qt.rgba(win.cardSolid.r, win.cardSolid.g, win.cardSolid.b, 0.97)
        border.color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.10)
        border.width: 1

        ParallelAnimation {
            id: showAnim
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: 150; easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "scale"; to: 1; duration: 170; easing.type: Easing.OutCubic }
        }
        MouseArea { anchors.fill: parent }   // clicks on the card don't cancel

        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape || e.key === Qt.Key_N) { win.cancel(); e.accepted = true; }
            else if (e.key === Qt.Key_Y) { win.confirm(); e.accepted = true; }
        }

        ColumnLayout {
            id: col
            anchors.centerIn: parent
            width: parent.width - 64
            spacing: 22

            // icon in a soft disc tinted with the warning colour
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 76; height: 76; radius: 38
                color: Qt.rgba(win.danger.r, win.danger.g, win.danger.b, 0.14)
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 36; height: 36
                    source: win.icon
                    isMask: true
                    color: win.danger
                }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: win.headline
                color: win.ink
                font.family: win.c.font
                font.pixelSize: 34
                font.weight: Font.Medium
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: (win.test ? "Test mode: Yes only closes this card. " : "")
                      + "Open apps will be asked to close first."
                color: win.dim
                font.family: win.c.font
                font.pixelSize: 15
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 14

                // No: the default (focused); neutral
                Rectangle {
                    id: noButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: height / 2
                    activeFocusOnTab: true
                    color: noMouse.containsMouse ? Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.16)
                                                 : Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.09)
                    border.width: activeFocus ? 2 : 0
                    border.color: win.accent
                    Text {
                        anchors.centerIn: parent
                        text: "No"
                        color: win.ink
                        font.family: win.c.font
                        font.pixelSize: 20
                        font.weight: Font.Medium
                    }
                    Keys.onReturnPressed: win.cancel()
                    Keys.onEnterPressed: win.cancel()
                    Keys.onSpacePressed: win.cancel()
                    Keys.onTabPressed: yesButton.forceActiveFocus()
                    Keys.onRightPressed: yesButton.forceActiveFocus()
                    MouseArea { id: noMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancel() }
                }
                // Yes: in the theme's warning colour
                Rectangle {
                    id: yesButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: height / 2
                    activeFocusOnTab: true
                    color: yesMouse.containsMouse ? Qt.lighter(win.danger, 1.12) : win.danger
                    border.width: activeFocus ? 2 : 0
                    border.color: win.ink
                    Text {
                        anchors.centerIn: parent
                        text: win.yesText
                        color: "#ffffff"
                        font.family: win.c.font
                        font.pixelSize: 20
                        font.weight: Font.Medium
                    }
                    Keys.onReturnPressed: win.confirm()
                    Keys.onEnterPressed: win.confirm()
                    Keys.onSpacePressed: win.confirm()
                    Keys.onTabPressed: noButton.forceActiveFocus()
                    Keys.onLeftPressed: noButton.forceActiveFocus()
                    MouseArea { id: yesMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.confirm() }
                }
            }
        }
    }
}
