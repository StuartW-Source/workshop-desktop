#!/usr/bin/env bash
# Install the Workshop desktop in one go: the README's steps, in order.
#
#   ./install.sh                 everything (asks before installing any package)
#   ./install.sh --theme forest  the theme to finish on (default: the current one, else graphite)
#   ./install.sh --no-packages   skip the package check
#   ./install.sh --boot-splash   also install the Plymouth boot splash without asking (sudo)
#   ./install.sh --no-boot-splash  don't offer it
#   ./install.sh --restore FILE  bring back a Workshop backup (workshop-backup save) as part of it
#
# What it sets up: the bar (desktop dots, clock and media, warning lamps with a clickable card,
# CPU/GPU/RAM readouts with their cards, theme/wallpaper/quick panel buttons and the tray), the
# Workshop widgets, launcher (Meta), clipboard (Meta+V), snap layouts (Meta+Z), Kando, animated
# wallpapers, the Alt+Tab switcher, volume popups, lock and log-out screens, login splash, window
# corners, cursors, the command-line tools and the login health check; the Plymouth boot splash
# if you say yes.
#
# Safe to re-run: every step is. Your current Plasma settings are backed up first to
# backups/<date-time>/ (and workshop-bar.py keeps its own backup of the panels). At the end it
# runs `workshop-check` and prints anything that still needs attention.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
S=scripts

theme=""
packages=1
boot_splash=ask
restore=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --theme) theme=$2; shift 2 ;;
    --no-packages) packages=0; shift ;;
    --boot-splash) boot_splash=yes; shift ;;
    --no-boot-splash) boot_splash=no; shift ;;
    --restore) restore=$2; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done
if [[ -n $restore ]]; then
  [[ -f $restore ]] || { echo "no such backup: $restore" >&2; exit 1; }
  # the backup's theme, unless --theme says otherwise
  [[ -n $theme ]] || theme=$(tar xzOf "$restore" manifest.json | python3 -c 'import json,sys; print(json.load(sys.stdin).get("theme",""))')
fi
[[ -n $theme ]] || theme=$(cat "$HOME/.config/workshop/theme" 2>/dev/null || echo graphite)
[[ -f presets/themes/$theme.json ]] || { echo "unknown theme: $theme" >&2; exit 1; }

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

# ---- packages: list what's missing, ask before installing -------------------------------------
REPO_PKGS=(python-pyqt6 python-dbus python-gobject python-pillow python-numpy ttf-ibm-plex ttf-jetbrains-mono spectacle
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
step "Tray defaults";           python3 $S/workshop-tray.py --install
step "Launcher";                python3 $S/workshop-launcher-setup.py
step "Widget performance fixes"; $S/workshop-patch-plugins.sh
step "Live wallpapers";         $S/workshop-livewall.sh
step "Restyled screens";        python3 $S/workshop-shell.py   # OSD, lock and log-out screens, login splash
step "Wallpaper folders";       python3 $S/workshop-wallpaper.py folders >/dev/null && echo "~/Pictures/Wallpapers/<theme>"
step "Cursors";                 python3 $S/workshop-cursors.py
step "Login self-check";        python3 $S/workshop-check.py --install-autostart
if [[ -n $restore ]]; then
  step "Restore backup";        python3 $S/workshop-backup.py restore "$restore" --no-apply
fi
step "Theme: $theme";           python3 $S/workshop-theme.py "$theme"
if [[ -n $restore ]] && python3 -c 'import json,sys,pathlib; sys.exit(0 if json.loads((pathlib.Path.home()/".config/workshop/autotheme.json").read_text()).get("enabled") else 1)' 2>/dev/null; then
  python3 $S/workshop-theme.py auto on   # the backup had day/night switching on
fi

# ---- boot splash (optional: needs sudo, rebuilds the boot image) ---------------------------
if command -v plymouth-set-default-theme >/dev/null && [[ $boot_splash != no ]]; then
  step "Boot splash"
  if [[ $boot_splash == ask ]]; then
    if [[ -t 0 ]]; then
      read -r -p "Install the Workshop boot splash (Plymouth, needs sudo, rebuilds the boot image)? [y/N] " ok
      [[ $ok == [yY]* ]] && boot_splash=yes
    fi
  fi
  if [[ $boot_splash == yes ]]; then
    python3 $S/workshop-plymouth.py || echo "boot splash not installed; run scripts/workshop-plymouth.py later"
  else
    echo "skipped (later: scripts/workshop-plymouth.py)"
  fi
fi

# ---- check ---------------------------------------------------------------------------------
step "Check"
python3 $S/workshop-check.py || true
cat <<EOF

Done. Log out and back in once: the Workshop volume/brightness popups and lock screen need a
fresh session, and the splash shows at login. Meta+Z (snap layouts), Alt+Tab and the launcher
work straight away.

Optional, needs your password once:
  sudo $PWD/scripts/workshop-login-sync.sh --auto   # login screen follows the theme
  $PWD/scripts/workshop-plymouth.py                  # boot splash, if you skipped it above
EOF
