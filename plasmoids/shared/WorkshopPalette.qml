// Shared palette for all Workshop widgets.
//
// Colours come from the Plasma colour scheme (Kirigami.Theme), so a theme switch or a
// new accent colour recolours every widget live, with no polling. Optional overrides
// and the gauge style come from ~/.config/workshop/palette.json, e.g.
//   { "style": "metal", "needle": "#ff5a1f", "accent": "#ffb000" }
// Keys: style (metal | neon | outline), face, bezel, ink, dim, needle, accent, warn,
// danger, ok, glow. The file is re-read once a minute (one tiny `cat`).
import QtQuick
import org.kde.kirigami as Kirigami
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

    readonly property string style: overrides.style || "metal"
    readonly property bool outline: style === "outline"
    readonly property bool neon: style === "neon"

    readonly property color ink: pick("ink", Kirigami.Theme.textColor)
    readonly property color dim: pick("dim", Qt.alpha(Kirigami.Theme.textColor, 0.55))
    readonly property color face: pick("face", outline ? "transparent" : Qt.darker(Kirigami.Theme.backgroundColor, 1.25))
    readonly property color faceHi: Qt.lighter(face, 1.35)
    readonly property color bezel: pick("bezel", Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.textColor, 0.25)))
    readonly property color accent: pick("accent", Kirigami.Theme.highlightColor)
    // Instrument colours are fixed defaults (colour schemes often have odd "negative"
    // colours); themes override them in palette.json.
    readonly property color needle: pick("needle", "#ff5a1f")
    readonly property color warn: pick("warn", "#ffb000")
    readonly property color danger: pick("danger", "#e5383b")
    readonly property color ok: pick("ok", "#4caf50")
    readonly property color second: pick("second", "#b8c2cc") // second needle (e.g. GPU)
    readonly property color glow: pick("glow", accent)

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

    function reload() {
        reader.connectSource("cat \"" + paletteFile + "\" 2>/dev/null");
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: pal.reload()
    }
}
