/*
    Workshop on-screen display (volume, brightness, mic, keyboard layout...): a pill in the
    launcher's card style instead of Plasma's dialog frame. Installed over Plasma's own OSD
    module for plasmashell only (scripts/workshop-shell.py); colours and fonts follow the colour
    scheme, so it changes with the theme by itself.

    Based on Plasma's Osd.qml (SPDX-FileCopyrightText: 2014 Martin Klapetek, 2026 David
    Edmundson; SPDX-License-Identifier: GPL-2.0-or-later).
*/
import QtQuick
import org.kde.kirigami as Kirigami

import org.kde.plasma.workspace.osd

OsdWindow {
    id: window

    property alias timeout: osd.timeout
    property alias osdValue: osd.osdValue
    property alias osdMaxValue: osd.osdMaxValue
    property alias osdAdditionalText: osd.osdAdditionalText
    property alias icon: osd.icon
    property alias showingProgress: osd.showingProgress

    title: "workshop-osd"
    // Plasma's frame is hidden (below); its margins are kept as room for the pill's shadow
    width: osd.implicitWidth + leftPadding + rightPadding
    height: osd.implicitHeight + topPadding + bottomPadding

    function hideFrame() {
        for (let i = 0; i < contentItem.children.length; ++i) {
            const c = contentItem.children[i];
            if (c !== osd && c.imagePath !== undefined)   // the FrameSvgItem behind mainItem
                c.visible = false;
        }
    }
    Component.onCompleted: hideFrame()
    onVisibleChanged: if (visible) hideFrame()

    mainItem: OsdItem {
        id: osd
    }
}
