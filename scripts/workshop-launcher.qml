// Workshop launcher window. Loaded by workshop-launcher.py, which passes `backend`.
// A transparent full-screen overlay (layer shell) with a centred card: search field on top,
// folder chips (Recent, All, Internet, Games, ...) and a scrolling list of apps below.
// Type to search (names and what apps do), Left/Right with an empty field (or Ctrl+Left/Right)
// to change folder, Up/Down/Tab/PageUp/PageDown to move, Enter to launch, Esc or a click
// outside the card to close. With no matches, Enter hands the text to KRunner.
// Extras: "=sum" (or plain arithmetic) calculates and Enter copies the answer; ">command" runs
// a command (second row: in a terminal); ":word" finds an emoji (Enter copies); "?words"
// searches the web; "5 km in mi" / "70 f to c" / "20 usd in gbp" convert (Enter copies);
// quick actions ("lock", "night light on", "forest", "game mode"...) show above the apps;
// recent files and folders show under the apps and in the Files folder.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.taskmanager as TaskManager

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
    // "wi:name" = a Workshop line icon (drawn as a mask in the theme's colours)
    function wi(name) { return backend.iconDir + "/wi-" + name + ".svg"; }
    function isWi(src) { return typeof src === "string" && src.indexOf("wi:") === 0; }
    function iconSource(src) { return isWi(src) ? wi(src.slice(3)) : src; }

    property var results: []
    property int current: 0
    property var folders: []
    property int folder: 0               // index into folders
    readonly property int rowH: 54
    readonly property int rowGap: 6
    readonly property int visibleRows: 7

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

    readonly property string folderKey: folders.length ? folders[folder].key : "recent"
    function refresh() {
        results = backend.search(field.text, folderKey);
        current = 0;
        list.positionViewAtBeginning();
    }
    function setFolder(i) {
        if (!folders.length)
            return;
        folder = (i + folders.length) % folders.length;
        chips.positionViewAtIndex(folder, ListView.Contain);
        refresh();
    }
    function move(delta) {
        if (!results.length)
            return;
        current = Math.max(0, Math.min(results.length - 1, current + delta));
        list.positionViewAtIndex(current, ListView.Contain);
    }
    function open() {
        backend.refreshTheme();
        backend.reloadUsage();   // apps opened elsewhere (pit board) count too
        folders = backend.folders();
        const want = backend.defaultFolder();
        folder = Math.max(0, folders.findIndex(f => f.key === want));
        field.text = "";
        refresh();
        visible = true;
        dockRise.restart();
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
            close();
            return;
        }
        const r = results[Math.max(0, Math.min(i, results.length - 1))];
        switch (r.kind || "app") {
        case "hint": return;                                  // nothing to do yet
        case "calc": backend.copyText(r.id); break;           // copy the answer
        case "copy": backend.copyText(r.id); break;           // a conversion or an emoji
        case "url": backend.openPath(r.id); break;            // a web search
        case "action":                                        // a quick action
            if (r.id.indexOf("power:") === 0) { backend.askPower(r.id.slice(6)); break; }
            if (r.id.indexOf("term:") === 0) { backend.runCommand(r.id.slice(5), "term"); break; }
            backend.runCommand(r.id, "bg");
            break;
        case "cmd": backend.runCommand(r.id, "bg"); break;
        case "term": backend.runCommand(r.id, "term"); break;
        case "file": backend.openPath(r.path); break;
        default: backend.launch(r.id);
        }
        close();
    }

    Connections {
        target: win.backend
        function onSearchAgain() {   // exchange rates arrived for a currency conversion
            if (win.visible) win.refresh();
        }
        function onToggled() {
            if (!win.visible && win.backend.launcherStyle() === "xp")
                return;   // the XP start menu (workshop-launcher-xp.qml) answers instead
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

    // ---- the dock, up with the launcher ------------------------------------------------------
    // The Workshop dock auto-hides and Plasma has no way to raise it without taking screen space
    // (which would move your windows), so the launcher shows it itself, in the same place: the
    // open apps, grouped, on every screen and desktop. Click one to go to it.
    TaskManager.TasksModel {
        id: openApps
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortVirtualDesktop
        filterByScreen: false
        filterByVirtualDesktop: false
        filterByActivity: false
    }
    function goTo(row, model) {
        // a group (several windows): its first window; the next click on it steps on from there
        openApps.requestActivate(model.IsGroupParent ? openApps.makeModelIndex(row, 0) : openApps.makeModelIndex(row));
        close();
    }
    Rectangle {
        id: dockBar
        visible: openApps.count > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8 - rise
        property real rise: 0                      // 0 = in place; negative while sliding up
        width: dockRow.width + 20
        height: 52
        radius: 16
        color: win.cardBg
        border.color: win.edge
        MouseArea { anchors.fill: parent }         // a click between icons doesn't close
        NumberAnimation { id: dockRise; target: dockBar; property: "rise"; from: -60; to: 0; duration: 170; easing.type: Easing.OutCubic }
        Row {
            id: dockRow
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: openApps
                delegate: Rectangle {
                    id: app
                    required property var model
                    required property int index
                    width: 44; height: 44; radius: 12
                    color: appMouse.containsMouse ? Qt.rgba(win.ink.r, win.ink.g, win.ink.b, 0.14)
                          : model.IsActive === true ? win.pick : "transparent"
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 32; height: 32
                        source: app.model.decoration
                        opacity: app.model.IsMinimized === true ? 0.55 : 1
                        scale: appMouse.containsMouse ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 90 } }
                    }
                    Rectangle {                    // the "open" mark; wider for the active app
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: app.model.IsActive === true ? 16 : 6
                        height: 3; radius: 1.5
                        color: app.model.IsActive === true ? win.accent : win.dim
                    }
                    // the window's name above the icon
                    Rectangle {
                        visible: appMouse.containsMouse
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 12
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(320, tip.implicitWidth + 18); height: 26; radius: 9
                        color: win.cardBg
                        border.color: win.edge
                        Text {
                            id: tip
                            anchors.centerIn: parent
                            width: parent.width - 18
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            text: app.model.display || ""
                            color: win.ink
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.goTo(app.index, app.model)
                    }
                }
            }
        }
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
                        source: win.wi("search")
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
                            } else if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right)
                                       && (field.text === "" || (e.modifiers & Qt.ControlModifier))) {
                                win.setFolder(win.folder + (e.key === Qt.Key_Right ? 1 : -1));
                            } else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) {
                                win.move(1);
                            } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) {
                                win.move(-1);
                            } else if (e.key === Qt.Key_PageDown) {
                                win.move(win.visibleRows);
                            } else if (e.key === Qt.Key_PageUp) {
                                win.move(-win.visibleRows);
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

            // ---- folders ----
            ListView {
                id: chips
                Layout.fillWidth: true
                Layout.topMargin: 12
                Layout.preferredHeight: 36
                orientation: ListView.Horizontal
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: win.folders
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === win.folder
                    height: 36
                    width: chipRow.implicitWidth + 28
                    radius: height / 2
                    color: sel ? win.pick : (chipMouse.containsMouse ? win.fieldBg : "transparent")
                    border.color: sel ? "transparent" : win.edge
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 7
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: win.wi(chip.modelData.key)
                            isMask: true
                            color: chip.sel ? win.ink : win.dim
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.name
                            color: chip.sel ? win.ink : win.dim
                            font.family: win.c.font
                            font.pixelSize: 14
                        }
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { win.setFolder(chip.index); field.forceActiveFocus(); }
                    }
                }
            }

            Item { Layout.preferredHeight: 10 }

            // ---- results (scrolls past about seven rows) ----
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(count, win.visibleRows) * (win.rowH + win.rowGap)
                clip: true
                spacing: win.rowGap
                boundsBehavior: Flickable.StopAtBounds
                model: win.results
                currentIndex: win.current
                highlightFollowsCurrentItem: false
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
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14
                        Kirigami.Icon {
                            visible: !row.modelData.glyph
                            source: win.iconSource(row.modelData.icon)
                            isMask: win.isWi(row.modelData.icon)
                            color: win.accent
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {   // an emoji
                            visible: !!row.modelData.glyph
                            text: row.modelData.glyph || ""
                            font.pixelSize: 26
                            horizontalAlignment: Text.AlignHCenter
                            Layout.preferredWidth: 34
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            Layout.maximumWidth: row.width * 0.55
                            Layout.alignment: Qt.AlignVCenter
                            text: row.modelData.name
                            color: row.modelData.kind === "calc" ? win.accent : win.ink
                            font.family: win.c.font
                            font.pixelSize: row.modelData.kind === "calc" ? 24 : 19
                            font.letterSpacing: 0.3
                            elide: Text.ElideRight
                        }
                        // what the app is, so unfamiliar names still make sense
                        Text {
                            Layout.leftMargin: 4
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            text: row.modelData.generic && row.modelData.generic !== row.modelData.name
                                  ? row.modelData.generic : (row.modelData.comment || "")
                            color: win.dim
                            opacity: row.sel ? 1 : 0.7
                            font.family: win.c.font
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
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

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                horizontalAlignment: Text.AlignHCenter
                text: "←/→ folders   ↑/↓ move   ↵ open   =sum   >command   :emoji   ?web   esc close"
                color: win.dim
                opacity: 0.6
                font.family: win.c.font
                font.pixelSize: 12
            }
        }
    }
}
