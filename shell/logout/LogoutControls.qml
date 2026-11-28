// Workshop log-out card: the user's picture and name, then a row of round-cornered tiles
// (Sleep, Restart, Shut down, Log out) and Cancel, like the power card. When Plasma asks for one
// action (a countdown), only that action and Cancel show, with the time left.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.coreaddons as KCoreAddons
import org.kde.kirigami as Kirigami

import "timer.js" as AutoTriggerTimer

Item {
    id: controls
    anchors.fill: parent

    readonly property Item hostRoot: parent
    readonly property bool showAllOptions: sdtype === ShutdownType.ShutdownTypeDefault

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    readonly property color base: Kirigami.Theme.backgroundColor
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property color danger: Kirigami.Theme.negativeTextColor
    readonly property bool light: base.hslLightness > 0.5
    readonly property color cardSolid: light ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property color dim: Qt.rgba(ink.r, ink.g, ink.b, 0.6)
    readonly property string mono: Kirigami.Theme.fixedWidthFont.family

    opacity: 0
    onHostRootChanged: showAnim.restart()
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: controls; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1; duration: 180; easing.type: Easing.OutCubic }
    }

    KCoreAddons.KUser { id: kuser }

    readonly property string countdownText: {
        const s = controls.hostRoot.remainingTime;
        switch (sdtype) {
        case ShutdownType.ShutdownTypeReboot: return "Restarting in " + s + " s";
        case ShutdownType.ShutdownTypeHalt: return "Shutting down in " + s + " s";
        default: return "Logging out in " + s + " s";
        }
    }

    MultiEffect {
        source: card
        anchors.fill: card
        scale: card.scale
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: controls.light ? 0.2 : 0.5
        shadowBlur: 1.0
        shadowVerticalOffset: 12
        blurMax: 48
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.max(560, tiles.implicitWidth + 64)
        height: col.implicitHeight + 64
        radius: 26
        color: Qt.rgba(controls.cardSolid.r, controls.cardSolid.g, controls.cardSolid.b, 0.97)
        border.color: Qt.rgba(controls.ink.r, controls.ink.g, controls.ink.b, 0.10)
        border.width: 1
        MouseArea { anchors.fill: parent }   // clicks on the card don't cancel

        ColumnLayout {
            id: col
            anchors.centerIn: parent
            width: parent.width - 64
            spacing: 18

            // picture (or initial) and name
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 76; height: 76; radius: 38
                color: Qt.rgba(controls.accent.r, controls.accent.g, controls.accent.b, 0.16)
                Text {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: (kuser.fullName || kuser.loginName || "?").charAt(0).toUpperCase()
                    color: controls.accent
                    font.family: controls.mono
                    font.pixelSize: 32
                    font.weight: Font.Medium
                }
                Image {
                    id: face
                    anchors.fill: parent
                    anchors.margins: 3
                    source: kuser.faceIconUrl
                    sourceSize: Qt.size(140, 140)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                MultiEffect {
                    anchors.fill: face
                    source: face
                    visible: face.status === Image.Ready
                    maskEnabled: true
                    maskSource: faceMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                Item {
                    id: faceMask
                    anchors.fill: face
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: kuser.fullName || kuser.loginName
                color: controls.ink
                font.family: controls.mono
                font.pixelSize: 28
                font.weight: Font.Medium
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: controls.hostRoot.countingDown ? controls.countdownText
                      : softwareUpdatePending ? "Updates are ready to install." : "Leave the desktop?"
                color: controls.dim
                font.family: controls.mono
                font.pixelSize: 15
            }

            RowLayout {
                id: tiles
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                spacing: 12

                Tile {
                    id: sleepTile
                    icon: "wi-moon"
                    text: "Sleep"
                    visible: spdMethods.SuspendState && controls.showAllOptions
                    onActivated: controls.hostRoot.sleepRequested()
                }
                Tile {
                    id: rebootTile
                    icon: "wi-reboot"
                    text: softwareUpdatePending ? "Update and restart" : "Restart"
                    visible: maysd && (sdtype === ShutdownType.ShutdownTypeReboot || controls.showAllOptions)
                    onActivated: softwareUpdatePending ? controls.hostRoot.rebootUpdateRequested() : controls.hostRoot.rebootRequested()
                }
                Tile {
                    id: shutdownTile
                    icon: "wi-shutdown"
                    text: softwareUpdatePending ? "Update and shut down" : "Shut down"
                    warn: true
                    visible: maysd && (sdtype === ShutdownType.ShutdownTypeHalt || controls.showAllOptions)
                    onActivated: softwareUpdatePending ? controls.hostRoot.haltUpdateRequested() : controls.hostRoot.haltRequested()
                }
                Tile {
                    id: logoutTile
                    icon: "wi-logout"
                    text: "Log out"
                    visible: canLogout && (sdtype === ShutdownType.ShutdownTypeNone || controls.showAllOptions)
                    onActivated: controls.hostRoot.logoutRequested()
                }
            }

            // Cancel: a wide neutral pill
            Rectangle {
                id: cancelButton
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.preferredHeight: 50
                radius: height / 2
                activeFocusOnTab: true
                color: cancelMouse.containsMouse ? Qt.rgba(controls.ink.r, controls.ink.g, controls.ink.b, 0.16)
                                                 : Qt.rgba(controls.ink.r, controls.ink.g, controls.ink.b, 0.09)
                border.width: activeFocus ? 2 : 0
                border.color: controls.accent
                Text {
                    anchors.centerIn: parent
                    text: "Cancel"
                    color: controls.ink
                    font.family: controls.mono
                    font.pixelSize: 18
                    font.weight: Font.Medium
                }
                Keys.onReturnPressed: controls.hostRoot.cancelRequested()
                Keys.onEnterPressed: controls.hostRoot.cancelRequested()
                Keys.onSpacePressed: controls.hostRoot.cancelRequested()
                Keys.onUpPressed: controls.firstTile().forceActiveFocus()
                MouseArea { id: cancelMouse; anchors.fill: parent; hoverEnabled: true; onClicked: controls.hostRoot.cancelRequested() }
            }
        }
    }

    function firstTile() {
        for (const t of [shutdownTile, rebootTile, logoutTile, sleepTile])
            if (t.visible) return t;
        return cancelButton;
    }
    // the action Plasma asked for (or Shut down) starts focused
    Component.onCompleted: {
        const asked = sdtype === ShutdownType.ShutdownTypeReboot ? rebootTile
                    : sdtype === ShutdownType.ShutdownTypeNone ? logoutTile : shutdownTile;
        (asked.visible ? asked : firstTile()).forceActiveFocus();
    }

    // an action tile: icon disc over a label; arrows move along the row, Down goes to Cancel
    component Tile: Rectangle {
        id: tile
        property string icon
        property string text
        property bool warn: false
        signal activated()
        readonly property color tint: warn ? controls.danger : controls.accent
        Layout.preferredWidth: 118
        Layout.preferredHeight: 118
        radius: 20
        activeFocusOnTab: true
        color: tileMouse.containsMouse || activeFocus ? Qt.rgba(tint.r, tint.g, tint.b, 0.16)
                                                      : Qt.rgba(controls.ink.r, controls.ink.g, controls.ink.b, 0.06)
        border.width: activeFocus ? 2 : 0
        border.color: tint
        Behavior on color { ColorAnimation { duration: 100 } }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 20
            width: 48; height: 48; radius: 24
            color: Qt.rgba(tile.tint.r, tile.tint.g, tile.tint.b, 0.16)
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 24; height: 24
                source: Qt.resolvedUrl("images/" + tile.icon + ".svg")
                isMask: true
                color: tile.tint
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            width: parent.width - 12
            horizontalAlignment: Text.AlignHCenter
            text: tile.text
            color: controls.ink
            font.family: controls.mono
            font.pixelSize: 14
            elide: Text.ElideRight
        }
        Keys.onReturnPressed: tile.activated()
        Keys.onEnterPressed: tile.activated()
        Keys.onSpacePressed: tile.activated()
        Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()
        Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
        Keys.onDownPressed: cancelButton.forceActiveFocus()
        Keys.onPressed: (event) => { AutoTriggerTimer.cancelAutoTrigger(); event.accepted = false; }
        MouseArea { id: tileMouse; anchors.fill: parent; hoverEnabled: true; onClicked: tile.activated() }
    }
}
