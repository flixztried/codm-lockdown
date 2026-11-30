#!/system/bin/sh
# Source from lockdown-on.sh:  . /data/adb/modules/game-lockdown/bin/safe.sh
# Fewer binder calls, retried with backoff, with a visible result.

retry() {   # retry <cmd...>
  i=0
  while [ "$i" -lt 4 ]; do
    "$@" >/dev/null 2>&1 && return 0
    i=$((i + 1)); sleep 0.$((i * 3))
  done
  return 1
}

DISABLED=$(pm list packages -d 2>/dev/null)   # one call instead of one per app

stop_app() {   # stop_app <pkg>
  pids=$(pidof "$1") || return 0              # not running: no binder call at all
  retry cmd activity force-stop "$1" && { echo "stopped $1"; return 0; }
  kill -9 $pids 2>/dev/null                   # fallback, no binder; AMS may restart it
  echo "force-stop failed for $1, killed pid(s) $pids directly"
}

disable_app() {   # disable_app <pkg>
  echo "$DISABLED" | grep -qxF "package:$1" && return 0   # already disabled
  retry cmd package disable-user --user 0 "$1" \
    && echo "disabled $1" || echo "DISABLE FAILED $1"
}

put_setting() {   # put_setting <global|system|secure> <key> <value>
  retry cmd settings put "$1" "$2" "$3" || echo "SETTING FAILED $1 $2"
}

write_node() {    # write_node <value> <sysfs file>; logs the reason instead of dying
  [ -e "$2" ] || return 0
  echo "$1" > "$2" 2>/dev/null || echo "write denied: $2 ($(ls -lZ "$2" 2>/dev/null))"
}
