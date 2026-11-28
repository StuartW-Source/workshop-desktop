#!/usr/bin/env bash
# An overview of failed systemd units, system and user: what failed, its status and last log
# lines, and how to deal with it. Opened in a terminal by the SYS warning lamp's card (also
# runs on its own: workshop-failed-units).
b=$'\e[1m'; d=$'\e[2m'; r=$'\e[0m'; red=$'\e[31m'; grn=$'\e[32m'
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
    systemctl $scope status --no-pager --lines=6 "$u" 2>/dev/null | sed -n '2,4p;/^$/q' | sed 's/^/    /'
    printf '    %slast log lines:%s\n' "$d" "$r"
    journalctl $scope -u "$u" -b -n 6 --no-pager -o cat 2>/dev/null | sed 's/^/      /'
  done
  echo
}
printf '%sWorkshop · failed units%s\n\n' "$b" "$r"
show ""
show --user
cat <<TIP
${d}Restart one:      sudo systemctl restart <unit>      (user: systemctl --user restart <unit>)
Full log:         journalctl -u <unit> -b                  (user: journalctl --user -u <unit> -b)
Clear the list:   sudo systemctl reset-failed            (user: systemctl --user reset-failed)
The SYS lamp re-checks every 5 minutes.${r}
TIP
