// The popup card for a system readout (CPU, GPU, RAM), in the Workshop card style: the label
// and the part's name, the value large in the theme's monospace font, a one-minute history
// graph in the accent (amber/red past the warning and danger lines), and a grid of detail tiles.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

ColumnLayout {
    id: card

    required property var pal
    property string label: ""             // "CPU"
    property string subtitle: ""          // "AMD Ryzen 7 9800X3D"
    property real value: 0                // 0-100
    property string valueText: Math.round(value) + "%"
    property string secondText: ""        // e.g. the temperature, next to the value
    property color secondColor: ink
    property var history: []              // the last minute of values, oldest first
    property int historyLength: 60
    property real warnFrom: 80
    property real dangerFrom: 95
    property var stats: []                // [{label, value, color (optional)}]
    // the busiest apps ("cpu", "ram" or "gpu"; workshop-procs), refreshed while the card is open,
    // each with an End button that asks first
    property string procMetric: ""
    property bool procActive: false
    property var procs: []
    property string ending: ""            // the app the End question is open for
    readonly property string procCmd: "\"$HOME/.local/bin/workshop-procs\""

    readonly property color ink: Kirigami.Theme.textColor
    readonly property color dim: Qt.rgba(ink.r, ink.g, ink.b, 0.55)
    readonly property color accent: pal.accent
    readonly property color levelColor: value >= dangerFrom ? pal.danger : value >= warnFrom ? pal.warn : accent
    readonly property string mono: Kirigami.Theme.fixedWidthFont.family

    spacing: 14
    Layout.preferredWidth: 340
    Layout.minimumWidth: 300

    // ---- header: label and name, value on the right --------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                text: card.label
                color: card.dim
                font.family: card.mono
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.letterSpacing: 1
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: card.subtitle
                color: card.ink
                font.pixelSize: 13
                elide: Text.ElideRight
            }
        }
        Text {
            text: card.valueText
            color: card.ink
            font.family: card.mono
            font.pixelSize: 34
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
        Text {
            visible: card.secondText !== ""
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: 5
            text: card.secondText
            color: card.secondColor
            font.family: card.mono
            font.pixelSize: 18
            font.features: { "tnum": 1 }
        }
    }

    // ---- one minute of history ---------------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 92
        radius: 14
        color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.05)
        border.color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.08)

        Canvas {
            id: graph
            anchors.fill: parent
            anchors.margins: 8
            renderStrategy: Canvas.Cooperative
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const h = card.history, n = card.historyLength;
                // warning line
                const wy = height * (1 - card.warnFrom / 100);
                ctx.strokeStyle = Qt.rgba(card.pal.warn.r, card.pal.warn.g, card.pal.warn.b, 0.35);
                ctx.lineWidth = 1;
                ctx.setLineDash([3, 4]);
                ctx.beginPath(); ctx.moveTo(0, wy); ctx.lineTo(width, wy); ctx.stroke();
                ctx.setLineDash([]);
                if (h.length < 2)
                    return;
                const step = width / (n - 1);
                const x0 = width - (h.length - 1) * step;
                const y = v => height * (1 - Math.max(0, Math.min(100, v)) / 100);
                const c = card.levelColor;
                // filled area
                ctx.beginPath();
                ctx.moveTo(x0, height);
                for (let i = 0; i < h.length; ++i)
                    ctx.lineTo(x0 + i * step, y(h[i]));
                ctx.lineTo(width, height);
                ctx.closePath();
                const grad = ctx.createLinearGradient(0, 0, 0, height);
                grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.35));
                grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0.02));
                ctx.fillStyle = grad;
                ctx.fill();
                // the line
                ctx.beginPath();
                for (let i = 0; i < h.length; ++i) {
                    const px = x0 + i * step, py = y(h[i]);
                    if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
                }
                ctx.strokeStyle = c;
                ctx.lineWidth = 2;
                ctx.lineJoin = "round";
                ctx.stroke();
            }
            Connections {
                target: card
                function onHistoryChanged() { if (graph.visible) graph.requestPaint(); }
                function onLevelColorChanged() { graph.requestPaint(); }
            }
            onVisibleChanged: if (visible) requestPaint()
        }
        Text {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 8
            text: "1 min"
            color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.35)
            font.family: card.mono
            font.pixelSize: 10
        }
    }

    // ---- the busiest apps ------------------------------------------------------------------
    P5Support.DataSource {
        id: procRunner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            if (source.indexOf(" top ") >= 0) {
                try { card.procs = JSON.parse((data["stdout"] || "").trim()); } catch (e) {}
            } else {   // an End finished: look again
                card.ending = "";
                card.refreshProcs();
            }
        }
    }
    // a unique " #tag" per run: Plasma's executable engine shares identical command lines
    function runProc(args) {
        procRunner.connectSource(card.procCmd + " " + args + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    function refreshProcs() {
        if (card.procMetric !== "" && card.procActive)
            card.runProc("top " + card.procMetric + " 5");
    }
    Timer {
        interval: 3000
        running: card.procMetric !== "" && card.procActive
        repeat: true
        triggeredOnStart: true
        onTriggered: card.refreshProcs()
    }
    ColumnLayout {
        visible: card.procMetric !== ""
        Layout.fillWidth: true
        spacing: 6
        Text {
            text: card.procMetric === "ram" ? "MOST MEMORY" : card.procMetric === "gpu" ? "MOST GPU" : "BUSIEST APPS"
            color: card.dim
            font.family: card.mono
            font.pixelSize: 11
            font.letterSpacing: 0.8
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 5 * 34 + 8   // five rows are always reserved: the card doesn't jump
            radius: 12
            color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.05)
            Text {
                visible: card.procs.length === 0
                anchors.centerIn: parent
                text: card.procActive ? "measuring…" : ""
                color: card.dim
                font.pixelSize: 12
            }
            Column {
                anchors.fill: parent
                anchors.margins: 4
                Repeater {
                    model: card.procs
                    delegate: Item {
                        id: pr
                        required property var modelData
                        readonly property bool safe: !modelData.protected && /^[A-Za-z0-9._ -]+$/.test(modelData.name)
                        width: parent.width
                        height: 34
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 4
                            spacing: 8
                            visible: card.ending !== pr.modelData.name
                            Text {
                                Layout.fillWidth: true
                                text: pr.modelData.name
                                color: card.ink
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                text: pr.modelData.text
                                color: card.dim
                                font.family: card.mono
                                font.pixelSize: 12
                                font.features: { "tnum": 1 }
                            }
                            Rectangle {   // End: asks first
                                visible: pr.safe
                                Layout.preferredWidth: 38; Layout.preferredHeight: 22; radius: 11
                                color: endMouse.containsMouse ? Qt.rgba(0.9, 0.25, 0.3, 0.55) : Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.08)
                                Text { anchors.centerIn: parent; text: "End"; color: card.ink; font.pixelSize: 11 }
                                MouseArea { id: endMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.ending = pr.modelData.name }
                            }
                            Item { visible: !pr.safe; Layout.preferredWidth: 38 }
                        }
                        RowLayout {   // "End zen?"
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 4
                            spacing: 6
                            visible: card.ending === pr.modelData.name
                            Text {
                                Layout.fillWidth: true
                                text: "End " + pr.modelData.name + "? Unsaved work is lost."
                                color: card.ink
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                Layout.preferredWidth: 38; Layout.preferredHeight: 22; radius: 11
                                color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.1)
                                Text { anchors.centerIn: parent; text: "Keep"; color: card.ink; font.pixelSize: 11 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.ending = "" }
                            }
                            Rectangle {
                                Layout.preferredWidth: 38; Layout.preferredHeight: 22; radius: 11
                                color: Qt.rgba(0.9, 0.25, 0.3, 0.75)
                                Text { anchors.centerIn: parent; text: "End"; color: "#ffffff"; font.pixelSize: 11 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.runProc("end '" + pr.modelData.name + "'") }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- detail tiles ----------------------------------------------------------------------
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 8
        columnSpacing: 8
        Repeater {
            model: card.stats
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 54
                radius: 12
                color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.05)
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12
                    width: parent.width - 24
                    spacing: 2
                    Text {
                        text: modelData.label
                        color: card.dim
                        font.family: card.mono
                        font.pixelSize: 11
                        font.letterSpacing: 0.4
                    }
                    Text {
                        width: parent.width
                        text: modelData.value
                        color: modelData.color || card.ink
                        font.family: card.mono
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
