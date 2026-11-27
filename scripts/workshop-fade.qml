// Cross-fade overlay for workshop-theme.
//   qml6 workshop-fade.qml -- <screenshot.png> <done-file>
// Covers every screen with its part of the screenshot (taken just before the theme change),
// as a layer-shell overlay surface, so it sits above panels too (run with
// QT_WAYLAND_SHELL_INTEGRATION=layer-shell; without it, it falls back to a normal window),
// waits until <done-file> exists, fades out over 700 ms, then quits. Needs
// QML_XHR_ALLOW_FILE_READ=1 to poll the done file. Gives up after 20 s.
import QtQuick
import QtQuick.Window
import QtQml
import org.kde.layershell as LayerShell

QtObject {
    id: app
    readonly property var args: Qt.application.arguments
    readonly property string shot: args[args.length - 2]
    readonly property string doneFile: args[args.length - 1]
    // written once every screen's overlay has drawn a frame, so the theme change can start
    readonly property string readyFile: doneFile + ".ready"
    property real level: 1
    property int shown: 0
    function frameShown() {
        if (++shown !== Qt.application.screens.length)
            return;
        const xhr = new XMLHttpRequest();   // needs QML_XHR_ALLOW_FILE_WRITE=1 (this process only)
        xhr.open("PUT", "file://" + readyFile, false);
        try { xhr.send("1"); } catch (e) {}
    }

    property var poll: Timer {
        interval: 100
        repeat: true
        running: true
        property int ticks: 0
        onTriggered: {
            if (++ticks > 200) { // 20 s safety
                running = false;
                fade.start();
                return;
            }
            const xhr = new XMLHttpRequest();
            xhr.open("GET", "file://" + app.doneFile, false);
            try {
                xhr.send();
                if (xhr.status === 200 || (xhr.status === 0 && xhr.responseText.length > 0)) {
                    running = false;
                    fade.start();
                }
            } catch (e) {
            }
        }
    }

    property var fade: NumberAnimation {
        target: app
        property: "level"
        to: 0
        duration: 480
        easing.type: Easing.InOutCubic
        onFinished: Qt.quit()
    }

    property var windows: Instantiator {
        model: Qt.application.screens
        delegate: Window {
            required property var modelData
            screen: modelData
            LayerShell.Window.layer: LayerShell.Window.LayerOverlay
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
            LayerShell.Window.exclusionZone: -1
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            LayerShell.Window.scope: "workshop-fade"
            x: modelData.virtualX
            y: modelData.virtualY
            width: modelData.width
            height: modelData.height
            visibility: Window.FullScreen
            flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus
            color: "transparent"
            visible: true
            title: "workshop-fade"
            property bool reported: false
            onFrameSwapped: if (!reported) { reported = true; app.frameShown(); }
            Image {
                anchors.fill: parent
                source: "file://" + app.shot
                sourceClipRect: Qt.rect(modelData.virtualX, modelData.virtualY, modelData.width, modelData.height)
                opacity: app.level
                cache: false
            }
        }
    }
}
