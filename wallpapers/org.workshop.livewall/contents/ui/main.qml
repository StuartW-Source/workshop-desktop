// Workshop Live wallpaper: the image with a slow drift, a subtle per-theme effect and an
// optional stepped "cape" ripple (all in shaders/wall.frag). Frames are only drawn while it
// runs: the clock is a Timer capped at `Fps`, and everything stops while a fullscreen window
// (or, with PauseOnMaximized, a maximised one) is on this screen, or the screen is locked off.
import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

WallpaperItem {
    id: root

    readonly property var cfg: root.configuration
    readonly property string imageUrl: cfg.Image || ""
    readonly property var effects: ({ none: 0, sweep: 1, haze: 2, stars: 3, embers: 4, fireflies: 5 })
    readonly property var capeParts: (cfg.Cape || "").split(",").map(Number)
    readonly property bool hasCape: capeParts.length === 5 && capeParts[4] > 0

    // ---- pause while a fullscreen (or maximised) window is on this screen ---------------------
    TaskManager.TasksModel {
        id: tasks
        filterByScreen: true
        screenGeometry: Qt.rect(root.Screen.virtualX, root.Screen.virtualY, root.Screen.width, root.Screen.height)
        filterByVirtualDesktop: true
        filterByActivity: true
        filterMinimized: true
        onCountChanged: root.recheck()
        onDataChanged: root.recheck()
        onModelReset: root.recheck()
    }
    property bool covered: false
    function recheck() {
        let hit = false;
        for (let i = 0; i < tasks.count && !hit; i++) {
            const idx = tasks.index(i, 0);
            if (tasks.data(idx, TaskManager.AbstractTasksModel.IsFullScreen)
                    || (cfg.PauseOnMaximized && tasks.data(idx, TaskManager.AbstractTasksModel.IsMaximized)))
                hit = true;
        }
        covered = hit;
    }
    Component.onCompleted: recheck()
    readonly property bool running: !covered && img.status === Image.Ready && root.visible

    // ---- clock: stepped, capped; nothing redraws while paused --------------------------------
    property real t: 0
    property real capePhase: 0
    Timer {
        interval: Math.max(16, Math.round(1000 / Math.max(1, root.cfg.Fps)))
        running: root.running && (root.cfg.Effect !== "none" || root.cfg.Drift)
        repeat: true
        onTriggered: root.t += interval / 1000
    }
    Timer { // the cape moves in steps, like hand-drawn frames
        interval: Math.round(1000 / Math.max(1, root.cfg.CapeFps))
        running: root.running && root.hasCape
        repeat: true
        onTriggered: root.capePhase += 0.62
    }

    Rectangle { anchors.fill: parent; color: "black" }

    Image {
        id: img
        visible: false
        source: root.imageUrl
        asynchronous: true
        cache: false
        // decode close to screen size (the shader samples it), not the full 4K/5K original
        sourceSize.width: Math.round(root.width * 1.15)
        smooth: true
        mipmap: true
    }

    ShaderEffect {
        anchors.fill: parent
        visible: img.status === Image.Ready
        property variant src: img
        property real t: root.t
        property real effect: root.effects[root.cfg.Effect] ?? 0
        property real itemAspect: width / Math.max(1, height)
        property real imgAspect: img.implicitWidth / Math.max(1, img.implicitHeight)
        property real intensity: Math.max(0, Math.min(1, (root.cfg.Intensity ?? 100) / 100))
        property real drift: root.cfg.Drift ? 1 : 0
        property real capePhase: root.capePhase
        property real capeAmp: root.hasCape ? root.capeParts[4] : 0
        property vector4d cape: root.hasCape ? Qt.vector4d(root.capeParts[0], root.capeParts[1], root.capeParts[2], root.capeParts[3]) : Qt.vector4d(0, 0, 0, 0)
        property color tint: root.cfg.Tint || "#ffffff"
        fragmentShader: "shaders/wall.frag.qsb"
    }

}
