#!/usr/bin/env bash
# KWin settings for the Workshop desktop: blur, cube, wobbly windows.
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

# --- Desktop cube (built in; default shortcut Meta+C) --------------------------
kw --group Plugins --key cubeEnabled true

# --- Wobbly windows: subtle; off by default, toggled with Meta+Shift+W ---------
# (the toggle shortcut is installed by workshop-shortcuts.sh)
kw --group Plugins --key wobblywindowsEnabled false
G=Effect-wobblywindows
kw --group $G --key Stiffness 20   # stiffer spring = less wobble (default 15)
kw --group $G --key Drag 85        # more damping = settles faster (default 80)
kw --group $G --key MoveFactor 5   # smaller reaction to movement (default 10)

qdbus6 org.kde.KWin /KWin reconfigure
E=(qdbus6 org.kde.KWin /Effects)
"${E[@]}" org.kde.kwin.Effects.unloadEffect blur >/dev/null 2>&1 || true
"${E[@]}" org.kde.kwin.Effects.loadEffect better_blur_dx >/dev/null
"${E[@]}" org.kde.kwin.Effects.loadEffect cube >/dev/null
"${E[@]}" org.kde.kwin.Effects.reconfigureEffect better_blur_dx >/dev/null 2>&1 || true

for e in blur better_blur_dx cube wobblywindows; do
  echo "$e loaded: $("${E[@]}" org.kde.kwin.Effects.isEffectLoaded $e)"
done
