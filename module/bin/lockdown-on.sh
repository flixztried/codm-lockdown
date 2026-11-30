#!/system/bin/sh
# --- Game Lockdown ON v1.6 ---
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/lockdown_on.log"
exec >> "$LOG" 2>&1 
echo "--- $(date) --- Lockdown ON started ---"

[ "$(id -u)" != "0" ] && { echo "ERROR: Need root"; exit 1; }

# Source the safe functions
. /data/adb/modules/game-lockdown/bin/safe.sh

# --- 1. Kill User Apps ---
echo "Step 1: Killing non-whitelisted user apps..."
WHITELIST="com.activision.callofduty.shooter|com.android.dialer|com.android.mms|com.sohu.inputmethod.sogou|com.google.android.inputmethod.latin"
for pkg in $(pm list packages -3 2>/dev/null | cut -d: -f2); do
    if ! echo "$pkg" | grep -qE "$WHITELIST"; then
        stop_app "$pkg"
    fi
done

# --- 2. Disable Safe System Bloatware ---
echo "Step 2: Disabling safe system bloatware..."
BLOAT_PACKAGES=(
    "com.oplus.games"
    "com.google.android.apps.tachyon" 
    "com.google.android.videos"
    "com.google.android.apps.photos"
    "com.google.android.apps.youtube.music"
    "com.google.android.gm" 
    "com.google.android.apps.maps"
    "com.google.android.apps.docs"
    "com.google.android.calendar"
    "com.realme.as.photobackup"
    "com.coloros.assistantscreen"
)
for pkg in "${BLOAT_PACKAGES[@]}"; do
    disable_app "$pkg"
done

# --- 3. Native Android 12 Cached Apps Freezer ---
echo "Step 3: Enabling Native Cached Apps Freezer..."
# This uses Android's native freezer instead of dangerous cgroup hacks
put_setting global cached_apps_freezer enabled

# --- 4. Tune LMKD & VM ---
echo "Step 4: Tuning LMKD and VM..."
write_node "18432,23040,27648,32256,55296,80640" "/sys/module/lowmemorykiller/parameters/minfree"
write_node "60" "/proc/sys/vm/swappiness"

# --- 5. CPU & GPU ---
echo "Step 5: Applying CPU/GPU settings..."
for cpu in 0 4 7; do
    write_node "schedutil" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"
done

if [ "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)" = "schedutil" ]; then
    for cpu in 0 4 7; do
        dir="/sys/devices/system/cpu/cpu$cpu/cpufreq/schedutil"
        [ -d "$dir" ] && {
            write_node "500"  "$dir/up_rate_limit_us"
            write_node "2000" "$dir/down_rate_limit_us"
            write_node "85"   "$dir/hispeed_load"
        }
    done
fi

write_node "performance" "/sys/class/kgsl/kgsl-3d0/devfreq/governor"

# --- 6. UI & Network (No I/O tweaks) ---
echo "Step 6: Applying UI and Network tweaks..."
put_setting global window_animation_scale 0
put_setting global transition_animation_scale 0
put_setting global animator_duration_scale 0

if [ -e /proc/sys/net/ipv4/tcp_available_congestion_control ]; then
    avail=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)
    case "$avail" in *bbr*) write_node "bbr" "/proc/sys/net/ipv4/tcp_congestion_control" ;; *cubic*) write_node "cubic" "/proc/sys/net/ipv4/tcp_congestion_control" ;; esac
fi
write_node "1" "/proc/sys/net/ipv4/tcp_low_latency"

# --- 7. Phase B Thermal ---
if [ "${PHASE:-A}" = "B" ]; then
    echo "Phase B: Raising thermal trips..."
    for tz_name in sdm-skin-therm-usr quiet-therm-usr; do
        tz_path=$(grep -l "$tz_name" /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | xargs dirname 2>/dev/null)
        [ -n "$tz_path" ] || continue
        orig=$(cat "$tz_path/trip_point_0_temp" 2>/dev/null)
        [ -n "$orig" ] && [ "$orig" -gt 0 ] 2>/dev/null && \
            write_node "$((orig + 8000))" "$tz_path/trip_point_0_temp"
    done
fi

echo "--- Lockdown ON finished ---"
