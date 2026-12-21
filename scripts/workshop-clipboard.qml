// Clipboard history (Meta+V): the launcher's rounded card listing Klipper's history, newest
// first. Type to filter, Up/Down to move, Enter (or a click) puts the item back on the
// clipboard and closes, Esc or a click outside closes. Loaded by workshop-launcher.py next to
// the launcher, so it opens instantly and follows the theme the same way.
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
    readonly property bool lightTheme: base.hslLightness > 0.5
    readonly property color cardSolid: lightTheme ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property color cardBg: Qt.rgba(cardSolid.r, cardSolid.g, cardSolid.b, 0.95)
    readonly property color fieldBg: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color dim: Qt.rgba(ink.r, ink.g, ink.b, 0.55)
    readonly property color edge: Qt.rgba(ink.r, ink.g, ink.b, 0.10)
    readonly property color pick: Qt.rgba(accent.r, accent.g, accent.b, 0.22)

    property var items: []       // [{i, text, lines}] from Klipper, newest first
    property var shown: []
    property int current: 0
    readonly property int rowH: 64
    readonly property int rowGap: 6
    readonly property int visibleRows: 7

    color: "transparent"
    visible: false
    title: "workshop-clipboard"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-clipboard"
    LayerShell.Window.wantsToBeOnActiveScreen: true

    function filter() {
        const q = field.text.trim().toLowerCase();
        shown = q === "" ? items : items.filter(it => it.text.toLowerCase().indexOf(q) >= 0);
        current = 0;
        list.positionViewAtBeginning();
    }
    function move(delta) {
        if (!shown.length)
            return;
        current = Math.max(0, Math.min(shown.length - 1, current + delta));
        list.positionViewAtIndex(current, ListView.Contain);
    }
    property point mouseRef: Qt.point(-1, -1)   // where the pointer was when the card opened

    function open() {
        mouseRef = Qt.point(-1, -1);
        backend.refreshTheme();
        items = backend.clipHistory();
        field.text = "";
        filter();
        visible = true;
        card.opacity = 0;
        card.scale = 0.97;
        showAnim.restart();
        field.forceActiveFocus();
    }
    function close() {
        visible = false;
    }
    function choose(i) {
        if (shown.length)
            backend.pickClip(shown[Math.max(0, Math.min(i, shown.length - 1))].i);
        close();
    }

    Connections {
        target: win.backend
        function onClipboardToggled() {
            if (win.visible)
                win.close();
            else
                win.open();
        }
    }

    MouseArea { anchors.fill: parent; onClicked: win.close() }

    MultiEffect {
        source: card
        anchors.fill: card
        scale: card.scale
        opacity: card.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: win.lightTheme ? 0.18 : 0.45
        shadowBlur: 1.0
        shadowVerticalOffset: 10
        blurMax: 48
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -parent.height * 0.04
        width: Math.min(parent.width - 64, 760)
        height: col.implicitHeight + 26
        radius: 24
        color: win.cardBg
        border.color: win.edge
        border.width: 1
        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        ParallelAnimation {
            id: showAnim
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "scale"; to: 1; duration: 160; easing.type: Easing.OutCubic }
        }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 58
                radius: height / 2
                color: win.fieldBg
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 12
                    Kirigami.Icon {
                        source: win.backend.iconDir + "/wi-clipboard.svg"
                        isMask: true
                        color: win.dim
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                    }
                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        color: win.ink
                        selectionColor: win.pick
                        font.family: win.c.font
                        font.pixelSize: 20
                        cursorDelegate: Rectangle {
                            width: 2
                            color: win.ink
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: field.activeFocus && win.visible
                                NumberAnimation { to: 1; duration: 0 }
                                PauseAnimation { duration: 530 }
                                NumberAnimation { to: 0; duration: 0 }
                                PauseAnimation { duration: 530 }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: field.text === ""
                            text: "Clipboard history"
                            color: win.dim
                            font: field.font
                        }
                        onTextChanged: win.filter()
                        Keys.onPressed: (e) => {
                            if (e.key === Qt.Key_Escape) {
                                win.close();
                            } else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) {
                                win.move(1);
                            } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) {
                                win.move(-1);
                            } else if (e.key === Qt.Key_PageDown) {
                                win.move(win.visibleRows);
                            } else if (e.key === Qt.Key_PageUp) {
                                win.move(-win.visibleRows);
                            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                win.choose(win.current);
                            } else {
                                return;
                            }
                            e.accepted = true;
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 12 }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(count, win.visibleRows) * (win.rowH + win.rowGap)
                clip: true
                spacing: win.rowGap
                boundsBehavior: Flickable.StopAtBounds
                model: win.shown
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === win.current
                    x: 14
                    width: ListView.view.width - 28
                    height: win.rowH
                    radius: 14
                    color: sel ? win.pick : "transparent"
                    Behavior on color { ColorAnimation { duration: 90 } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 14
                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: row.modelData.preview
                            color: win.ink
                            font.family: win.c.font
                            font.pixelSize: 15
                            lineHeight: 1.1
                            maximumLineCount: 2
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            visible: row.modelData.lines > 1
                            text: row.modelData.lines + " lines"
                            color: win.dim
                            font.family: win.c.font
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: (m) => {   // only a real mouse move selects, not a pointer that was already there
                            const g = mapToGlobal(m.x, m.y);
                            if (win.mouseRef.x < 0) { win.mouseRef = g; return; }
                            if (Math.abs(g.x - win.mouseRef.x) + Math.abs(g.y - win.mouseRef.y) >= 3) { win.mouseRef = g; win.current = row.index; }
                        }
                        onClicked: win.choose(row.index)
                    }
                }
            }

            Text {
                visible: win.shown.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: win.rowH
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: win.items.length === 0 ? "Nothing copied yet" : "No matches"
                color: win.dim
                font.family: win.c.font
                font.pixelSize: 16
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                horizontalAlignment: Text.AlignHCenter
                text: "type to filter   ↑/↓ move   ↵ copy   esc close"
                color: win.dim
                opacity: 0.6
                font.family: win.c.font
                font.pixelSize: 12
            }
        }
    }
}
