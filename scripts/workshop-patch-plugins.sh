#!/usr/bin/env bash
# Local performance fixes for two third-party widgets. Each gets a copy in
# ~/.local/share/plasma/plasmoids (which takes precedence over the system copy) with one change:
#   - Kurve audio visualizer (plasma6-applets-kurve-git): its popup ran `cava -v` every second
#     to show the cava version, even when nothing is open.
#   - Panel Colorizer (plasma6-applets-panel-colorizer): checked its own version every 5 s by
#     piping its metadata through cat/grep/sed (4 processes per bar, every 5 s).
# Both now check once at start. Re-run after either package updates; delete the copy in
# ~/.local/share/plasma/plasmoids to go back to the packaged version.
set -euo pipefail

patch_widget() {   # id, file (relative to contents/ui), python snippet reading/writing `s`
  local id="$1" rel="$2" code="$3"
  local src="/usr/share/plasma/plasmoids/$id" dst="$HOME/.local/share/plasma/plasmoids/$id"
  [[ -d "$src" ]] || { echo "$id: not installed, skipped"; return; }
  rm -rf "$dst"; mkdir -p "$(dirname "$dst")"; cp -r "$src" "$dst"
  python3 - "$dst/contents/ui/$rel" "$code" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text()
ns = {"s": s}
exec(sys.argv[2], ns)
if ns["s"] == s:
    sys.exit(f"{p}: changed upstream, patch no longer applies (left unpatched)")
p.write_text(ns["s"])
PY
  echo "patched $id"
}

patch_widget luisbocanegra.audio.visualizer FullRepresentation.qml '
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
if old in s: s = s.replace(old, "    // Workshop patch: cava version checked once at start, not every second")
'

patch_widget luisbocanegra.panel.colorizer main.qml '
old = """    Timer {
        running: true
        interval: 5000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            versionChecker.exec(main.localVersionCmd);
        }
    }"""
if old in s: s = s.replace(old, "    // Workshop patch: own version checked once at start, not every 5 s\n    Timer {\n        running: true\n        interval: 2000\n        onTriggered: versionChecker.exec(main.localVersionCmd)\n    }")
'
echo "restart plasmashell to load them: systemctl --user restart plasma-plasmashell"
