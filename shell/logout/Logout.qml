/*
    Workshop log-out screen: the desktop dimmed, with one card in the launcher's style holding
    Sleep / Restart / Shut down / Log out. Used by Plasma's log-out greeter through the Workshop
    shell package (scripts/workshop-shell.py). Colours and fonts follow the colour scheme.

    The plumbing (signals, countdown, one set of controls following the pointer between screens)
    is Plasma's own Logout.qml (SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez;
    SPDX-License-Identifier: GPL-2.0-or-later); timer.js and controlsowner.js are Plasma's.
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami

import "timer.js" as AutoTriggerTimer
import "controlsowner.js" as ControlsOwner

Item {
    id: root

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    function sleepRequested() { root.suspendRequested(2); }
    function hibernateRequested() { root.suspendRequested(4); }

    property real timeout: 30
    property real remainingTime: root.timeout
    readonly property bool countingDown: countDownTimer.running

    property var currentAction: {
        switch (sdtype) {
        case ShutdownType.ShutdownTypeReboot:
            return () => softwareUpdatePending ? rebootUpdateRequested() : rebootRequested();
        case ShutdownType.ShutdownTypeHalt:
            return () => softwareUpdatePending ? haltUpdateRequested() : haltRequested();
        default:
            return () => logoutRequested();
        }
    }

    readonly property bool showAllOptions: sdtype === ShutdownType.ShutdownTypeDefault

    Component {
        id: controlsComponent
        LogoutControls {}
    }
    function ensureControlsExist() {
        if (!ControlsOwner.controls)
            ControlsOwner.controls = controlsComponent.createObject(root);
    }
    Component.onCompleted: ensureControlsExist()

    // one set of controls, on the screen the pointer is on
    HoverHandler {
        onHoveredChanged: {
            if (hovered) {
                if (root.Window.window)
                    root.Window.window.requestActivate();
                if (ControlsOwner.controls && ControlsOwner.controls.parent !== root)
                    ControlsOwner.controls.parent = root;
            }
        }
    }

    QQC2.Action {
        onTriggered: root.cancelRequested()
        shortcut: "Escape"
    }

    onRemainingTimeChanged: {
        if (remainingTime <= 0)
            (currentAction)();
    }

    Timer {
        id: countDownTimer
        running: !showAllOptions
        repeat: true
        interval: 1000
        onTriggered: remainingTime--
        Component.onCompleted: {
            AutoTriggerTimer.addCancelAutoTriggerCallback(function() {
                countDownTimer.running = false;
            });
        }
    }

    // the desktop, dimmed (fades in)
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0
        Component.onCompleted: opacity = 0.55
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.cancelRequested()
    }
}
