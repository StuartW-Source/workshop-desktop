#!/usr/bin/env bash
# KWin settings for the Workshop desktop: blur, cube, wobbly windows, rounded corners.
# Safe to re-run. Applies live (no logout).
set -euo pipefail
kw() { kwriteconfig6 --file kwinrc "$@"; }

# --- Blur: Better Blur DX replaces the stock blur (they conflict) -------------
# Key names from src/blur.kcfg of xarblu/kwin-effects-better-blur-dx.
kw --group Plugins --key blurEnabled false
kw --group Plugins --key better_blur_dxEnabled true
G=Effect-better-blur-dx
kw --group $G --key BlurStrength 13
kw --group $G --key NoiseStrength 6
kw --group $G --key Saturation 175
kw --group $G --key Brightness 100
kw --group $G --key Contrast 100
kw --group $G --key CornerRadius 0
# Force blur on plasmashell (the bar), including dock-type windows and menus.
kw --group $G --key WindowClasses plasmashell
kw --group $G --key BlurMatching true
kw --group $G --key BlurNonMatching false
kw --group $G --key BlurDocks true
kw --group $G --key BlurMenus true

# --- Popups: one scale-and-fade for every popup (kwin/workshoppopups), like the launcher.
# It replaces the stock Sliding popups and Fading popups, which would fight over the windows.
here="$(cd "$(dirname "$0")/.." && pwd)"
fxdir="$HOME/.local/share/kwin/effects/workshoppopups"
mkdir -p "$(dirname "$fxdir")"
rm -rf "$fxdir" && cp -r "$here/kwin/workshoppopups" "$fxdir"
kw --group Plugins --key slidingpopupsEnabled false
kw --group Plugins --key fadingpopupsEnabled false
kw --group Plugins --key workshoppopupsEnabled true

# --- Desktop cube (built in; default shortcut Meta+C) --------------------------
kw --group Plugins --key cubeEnabled true

# --- Wobbly windows: subtle; off by default, toggled with Meta+Shift+W ---------
# (the toggle shortcut is installed by workshop-shortcuts.sh)
kw --group Plugins --key wobblywindowsEnabled false
G=Effect-wobblywindows
kw --group $G --key Stiffness 20   # stiffer spring = less wobble (default 15)
kw --group $G --key Drag 85        # more damping = settles faster (default 80)
kw --group $G --key MoveFactor 5   # smaller reaction to movement (default 10)

# --- Rounded corners (kwin-effect-rounded-corners, CachyOS repo) ---------------
# Rounds every window as KWin draws it, including maximised and tiled ones, so their top
# corners curve under the pill bar, and apps with their own title bars (Electron). Radius
# matches Klassy's 18 px; Klassy draws the hairline and shadows, so the effect's are off.
# Fullscreen windows (games, video) stay square.
if [[ -e /usr/lib/qt6/plugins/kwin/effects/plugins/kwin4_effect_shapecorners.so ]]; then
  kw --group Plugins --key kwin4_effect_shapecornersEnabled true
  G=Round-Corners
  kw --group $G --key Size 18
  kw --group $G --key InactiveCornerRadius 18
  kw --group $G --key DisableRoundMaximize false
  kw --group $G --key DisableRoundTile false
  kw --group $G --key DisableRoundFullScreen true
  for k in OutlineThickness SecondOutlineThickness OuterOutlineThickness \
           InactiveOutlineThickness InactiveSecondOutlineThickness InactiveOuterOutlineThickness; do
    kw --group $G --key $k 0
  done
  kw --group $G --key UseNativeDecorationShadows true
  kw --group $G --key IncludeNormalWindows true
  kw --group $G --key IncludeDialogs true
fi

qdbus6 org.kde.KWin /KWin reconfigure
E=(qdbus6 org.kde.KWin /Effects)
"${E[@]}" org.kde.kwin.Effects.unloadEffect blur >/dev/null 2>&1 || true
"${E[@]}" org.kde.kwin.Effects.loadEffect better_blur_dx >/dev/null
"${E[@]}" org.kde.kwin.Effects.loadEffect cube >/dev/null
for fx in slidingpopups fadingpopups workshoppopups; do
  "${E[@]}" org.kde.kwin.Effects.unloadEffect "$fx" >/dev/null 2>&1 || true
done
"${E[@]}" org.kde.kwin.Effects.loadEffect workshoppopups >/dev/null
if [[ -e /usr/lib/qt6/plugins/kwin/effects/plugins/kwin4_effect_shapecorners.so ]]; then
  "${E[@]}" org.kde.kwin.Effects.unloadEffect kwin4_effect_shapecorners >/dev/null 2>&1 || true
  "${E[@]}" org.kde.kwin.Effects.loadEffect kwin4_effect_shapecorners >/dev/null
fi
"${E[@]}" org.kde.kwin.Effects.reconfigureEffect better_blur_dx >/dev/null 2>&1 || true

for e in blur better_blur_dx cube wobblywindows; do
  echo "$e loaded: $("${E[@]}" org.kde.kwin.Effects.isEffectLoaded $e)"
done
