/*
    Workshop notification centre: a panel that slides out of the right edge, like Windows',
    with every notification in full (nothing cut off), in the theme's colours. Opened by clicking
    a notification in the quick menu (that one is highlighted and scrolled to). Each one can be
    opened (its action), copied (the whole text) or dismissed. Esc, the ×, or clicking elsewhere
    closes it.

    It lives in plasmashell, with the quick panel, because Plasma's notification history is held
    there; a layer-shell window puts it at the screen edge, under the top bar.
*/
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.notificationmanager as NotificationManager

Window {
    id: win

    property var model              // the quick panel's NotificationManager.Notifications
    property int focusRow: 0
    property bool square: false     // the terminal widget style (Kissa)

    signal closed()
    signal muteApp(string entry)
    property string query: ""
    function matches(m) {
        const q = query.trim().toLowerCase();
        if (!q) return true;
        return (String(m.applicationName || "") + " " + plain(m.summary) + " " + plain(m.body)).toLowerCase().indexOf(q) >= 0;
    }

    width: 440
    height: 800                     // the anchors give the real height
    color: "transparent"
    flags: Qt.FramelessWindowHint
    title: "workshop-notifications"

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.scope: "workshop-notifications"
    // on the monitor you're using (where you clicked); a new surface is made each time it opens
    LayerShell.Window.wantsToBeOnActiveScreen: true

    function show_(row) {
        query = "";
        if (visible)
            visible = false;   // already open on the other monitor: move to this one
        focusRow = row;
        visible = true;
        requestActivate();
        slide.restart();
        Qt.callLater(() => list.positionViewAtIndex(Math.max(0, Math.min(row, list.count - 1)), ListView.Beginning));
    }
    function hide_() {
        if (!visible)
            return;
        visible = false;
        closed();
    }
    // clicking anywhere else closes it (after it has had the focus once)
    property bool hadFocus: false
    onActiveChanged: {
        if (active)
            hadFocus = true;
        else if (hadFocus && visible)
            hide_();
    }
    onVisibleChanged: if (!visible) hadFocus = false

    function plain(html) {
        return String(html || "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&amp;/g, "&");
    }
    function rich(body) {   // Plasma already cleans the markup; no pictures are fetched from it
        return String(body || "").replace(/<img[^>]*>/gi, "").replace(/\n/g, "<br/>");
    }
    function when(d) {
        return d ? Qt.formatDateTime(d, "ddd d MMM, HH:mm") : "";
    }

    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.hide_()

        Kirigami.Theme.colorSet: Kirigami.Theme.View
        Kirigami.Theme.inherit: false
        readonly property color base: Kirigami.Theme.backgroundColor
        readonly property color ink: Kirigami.Theme.textColor
        readonly property color accent: Kirigami.Theme.highlightColor
        readonly property color solid: base.hslLightness > 0.5 ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
        function tint(a) { return Qt.rgba(ink.r, ink.g, ink.b, a); }
        readonly property int round: win.square ? 3 : 16

        Rectangle {
            id: panel
            width: parent.width - 8
            height: parent.height - 16
            y: 8
            x: 0
            radius: root.round
            color: Qt.rgba(root.solid.r, root.solid.g, root.solid.b, 0.98)
            border.color: root.tint(0.10)
            NumberAnimation { id: slide; target: panel; property: "x"; from: win.width; to: 0; duration: 190; easing.type: Easing.OutCubic }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: i18n("Notifications")
                        color: root.ink
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                    Chip {
                        visible: list.count > 0
                        label: i18n("Clear all")
                        onClicked: {
                            win.model.clear(NotificationManager.Notifications.ClearExpired);
                            for (let i = win.model.count - 1; i >= 0; i--)
                                win.model.close(win.model.index(i, 0));
                        }
                    }
                    Chip { label: "✕"; onClicked: win.hide_() }
                }

                TextField {
                    id: search
                    visible: list.count > 0
                    Layout.fillWidth: true
                    placeholderText: i18n("Search notifications")
                    text: win.query
                    onTextChanged: win.query = text
                    Keys.onEscapePressed: win.hide_()
                }

                Text {
                    visible: list.count === 0
                    Layout.fillWidth: true
                    Layout.topMargin: 30
                    horizontalAlignment: Text.AlignHCenter
                    text: i18n("No notifications")
                    color: root.tint(0.5)
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: win.model
                    boundsBehavior: Flickable.StopAtBounds
                    cacheBuffer: 4000

                    delegate: Rectangle {
                        id: note
                        required property int index
                        required property var model
                        readonly property bool shown: win.matches(note.model)
                        visible: shown
                        width: ListView.view.width
                        height: shown ? col.implicitHeight + 24 : -list.spacing
                        radius: win.square ? 3 : 12
                        color: root.tint(0.05)
                        border.width: note.index === win.focusRow ? 1 : 0
                        border.color: root.accent

                        ColumnLayout {
                            id: col
                            x: 14; y: 12
                            width: parent.width - 28
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Kirigami.Icon {
                                    source: note.model.applicationIconName || note.model.iconName || "preferences-desktop-notification"
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: note.model.applicationName || ""
                                    color: root.tint(0.6)
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: win.when(note.model.updated || note.model.created)
                                    color: root.tint(0.45)
                                    font.pixelSize: 11
                                }
                            }
                            Text {   // the title, in full
                                visible: text !== ""
                                Layout.fillWidth: true
                                text: win.plain(note.model.summary)
                                color: root.ink
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                            }
                            TextEdit {   // the whole text; select and copy as you like
                                id: bodyText
                                visible: (note.model.body || "") !== ""
                                Layout.fillWidth: true
                                text: win.rich(note.model.body)
                                textFormat: TextEdit.RichText
                                wrapMode: TextEdit.Wrap
                                readOnly: true
                                selectByMouse: true
                                color: root.tint(0.85)
                                selectionColor: root.accent
                                font.pixelSize: 13
                                onLinkActivated: link => {
                                    if (/^(https?|file):/i.test(link))
                                        Qt.openUrlExternally(link);
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                spacing: 6
                                Chip {
                                    visible: !!note.model.hasDefaultAction
                                    label: i18n("Open")
                                    strong: true
                                    onClicked: {
                                        win.model.invokeDefaultAction(win.model.index(note.index, 0), NotificationManager.Notifications.Close);
                                        win.hide_();
                                    }
                                }
                                Chip {
                                    visible: !!note.model.desktopEntry
                                    label: i18n("Mute app")
                                    onClicked: {
                                        win.muteApp(note.model.desktopEntry);
                                        win.model.close(win.model.index(note.index, 0));
                                    }
                                }
                                Repeater {
                                    model: note.model.actionNames || []
                                    Chip {
                                        required property int index
                                        required property string modelData
                                        label: (note.model.actionLabels || [])[index] || modelData
                                        onClicked: {
                                            win.model.invokeAction(win.model.index(note.index, 0), modelData, NotificationManager.Notifications.Close);
                                            win.hide_();
                                        }
                                    }
                                }
                                Chip {
                                    label: i18n("Copy")
                                    onClicked: {
                                        copier.text = [win.plain(note.model.summary), win.plain(note.model.body)].filter(t => t).join("\n");
                                        copier.selectAll();
                                        copier.copy();
                                    }
                                }
                                Chip {
                                    label: i18n("Dismiss")
                                    onClicked: win.model.close(win.model.index(note.index, 0))
                                }
                            }
                        }
                    }
                }
            }
        }
        TextEdit { id: copier; visible: false }

        component Chip: Rectangle {
            id: chip
            property string label
            property bool strong: false
            signal clicked()
            implicitWidth: chipText.implicitWidth + 22
            implicitHeight: 28
            radius: win.square ? 3 : height / 2
            color: strong ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, chipMouse.containsMouse ? 0.4 : 0.26)
                          : root.tint(chipMouse.containsMouse ? 0.14 : 0.07)
            Text {
                id: chipText
                anchors.centerIn: parent
                text: chip.label
                color: root.ink
                font.pixelSize: 12
            }
            MouseArea {
                id: chipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chip.clicked()
            }
        }
    }
}
