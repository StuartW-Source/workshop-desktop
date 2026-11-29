// Snap layouts and snap assist: the launcher's side (the KWin side is workshop-snap.js).
//
// One overlay on the window's screen, in one of three modes:
//   "drag"    a window is being dragged to the top of the screen: the layouts drop down under
//             the bar; the space under the pointer lights up; dropping snaps it there. This mode
//             takes no input (KWin holds the pointer during a move; KWin reports where it is).
//   "keys"    Meta+Z: the same strip; arrows/Tab and Enter, or click a space; Esc or a click
//             elsewhere closes.
//   "assist"  after a snap, each other space of the layout in turn shows a card listing the
//             other windows on that screen; pick one to put it there. Esc or a click elsewhere
//             stops.
// Snapped windows fill their space exactly, like KWin's own tiling.
import QtQuick
import QtQuick.Window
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
    readonly property bool lightTheme: base.hslLightness > 0.5
    readonly property color cardSolid: lightTheme ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)

    // each layout: its spaces as [x, y, width, height] fractions of the work area
    readonly property var layouts: [
        [[0, 0, 1/2, 1], [1/2, 0, 1/2, 1]],
        [[0, 0, 2/3, 1], [2/3, 0, 1/3, 1]],
        [[0, 0, 1/3, 1], [1/3, 0, 2/3, 1]],
        [[0, 0, 1/3, 1], [1/3, 0, 1/3, 1], [2/3, 0, 1/3, 1]],
        [[0, 0, 1/2, 1], [1/2, 0, 1/2, 1/2], [1/2, 1/2, 1/2, 1/2]],
        [[0, 0, 1/2, 1/2], [1/2, 0, 1/2, 1/2], [0, 1/2, 1/2, 1/2], [1/2, 1/2, 1/2, 1/2]]
    ]

    property string mode: ""       // "drag" | "keys" | "assist"
    property var info: null         // from workshop-snap.js: id, screen, screenGeometry, area, others
    property var hot: null          // {layout, space}
    // snap assist
    property var rest: []           // rects still to fill (global)
    property var used: []           // window ids already placed
    property var choices: []
    property int choice: 0

    color: "transparent"
    visible: false
    title: "workshop-snap"
    flags: mode === "drag" ? (Qt.FramelessWindowHint | Qt.WindowTransparentForInput) : Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: mode === "drag" ? LayerShell.Window.KeyboardInteractivityNone
                                                             : LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-snap"
    LayerShell.Window.wantsToBeOnActiveScreen: false

    // screen-local geometry
    readonly property var sg: info ? info.screenGeometry : ({ x: 0, y: 0, width: 1, height: 1 })
    readonly property var area: info ? info.area : ({ x: 0, y: 0, width: 1, height: 1 })
    readonly property real aspect: area.width / Math.max(1, area.height)

    function spaceRect(s) {
        const x0 = Math.round(area.x + s[0] * area.width), x1 = Math.round(area.x + (s[0] + s[2]) * area.width);
        const y0 = Math.round(area.y + s[1] * area.height), y1 = Math.round(area.y + (s[1] + s[3]) * area.height);
        return { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
    }

    function showOn(newInfo, newMode) {
        if (!newInfo)
            return;
        if (!visible)
            backend.refreshTheme();   // the theme may have changed since the launcher started
        const moved = !info || info.screen !== newInfo.screen;
        info = newInfo;
        if (visible && mode === newMode && !moved)
            return;
        visible = false;
        mode = newMode;
        const scr = backend.screens.find(s => s.name === newInfo.screen);   // QScreen, for layer-shell
        if (scr)
            win.LayerShell.Window.screen = scr;
        visible = true;
        strip.opacity = 0;
        strip.scale = 0.96;
        stripIn.restart();
        if (mode !== "drag") {
            requestActivate();
            strip.forceActiveFocus();
        }
    }
    property string lastPlaced: ""  // focused when the overlay closes
    function close() {
        visible = false;
        mode = "";
        hot = null;
        rest = [];
        if (lastPlaced)
            backend.snapFocus(lastPlaced);
        lastPlaced = "";
    }

    // ---- from the launcher (workshop-snap.js) ----
    Connections {
        target: win.backend
        function onSnapOpen(newInfo) {
            if (win.visible && win.mode === "keys") {
                win.close();
                return;
            }
            win.hot = { layout: 0, space: 0 };
            win.showOn(newInfo, "keys");
        }
        function onSnapDrag(newInfo) {
            dragAlive.restart();
            const p = newInfo.cursor;
            if (win.visible && win.mode === "drag") {
                win.info = newInfo;
                if (win.nearStrip(p)) {
                    win.hot = win.spaceAt(p.x - win.sg.x, p.y - win.sg.y);
                    return;
                }
                if (!newInfo.zone) {
                    win.close();
                    return;
                }
            }
            if (newInfo.zone) {
                win.hot = null;
                win.showOn(newInfo, "drag");
            }
        }
        function onSnapDrop(dropInfo) {
            if (!win.visible || win.mode !== "drag")
                return;
            const h = win.hot;
            const keep = win.info;   // the strip's screen, not where the window ended up
            win.close();
            if (h) {
                keep.others = dropInfo.others;
                win.snap(dropInfo.id, h.layout, h.space, keep);
            }
        }
    }

    // while dragging, KWin reports the pointer many times a second; if the reports (or the drop)
    // stop arriving, don't leave the strip on screen
    Timer {
        id: dragAlive
        interval: 10000   // (a pointer held still sends nothing, so allow a long pause)
        onTriggered: if (win.visible && win.mode === "drag") win.close()
    }

    // ---- snapping ----
    function snap(id, layoutIndex, spaceIndex, at) {
        info = at;
        const spaces = layouts[layoutIndex];
        const r = spaceRect(spaces[spaceIndex]);
        backend.snapPlace(id, r.x, r.y, r.width, r.height);
        lastPlaced = id;
        const rects = [];
        for (let i = 0; i < spaces.length; ++i)
            if (i !== spaceIndex)
                rects.push(spaceRect(spaces[i]));
        rest = rects;
        used = [id];
        nextSpace();
    }
    function nextSpace() {
        choices = rest.length ? (info.others || []).filter(o => used.indexOf(o.id) < 0) : [];
        if (!choices.length) {
            close();
            return;
        }
        choice = 0;
        if (visible && mode === "keys") {
            mode = "assist";   // same window, no flicker
        } else {
            visible = false;
            mode = "assist";
            visible = true;
        }
        assistCard.opacity = 0;
        assistIn.restart();
        requestActivate();
        assistGrid.forceActiveFocus();
    }
    function pick(o) {
        const r = rest[0];
        rest = rest.slice(1);
        used = used.concat([o.id]);
        backend.snapPlace(o.id, r.x, r.y, r.width, r.height);
        lastPlaced = o.id;
        nextSpace();
    }

    // dragging: is the pointer over (or near) the strip, and which space is under it
    function nearStrip(p) {
        const lx = p.x - sg.x, ly = p.y - sg.y;
        return lx >= strip.x - 40 && lx <= strip.x + strip.width + 40 && ly >= -20 && ly <= strip.y + strip.height + 40;
    }
    function spaceAt(lx, ly) {
        const all = strip.spaces;
        for (let i = 0; i < all.length; ++i) {
            const s = all[i];
            const tl = s.mapToItem(null, 0, 0);
            if (lx >= tl.x && lx < tl.x + s.width && ly >= tl.y && ly < tl.y + s.height)
                return { layout: s.layoutIndex, space: s.spaceIndex };
        }
        return null;
    }
    function step(d) {
        const flat = [];
        for (let l = 0; l < layouts.length; ++l)
            for (let s = 0; s < layouts[l].length; ++s)
                flat.push({ layout: l, space: s });
        let i = flat.findIndex(f => hot && f.layout === hot.layout && f.space === hot.space);
        hot = flat[(i + d + flat.length) % flat.length];
    }

    // a click outside the cards closes (keys and assist modes)
    MouseArea {
        anchors.fill: parent
        enabled: win.mode !== "drag"
        onClicked: win.close()
    }

    // ================= the layout strip =================
    MultiEffect {
        source: strip
        anchors.fill: strip
        visible: strip.visible
        scale: strip.scale
        opacity: strip.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: win.lightTheme ? 0.2 : 0.5
        shadowBlur: 1.0
        shadowVerticalOffset: 8
        blurMax: 32
    }
    Rectangle {
        id: strip
        visible: win.mode === "drag" || win.mode === "keys"
        property var spaces: []
        readonly property int thumbW: 118
        readonly property int thumbH: Math.round(thumbW / win.aspect)
        x: Math.round((win.width - width) / 2)
        y: win.area.y - win.sg.y + 6
        width: row.width + 36
        height: row.height + label.height + 40
        radius: 22
        color: Qt.rgba(win.cardSolid.r, win.cardSolid.g, win.cardSolid.b, 0.97)
        border.color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.10)
        border.width: 1

        ParallelAnimation {
            id: stripIn
            NumberAnimation { target: strip; property: "opacity"; to: 1; duration: 130; easing.type: Easing.OutCubic }
            NumberAnimation { target: strip; property: "scale"; to: 1; duration: 150; easing.type: Easing.OutCubic }
        }
        MouseArea { anchors.fill: parent }   // clicks between the layouts don't close

        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) win.close();
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab || e.key === Qt.Key_Down) win.step(1);
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab || e.key === Qt.Key_Up) win.step(-1);
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && win.hot)
                win.snap(win.info.id, win.hot.layout, win.hot.space, win.info);
            else return;
            e.accepted = true;
        }

        Text {
            id: label
            x: 18
            y: 12
            text: win.mode === "keys" ? "Snap layouts  ·  arrows, Enter" : "Drop on a space"
            color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.55)
            font.family: win.c.font
            font.pixelSize: 12
        }
        Row {
            id: row
            x: 18
            y: label.y + label.height + 10
            spacing: 12
            Repeater {
                model: win.layouts.length
                Rectangle {   // one layout: a small screen with its spaces
                    id: thumb
                    required property int index
                    readonly property int layoutIndex: index
                    width: strip.thumbW
                    height: strip.thumbH
                    radius: 9
                    color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.05)
                    border.color: win.hot && win.hot.layout === layoutIndex ? Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.6)
                                                                           : Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.10)
                    Repeater {
                        model: win.layouts[thumb.layoutIndex]
                        Rectangle {
                            id: space
                            required property int index
                            required property var modelData
                            readonly property int layoutIndex: thumb.layoutIndex
                            readonly property int spaceIndex: index
                            readonly property bool lit: win.hot !== null && win.hot.layout === layoutIndex && win.hot.space === spaceIndex
                            x: 4 + modelData[0] * (thumb.width - 8) + 2
                            y: 4 + modelData[1] * (thumb.height - 8) + 2
                            width: modelData[2] * (thumb.width - 8) - 4
                            height: modelData[3] * (thumb.height - 8) - 4
                            radius: 5
                            color: lit ? win.accent : Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.14)
                            Behavior on color { ColorAnimation { duration: 80 } }
                            Component.onCompleted: strip.spaces.push(space)
                            MouseArea {
                                anchors.fill: parent
                                enabled: win.mode === "keys"
                                hoverEnabled: true
                                onEntered: win.hot = { layout: space.layoutIndex, space: space.spaceIndex }
                                onClicked: win.snap(win.info.id, space.layoutIndex, space.spaceIndex, win.info)
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= snap assist =================
    MultiEffect {
        source: assistCard
        anchors.fill: assistCard
        visible: assistCard.visible
        opacity: assistCard.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: win.lightTheme ? 0.2 : 0.45
        shadowBlur: 1.0
        shadowVerticalOffset: 8
        blurMax: 32
    }
    Rectangle {
        id: assistCard
        visible: win.mode === "assist" && win.rest.length > 0
        readonly property var r: win.rest.length ? win.rest[0] : ({ x: 0, y: 0, width: 0, height: 0 })
        x: r.x - win.sg.x + 12
        y: r.y - win.sg.y + 12
        width: Math.max(0, r.width - 24)
        height: Math.max(0, r.height - 24)
        radius: 22
        color: Qt.rgba(win.cardSolid.r, win.cardSolid.g, win.cardSolid.b, 0.96)
        border.color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.10)
        border.width: 1
        NumberAnimation { id: assistIn; target: assistCard; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
        MouseArea { anchors.fill: parent }

        Text {
            id: assistLabel
            x: 22
            y: 18
            text: "Fill this space  ·  Esc to skip"
            color: Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.55)
            font.family: win.c.font
            font.pixelSize: 13
        }
        GridView {
            id: assistGrid
            anchors.fill: parent
            anchors.topMargin: assistLabel.y + assistLabel.height + 14
            anchors.leftMargin: 18
            anchors.rightMargin: 6
            anchors.bottomMargin: 12
            clip: true
            model: win.choices
            readonly property int cols: Math.max(1, Math.floor(width / 150))
            cellWidth: Math.floor(width / cols)
            cellHeight: 132
            currentIndex: win.choice
            focus: true
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Escape) win.close();
                else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.choice = (win.choice + 1) % win.choices.length;
                else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) win.choice = (win.choice - 1 + win.choices.length) % win.choices.length;
                else if (e.key === Qt.Key_Down) win.choice = Math.min(win.choices.length - 1, win.choice + cols);
                else if (e.key === Qt.Key_Up) win.choice = Math.max(0, win.choice - cols);
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.pick(win.choices[win.choice]);
                else return;
                e.accepted = true;
            }
            delegate: Rectangle {
                id: tile
                required property int index
                required property var modelData
                width: assistGrid.cellWidth - 12
                height: assistGrid.cellHeight - 12
                radius: 16
                readonly property bool current: win.choice === index
                color: current || tileMouse.containsMouse ? Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.16)
                                                          : Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.06)
                border.width: current ? 2 : 0
                border.color: win.accent
                Kirigami.Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 16
                    width: 48; height: 48
                    source: tile.modelData.icon
                    opacity: tile.modelData.minimized ? 0.6 : 1
                }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    x: 8
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    text: tile.modelData.caption
                    color: tile.current ? win.ink : Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.65)
                    font.pixelSize: 13
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: win.choice = tile.index
                    onClicked: win.pick(tile.modelData)
                }
            }
        }
    }

}
