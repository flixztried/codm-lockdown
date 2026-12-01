#!/system/bin/sh
# --- Game Launcher v1.8.1 (Setsid Detached) ---
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/launch_game.log"
exec >> "$LOG" 2>&1
echo "--- $(date) --- Launch Game sequence started ---"

# 1. Run the lockdown script
sh "$MODDIR/bin/lockdown-on.sh"

# 2. Aggressively clear caches
echo "Trimming caches..."
pm trim-caches 1024G >/dev/null 2>&1
sync; echo 3 > /proc/sys/vm/drop_caches >/dev/null 2>&1

# 3. Start the game prioritizer (detached with setsid)
setsid sh "$MODDIR/bin/game-watch.sh" >/dev/null 2>&1 &

# 4. Launch CODM using setsid to prevent shell termination
echo "Launching CODM..."
setsid monkey -p com.activision.callofduty.shooter -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 &

echo "--- Launch sequence finished ---"
