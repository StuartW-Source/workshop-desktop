// Workshop window switcher (Alt+Tab): the launcher's card, holding a live preview of every
// window. The current one is ringed in the theme's accent, its title is shown large at the top.
// Colours and fonts follow the colour scheme, so it changes with the theme by itself.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            id: dialog
            location: PlasmaCore.Types.Floating
            backgroundHints: PlasmaCore.Dialog.NoBackground
            visible: true
            title: "workshop-switcher"
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + Math.round((tabBox.screenGeometry.width - main.width) / 2)
            y: tabBox.screenGeometry.y + Math.round((tabBox.screenGeometry.height - main.height) / 2)

            mainItem: FocusScope {
                id: main
                focus: true

                Kirigami.Theme.colorSet: Kirigami.Theme.View
                Kirigami.Theme.inherit: false
                readonly property color base: Kirigami.Theme.backgroundColor
                readonly property color ink: Kirigami.Theme.textColor
                readonly property color accent: Kirigami.Theme.highlightColor
                readonly property bool light: base.hslLightness > 0.5
                readonly property color cardSolid: light ? Qt.lighter(base, 1.03) : Qt.darker(base, 1.45)
                readonly property string titleFont: Kirigami.Theme.fixedWidthFont.family

                // tiles: previews in the screen's shape
                readonly property real aspect: tabBox.screenGeometry.width / Math.max(1, tabBox.screenGeometry.height)
                readonly property int tileW: 232
                readonly property int thumbH: Math.round(tileW / aspect)
                readonly property int tileH: thumbH + 34
                readonly property int gap: 14
                readonly property int pad: 26
                readonly property int shadow: 36       // room for the card's shadow
                readonly property int maxCols: Math.max(1, Math.floor((tabBox.screenGeometry.width * 0.86 - 2 * pad) / (tileW + gap)))
                readonly property int count: grid.count
                readonly property int cols: Math.max(1, Math.min(count, maxCols, count > 4 ? Math.ceil(Math.sqrt(count * 1.6)) : count))
                readonly property int rows: Math.max(1, Math.ceil(count / cols))
                readonly property int visibleRows: Math.min(rows, Math.max(1, Math.floor((tabBox.screenGeometry.height * 0.72) / (tileH + gap))))

                width: card.width + 2 * shadow
                height: card.height + 2 * shadow

                MultiEffect {
                    source: card
                    anchors.fill: card
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: main.light ? 0.2 : 0.5
                    shadowBlur: 1.0
                    shadowVerticalOffset: 10
                    blurMax: 40
                }

                Rectangle {
                    id: card
                    x: main.shadow
                    y: main.shadow - 6
                    width: main.cols * (main.tileW + main.gap) - main.gap + 2 * main.pad
                    height: titleRow.height + main.visibleRows * (main.tileH + main.gap) - main.gap + 2 * main.pad + 14
                    radius: 26
                    color: Qt.rgba(main.cardSolid.r, main.cardSolid.g, main.cardSolid.b, 0.97)
                    border.color: Qt.rgba(main.ink.r, main.ink.g, main.ink.b, 0.10)
                    border.width: 1

                    // the current window's title, large, like the launcher's search line
                    RowLayout {
                        id: titleRow
                        x: main.pad
                        y: main.pad - 4
                        width: parent.width - 2 * main.pad
                        height: 34
                        spacing: 12
                        Kirigami.Icon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            source: grid.currentItem ? grid.currentItem.icon : ""
                        }
                        Text {
                            Layout.fillWidth: true
                            text: grid.currentItem ? grid.currentItem.caption : "No open windows"
                            color: main.ink
                            font.family: main.titleFont
                            font.pixelSize: 19
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Text {
                            visible: main.count > 1
                            text: (tabBox.currentIndex + 1) + " / " + main.count
                            color: Qt.rgba(main.ink.r, main.ink.g, main.ink.b, 0.5)
                            font.family: main.titleFont
                            font.pixelSize: 14
                        }
                    }

                    GridView {
                        id: grid
                        x: main.pad
                        y: titleRow.y + titleRow.height + 14
                        width: parent.width - 2 * main.pad + main.gap
                        height: main.visibleRows * (main.tileH + main.gap)
                        cellWidth: main.tileW + main.gap
                        cellHeight: main.tileH + main.gap
                        clip: true
                        focus: true
                        model: tabBox.model
                        currentIndex: tabBox.currentIndex
                        keyNavigationWraps: true
                        highlightMoveDuration: 0
                        boundsBehavior: Flickable.StopAtBounds
                        onCurrentIndexChanged: tabBox.currentIndex = currentIndex

                        delegate: MouseArea {
                            id: tile
                            required property int index
                            required property var model
                            readonly property string caption: model.caption
                            readonly property var icon: model.icon
                            readonly property bool current: GridView.isCurrentItem
                            width: main.tileW
                            height: main.tileH
                            hoverEnabled: true
                            onClicked: tabBox.model.activate(index)

                            // the preview, with rounded corners
                            Rectangle {
                                id: frame
                                width: parent.width
                                height: main.thumbH
                                radius: 14
                                color: Qt.rgba(main.ink.r, main.ink.g, main.ink.b, tile.containsMouse ? 0.10 : 0.06)

                                Item {
                                    id: thumbBox
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        maskEnabled: true
                                        maskSource: thumbMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1.0
                                    }
                                    KWin.WindowThumbnail {
                                        anchors.fill: parent
                                        wId: tile.model.windowId
                                    }
                                }
                                Item {
                                    id: thumbMask
                                    anchors.fill: thumbBox
                                    layer.enabled: true
                                    visible: false
                                    Rectangle { anchors.fill: parent; radius: 9; color: "black" }
                                }

                                // the current window: an accent ring
                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: "transparent"
                                    border.width: tile.current ? 3 : 0
                                    border.color: main.accent
                                }

                                // app icon on a small disc, bottom left
                                Rectangle {
                                    x: 12
                                    y: parent.height - height - 10
                                    width: 34; height: 34; radius: 17
                                    color: main.cardSolid
                                    border.color: Qt.rgba(main.ink.r, main.ink.g, main.ink.b, 0.12)
                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 22; height: 22
                                        source: tile.icon
                                    }
                                }

                                // close, on hover
                                Rectangle {
                                    visible: tile.containsMouse && tile.model.closeable
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 10
                                    width: 26; height: 26; radius: 13
                                    color: closeMouse.containsMouse ? main.accent : Qt.rgba(main.cardSolid.r, main.cardSolid.g, main.cardSolid.b, 0.9)
                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: closeMouse.containsMouse ? "#ffffff" : main.ink
                                        font.pixelSize: 17
                                    }
                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: tabBox.model.close(tile.index)
                                    }
                                }
                            }
                            Text {
                                anchors.top: frame.bottom
                                anchors.topMargin: 8
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.caption
                                color: tile.current ? main.ink : Qt.rgba(main.ink.r, main.ink.g, main.ink.b, 0.55)
                                font.pixelSize: 13
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Left) moveCurrentIndexLeft();
                            else if (event.key === Qt.Key_Right) moveCurrentIndexRight();
                            else if (event.key === Qt.Key_Up) moveCurrentIndexUp();
                            else if (event.key === Qt.Key_Down) moveCurrentIndexDown();
                        }
                    }
                }
            }

            onSceneGraphError: () => {}   // a graphics reset must not take KWin down
        }
    }
}
