// Workshop launcher window. Loaded by workshop-launcher.py, which passes `backend`.
// A transparent full-screen overlay (layer shell) with a centred card: search field on top,
// matching apps below. Type to filter, Up/Down/Tab to move, Enter to launch, Esc or a click
// outside the card to close. With no matches, Enter hands the text to KRunner.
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
    // card colours, derived from the Plasma colour scheme and the Workshop accent
    readonly property color base: c.bg
    readonly property color ink: c.fg
    readonly property color accent: c.accent
    // soft, rounded, minimal: no hard frame, a faint hairline and a soft shadow
    readonly property bool lightTheme: base.hslLightness > 0.5
    readonly property color cardSolid: lightTheme ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
    readonly property color cardBg: Qt.rgba(cardSolid.r, cardSolid.g, cardSolid.b, 0.95)
    readonly property color fieldBg: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color dim: Qt.rgba(ink.r, ink.g, ink.b, 0.55)
    readonly property color edge: Qt.rgba(ink.r, ink.g, ink.b, 0.10)
    readonly property color pick: Qt.rgba(accent.r, accent.g, accent.b, 0.22)

    property var results: []
    property int current: 0
    readonly property int rowH: 54

    color: "transparent"
    visible: false
    title: "workshop-launcher"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-launcher"
    LayerShell.Window.wantsToBeOnActiveScreen: true

    function refresh() {
        results = backend.search(field.text);
        current = 0;
    }
    function open() {
        backend.refreshTheme();
        field.text = "";
        refresh();
        visible = true;
        card.opacity = 0;
        card.scale = 0.97;
        showAnim.restart();
        field.forceActiveFocus();
    }
    function close() {
        visible = false;
    }
    function activate(i) {
        if (results.length === 0) {
            if (field.text.trim() !== "")
                backend.searchEverything(field.text.trim());
        } else {
            backend.launch(results[Math.max(0, Math.min(i, results.length - 1))].id);
        }
        close();
    }

    Connections {
        target: win.backend
        function onToggled() {
            if (win.visible)
                win.close();
            else
                win.open();
        }
    }

    // click outside the card closes
    MouseArea {
        anchors.fill: parent
        onClicked: win.close()
    }

    // soft shadow under the card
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
        width: Math.min(parent.width - 64, 860)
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

        MouseArea { anchors.fill: parent } // swallow clicks on the card

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 0

            // ---- search field ----
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 58
                radius: height / 2   // pill
                color: win.fieldBg
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 12
                    Kirigami.Icon {
                        source: "search"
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
                        onTextChanged: win.refresh()
                        Keys.onPressed: (e) => {
                            if (e.key === Qt.Key_Escape) {
                                win.close();
                            } else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) {
                                win.current = Math.min(win.current + 1, win.results.length - 1);
                            } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) {
                                win.current = Math.max(win.current - 1, 0);
                            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                win.activate(win.current);
                            } else {
                                return;
                            }
                            e.accepted = true;
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 16 }

            // ---- results ----
            Repeater {
                model: win.results
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === win.current
                    Layout.fillWidth: true
                    Layout.preferredHeight: win.rowH
                    Layout.bottomMargin: 6
                    Layout.leftMargin: 14
                    Layout.rightMargin: 14
                    radius: 14
                    color: sel ? win.pick : "transparent"
                    Behavior on color { ColorAnimation { duration: 90 } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14
                        Kirigami.Icon {
                            source: row.modelData.icon
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            Layout.maximumWidth: row.width * 0.6
                            Layout.alignment: Qt.AlignVCenter
                            text: row.modelData.name
                            color: win.ink
                            font.family: win.c.font
                            font.pixelSize: 19
                            font.letterSpacing: 0.3
                            elide: Text.ElideRight
                        }
                        Text { // generic name, on the selected row only
                            Layout.leftMargin: 4
                            Layout.alignment: Qt.AlignVCenter
                            Layout.maximumWidth: row.width * 0.3
                            text: row.sel && row.modelData.generic && row.modelData.generic !== row.modelData.name ? row.modelData.generic : ""
                            color: win.dim
                            font.family: win.c.font
                            font.pixelSize: 15
                            elide: Text.ElideRight
                        }
                        Item { Layout.fillWidth: true } // keeps everything left-aligned
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: win.current = row.index
                        onClicked: win.activate(row.index)
                    }
                }
            }

            // nothing matched: Enter searches everything with KRunner
            Text {
                visible: win.results.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: win.rowH
                Layout.leftMargin: 28
                verticalAlignment: Text.AlignVCenter
                text: field.text.trim() === "" ? "" : "↵  Search everything for “" + field.text.trim() + "”"
                color: win.dim
                font.family: win.c.font
                font.pixelSize: 18
                elide: Text.ElideRight
            }
        }
    }
}
