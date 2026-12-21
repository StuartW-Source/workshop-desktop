/*
    Workshop OSD content: icon in an accent disc, a slim accent track, the value in the theme's
    monospace font (like the launcher). Text-only OSDs (keyboard layout, profiles) are the icon
    and the text. Same properties as Plasma's OsdItem.qml, which this replaces
    (SPDX-FileCopyrightText: 2014 Martin Klapetek, 2019 Kai Uwe Broulik;
    SPDX-License-Identifier: GPL-2.0-or-later).
*/
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: root

    property int timeout: 1800
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon
    property bool showingProgress: false

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    readonly property color base: Kirigami.Theme.backgroundColor
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property bool light: base.hslLightness > 0.5
    readonly property color cardSolid: light ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property string mono: Kirigami.Theme.fixedWidthFont.family

    readonly property real value: Number(osdValue) || 0
    readonly property string label: (showingProgress ? osdAdditionalText : osdValue) ?? ""

    // the pill's size: the window is made exactly this big and the pill covers all of it (whatever
    // padding Plasma's frame leaves round the item), so nothing but the pill is on screen
    readonly property int pillWidth: showingProgress ? 380 : Math.min(560, Math.max(220, textLabel.implicitWidth + 96))
    readonly property int pillHeight: 60
    implicitWidth: pillWidth
    implicitHeight: pillHeight

    // no drop shadow: the window is only a little bigger than the pill, so a shadow was cut off at
    // its edge and showed as a dark rectangle behind it

    Rectangle {
        id: pill
        x: -root.x
        y: -root.y
        width: root.Window.window ? root.Window.window.width : root.width
        height: root.Window.window ? root.Window.window.height : root.height
        radius: height / 2
        color: Qt.rgba(root.cardSolid.r, root.cardSolid.g, root.cardSolid.b, 0.97)
        border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.10)
        border.width: 1

        // icon in a soft accent disc
        Rectangle {
            id: disc
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 40; height: 40; radius: 20
            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.16)
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 22; height: 22
                source: root.icon
                isMask: true
                color: root.accent
            }
        }

        // progress: an optional small label, the track, the percentage
        Item {
            visible: root.showingProgress
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: percent.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            height: 30

            Text {
                id: small
                visible: text !== ""
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                text: root.osdAdditionalText
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.6)
                font.pixelSize: 12
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            Rectangle {
                id: track
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: small.visible ? undefined : parent.verticalCenter
                anchors.bottom: small.visible ? parent.bottom : undefined
                anchors.bottomMargin: 4
                height: 6
                radius: 3
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Math.max(0, Math.min(1, root.value / Math.max(1, root.osdMaxValue)))
                    // over 100 % (volume boost): the theme's warning colour
                    color: root.value > 100 ? Kirigami.Theme.neutralTextColor : root.accent
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
        }
        TextMetrics { id: widest; text: "100%"; font: percent.font }
        Text {
            id: percent
            visible: root.showingProgress
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            width: Math.ceil(widest.advanceWidth)
            horizontalAlignment: Text.AlignRight
            text: Math.round(root.value) + "%"
            color: root.value > 125 ? Kirigami.Theme.negativeTextColor : root.ink
            font.family: root.mono
            font.pixelSize: 17
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }

        // text-only OSD
        Text {
            id: textLabel
            visible: !root.showingProgress
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.ink
            font.family: root.mono
            font.pixelSize: 16
            font.weight: Font.Medium
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }
}
