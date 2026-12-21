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
    // Plasma's frame is hidden (below) and reshaped as a pill, so the window and the blur behind it are a pill too
    width: osd.pillWidth
    height: osd.pillHeight

    readonly property string pillPath: Qt.resolvedUrl("osd-pill.svg").toString().replace("file://", "")

    function hideFrame() {
        borders = 0;   // no frame edges, so Plasma draws no rectangular drop shadow around the window
        for (let i = 0; i < contentItem.children.length; ++i) {
            const c = contentItem.children[i];
            // Plasma's frame behind mainItem: a FrameSvgItem (imagePath) or, in newer Plasma, a DialogBackground
            if (c !== osd && (c.imagePath !== undefined || String(c).indexOf("DialogBackground") >= 0))
                { c.visible = false; for (let k = 0; k < c.children.length; ++k) if (c.children[k].imagePath !== undefined) c.children[k].imagePath = pillPath; }   // an invisible frame shaped as the pill: the window, and its blur, follow it
        }
    }
    Component.onCompleted: hideFrame()
    onVisibleChanged: if (visible) hideFrame()

    mainItem: OsdItem {
        id: osd
    }
}
