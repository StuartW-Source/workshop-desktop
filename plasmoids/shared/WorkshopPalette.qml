// Shared palette for all Workshop widgets.
//
// Colours come from ~/.config/workshop/palette.json, written by workshop-theme from the theme's
// "widgets" section. Keys: face, bezel, ink, dim, needle, accent, warn, danger, ok, second,
// glow, led. Read at start, then again whenever the colour scheme changes (a theme switch), the
// workshopStamp config key is bumped (game mode), or, with watch: true, the theme file changes.
// panelInk follows the Plasma colour scheme so bar readouts match the rest of the bar.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

Item {
    id: pal
    visible: true  // must be visible: hidden items never get Kirigami theme colours (stay black)
    width: 0
    height: 0

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false

    property var overrides: ({})
    function pick(key, fallback) {
        const v = overrides[key];
        return v ? v : fallback;
    }


    readonly property color ink: pick("ink", "#f2f3f5")
    readonly property color dim: pick("dim", "#8a9099")
    readonly property color face: pick("face", "#141518")
    readonly property color bezel: pick("bezel", "#3a3e46")
    readonly property color accent: pick("accent", "#ff6a00")
    readonly property color needle: pick("needle", "#ff6a00")
    readonly property color warn: pick("warn", "#ffb000")
    readonly property color danger: pick("danger", "#ff2d2d")
    readonly property color ok: pick("ok", "#2bd96b")
    readonly property color second: pick("second", "#33d1ff") // second needle (e.g. GPU): contrasts with the main needle
    readonly property color glow: pick("glow", needle)
    readonly property color led: pick("led", "#ff6a00")
    // XP theme: tray icons in full colour from the icon theme instead of line glyphs
    readonly property bool colourIcons: pick("trayIcons", "") === "colour"
    // "terminal" widget style (Kissa): bar readouts as text ("CPU:12%"), desktops as numbers
    readonly property bool terminal: pick("style", "") === "terminal"
    // the colour of a readout's tag in the terminal style: each kind of reading its own
    function tagColor(label) {
        const tags = overrides.labels || [];
        if (!tags.length)
            return accent;
        const fixed = { CPU: 0, RAM: 1, GPU: 2, VRAM: 3, TEMP: 4 }[label];
        let h = 0;
        for (let i = 0; i < label.length; ++i)
            h = (h * 31 + label.charCodeAt(i)) % 9973;
        return tags[(fixed ?? h) % tags.length];
    }
    // game mode (workshop-gamemode): the bar's gauges hide and stop their sensors
    readonly property bool gameMode: pick("gameMode", false) === true
    readonly property color panelInk: Kirigami.Theme.textColor
    // recessed areas (LED strips, unlit lamps, odometer drums) and their rims
    readonly property color well: Qt.rgba(ink.r, ink.g, ink.b, 0.07)
    readonly property color wellEdge: Qt.rgba(ink.r, ink.g, ink.b, 0.14)
    readonly property color wellInk: Qt.rgba(ink.r, ink.g, ink.b, 0.32)

    readonly property string paletteFile: "$HOME/.config/workshop/palette.json"

    P5Support.DataSource {
        id: reader
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const out = (data["stdout"] || "").trim();
            if (!out) {
                pal.overrides = {};
                return;
            }
            try {
                pal.overrides = JSON.parse(out);
            } catch (e) {
                console.warn("Workshop palette: bad JSON in palette.json:", e);
            }
        }
    }

    // Plasma's executable engine is shared by every widget in plasmashell: identical command
    // strings share one result, which only the first widget to disconnect receives. Each read
    // gets a unique " #tag" so every widget gets its own result.
    function reload() {
        reader.connectSource("cat \"" + paletteFile + "\" 2>/dev/null #" + Date.now() + Math.floor(Math.random() * 1e6));
    }

    // Widgets inside the system tray never get the stamp below (Plasma's scripting can't reach
    // them), so they set watch: true: a sleeping inotify watcher (workshop-wait-change.py)
    // returns when the palette or theme file is written; reload, tell the widget, watch again.
    property bool watch: false
    signal themeFilesChanged()
    // only the theme file: workshop-theme writes it last, after palette.json and everything else
    readonly property string watchCmd: "\"$HOME/.local/bin/workshop-wait-change\" \"$HOME/.config/workshop/theme\""
    P5Support.DataSource {
        id: watcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            pal.reload();
            pal.themeFilesChanged();
            if (pal.watch)
                rewatch.start();
        }
    }
    Timer { id: rewatch; interval: 500; onTriggered: pal.startWatch() }
    function startWatch() {
        watcher.connectSource(watchCmd + " #" + Date.now() + Math.floor(Math.random() * 1e6));
    }
    onWatchChanged: if (watch) startWatch()
    Component.onCompleted: {
        pal.reload();   // read once at start; after that changes arrive by themselves (colour
                        // scheme change, the stamp for game mode, the file watcher for watch: true)
        if (watch)
            startWatch();   // (onWatchChanged misses the initial value)
    }

    // A theme switch changes the colour scheme, which Plasma tells every widget about for free:
    // re-read palette.json then (shortly after, as the switch writes it at the same time), and
    // let the widget re-read the theme (themeFilesChanged). Writing a config stamp into every
    // widget instead cost Plasma about 0.8 s of CPU per switch.
    readonly property color schemeText: Kirigami.Theme.textColor
    readonly property color schemeBackground: Kirigami.Theme.backgroundColor
    onSchemeTextChanged: schemeSettled.restart()
    onSchemeBackgroundChanged: schemeSettled.restart()
    Timer {
        id: schemeSettled
        interval: 400
        onTriggered: { pal.reload(); pal.themeFilesChanged(); }
    }

    // still bumped through Plasma scripting for changes without a new colour scheme (game mode)
    readonly property string stamp: Plasmoid.configuration.workshopStamp || ""
    onStampChanged: reload()

}
