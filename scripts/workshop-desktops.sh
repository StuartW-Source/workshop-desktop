#!/usr/bin/env bash
# Make 6 virtual desktops named N 1 2 3 4 5 (gearbox layout), in one row.
# Safe to re-run: keeps existing desktops (and their windows), only adds or renames.
set -euo pipefail
VDM=(qdbus6 org.kde.KWin /VirtualDesktopManager)
NAMES=(N 1 2 3 4 5)

count=$("${VDM[@]}" org.freedesktop.DBus.Properties.Get org.kde.KWin.VirtualDesktopManager count)
for ((i = count; i < ${#NAMES[@]}; i++)); do
  "${VDM[@]}" org.kde.KWin.VirtualDesktopManager.createDesktop "$i" "${NAMES[$i]}"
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
