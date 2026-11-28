/*
    Workshop lock screen: the password prompt as one card in the launcher's style (picture,
    name, a pill password field with a round accent unlock button, messages, media and the
    Sleep / Switch user buttons). Only this file is Workshop's: the rest of the lock screen
    (authentication, wallpaper, clock, timers) is Plasma's own, copied fresh from Plasma by
    scripts/workshop-shell.py, so unlocking works exactly as in Plasma.

    Same interface as Plasma's MainBlock.qml and SessionManagementScreen.qml, which this replaces
    (SPDX-FileCopyrightText: 2016 David Edmundson; SPDX-License-Identifier: LGPL-2.0-or-later).
*/
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker

import org.kde.breeze.components

FocusScope {
    id: sessionManager

    // ---- the interface LockScreenUi.qml and NoPasswordUnlock.qml use ----
    property alias passwordInputVisible: passwordLayout.visible
    readonly property alias mainPasswordBox: passwordBox
    property bool lockScreenUiVisible: false
    property alias showPassword: passwordBox.showPassword
    property alias notificationMessage: notificationsLabel.text
    property alias actionItems: actionItemsLayout.children
    property alias actionItemsVisible: actionItemsLayout.visible
    property var userListModel
    property bool showUserList: true
    property alias userList: userAnchor         // LockScreenUi centres the clock above its y
    property Item authenticationTypeItem: null
    default property alias _children: innerLayout.children
    property int visibleBoundary: mapFromItem(loginButton, 0, 0).y
    onHeightChanged: visibleBoundary = mapFromItem(loginButton, 0, 0).y + loginButton.height + Kirigami.Units.smallSpacing

    signal passwordResult(string password)
    signal userSelected()

    function playHighlightAnimation() {
        bounceAnimation.start();
    }
    function startLogin() {
        const password = passwordBox.text;
        loginButton.forceActiveFocus();   // works round QTBUG-55460 (see Plasma's MainBlock.qml)
        passwordResult(password);
    }

    // ---- look ----
    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    readonly property color base: Kirigami.Theme.backgroundColor
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property bool light: base.hslLightness > 0.5
    readonly property color cardSolid: light ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property string mono: Kirigami.Theme.fixedWidthFont.family

    readonly property var user: userListModel && userListModel.count > 0 ? userListModel.get(0) : null

    // the top of the card in this item's coordinates (the clock sits halfway above it)
    Item {
        id: userAnchor
        y: card.y
        width: 1
        height: 1
        function decrementCurrentIndex() {}
        function incrementCurrentIndex() {}
    }

    MultiEffect {
        source: card
        anchors.fill: card
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: sessionManager.light ? 0.2 : 0.5
        shadowBlur: 1.0
        shadowVerticalOffset: 12
        blurMax: 48
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Kirigami.Units.gridUnit * 2
        width: 440
        height: col.implicitHeight + 56
        radius: 26
        color: Qt.rgba(sessionManager.cardSolid.r, sessionManager.cardSolid.g, sessionManager.cardSolid.b, 0.95)
        border.color: Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.10)
        border.width: 1

        ColumnLayout {
            id: col
            anchors.centerIn: parent
            width: parent.width - 56
            spacing: 14

            // picture (or initial) and name
            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 84
                implicitHeight: 84
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.rgba(sessionManager.accent.r, sessionManager.accent.g, sessionManager.accent.b, 0.16)
                    Text {
                        anchors.centerIn: parent
                        visible: face.status !== Image.Ready
                        text: ((sessionManager.user && (sessionManager.user.realName || sessionManager.user.name)) || "?").charAt(0).toUpperCase()
                        color: sessionManager.accent
                        font.family: sessionManager.mono
                        font.pixelSize: 36
                        font.weight: Font.Medium
                    }
                }
                Image {
                    id: face
                    anchors.fill: parent
                    anchors.margins: 3
                    source: sessionManager.user ? sessionManager.user.icon : ""
                    sourceSize: Qt.size(160, 160)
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
                Layout.maximumWidth: col.width
                elide: Text.ElideRight
                text: sessionManager.user ? (sessionManager.user.realName || sessionManager.user.name) : ""
                color: sessionManager.ink
                font.family: sessionManager.mono
                font.pixelSize: 24
                font.weight: Font.Medium
            }

            // the authentication types (password, fingerprint...) when there are several
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                visible: sessionManager.authenticationTypeItem !== null
                children: [sessionManager.authenticationTypeItem]
            }

            // "Unlocking failed", Caps Lock...
            Text {
                id: notificationsLabel
                Layout.fillWidth: true
                visible: text !== ""
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.7)
                font.family: sessionManager.mono
                font.pixelSize: 14
                SequentialAnimation {
                    id: bounceAnimation
                    PropertyAnimation { target: notificationsLabel; property: "scale"; from: 1.0; to: 1.1; duration: Kirigami.Units.longDuration; easing.type: Easing.OutQuad }
                    PropertyAnimation { target: notificationsLabel; property: "scale"; from: 1.1; to: 1.0; duration: Kirigami.Units.longDuration; easing.type: Easing.InQuad }
                }
            }

            // password: a pill field and a round unlock button
            RowLayout {
                id: passwordLayout
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 10

                PlasmaExtras.PasswordField {
                    id: passwordBox
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    leftPadding: 22
                    font.family: sessionManager.mono
                    font.pixelSize: 17
                    color: sessionManager.ink
                    placeholderTextColor: Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.45)
                    text: PasswordSync.password
                    placeholderText: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Password")
                    focus: true
                    // wakes the lock screen from its idle state; no blinking cursor when hidden
                    cursorVisible: visible
                    background: Rectangle {
                        radius: height / 2
                        color: Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.08)
                        border.width: passwordBox.activeFocus ? 2 : 1
                        border.color: passwordBox.activeFocus ? sessionManager.accent
                                                             : Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.10)
                    }

                    onAccepted: {
                        if (sessionManager.lockScreenUiVisible)
                            sessionManager.startLogin();
                    }

                    Connections {
                        target: root
                        function onClearPassword() {
                            passwordBox.forceActiveFocus();
                            passwordBox.text = "";
                            passwordBox.text = Qt.binding(() => PasswordSync.password);
                        }
                        function onNotificationRepeated() {
                            sessionManager.playHighlightAnimation();
                        }
                    }
                }
                Binding {
                    target: PasswordSync
                    property: "password"
                    value: passwordBox.text
                }

                Rectangle {
                    id: loginButton
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52
                    radius: 26
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button accessible only", "Unlock")
                    color: loginMouse.containsMouse ? Qt.lighter(sessionManager.accent, 1.12) : sessionManager.accent
                    border.width: activeFocus ? 2 : 0
                    border.color: sessionManager.ink
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 22; height: 22
                        source: LayoutMirroring.enabled ? "go-previous" : "go-next"
                        isMask: true
                        color: "#ffffff"
                    }
                    Keys.onEnterPressed: sessionManager.startLogin()
                    Keys.onReturnPressed: sessionManager.startLogin()
                    Keys.onSpacePressed: sessionManager.startLogin()
                    MouseArea {
                        id: loginMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: sessionManager.startLogin()
                    }
                }
            }

            // fingerprint / smartcard hints (Plasma's, restyled)
            FailableLabel {
                kind: ScreenLocker.Authenticator.Fingerprint
                label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your fingerprint on the reader)")
            }
            FailableLabel {
                kind: ScreenLocker.Authenticator.Smartcard
                label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your smartcard)")
            }

            // media controls (passed in by LockScreenUi)
            ColumnLayout {
                id: innerLayout
                Layout.fillWidth: true
            }
        }
    }

    // Sleep / Hibernate / Switch user (passed in by LockScreenUi), under the card
    GridLayout {
        id: actionItemsLayout
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: card.bottom
        anchors.topMargin: Kirigami.Units.gridUnit
        columnSpacing: Kirigami.Units.largeSpacing
        columns: Math.max(1, visibleChildren.length)
    }

    component FailableLabel : Text {
        id: _failableLabel
        required property int kind
        required property string label

        visible: authenticator.authenticatorTypes & kind
        text: label
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        color: Qt.rgba(sessionManager.ink.r, sessionManager.ink.g, sessionManager.ink.b, 0.6)
        font.pixelSize: 13

        RejectPasswordAnimation {
            id: _rejectAnimation
            target: _failableLabel
            onFinished: _timer.restart()
        }
        Connections {
            target: authenticator
            function onNoninteractiveError(kind, authenticator) {
                if (kind & _failableLabel.kind) {
                    _failableLabel.text = Qt.binding(() => authenticator.errorMessage);
                    _rejectAnimation.start();
                }
            }
        }
        Timer {
            id: _timer
            interval: Kirigami.Units.humanMoment
            onTriggered: _failableLabel.text = Qt.binding(() => _failableLabel.label)
        }
    }
}
