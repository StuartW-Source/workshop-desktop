/*
    Workshop OSD content: icon in an accent disc, a slim accent track, the value in the theme's
    monospace font (like the launcher). Text-only OSDs (keyboard layout, profiles) are the icon
    and the text. Same properties as Plasma's OsdItem.qml, which this replaces
    (SPDX-FileCopyrightText: 2014 Martin Klapetek, 2019 Kai Uwe Broulik;
    SPDX-License-Identifier: GPL-2.0-or-later).
*/
import QtQuick
import QtQuick.Effects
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

    implicitWidth: showingProgress ? 380 : Math.min(560, Math.max(220, textLabel.implicitWidth + 96))
    implicitHeight: 60

    MultiEffect {
        source: pill
        anchors.fill: pill
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: root.light ? 0.18 : 0.45
        shadowBlur: 0.8
        shadowVerticalOffset: 6
        blurMax: 24
    }

    Rectangle {
        id: pill
        anchors.fill: parent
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
