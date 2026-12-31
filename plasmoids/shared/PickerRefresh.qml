// Warm the picker at startup. Coalesce requests from rapid reopens and theme
// changes, and never let an older read overwrite a selection being saved.
import QtQuick

Timer {
    id: refresh
    required property string command
    property bool paused: false
    property bool reading: false
    property bool pending: false
    signal received(var snapshot)

    function request() {
        pending = true;
        if (!reading && !paused)
            restart();
    }

    interval: 32   // let the popup render first
    Component.onCompleted: request()
    onPausedChanged: if (!paused && pending) request()
    onTriggered: {
        if (paused)
            return;
        pending = false;
        reading = true;
        reader.run(command);
    }

    readonly property CommandRunner reader: CommandRunner {
        onFinished: (cmd, data) => {
            refresh.reading = false;
            if (refresh.pending) {
                refresh.request();
                return;
            }
            if (refresh.paused || data["exit code"] !== 0)
                return;
            try {
                refresh.received(JSON.parse(data["stdout"]));
            } catch (e) {
                console.warn("Workshop picker refresh failed:", e);
            }
        }
    }
}
