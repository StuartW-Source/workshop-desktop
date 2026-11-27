#!/usr/bin/env bash
# Install or update the Workshop plasmoids.
# Copies plasmoids/shared/*.qml into each widget's contents/ui/shared/ (a build copy,
# gitignored), then installs with kpackagetool6 (-i the first time, -u after).
# Usage: workshop-plasmoids.sh [id ...]     (default: all org.workshop.* widgets)
set -euo pipefail
cd "$(dirname "$0")/../plasmoids"
ids=("$@")
[[ ${#ids[@]} -eq 0 ]] && ids=(org.workshop.*)
for id in "${ids[@]}"; do
  id=${id%/}
  if grep -rqs 'import "shared"' "$id/contents/ui"; then
    rm -rf "$id/contents/ui/shared"
    mkdir -p "$id/contents/ui/shared"
    cp shared/*.qml shared/*.png shared/*.svg "$id/contents/ui/shared/"
  fi
  if [[ -d "$HOME/.local/share/plasma/plasmoids/$id" ]]; then
    kpackagetool6 -t Plasma/Applet -u "$id" >/dev/null
    echo "updated   $id"
  else
    kpackagetool6 -t Plasma/Applet -i "$id" >/dev/null
    echo "installed $id"
  fi
done
