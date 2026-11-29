// Theme-switch veil: hides the moment a theme changes, so the switch looks like one smooth
// dissolve instead of the desktop restyling itself in steps.
//
//   in    on every screen, a softly blurred picture of the NEW theme's wallpaper (or its
//         background colour) fades in over the desktop (280 ms)
//   ...   workshop-theme applies the theme underneath; this keeps animating even while
//         plasmashell is busy recolouring, since it runs in the launcher's own process
//   out   once plasmashell has settled, it fades away to the new desktop (520 ms)
//
// Driven by workshop-theme through the launcher's D-Bus interface (veilIn / veilOut / veilState).
// Takes no input; above panels (layer-shell overlay). Loaded by workshop-launcher.py.
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import org.kde.layershell as LayerShell

Item {
    id: root

    required property var backend

    property string state: "hidden"    // hidden | in | shown | out
    property string image: ""
    property color colour: "#101010"
    property real level: 0
    property int ready: 0              // screens whose picture is loaded (or failed)

    function start(img, col) {
        image = img;
        colour = col;
        ready = 0;
        level = 0;
        state = "in";
        screens.active = true;   // the windows exist only during a switch (they hold ~65 MiB of buffers)
        waitImage.restart();
        safety.restart();
    }
    function finish() {
        if (state === "hidden")
            return;
        fadeIn.stop();
        safety.stop();
        state = "out";
        fadeOut.restart();
    }

    // start fading in once the pictures are decoded (or after 300 ms, with the plain colour)
    function imageDone() {
        if (++ready >= screens.count && state === "in" && !fadeIn.running)
            fadeIn.restart();
    }
    // never cover the screens for good: if workshop-theme died before lifting the veil, lift it
    Timer {
        id: safety
        interval: 15000
        onTriggered: root.finish()
    }
    Timer {
        id: waitImage
        interval: 300
        onTriggered: if (root.state === "in" && !fadeIn.running) fadeIn.restart()
    }
    NumberAnimation {
        id: fadeIn
        target: root
        property: "level"
        to: 1
        duration: 280
        easing.type: Easing.OutCubic
        onFinished: if (root.state === "in") root.state = "shown"
    }
    NumberAnimation {
        id: fadeOut
        target: root
        property: "level"
        to: 0
        duration: 520
        easing.type: Easing.InOutCubic
        onFinished: {
            root.state = "hidden";
            screens.active = false;   // destroy the windows and their buffers
            root.image = "";
            root.backend.trimMemory();   // and hand the memory back
        }
    }

    Connections {
        target: root.backend
        function onVeilIn(img, col) { root.start(img, col); }
        function onVeilOut() { root.finish(); }
    }
    Binding {
        target: root.backend
        property: "veilState"
        value: root.state
    }

    Instantiator {
        id: screens
        active: false
        model: root.backend.screens   // QScreen objects, for layer-shell
        delegate: Window {
            id: w
            required property var modelData
            visible: true
            color: "transparent"
            title: "workshop-veil"
            flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus

            LayerShell.Window.layer: LayerShell.Window.LayerOverlay
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
            LayerShell.Window.exclusionZone: -1
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            LayerShell.Window.scope: "workshop-veil"
            LayerShell.Window.wantsToBeOnActiveScreen: false
            LayerShell.Window.screen: modelData   // places the surface on that screen

            Item {
                anchors.fill: parent
                opacity: root.level
                Rectangle {
                    anchors.fill: parent
                    color: root.colour
                }
                Image {
                    id: pic
                    anchors.fill: parent
                    anchors.margins: -64
                    source: root.image ? "file://" + root.image : ""
                    sourceSize.width: 1280   // blurred anyway: a small decode is quick
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: false
                    onStatusChanged: if (status === Image.Ready || status === Image.Error) root.imageDone()
                }
                MultiEffect {
                    anchors.fill: parent
                    anchors.margins: -64   // past the screen edges: blur darkens a picture's rim
                    source: pic
                    visible: pic.status === Image.Ready
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 64
                    brightness: -0.12
                    saturation: -0.1
                }
            }
        }
    }
}
