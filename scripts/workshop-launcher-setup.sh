#!/usr/bin/env bash
# Set up the Workshop launcher: CLI link, app entry, autostart, and Meta (on its own) to open it.
#   workshop-launcher-setup.sh          install
#   workshop-launcher-setup.sh --undo   Meta back to Plasma's launcher, autostart removed
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
if [[ "${1:-}" == "--undo" ]]; then
  kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta --delete
  rm -f ~/.config/autostart/workshop-launcher.desktop
  qdbus6 org.kde.KWin /KWin reconfigure
  echo "Meta opens Plasma's launcher again; workshop-launcher no longer autostarts"
  exit 0
fi
ln -sf "$here/workshop-launcher.py" ~/.local/bin/workshop-launcher
mkdir -p ~/.local/share/applications ~/.config/autostart
cat > ~/.local/share/applications/workshop-launcher.desktop <<DESK
[Desktop Entry]
Type=Application
Name=Workshop Launcher
Comment=Keyboard-first application launcher (Meta)
Exec=$HOME/.local/bin/workshop-launcher
Icon=search
NoDisplay=true
X-KDE-StartupNotify=false
DESK
cp ~/.local/share/applications/workshop-launcher.desktop ~/.config/autostart/workshop-launcher.desktop
# KWin calls this D-Bus method when Meta is pressed and released on its own
kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta \
  "org.workshop.Launcher,/Launcher,org.workshop.Launcher,toggle"
qdbus6 org.kde.KWin /KWin reconfigure
echo "Meta opens the Workshop launcher (Alt+F1 still opens Kickoff)"
