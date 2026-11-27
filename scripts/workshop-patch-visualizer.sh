#!/usr/bin/env bash
# Local fix for the Kurve audio visualizer (luisbocanegra.audio.visualizer, package
# plasma6-applets-kurve-git): its popup runs `cava -v` every second to show the cava version,
# even when nothing is open, which is two new processes a second with a bar on each screen.
# This installs a copy in ~/.local/share/plasma/plasmoids (it takes precedence over the system
# copy) that checks the version once instead. Re-run after the package updates; remove the copy
# to go back to the packaged version.
set -euo pipefail
SRC=/usr/share/plasma/plasmoids/luisbocanegra.audio.visualizer
DST="$HOME/.local/share/plasma/plasmoids/luisbocanegra.audio.visualizer"
[[ -d "$SRC" ]] || { echo "visualizer not installed"; exit 0; }
rm -rf "$DST"
mkdir -p "$(dirname "$DST")"
cp -r "$SRC" "$DST"
f="$DST/contents/ui/FullRepresentation.qml"
python3 - "$f" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text()
old = """    Timer {
        interval: 1000
        onTriggered: {
            if (root.visible) {
                cavaVersion.run("cava -v");
            }
        }
        running: root.visible
        repeat: true
        triggeredOnStart: true
    }"""
if old not in s:
    sys.exit("visualizer changed upstream: patch no longer applies (nothing changed)")
p.write_text(s.replace(old, "    // Workshop patch: version checked once at start, not every second"))
PY
echo "patched $DST (restart plasmashell to load it)"
