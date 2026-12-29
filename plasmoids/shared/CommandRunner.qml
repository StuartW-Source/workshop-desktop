pragma ComponentBehavior: Bound
// Plasma shares identical executable sources across widgets. Keep the unique tag,
// but give each call its own short-lived DataSource. Its data map retains keys
// even after disconnectSource, making a long-lived runner slower with every call.
import QtQuick
import org.kde.plasma.plasma5support as P5Support

QtObject {
    id: runner
    signal finished(string command, var data)

    function run(command) {
        const job = factory.createObject(runner) as P5Support.DataSource;
        job.connectSource(command + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }

    readonly property Component factory: Component {
        P5Support.DataSource {
            id: job
            engine: "executable"
            connectedSources: []
            onNewData: (source, data) => {
                job.disconnectSource(source);
                job.destroy();   // deferred until this handler returns
                runner.finished(source.replace(/ #\d+$/, ""), data);
            }
        }
    }
}
