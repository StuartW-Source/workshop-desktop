#!/usr/bin/env bash
# Build and install the Workshop Live wallpaper plugin (org.workshop.livewall): compiles the
# shader with qsb (qt6-shadertools) and installs or updates the package. Then use
# `workshop-wallpaper live on` (default) or `off`; `workshop-theme <name>` applies it.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)/wallpapers/org.workshop.livewall"
/usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 \
  -o "$here/contents/ui/shaders/wall.frag.qsb" "$here/contents/ui/shaders/wall.frag"
if [[ -d "$HOME/.local/share/plasma/wallpapers/org.workshop.livewall" ]]; then
  kpackagetool6 -t Plasma/Wallpaper -u "$here" >/dev/null && echo "updated org.workshop.livewall"
else
  kpackagetool6 -t Plasma/Wallpaper -i "$here" >/dev/null && echo "installed org.workshop.livewall"
fi
echo "restart plasmashell to load a changed plugin: systemctl --user restart plasma-plasmashell"
