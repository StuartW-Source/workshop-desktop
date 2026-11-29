// Workshop Live wallpaper: the image with a slow drift and a subtle per-theme effect (both in
// shaders/wall.frag). Frames are only drawn while it
// runs: the clock is a Timer capped at `Fps`, and everything stops while a fullscreen window
// (or, with PauseOnMaximized, a maximised one) is on this screen, or the screen is locked off.
// With MusicReact, the effect also pulses with the music that's playing (MusicPulse.qml).
import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

WallpaperItem {
    id: root

    readonly property var cfg: root.configuration
    // per-desktop wallpapers: an override for the current virtual desktop, else Image
    TaskManager.VirtualDesktopInfo { id: vdi }
    readonly property var desktopImages: {
        try { return JSON.parse(cfg.DesktopImages || "[]"); } catch (e) { return []; }
    }
    readonly property int desktopIndex: vdi.desktopIds.indexOf(vdi.currentDesktop)
    readonly property string imageUrl: (desktopIndex >= 0 && desktopImages[desktopIndex]) || cfg.Image || ""
    readonly property var effects: ({ none: 0, sweep: 1, haze: 2, stars: 3, embers: 4, fireflies: 5 })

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
    Component.onCompleted: { recheck(); show(imageUrl); }
    readonly property bool running: !covered && frontReady && root.visible

    // ---- clock: stepped, capped; nothing redraws while paused --------------------------------
    property real t: 0
    Timer {
        // 30 fps while the music drives it (beats need it), else the configured rate
        interval: root.pulsing ? 33 : Math.max(16, Math.round(1000 / Math.max(1, root.cfg.Fps)))
        running: root.running && (root.cfg.Effect !== "none" || root.cfg.Drift)
        repeat: true
        onTriggered: {
            root.follow();
            root.t += interval / 1000 * (1 + 0.9 * root.beat);   // the effect quickens on the beat
        }
    }

    // ---- music: the beat (0..1) from the speakers' peak level ------------------------------
    Loader {
        id: music
        active: root.cfg.MusicReact && root.running && root.cfg.Effect !== "none"
        source: "MusicPulse.qml"
    }
    readonly property bool pulsing: !!music.item && music.item.playing
    property real beat: 0
    property real gain: 0.3      // recent loudest peak: the beat follows the song, not the volume
    function follow() {
        const p = music.item ? music.item.peak : 0;
        if (!pulsing && beat < 0.01) {
            beat = 0;
            return;
        }
        gain = Math.max(p, gain * 0.995, 0.04);
        const lvl = Math.max(0, (p / gain - 0.4) / 0.6);   // only the louder part counts as a beat
        beat = lvl > beat ? beat + (lvl - beat) * 0.6 : beat * 0.85;   // quick rise, soft fall
    }

    Rectangle { anchors.fill: parent; color: "black" }

    // Two layers, so a new image (another desktop's, or a new pick) cross-fades in once it has
    // loaded. Only the front layer keeps an image; the other is emptied after the fade.
    component Layer: Item {
        id: layer
        property string source
        readonly property bool ready: img.status === Image.Ready
        anchors.fill: parent
        Image {
            id: img
            visible: false
            source: layer.source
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
            property color tint: root.cfg.Tint || "#ffffff"
            property real beat: root.beat
            fragmentShader: "shaders/wall.frag.qsb"
        }
    }
    Layer { id: layerA; z: root.front === layerA ? 0 : 1 }
    Layer { id: layerB; z: root.front === layerB ? 0 : 1; opacity: 0 }
    property Item front: layerA
    readonly property Item back: front === layerA ? layerB : layerA
    readonly property bool frontReady: front.ready

    function show(url) {
        if (url === front.source)
            return;
        if (!front.source) {            // first image: no fade
            front.source = url;
            return;
        }
        fade.stop();
        back.opacity = 0;
        back.source = url;
        if (back.ready)                 // already loaded (switching back and forth)
            fade.restart();
    }
    // cross-fade between virtual desktops; a new picture (theme switch, wallpaper picker) swaps
    // as soon as it has loaded, so a theme switch's cover never fades onto the old picture
    property int lastDesktop: desktopIndex
    property bool instant: false
    onImageUrlChanged: {
        instant = desktopIndex === lastDesktop;
        lastDesktop = desktopIndex;
        show(imageUrl);
    }
    Connections {
        target: root.back
        function onReadyChanged() {
            if (root.back.ready && root.back.source === root.imageUrl)
                fade.restart();
        }
    }
    NumberAnimation {
        id: fade
        target: root.back
        property: "opacity"
        to: 1
        duration: root.instant ? 0 : 450
        easing.type: Easing.InOutQuad
        onFinished: {
            const old = root.front;
            root.front = root.back;     // the faded-in layer is now the front one
            old.opacity = 0;
            old.source = "";
        }
    }
}
