#!/system/bin/sh
# --- Game Launcher v1.9.1 ---
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/launch_game.log"
exec >> "$LOG" 2>&1
echo "--- $(date) --- Launch Game sequence started ---"

# 1. Run the lockdown script (FolkPatch is now whitelisted)
sh "$MODDIR/bin/lockdown-on.sh"

# 2. Aggressively clear caches
echo "Trimming caches..."
pm trim-caches 1024G >/dev/null 2>&1
sync; echo 3 > /proc/sys/vm/drop_caches >/dev/null 2>&1

# 3. Start the game prioritizer (detached with setsid)
setsid sh "$MODDIR/bin/game-watch.sh" >/dev/null 2>&1 &

# 4. Launch CODM using am start (resolves MainActivity automatically)
echo "Launching CODM..."
setsid am start -n com.activision.callofduty.shooter/com.activision.callofduty.shooter.MainActivity >/dev/null 2>&1 &

echo "--- Launch sequence finished ---"
