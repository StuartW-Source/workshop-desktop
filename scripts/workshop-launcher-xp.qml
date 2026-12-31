// XP theme: the start menu. Loaded by workshop-launcher.py next to the Workshop launcher; while
// the XP theme is on, the start button and Meta open this instead. Drawn from scratch in the
// style of the early-2000s start menu (no original artwork): a blue header with your name and
// picture, a white column with the web browser, the file manager and your most used apps, a
// light blue column of places, "All Programs" with cascading category menus, and Log Off /
// Turn Off Computer at the bottom. Typing searches (apps, =sums, >commands, recent files), like
// the Workshop launcher: Up/Down, Enter, Esc.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

Window {
    id: win

    required property var backend

    readonly property string face: "Tahoma"
    readonly property int taskbarH: 30
    readonly property int menuW: 420
    readonly property int colW: 210
    readonly property int fontPx: 12
    readonly property color selBg: "#316ac5"
    readonly property color navy: "#0c2a7a"
    property var user: ({ name: "", avatar: "" })
    property var pinned: []
    property var recent: []
    property var results: []
    property string query: ""
    property int current: -1
    readonly property var leftItems: query === "" ? pinned.concat(recent) : results
    // All Programs cascade
    property bool allOpen: false
    property var categories: []
    property var catApps: []
    property int catIndex: -1
    // My Recent Documents cascade
    property bool docsOpen: false
    property var recentDocs: []

    color: "transparent"
    visible: false
    title: "workshop-startmenu"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "workshop-startmenu"
    LayerShell.Window.wantsToBeOnActiveScreen: true

    property point mouseRef: Qt.point(-1, -1)   // where the pointer was when the card opened

    function open() {
        mouseRef = Qt.point(-1, -1);
        backend.reloadUsage();
        user = backend.userInfo();
        pinned = backend.pinnedApps().map(a => Object.assign({ pinned: true }, a));
        const ids = pinned.map(a => a.id);
        recent = backend.search("", "recent").filter(a => ids.indexOf(a.id) < 0).slice(0, 7);
        categories = backend.folders().filter(f => ["recent", "all", "files"].indexOf(f.key) < 0);
        recentDocs = backend.search("", "files").slice(0, 15);
        allOpen = false;
        docsOpen = false;
        catIndex = -1;
        search.text = "";
        current = -1;
        visible = true;
        menu.opacity = 0;
        menu.y = menu.restY + 16;
        showAnim.restart();
        search.forceActiveFocus();
    }
    function close() {
        visible = false;
        allOpen = false;
        docsOpen = false;
    }
    function activate(r) {
        if (!r)
            return;
        switch (r.kind || "app") {
        case "hint": return;
        case "calc": backend.copyText(r.id); break;
        case "cmd": backend.runCommand(r.id, "bg"); break;
        case "term": backend.runCommand(r.id, "term"); break;
        case "file": backend.openPath(r.path); break;
        default: backend.launch(r.id);
        }
        close();
    }
    function place(what) {
        const home = backend.homeDir();
        switch (what) {
        case "documents": backend.openPath(home + "/Documents"); break;
        case "pictures": backend.openPath(home + "/Pictures"); break;
        case "music": backend.openPath(home + "/Music"); break;
        case "computer": backend.openPath("/"); break;
        case "control": backend.launch("systemsettings.desktop"); break;
        case "search": search.forceActiveFocus(); return;   // typing searches
        case "run": backend.searchEverything(""); break;    // KRunner
        case "help": backend.openPath("https://userbase.kde.org"); break;
        case "recentdocs": docsOpen = !docsOpen; return;
        }
        close();
    }
    function openCategory(i) {
        catIndex = i;
        catApps = i >= 0 ? backend.search("", categories[i].key) : [];
    }

    Connections {
        target: win.backend
        // More than one key can reach the desktop before Wayland moves focus.
        function onDesktopTyped(text) {
            if (win.backend.launcherStyle() !== "xp")
                return;
            if (!win.visible)
                win.open();
            search.insert(search.cursorPosition, text);
        }
        function onToggled() {
            if (win.backend.launcherStyle() !== "xp") {
                if (win.visible)
                    win.close();
                return;
            }
            if (win.visible)
                win.close();
            else
                win.open();
        }
    }

    // click outside closes
    MouseArea { anchors.fill: parent; onClicked: win.close() }

    // ---- pieces ---------------------------------------------------------------------------------
    component Sep: Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 9
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 16; height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: "#b9c4d8" }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
    // an item in the white column: icon, title (bold when pinned), and for pinned apps the app name
    component LeftItem: Rectangle {
        id: li
        property var item
        property int pos: -1
        readonly property bool sel: pos === win.current
        Layout.fillWidth: true
        Layout.preferredHeight: item && item.pinned ? 40 : 36
        color: sel ? win.selBg : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 6
            spacing: 8
            Kirigami.Icon {
                source: li.item ? (String(li.item.icon).indexOf("wi:") === 0 ? "accessories-calculator" : li.item.icon) : ""
                Layout.preferredWidth: 32
                Layout.preferredHeight: Layout.preferredWidth
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: li.item ? (li.item.title || li.item.name) : ""
                    font.family: win.face
                    font.pixelSize: win.fontPx
                    font.bold: !!(li.item && li.item.pinned)
                    color: li.sel ? "#ffffff" : "#000000"
                    elide: Text.ElideRight
                }
                Text {
                    visible: !!(li.item && (li.item.pinned || li.item.kind))
                    Layout.fillWidth: true
                    text: li.item ? (li.item.pinned ? li.item.name : (li.item.comment || "")) : ""
                    font.family: win.face
                    font.pixelSize: 11
                    color: li.sel ? "#dde8fb" : "#6d6d6d"
                    elide: Text.ElideRight
                }
            }
        }
        MouseArea {
            id: liMouse
            anchors.fill: parent
            hoverEnabled: true
            onPositionChanged: (m) => {   // only a real mouse move selects, not a pointer that was already there
                            const g = mapToGlobal(m.x, m.y);
                            if (win.mouseRef.x < 0) { win.mouseRef = g; return; }
                            if (Math.abs(g.x - win.mouseRef.x) + Math.abs(g.y - win.mouseRef.y) >= 3) { win.mouseRef = g; win.current = li.pos; win.allOpen = false; win.docsOpen = false; }
                        }
            onClicked: win.activate(li.item)
        }
    }
    // an item in the blue column: icon and bold navy label
    component RightItem: Rectangle {
        id: ri
        property string icon
        property string label
        property string what
        property bool bold: true
        property bool arrow: false
        readonly property bool lit: riMouse.containsMouse || (arrow && win.docsOpen)
        Layout.fillWidth: true
        Layout.preferredHeight: ri.bold ? 34 : 28
        color: lit ? win.selBg : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            spacing: 8
            // full-colour icons: the big ones at 32 px, as in the original menu
            // drawn at 32 px and scaled: below that the icon theme serves line-style place icons
            Item {
                Layout.preferredWidth: ri.bold ? 28 : 22
                Layout.preferredHeight: Layout.preferredWidth
                Kirigami.Icon { anchors.centerIn: parent; width: 32; height: 32; scale: parent.width / 32; source: ri.icon }
            }
            Text {
                Layout.fillWidth: true
                text: ri.label
                font.family: win.face
                font.pixelSize: win.fontPx
                font.bold: ri.bold
                color: ri.lit ? "#ffffff" : win.navy
                elide: Text.ElideRight
            }
            Text { visible: ri.arrow; text: "▶"; font.pixelSize: 8; color: ri.lit ? "#ffffff" : win.navy; Layout.rightMargin: 8 }
        }
        MouseArea {
            id: riMouse
            anchors.fill: parent
            hoverEnabled: true
            onEntered: { win.allOpen = false; win.docsOpen = ri.arrow; }
            onClicked: win.place(ri.what)
        }
    }
    // a footer button: coloured square glyph + white label
    component FootButton: Rectangle {
        id: fb
        property string label
        property color tile
        property string glyph
        signal clicked
        implicitWidth: fbRow.implicitWidth + 12
        implicitHeight: 30
        radius: 3
        color: fbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
        Row {
            id: fbRow
            anchors.centerIn: parent
            spacing: 6
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: 3
                border.color: "#ffffff"; border.width: 1
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(fb.tile, 1.35) }
                    GradientStop { position: 1; color: fb.tile }
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: fb.glyph
                    isMask: true
                    color: "#ffffff"
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: fb.label
                color: "#ffffff"
                font.family: win.face
                font.pixelSize: win.fontPx
                style: Text.Raised
                styleColor: "#0f2f8a"
            }
        }
        MouseArea { id: fbMouse; anchors.fill: parent; hoverEnabled: true; onClicked: fb.clicked() }
    }
    // a row in the All Programs cascade
    component CascadeRow: Rectangle {
        id: cr
        property string icon
        property string label
        property bool arrow: false
        property bool sel: false
        signal hovered
        signal clicked
        width: parent ? parent.width : 0
        height: 24
        color: sel || crMouse.containsMouse ? win.selBg : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 8
            spacing: 6
            Kirigami.Icon { source: cr.icon; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
            Text {
                Layout.fillWidth: true
                text: cr.label
                font.family: win.face
                font.pixelSize: 11
                color: cr.sel || crMouse.containsMouse ? "#ffffff" : "#000000"
                elide: Text.ElideRight
            }
            Text { visible: cr.arrow; text: "▶"; font.pixelSize: 8; color: cr.sel || crMouse.containsMouse ? "#ffffff" : "#000000" }
        }
        MouseArea {
            id: crMouse
            anchors.fill: parent
            hoverEnabled: true
            onEntered: cr.hovered()
            onClicked: cr.clicked()
        }
    }

    // ---- the menu -------------------------------------------------------------------------------
    MultiEffect {
        source: menu
        anchors.fill: menu
        opacity: menu.opacity
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: 0.45
        shadowBlur: 0.6
        shadowHorizontalOffset: 3
        shadowVerticalOffset: 3
    }
    Item {
        id: menu
        width: win.menuW
        height: col.implicitHeight
        x: 0
        readonly property real restY: win.height - win.taskbarH - height
        y: restY
        ParallelAnimation {
            id: showAnim
            NumberAnimation { target: menu; property: "opacity"; to: 1; duration: 110 }
            NumberAnimation { target: menu; property: "y"; to: menu.restY; duration: 120; easing.type: Easing.OutCubic }
        }
        MouseArea { anchors.fill: parent }   // clicks inside don't close it

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 0

            // header: your picture and name on blue
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                topLeftRadius: 7
                topRightRadius: 7
                gradient: Gradient {
                    GradientStop { position: 0.00; color: "#3e8bf6" }
                    GradientStop { position: 0.08; color: "#1b65e2" }
                    GradientStop { position: 0.40; color: "#0f58d8" }
                    GradientStop { position: 0.85; color: "#0d55d4" }
                    GradientStop { position: 1.00; color: "#1a62dc" }
                }
                Rectangle {   // top gloss line
                    x: 6; y: 1; width: parent.width - 12; height: 1
                    color: "#a9cdfd"; opacity: 0.8
                }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 10
                    spacing: 10
                    Rectangle {
                        width: 46; height: 46; radius: 4
                        color: "#e9f0fb"
                        border.color: "#ffffff"; border.width: 2
                        Image {
                            anchors.fill: parent; anchors.margins: 3
                            visible: win.user.avatar !== ""
                            source: win.user.avatar
                            fillMode: Image.PreserveAspectCrop
                        }
                        Kirigami.Icon {
                            anchors.fill: parent; anchors.margins: 6
                            visible: win.user.avatar === ""
                            source: "user-identity"
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.user.name
                        color: "#ffffff"
                        font.family: win.face
                        font.pixelSize: 15
                        font.bold: true
                        style: Text.Raised
                        styleColor: "#0c2f8c"
                    }
                }
            }
            // the orange line under the header
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#2463de" }
                    GradientStop { position: 0.5; color: "#f8a73d" }
                    GradientStop { position: 1; color: "#2463de" }
                }
            }

            // body: white column and blue column, inside a thin blue frame
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 400
                color: "#3c78e6"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    spacing: 0

                    Rectangle {   // left: white
                        Layout.preferredWidth: win.colW - 2
                        Layout.fillHeight: true
                        color: "#ffffff"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 6
                            anchors.bottomMargin: 4
                            spacing: 0
                            Repeater {
                                model: win.leftItems.slice(0, win.query === "" ? win.pinned.length : 8)
                                delegate: LeftItem { required property var modelData; required property int index; item: modelData; pos: index }
                            }
                            Sep { visible: win.query === "" }
                            Repeater {
                                model: win.query === "" ? win.recent : []
                                delegate: LeftItem {
                                    required property var modelData
                                    required property int index
                                    item: modelData
                                    pos: win.pinned.length + index
                                }
                            }
                            Text {
                                visible: win.query !== "" && win.results.length === 0
                                Layout.fillWidth: true
                                Layout.margins: 10
                                text: "No matches. Enter searches everything."
                                font.family: win.face
                                font.pixelSize: 12
                                color: "#6d6d6d"
                                wrapMode: Text.Wrap
                            }
                            Item { Layout.fillHeight: true }
                            // the search field shows once you type
                            Rectangle {
                                visible: win.query !== ""
                                Layout.fillWidth: true
                                Layout.margins: 6
                                Layout.preferredHeight: 26
                                color: "#ffffff"
                                border.color: "#7f9db9"
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 6
                                    text: "Search: " + win.query + "|"
                                    font.family: win.face
                                    font.pixelSize: 12
                                    color: "#000000"
                                }
                            }
                            Sep {}
                            // All Programs
                            Rectangle {
                                id: allRow
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                color: win.allOpen || allMouse.containsMouse ? win.selBg : "transparent"
                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Text {
                                        text: "All Programs"
                                        font.family: win.face
                                        font.pixelSize: win.fontPx
                                        font.bold: true
                                        color: win.allOpen || allMouse.containsMouse ? "#ffffff" : "#000000"
                                    }
                                    Rectangle {
                                        width: 20; height: 20; radius: 4
                                        border.color: "#2b7a22"; border.width: 1
                                        gradient: Gradient {
                                            GradientStop { position: 0; color: "#8fdc6c" }
                                            GradientStop { position: 1; color: "#2f9a27" }
                                        }
                                        Text { anchors.centerIn: parent; text: "▶"; color: "#ffffff"; font.pixelSize: 10 }
                                    }
                                }
                                MouseArea {
                                    id: allMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: { win.allOpen = true; win.docsOpen = false; win.openCategory(-1); }
                                    onClicked: win.allOpen = !win.allOpen
                                }
                            }
                        }
                    }
                    Rectangle {   // the divider
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        color: "#95bdee"
                    }
                    Rectangle {   // right: light blue places
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "#d3e5fa"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 6
                            spacing: 0
                            RightItem { icon: "folder-documents"; label: "My Documents"; what: "documents" }
                            RightItem { id: docsItem; icon: "document-open-recent"; label: "My Recent Documents"; what: "recentdocs"; arrow: true }
                            RightItem { icon: "folder-pictures"; label: "My Pictures"; what: "pictures" }
                            RightItem { icon: "folder-music"; label: "My Music"; what: "music" }
                            RightItem { icon: "computer"; label: "My Computer"; what: "computer" }
                            Sep {}
                            RightItem { icon: "preferences-system"; label: "Control Panel"; what: "control"; bold: false }
                            Sep {}
                            RightItem { icon: "help-contents"; label: "Help and Support"; what: "help"; bold: false }
                            RightItem { icon: "system-search"; label: "Search"; what: "search"; bold: false }
                            RightItem { icon: "system-run"; label: "Run..."; what: "run"; bold: false }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }

            // footer: Log Off and Turn Off Computer
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                gradient: Gradient {
                    GradientStop { position: 0.00; color: "#3e8bf6" }
                    GradientStop { position: 0.10; color: "#1b65e2" }
                    GradientStop { position: 0.60; color: "#0f58d8" }
                    GradientStop { position: 1.00; color: "#0c4fc7" }
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    FootButton { label: "Log Off"; tile: "#e8a72c"; glyph: "system-log-out"; onClicked: { win.close(); win.backend.logOff(); } }
                    FootButton { label: "Turn Off Computer"; tile: "#d9432a"; glyph: "system-shutdown"; onClicked: { win.close(); win.backend.askPower("shutdown"); } }
                }
            }
        }
    }

    // ---- All Programs: categories, then that category's apps -------------------------------------
    Rectangle {
        id: catMenu
        visible: win.visible && win.allOpen && win.query === ""
        width: 230
        height: catCol.height + 4
        x: menu.x + win.colW
        y: Math.max(0, menu.y + col.mapFromItem(allRow, 0, 0).y + allRow.height - height)
        color: "#ffffff"
        border.color: "#7a96df"
        MouseArea { anchors.fill: parent }
        Column {
            id: catCol
            x: 2; y: 2
            width: parent.width - 4
            Repeater {
                model: win.categories
                delegate: CascadeRow {
                    required property var modelData
                    required property int index
                    icon: "folder"
                    label: modelData.name
                    arrow: true
                    sel: index === win.catIndex
                    onHovered: win.openCategory(index)
                    onClicked: win.openCategory(index)
                }
            }
        }
    }
    Rectangle {
        id: appMenu
        visible: catMenu.visible && win.catIndex >= 0 && win.catApps.length > 0
        width: 280
        height: Math.min(appCol.height + 4, win.height - win.taskbarH)
        x: catMenu.x + catMenu.width - 2
        y: Math.max(0, Math.min(catMenu.y + 2 + win.catIndex * 24, win.height - win.taskbarH - height))
        color: "#ffffff"
        border.color: "#7a96df"
        clip: true
        MouseArea { anchors.fill: parent }
        Flickable {
            anchors.fill: parent
            anchors.margins: 2
            contentHeight: appCol.height
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: appCol
                width: parent.width
                Repeater {
                    model: win.catApps
                    delegate: CascadeRow {
                        required property var modelData
                        icon: modelData.icon
                        label: modelData.name
                        onClicked: win.activate(modelData)
                    }
                }
            }
        }
    }

    Rectangle {
        id: docsMenu
        visible: win.visible && win.docsOpen && win.query === ""
        width: 300
        height: Math.max(docsCol.height, 24) + 4
        x: menu.x + menu.width - 3
        y: Math.max(0, Math.min(menu.y + col.mapFromItem(docsItem, 0, 0).y, win.height - win.taskbarH - height))
        color: "#ffffff"
        border.color: "#7a96df"
        MouseArea { anchors.fill: parent }
        Column {
            id: docsCol
            x: 2; y: 2
            width: parent.width - 4
            Repeater {
                model: win.recentDocs
                delegate: CascadeRow {
                    required property var modelData
                    icon: modelData.icon || (modelData.dir ? "folder" : "text-x-generic")
                    label: modelData.name
                    onClicked: win.activate(modelData)
                }
            }
            Text {
                visible: win.recentDocs.length === 0
                padding: 6
                text: "(Empty)"
                font.family: win.face
                font.pixelSize: 11
                color: "#6d6d6d"
            }
        }
    }

    // ---- keyboard: type to search -----------------------------------------------------------------
    TextInput {
        id: search
        width: 0; height: 0
        opacity: 0
        onTextChanged: {
            win.query = text.trim();
            win.results = win.query === "" ? [] : win.backend.search(text, "all");
            win.current = win.query === "" ? -1 : 0;
            if (win.query !== "")
                win.allOpen = false;
        }
        Keys.onPressed: (e) => {
            const n = win.leftItems.length;
            if (e.key === Qt.Key_Escape) {
                if (win.allOpen) win.allOpen = false;
                else if (text !== "") text = "";
                else win.close();
            } else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) {
                win.current = n ? (win.current + 1) % n : -1;
            } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) {
                win.current = n ? (win.current - 1 + n) % n : -1;
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                if (win.current >= 0 && win.current < n)
                    win.activate(win.leftItems[win.current]);
                else if (win.query !== "") {
                    win.backend.searchEverything(win.query);
                    win.close();
                }
            } else {
                return;
            }
            e.accepted = true;
        }
    }
}
