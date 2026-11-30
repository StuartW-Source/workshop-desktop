#!/usr/bin/env bash
# An overview of failed systemd units, system and user: what failed, its status and last log
# lines, and how to deal with it. Opened in a terminal by the SYS warning lamp's card (also
# runs on its own: workshop-failed-units).
#   R  refresh        C  clear the list (system units ask for your password)        Q  quit
b=$'\e[1m'; d=$'\e[2m'; r=$'\e[0m'; red=$'\e[31m'; grn=$'\e[32m'; acc=$'\e[36m'
REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)

# how to fix the failures Workshop itself can cause
# (systemd escapes "-" in autostart names: app-workshop\x2dcheck@autostart.service)
hint() {   # $1: unit, $2: "" or "--user"
  local u=$1 scope=$2 name
  name=${u//\\x2d/-}
  case $name in
    workshop-login-sync.*)
      printf '    %sfix: sudo %s/scripts/workshop-login-sync.sh --auto%s  (re-installs the watcher)\n' "$acc" "$REPO" "$r" ;;
    app-workshop-check@*)
      printf '    %sfix: workshop-check%s  (shows what it found; it repairs what it can at login)\n' "$acc" "$r" ;;
    app-workshop-launcher@*)
      printf '    %sfix: systemd-run --user --collect --quiet workshop-launcher%s\n' "$acc" "$r" ;;
    workshop-*|app-workshop-*)
      printf '    %sfix: re-run %s/install.sh --no-packages%s\n' "$acc" "$REPO" "$r" ;;
  esac
  # and always the exact restart command and how to clear it once it's fixed
  if [[ $scope == --user ]]; then
    printf '    %srestart: systemctl --user restart \047%s\047%s\n' "$acc" "$u" "$r"
    printf '    %sfixed already? clear it: systemctl --user reset-failed \047%s\047%s  (or press C)\n' "$d" "$u" "$r"
  else
    printf '    %srestart: sudo systemctl restart \047%s\047%s\n' "$acc" "$u" "$r"
    printf '    %sfixed already? clear it: sudo systemctl reset-failed \047%s\047%s  (or press C)\n' "$d" "$u" "$r"
  fi
}

show() {   # $1: "" (system) or "--user"
  local scope=$1 label=${1:+user}; label=${label:-system}
  mapfile -t units < <(systemctl $scope --failed --no-legend --plain 2>/dev/null | awk '{print $1}')
  printf '%s%s units%s\n' "$b" "${label^}" "$r"
  if ((${#units[@]} == 0)); then
    printf '  %snone failed%s\n\n' "$grn" "$r"
    return
  fi
  for u in "${units[@]}"; do
    printf '\n  %s● %s%s  %s%s%s\n' "$red" "$u" "$r" "$d" \
      "$(systemctl $scope show -p Description --value "$u" 2>/dev/null)" "$r"
    systemctl $scope status --no-pager --lines=0 "$u" 2>/dev/null | sed -n '2,3p' | sed 's/^ */    /'
    printf '    %slast log lines:%s\n' "$d" "$r"
    journalctl $scope -u "$u" -b -n 5 --no-pager -o cat 2>/dev/null | sed 's/^/      /'
    hint "$u" "$scope"
  done
  echo
}

overview() {
  [[ -t 1 ]] && clear
  printf '%sWorkshop · failed units%s   %s%s%s\n\n' "$b" "$r" "$d" "$(date +%H:%M:%S)" "$r"
  show ""
  show --user
  cat <<TIP
${d}Restart one:   sudo systemctl restart <unit>      (user: systemctl --user restart <unit>)
Full log:      journalctl -u <unit> -b            (user: journalctl --user -u <unit> -b)
The SYS lamp re-checks every minute.${r}
TIP
}

overview
[[ -t 0 && -t 1 ]] || exit 0   # not interactive (piped, tests): just the overview
printf '\n%sR%s refresh   %sC%s clear the list   %sQ%s quit\n' "$b" "$r" "$b" "$r" "$b" "$r"
while read -rsn1 key; do
  case ${key,,} in
    r) overview ;;
    c) systemctl --user reset-failed 2>/dev/null
       if systemctl --failed --no-legend --plain 2>/dev/null | grep -q .; then
         echo; sudo systemctl reset-failed
       fi
       overview ;;
    q) exit 0 ;;
    *) continue ;;
  esac
  printf '\n%sR%s refresh   %sC%s clear the list   %sQ%s quit\n' "$b" "$r" "$b" "$r" "$b" "$r"
done
