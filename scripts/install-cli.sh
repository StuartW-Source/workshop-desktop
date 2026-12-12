#!/usr/bin/env bash
# Link the Workshop command-line tools into ~/.local/bin (on PATH).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$HOME/.local/bin"
for tool in workshop-wallpaper workshop-theme workshop-launcher workshop-controls workshop-check workshop-settings workshop-wait-change workshop-gamemode workshop-failed-units workshop-storage workshop-batteries workshop-backup workshop-theme-maker workshop-procs workshop-awake workshop-focus workshop-snapshots workshop-doctor workshop-scenes workshop-potd; do
  src="$here/$tool.py"
  [[ -f "$src" ]] || src="$here/$tool.sh"
  [[ -f "$src" ]] || continue
  ln -sf "$src" "$HOME/.local/bin/$tool"
  echo "linked $tool -> $src"
done
