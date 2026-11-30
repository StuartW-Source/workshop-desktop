#!/usr/bin/env bash
# Build and install the Workshop Live wallpaper plugin (org.workshop.livewall): compiles the
# shader with qsb (qt6-shadertools) and installs or updates the package. Then use
# `workshop-wallpaper live on` (default) or `off`; `workshop-theme <name>` applies it.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)/wallpapers/org.workshop.livewall"
/usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 \
  -o "$here/contents/ui/shaders/wall.frag.qsb" "$here/contents/ui/shaders/wall.frag"
# and Workshop Lock (org.workshop.lockwall): the lock screen's wallpaper, each screen's own picture
for pkg in "$here" "$(dirname "$here")/org.workshop.lockwall"; do
  id="$(basename "$pkg")"
  if [[ -d "$HOME/.local/share/plasma/wallpapers/$id" ]]; then
    kpackagetool6 -t Plasma/Wallpaper -u "$pkg" >/dev/null && echo "updated $id"
  else
    kpackagetool6 -t Plasma/Wallpaper -i "$pkg" >/dev/null && echo "installed $id"
  fi
done
echo "restart plasmashell to load a changed plugin: systemctl --user restart plasma-plasmashell"
