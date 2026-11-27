// Desktop character. Shows one of four states, in priority order:
//   hot      CPU >= 85 °C or GPU junction >= 95 °C
//   busy     CPU load averaged over ~10 s >= 60 %
//   updated  a pacman transaction finished in the last 10 minutes
//   idle     otherwise
//
// Sprite slots (your own art): ~/.local/share/workshop/character/<state>.gif or .png
// e.g. idle.gif, hot.png. Missing slots fall back to the built-in placeholder robot.
// No art is bundled or downloaded.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import "shared"

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: ({ hot: i18n("Running hot!"), busy: i18n("Hard at work"), updated: i18n("Fresh updates installed"), idle: i18n("Idling") })[mood]
    toolTipSubText: i18n("CPU %1 % · %2 °C", Math.round(avgLoad), Math.round(cpuT.value || 0))

    WorkshopPalette { id: workshopPalette }

    Sensors.Sensor { id: cpuT; sensorId: "cpu/all/maximumTemperature"; updateRateLimit: 2000 }
    Sensors.Sensor { id: gpuT; sensorId: "gpu/gpu0/temp2"; updateRateLimit: 2000 }
    Sensors.Sensor {
        id: load
        sensorId: "cpu/all/usage"
        updateRateLimit: 2000
        // exponential moving average, ~10 s
        onValueChanged: root.avgLoad = root.avgLoad * 0.8 + (value || 0) * 0.2
    }
    property real avgLoad: 0
    property real lastUpdate: 0   // ms since epoch of the last pacman transaction

    readonly property string mood: (cpuT.value || 0) >= 85 || (gpuT.value || 0) >= 95 ? "hot"
        : avgLoad >= 60 ? "busy"
        : (Date.now() - lastUpdate) < 10 * 60 * 1000 ? "updated"
        : "idle"

    readonly property string spriteDir: Qt.resolvedUrl("file://" + homeDir + "/.local/share/workshop/character/")
    property string homeDir: ""

    // One helper call per minute: home dir, last pacman transaction, and which sprite files
    // exist (so missing slots are never requested; that would log an error each time).
    readonly property string pacmanCmd: "echo \"HOME=$HOME\"; echo \"TS=$(tail -n 400 /var/log/pacman.log | grep 'transaction completed' | tail -n 1 | cut -c2-25)\"; echo \"SPRITES=$(ls \"$HOME/.local/share/workshop/character\" 2>/dev/null | tr '\\n' ' ')\""
    property var sprites: []
    // Plasma's executable engine is shared by every widget in plasmashell: identical command
    // strings share one result, which only the first widget to disconnect receives. Each run
    // gets a unique " #tag" so every widget gets its own result.
    function run(cmd) {
        runner.connectSource(cmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const kv = {};
            for (const line of (data["stdout"] || "").split("\n")) {
                const i = line.indexOf("=");
                if (i > 0)
                    kv[line.slice(0, i)] = line.slice(i + 1).trim();
            }
            root.homeDir = kv.HOME || root.homeDir;
            root.sprites = (kv.SPRITES || "").split(" ").filter(x => x);
            const ts = (kv.TS || "").replace(/([+-]\d\d)(\d\d)$/, "$1:$2"); // +0000 -> +00:00
            const ms = Date.parse(ts);
            if (!isNaN(ms))
                root.lastUpdate = ms;
        }
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.pacmanCmd)
    }

    fullRepresentation: Item {
        id: stage
        Layout.preferredWidth: Kirigami.Units.gridUnit * 11
        Layout.preferredHeight: Kirigami.Units.gridUnit * 11
        Layout.minimumWidth: Kirigami.Units.gridUnit * 5
        Layout.minimumHeight: Kirigami.Units.gridUnit * 5

        // ---- your sprite art, if present ------------------------------------------------------
        AnimatedImage {
            id: gif
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            source: root.sprites.indexOf(root.mood + ".gif") >= 0 ? root.spriteDir + root.mood + ".gif" : ""
            visible: status === Image.Ready
            playing: visible
            smooth: false   // pixel art stays crisp
        }
        Image {
            id: png
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            source: gif.status !== Image.Ready && root.sprites.indexOf(root.mood + ".png") >= 0 ? root.spriteDir + root.mood + ".png" : ""
            visible: gif.status !== Image.Ready && status === Image.Ready
            smooth: false
        }

        // ---- placeholder robot ----------------------------------------------------------------
        Item {
            id: bot
            visible: gif.status !== Image.Ready && png.status !== Image.Ready
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.9
            height: width
            readonly property real u: width / 100
            readonly property color body: root.mood === "hot" ? Qt.tint(workshopPalette.bezel, Qt.alpha(workshopPalette.danger, 0.55))
                                          : workshopPalette.outline ? "transparent" : workshopPalette.bezel
            readonly property color eye: root.mood === "hot" ? workshopPalette.danger
                                         : root.mood === "updated" ? workshopPalette.ok : workshopPalette.led

            // gentle hop when the state changes
            property string shown: root.mood
            onShownChanged: hop.restart()
            Connections { target: root; function onMoodChanged() { bot.shown = root.mood; } }
            SequentialAnimation {
                id: hop
                NumberAnimation { target: botBody; property: "y"; to: -bot.u * 8; duration: 140; easing.type: Easing.OutQuad }
                NumberAnimation { target: botBody; property: "y"; to: 0; duration: 260; easing.type: Easing.OutBounce }
            }

            Item {
                id: botBody
                width: parent.width
                height: parent.height

                // antenna with a cog that spins only while busy
                Rectangle { x: 49 * bot.u; y: 8 * bot.u; width: 2 * bot.u; height: 12 * bot.u; color: bot.body }
                Text {
                    id: cog
                    text: "⚙"
                    color: bot.eye
                    font.pixelSize: 14 * bot.u
                    x: 50 * bot.u - width / 2
                    y: 0
                    RotationAnimation on rotation {
                        running: root.mood === "busy"
                        loops: Animation.Infinite
                        from: 0; to: 360; duration: 1600
                    }
                }
                // head
                Rectangle {
                    x: 20 * bot.u; y: 20 * bot.u; width: 60 * bot.u; height: 46 * bot.u
                    radius: 12 * bot.u
                    color: bot.body
                    border.color: workshopPalette.outline ? workshopPalette.ink : Qt.darker(bot.body, 1.5)
                    border.width: 2 * bot.u
                    CarbonFace {
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        radius: parent.radius - parent.border.width
                        visible: workshopPalette.carbon && root.mood !== "hot"
                    }
                    // visor
                    Rectangle {
                        x: 8 * bot.u; y: 10 * bot.u; width: 44 * bot.u; height: 22 * bot.u
                        radius: 8 * bot.u
                        color: Qt.darker(workshopPalette.face, 1.4)
                        // eyes
                        Repeater {
                            model: 2
                            Item {
                                required property int index
                                x: (index === 0 ? 9 : 27) * bot.u
                                y: 5 * bot.u
                                width: 8 * bot.u; height: 12 * bot.u
                                // idle/hot: round lamps that blink; busy: squint bars; updated: happy arcs
                                Rectangle {
                                    id: lampEye
                                    visible: root.mood === "idle" || root.mood === "hot"
                                    anchors.centerIn: parent
                                    width: parent.width; height: parent.height * blink.open
                                    radius: width / 2
                                    color: bot.eye
                                }
                                Rectangle {
                                    visible: root.mood === "busy"
                                    anchors.centerIn: parent
                                    width: parent.width * 1.2; height: 3 * bot.u
                                    radius: height / 2
                                    color: bot.eye
                                    rotation: parent.index === 0 ? 12 : -12
                                }
                                Text {
                                    visible: root.mood === "updated"
                                    anchors.centerIn: parent
                                    text: "^"
                                    color: bot.eye
                                    font.pixelSize: 16 * bot.u
                                    font.bold: true
                                }
                            }
                        }
                    }
                    // mouth grille
                    Row {
                        x: 18 * bot.u; y: 36 * bot.u
                        spacing: 2 * bot.u
                        Repeater {
                            model: 5
                            Rectangle { width: 3 * bot.u; height: 5 * bot.u; radius: bot.u; color: Qt.darker(bot.body, 1.7) }
                        }
                    }
                }
                // body
                Rectangle {
                    x: 28 * bot.u; y: 68 * bot.u; width: 44 * bot.u; height: 26 * bot.u
                    radius: 8 * bot.u
                    color: bot.body
                    border.color: workshopPalette.outline ? workshopPalette.ink : Qt.darker(bot.body, 1.5)
                    border.width: 2 * bot.u
                    CarbonFace {
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        radius: parent.radius - parent.border.width
                        visible: workshopPalette.carbon && root.mood !== "hot"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: root.mood.toUpperCase()
                        color: bot.eye
                        font.pixelSize: 6 * bot.u
                        font.bold: true
                        font.letterSpacing: 0.5 * bot.u
                    }
                }
                // sweat drop when hot
                Rectangle {
                    visible: root.mood === "hot"
                    x: 82 * bot.u; y: 22 * bot.u
                    width: 6 * bot.u; height: width
                    radius: width / 2
                    color: "#6ec6ff"
                    Rectangle { // pointed top of the drop
                        width: parent.width * 0.7; height: width
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -height * 0.35
                        rotation: 45
                        color: parent.color
                    }
                }
            }

            // blink every ~5 s (two quick property animations, then idle)
            QtObject { id: blink; property real open: 1 }
            SequentialAnimation {
                running: bot.visible && (root.mood === "idle" || root.mood === "hot")
                loops: Animation.Infinite
                PauseAnimation { duration: 4800 }
                NumberAnimation { target: blink; property: "open"; to: 0.1; duration: 70 }
                NumberAnimation { target: blink; property: "open"; to: 1; duration: 90 }
            }
        }
    }
}
