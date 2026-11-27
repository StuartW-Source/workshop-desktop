#!/usr/bin/env bash
# Make 4 virtual desktops named 1 2 3 4, in one row (shown as four dots in the bar).
# Safe to re-run: adds or renames desktops; extra desktops beyond 4 are removed (KWin moves
# their windows to a remaining desktop).
set -euo pipefail
VDM=(qdbus6 org.kde.KWin /VirtualDesktopManager)
NAMES=(1 2 3 4)

count=$("${VDM[@]}" org.freedesktop.DBus.Properties.Get org.kde.KWin.VirtualDesktopManager count)
for ((i = count; i < ${#NAMES[@]}; i++)); do
  "${VDM[@]}" org.kde.KWin.VirtualDesktopManager.createDesktop "$i" "${NAMES[$i]}"
done

# Remove desktops beyond the wanted count, last first.
mapfile -t all < <(qdbus6 --literal org.kde.KWin /VirtualDesktopManager \
  org.freedesktop.DBus.Properties.Get org.kde.KWin.VirtualDesktopManager desktops |
  grep -oE '[0-9]+, "[0-9a-f-]{36}"' | sort -n | grep -oE '[0-9a-f-]{36}')
for ((i = ${#all[@]} - 1; i >= ${#NAMES[@]}; i--)); do
  "${VDM[@]}" org.kde.KWin.VirtualDesktopManager.removeDesktop "${all[$i]}"
done

# Rename in order (ids come from the desktops property: position, id, name).
mapfile -t ids < <(qdbus6 --literal org.kde.KWin /VirtualDesktopManager \
  org.freedesktop.DBus.Properties.Get org.kde.KWin.VirtualDesktopManager desktops |
  grep -oE '[0-9]+, "[0-9a-f-]{36}"' | sort -n | grep -oE '[0-9a-f-]{36}')
for i in "${!NAMES[@]}"; do
  [[ -n "${ids[$i]:-}" ]] && "${VDM[@]}" org.kde.KWin.VirtualDesktopManager.setDesktopName "${ids[$i]}" "${NAMES[$i]}"
done
"${VDM[@]}" org.freedesktop.DBus.Properties.Set org.kde.KWin.VirtualDesktopManager rows 1 >/dev/null 2>&1 || true
grep -E '^Name_[0-9]+=' ~/.config/kwinrc | tr '\n' ' '; echo
