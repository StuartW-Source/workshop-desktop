#!/usr/bin/env bash
# Install the Workshop desktop in one go: the README's steps, in order.
#
#   ./install.sh                 everything (asks before installing any package)
#   ./install.sh --theme forest  the theme to finish on (default: the current one, else graphite)
#   ./install.sh --no-packages   skip the package check
#
# Safe to re-run: every step is. Your current Plasma settings are backed up first to
# backups/<date-time>/ (and workshop-bar.py keeps its own backup of the panels). At the end it
# runs `workshop-check` and prints anything that still needs attention.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
S=scripts

theme=""
packages=1
while [[ $# -gt 0 ]]; do
  case $1 in
    --theme) theme=$2; shift 2 ;;
    --no-packages) packages=0; shift ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done
[[ -n $theme ]] || theme=$(cat "$HOME/.config/workshop/theme" 2>/dev/null || echo graphite)
[[ -f presets/themes/$theme.json ]] || { echo "unknown theme: $theme" >&2; exit 1; }

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

# ---- packages: list what's missing, ask before installing -------------------------------------
REPO_PKGS=(python-pyqt6 python-dbus python-pillow python-numpy ttf-ibm-plex ttf-jetbrains-mono spectacle
           layer-shell-qt qt6-shadertools qt6-declarative nodejs pacman-contrib cava
           power-profiles-daemon gamemode)
AUR_PKGS=(plasma6-applets-panel-colorizer plasma6-applets-kurve-git plasma6-applets-window-title
          kwin-effects-better-blur-dx kwin-effect-rounded-corners-git klassy kando-bin konsave
          tela-circle-icon-theme-git bibata-cursor-theme-bin)
missing() { local m=(); for p in "$@"; do pacman -Q "$p" &>/dev/null || m+=("$p"); done; echo "${m[@]:-}"; }
if (( packages )); then
  step "Packages"
  repo_missing=$(missing "${REPO_PKGS[@]}")
  aur_missing=$(missing "${AUR_PKGS[@]}")
  if [[ -z $repo_missing && -z $aur_missing ]]; then
    echo "all installed"
  else
    [[ -z $repo_missing ]] || echo "missing (repo): $repo_missing"
    [[ -z $aur_missing ]] || echo "missing (AUR):  $aur_missing"
    read -r -p "Install them now? [y/N] " ok
    if [[ $ok == [yY]* ]]; then
      # shellcheck disable=SC2086
      [[ -z $repo_missing ]] || sudo pacman -S --needed $repo_missing
      if [[ -n $aur_missing ]]; then
        helper=$(command -v paru || command -v yay || true)
        [[ -n $helper ]] || { echo "no AUR helper (paru or yay) found; install: $aur_missing" >&2; exit 1; }
        # shellcheck disable=SC2086
        "$helper" -S --needed $aur_missing
      fi
    else
      echo "Not installing. Steps that need them may fail; re-run when they're installed."
    fi
  fi
fi

# ---- backup ---------------------------------------------------------------------------------
step "Backup"
dest="backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$dest"
for f in kdeglobals kwinrc plasmarc plasmashellrc plasma-org.kde.plasma.desktop-appletsrc \
         kglobalshortcutsrc kcminputrc kscreenlockerrc konsolerc; do
  [[ -f $HOME/.config/$f ]] && cp -p "$HOME/.config/$f" "$dest/"
done
echo "saved your Plasma settings to $dest"

# ---- the README steps ----------------------------------------------------------------------
step "Command-line tools";      $S/install-cli.sh
step "Widgets";                 $S/workshop-plasmoids.sh
step "Bar presets";             python3 $S/workshop-colorizer-presets.py
step "Virtual desktops";        $S/workshop-desktops.sh
step "KWin effects";            $S/workshop-kwin.sh
step "Shortcuts";               python3 $S/workshop-shortcuts.py
step "Kando menu";              python3 $S/workshop-kando.py
step "Bar";                     python3 $S/workshop-bar.py
step "Launcher";                python3 $S/workshop-launcher-setup.py
step "Widget performance fixes"; $S/workshop-patch-plugins.sh
step "Live wallpapers";         $S/workshop-livewall.sh
step "OSD, log-out, splash";   python3 $S/workshop-shell.py
step "Wallpaper folders";       python3 $S/workshop-wallpaper.py folders >/dev/null && echo "~/Pictures/Wallpapers/<theme>"
step "Cursors";                 python3 $S/workshop-cursors.py
step "Login self-check";        python3 $S/workshop-check.py --install-autostart
step "Theme: $theme";           python3 $S/workshop-theme.py "$theme"

# ---- check ---------------------------------------------------------------------------------
step "Check"
python3 $S/workshop-check.py || true
cat <<EOF

Done. Log out and back in once: the Workshop volume/brightness popups and lock screen need a
fresh session, and the splash shows at login.

Optional, needs your password once:
  sudo $PWD/scripts/workshop-login-sync.sh --auto   # login screen follows the theme
  $PWD/scripts/workshop-plymouth.py                  # Workshop boot splash (asks for sudo)
EOF
