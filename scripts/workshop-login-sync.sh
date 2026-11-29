#!/usr/bin/env bash
# Match the login screen (Plasma Login Manager) to the current Workshop theme.
#
#   sudo scripts/workshop-login-sync.sh            sync now
#   sudo scripts/workshop-login-sync.sh --auto     sync now, and again after every theme or
#                                                  wallpaper change (a small systemd path unit)
#   sudo scripts/workshop-login-sync.sh --no-auto  remove that unit
#
# What it does, the same way System Settings' "Apply Plasma settings" does:
# - copies your colours, fonts and cursor (kdeglobals, plasmarc, kcminputrc), your Workshop
#   Plasma style and Workshop cursor set into the login screen's own home (/var/lib/plasmalogin), and clears its cache;
# - shows the lock screen's wallpaper (the current theme's) on the login screen:
#   /etc/plasmalogin.conf [Greeter] WallpaperPluginId + [Greeter][Wallpaper][org.kde.image].
# Your files are read as you and written as the plasmalogin user, so nothing is copied that you
# couldn't read yourself. /etc/plasmalogin.conf is backed up once to plasmalogin.conf.workshop-bak.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "run with sudo: sudo $0 $*" >&2; exit 1; }
USER_NAME=${WORKSHOP_USER:-${SUDO_USER:-}}
[[ -n $USER_NAME && $USER_NAME != root ]] || { echo "can't tell whose theme to use (set WORKSHOP_USER)" >&2; exit 1; }
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
GREETER=plasmalogin
GHOME=$(getent passwd "$GREETER" | cut -d: -f6)
[[ -n $GHOME && -d $GHOME ]] || { echo "the $GREETER user doesn't exist: is Plasma Login Manager installed?" >&2; exit 1; }
CONF=/etc/plasmalogin.conf
UNIT=workshop-login-sync
SELF=$(readlink -f "$0")

as_user() { runuser -u "$USER_NAME" -- env HOME="$USER_HOME" XDG_CONFIG_HOME="$USER_HOME/.config" "$@"; }
as_greeter() { runuser -u "$GREETER" -- "$@"; }

if [[ ${1:-} == --no-auto ]]; then
    systemctl disable --now "$UNIT.path" 2>/dev/null || true
    rm -f "/etc/systemd/system/$UNIT.path" "/etc/systemd/system/$UNIT.service" /usr/local/lib/workshop/workshop-login-sync
    systemctl daemon-reload
    echo "login screen no longer follows theme changes"
    exit 0
fi

# ---- colours, fonts, cursor, Plasma style ----
as_greeter mkdir -p "$GHOME/.config" "$GHOME/.local/share/plasma/desktoptheme"
for f in kdeglobals plasmarc kcminputrc; do
    if as_user test -f "$USER_HOME/.config/$f"; then
        as_user cat "$USER_HOME/.config/$f" | as_greeter tee "$GHOME/.config/$f" >/dev/null
    fi
done
style=$(as_user kreadconfig6 --file plasmarc --group Theme --key name || true)
if [[ $style == workshop-* ]] && as_user test -d "$USER_HOME/.local/share/plasma/desktoptheme/$style"; then
    as_greeter rm -rf "$GHOME/.local/share/plasma/desktoptheme/$style"
    # tar as the user, untar as the greeter: no ownership or permissions carried over
    as_user tar -C "$USER_HOME/.local/share/plasma/desktoptheme" -cf - --no-xattrs "$style" \
        | as_greeter tar -C "$GHOME/.local/share/plasma/desktoptheme" -xf - --no-same-owner --no-same-permissions
fi
cursor=$(as_user kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme || true)
if [[ $cursor == Workshop-Cursor-* ]] && as_user test -d "$USER_HOME/.local/share/icons/$cursor"; then
    as_greeter mkdir -p "$GHOME/.local/share/icons"
    as_greeter rm -rf "$GHOME/.local/share/icons/$cursor"
    as_user tar -C "$USER_HOME/.local/share/icons" -cf - --no-xattrs "$cursor" \
        | as_greeter tar -C "$GHOME/.local/share/icons" -xf - --no-same-owner --no-same-permissions
fi
rm -rf "${GHOME:?}/.cache"

# ---- wallpaper: the lock screen's ----
img=$(as_user kreadconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
      --group org.kde.image --group General --key Image || true)
img=${img#file://}
if [[ -n $img ]] && as_user test -f "$img"; then
    ext=${img##*.}; ext=${ext,,}
    case $ext in jpg|jpeg|png|webp) ;; *) ext=png ;; esac
    dest="$GHOME/workshop-wallpaper.$ext"
    as_greeter rm -f "$GHOME"/workshop-wallpaper.*
    as_user cat "$img" | as_greeter tee "$dest" >/dev/null
    [[ -f $CONF.workshop-bak || ! -f $CONF ]] || cp -p "$CONF" "$CONF.workshop-bak"
    kwriteconfig6 --file "$CONF" --group Greeter --key WallpaperPluginId org.kde.image
    kwriteconfig6 --file "$CONF" --group Greeter --group Wallpaper --group org.kde.image \
        --group General --key Image "file://$dest"
    echo "login wallpaper: $(basename "$img")"
else
    echo "no lock screen wallpaper set yet; keeping the login wallpaper as it is"
fi
echo "login screen: colours, fonts and cursor from $USER_NAME${style:+, style $style}"

# ---- optional: follow theme / wallpaper changes ----
if [[ ${1:-} == --auto ]]; then
    # root runs this automatically, so it runs a root-owned copy, not the one in your home
    install -D -m 755 -o root -g root "$SELF" /usr/local/lib/workshop/workshop-login-sync
    SELF=/usr/local/lib/workshop/workshop-login-sync
    cat >"/etc/systemd/system/$UNIT.service" <<EOF
[Unit]
Description=Match the login screen to the Workshop theme
# a theme switch writes the watched files several times, and switches can come close together:
# never give up on starting (the default limit, 5 starts in 10 s, left the sync failed and the
# path unit no longer watching)
StartLimitIntervalSec=0

[Service]
Type=oneshot
Environment=WORKSHOP_USER=$USER_NAME
# let a burst of writes settle, so one switch makes one sync (changes during the pause are
# merged into this run)
ExecStartPre=/usr/bin/sleep 3
ExecStart=$SELF
EOF
    cat >"/etc/systemd/system/$UNIT.path" <<EOF
[Unit]
Description=Watch for Workshop theme and wallpaper changes

[Path]
PathChanged=$USER_HOME/.config/workshop/theme
PathChanged=$USER_HOME/.config/kscreenlockerrc
TriggerLimitIntervalSec=0

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl reset-failed "$UNIT.service" "$UNIT.path" 2>/dev/null || true   # an older version may have given up
    systemctl enable --now "$UNIT.path"
    systemctl restart "$UNIT.path"
    echo "login screen will follow theme and wallpaper changes (undo: sudo $0 --no-auto)"
fi
