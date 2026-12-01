#!/system/bin/sh
PKG="com.activision.callofduty.shooter"
M=/data/adb/modules/game-lockdown
LOG=$M/game_watch.log
PIDF=$M/game_watch.pid

exec >> "$LOG" 2>&1
if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
  exit 0
fi
echo $$ > "$PIDF"
echo "$(date +%T) watching for $PKG"

pid=""; waited=0
while [ "$waited" -lt 300 ]; do
  pid=$(pidof "$PKG" | cut -d' ' -f1)
  [ -n "$pid" ] && break
  sleep 3; waited=$((waited + 3))
done
[ -z "$pid" ] && { echo "$(date +%T) game never started"; rm -f "$PIDF"; exit 0; }
echo "$(date +%T) game pid $pid"

# Monitor the game
while [ -d "/proc/$pid" ]; do
  echo -900 > "/proc/$pid/oom_score_adj"
  renice -n -20 -p $(ls "/proc/$pid/task") >/dev/null 2>&1
  sleep 5
done

# GAME EXITED: Time to revert!
echo "$(date +%T) game exited. Auto-reverting tweaks..."
rm -f "$PIDF"
sh "$M/bin/lockdown-off.sh"
