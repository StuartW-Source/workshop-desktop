// Workshop XP window switcher (Alt+Tab under the XP theme): a lookalike of the classic one,
// drawn here: a blue box with a grid of app icons, the current one framed, and its title in a
// sunken strip below. Tahoma, like the rest of the XP theme.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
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
                readonly property int cell: 52
                readonly property int cols: Math.max(1, Math.min(grid.count, 7))
                readonly property int rows: Math.max(1, Math.ceil(grid.count / cols))
                width: cols * cell + 36
                height: rows * cell + 86

                // the box: Luna blue, a lighter top edge, a dark rim
                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    border.color: "#0b2f8a"
                    border.width: 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#4a8af2" }
                        GradientStop { position: 0.08; color: "#2f6fe0" }
                        GradientStop { position: 1.0; color: "#1f55c6" }
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 5
                        color: "transparent"
                        border.color: Qt.rgba(1, 1, 1, 0.25)
                    }
                }

                GridView {
                    id: grid
                    x: 18
                    y: 16
                    width: main.cols * main.cell
                    height: main.rows * main.cell
                    cellWidth: main.cell
                    cellHeight: main.cell
                    interactive: false
                    focus: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    onCurrentIndexChanged: tabBox.currentIndex = currentIndex

                    // the current icon: a square frame
                    highlight: Rectangle {
                        width: main.cell; height: main.cell
                        color: Qt.rgba(1, 1, 1, 0.16)
                        border.color: "#ffffff"
                        border.width: 2
                        radius: 2
                    }

                    delegate: MouseArea {
                        required property int index
                        required property var model
                        readonly property string caption: model.caption
                        width: main.cell
                        height: main.cell
                        onClicked: tabBox.model.activate(index)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 32; height: 32
                            source: parent.model.icon
                        }
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Left) moveCurrentIndexLeft();
                        else if (event.key === Qt.Key_Right) moveCurrentIndexRight();
                        else if (event.key === Qt.Key_Up) moveCurrentIndexUp();
                        else if (event.key === Qt.Key_Down) moveCurrentIndexDown();
                    }
                }

                // the title in a sunken strip
                Rectangle {
                    x: 14
                    width: parent.width - 28
                    y: parent.height - 50
                    height: 34
                    color: "#1a4ab4"
                    border.color: "#0b2f8a"
                    Rectangle {   // lit bottom edge: sunken look
                        anchors.bottom: parent.bottom
                        width: parent.width; height: 1
                        color: Qt.rgba(1, 1, 1, 0.35)
                    }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: grid.currentItem ? grid.currentItem.caption : "No open windows"
                        color: "#ffffff"
                        font.family: "Tahoma"
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            onSceneGraphError: () => {}
        }
    }
}
