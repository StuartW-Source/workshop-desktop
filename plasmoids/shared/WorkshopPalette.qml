// Shared palette for all Workshop widgets.
//
// Default look: "carbon" (carbon-racing dash). Carbon-fibre faces, white numerals,
// racing-orange needles and LEDs. Themes override any role, and the style, in
// ~/.config/workshop/palette.json, e.g.
//   { "style": "metal", "needle": "#ff5a1f", "accent": "#ffb000" }
// Keys: face, bezel, ink, dim, needle, accent,
// warn, danger, ok, second, glow, led. The file is re-read every 10 minutes as a backup, and at once whenever
// workshop-theme / workshop-palette bump the widget's workshopStamp config key.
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

    // one style now: minimal (flat, thin, rounded). The old carbon / outline / neon looks were
    // removed with the themes that used them; the flags stay false for older code paths.
    readonly property string style: "minimal"
    readonly property bool carbon: false
    readonly property bool outline: false
    readonly property bool neon: false
    readonly property bool minimal: true

    readonly property color ink: pick("ink", "#f2f3f5")
    readonly property color dim: pick("dim", "#8a9099")
    readonly property color face: pick("face", outline ? "transparent" : "#141518")
    readonly property color faceHi: Qt.lighter(face, 1.45)
    readonly property color bezel: pick("bezel", "#3a3e46")
    readonly property color accent: pick("accent", "#ff6a00")
    readonly property color needle: pick("needle", "#ff6a00")
    readonly property color warn: pick("warn", "#ffb000")
    readonly property color danger: pick("danger", "#ff2d2d")
    readonly property color ok: pick("ok", "#2bd96b")
    readonly property color second: pick("second", "#33d1ff") // second needle (e.g. GPU): contrasts with the main needle
    readonly property color glow: pick("glow", needle)
    readonly property color led: pick("led", "#ff6a00")
    readonly property color panelInk: Kirigami.Theme.textColor
    // recessed areas (LED strips, unlit lamps, odometer drums) and their rims
    readonly property color well: minimal ? Qt.rgba(ink.r, ink.g, ink.b, 0.07) : (outline ? "transparent" : "#0c0d0f")
    readonly property color wellEdge: minimal ? Qt.rgba(ink.r, ink.g, ink.b, 0.14) : bezel
    readonly property color wellInk: minimal ? Qt.rgba(ink.r, ink.g, ink.b, 0.32) : "#3b3f47"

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

    // bumped through Plasma scripting when palette.json changes: reload now
    readonly property string stamp: Plasmoid.configuration.workshopStamp || ""
    onStampChanged: reload()

    Timer {
        interval: 600000   // backup only: theme changes arrive at once through workshopStamp
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: pal.reload()
    }
}
