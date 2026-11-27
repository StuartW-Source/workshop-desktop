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

# Updating a tray applet while plasmashell runs makes Plasma drop it from the tray's config:
# put it back (and restart plasmashell).
if [[ $tray_updated -eq 1 ]] && pgrep -x plasmashell >/dev/null; then
  python3 "$scripts/workshop-bar.py" --tray-fix
fi
