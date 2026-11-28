#!/usr/bin/env bash
# Install or update the Workshop plasmoids.
# Copies plasmoids/shared/*.qml into each widget's contents/ui/shared/ (a build copy,
# gitignored), then installs with kpackagetool6 (-i the first time, -u after).
# Usage: workshop-plasmoids.sh [id ...]     (default: all org.workshop.* widgets)
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
cd "$scripts/../plasmoids"
ids=("$@")
[[ ${#ids[@]} -eq 0 ]] && ids=(org.workshop.*)
tray_updated=0
for id in "${ids[@]}"; do
  id=${id%/}
  if grep -rqs 'import "shared"' "$id/contents/ui"; then
    rm -rf "$id/contents/ui/shared"
    mkdir -p "$id/contents/ui/shared"
    cp shared/*.qml "$id/contents/ui/shared/"
    cp shared/*.svg shared/*.png "$id/contents/ui/shared/" 2>/dev/null || true
  fi
  if [[ -d "$HOME/.local/share/plasma/plasmoids/$id" ]]; then
    kpackagetool6 -t Plasma/Applet -u "$id" >/dev/null
    echo "updated   $id"
    grep -qs '"X-Plasma-NotificationArea": "true"' "$id/metadata.json" && tray_updated=1
  else
    kpackagetool6 -t Plasma/Applet -i "$id" >/dev/null
    echo "installed $id"
  fi
done

# Workshop widgets that no longer exist in the repo (e.g. org.workshop.coolant, retired when the
# bar got labelled readouts): uninstall them, so an old install matches the repo. Only when
# installing everything.
if [[ $# -eq 0 ]]; then
  for d in "$HOME"/.local/share/plasma/plasmoids/org.workshop.*; do
    [[ -d $d ]] || continue
    id=$(basename "$d")
    if [[ ! -d $id ]]; then
      kpackagetool6 -t Plasma/Applet -r "$id" >/dev/null && echo "removed   $id (no longer part of Workshop)"
    fi
  done
fi

# Updating a tray applet while plasmashell runs makes Plasma drop it from the tray's config:
# put it back (and restart plasmashell).
if [[ $tray_updated -eq 1 ]] && pgrep -x plasmashell >/dev/null; then
  python3 "$scripts/workshop-bar.py" --tray-fix
fi
