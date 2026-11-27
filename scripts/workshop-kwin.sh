#!/usr/bin/env bash
# KWin settings for the Workshop desktop. Phase 2 extends this (Better Blur, cube, wobbly).
set -euo pipefail
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
qdbus6 org.kde.KWin /KWin reconfigure
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect blur >/dev/null
echo "blur loaded: $(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded blur)"
