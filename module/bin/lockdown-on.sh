#!/system/bin/sh
# --- Game Lockdown ON v1.8.1 (Thermal Conscious, ZRAM Kept) ---
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/lockdown_on.log"
exec >> "$LOG" 2>&1 
echo "--- $(date) --- Lockdown ON started ---"

[ "$(id -u)" != "0" ] && { echo "ERROR: Need root"; exit 1; }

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
    "com.oplus.games" "com.google.android.apps.tachyon" "com.google.android.videos"
    "com.google.android.apps.photos" "com.google.android.apps.youtube.music" "com.google.android.gm" 
    "com.google.android.apps.maps" "com.google.android.apps.docs" "com.google.android.calendar"
    "com.realme.as.photobackup" "com.coloros.assistantscreen"
)
for pkg in "${BLOAT_PACKAGES[@]}"; do
    disable_app "$pkg"
done

# --- 3. Native Cached Apps Freezer ---
put_setting global cached_apps_freezer enabled

# --- 4. Tune LMKD & VM ---
write_node "18432,23040,27648,32256,55296,80640" "/sys/module/lowmemorykiller/parameters/minfree"
write_node "60" "/proc/sys/vm/swappiness"

# --- 5. CPU: Asymmetric Governor (Performance on Big, Schedutil on Little) ---
echo "Applying asymmetric CPU governor..."
# Little cores (cpu0-5): schedutil to save heat
for cpu in 0 1 2 3 4 5; do
    write_node "schedutil" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"
done
# Big cores (cpu6-7): performance to ensure game rendering
for cpu in 6 7; do
    write_node "performance" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"
done

# Tune schedutil for little cores only
for cpu in 0 1 2 3 4 5; do
    dir="/sys/devices/system/cpu/cpu$cpu/cpufreq/schedutil"
    [ -d "$dir" ] && {
        write_node "500"  "$dir/up_rate_limit_us"
        write_node "2000" "$dir/down_rate_limit_us"
        write_node "85"   "$dir/hispeed_load"
    }
done

# --- 6. GPU: Cap frequency slightly to reduce heat (Not max) ---
echo "Capping GPU frequency for thermal headroom..."
GPU="/sys/class/kgsl/kgsl-3d0"
if [ -d "$GPU" ]; then
    write_node "performance" "$GPU/devfreq/governor"
    write_node "1" "$GPU/max_pwrlevel" # 0 is max, 1 is slightly lower
fi

# --- 7. UI & Network ---
put_setting global window_animation_scale 0
put_setting global transition_animation_scale 0
put_setting global animator_duration_scale 0

if [ -e /proc/sys/net/ipv4/tcp_available_congestion_control ]; then
    avail=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)
    case "$avail" in *bbr*) write_node "bbr" "/proc/sys/net/ipv4/tcp_congestion_control" ;; *cubic*) write_node "cubic" "/proc/sys/net/ipv4/tcp_congestion_control" ;; esac
fi
write_node "1" "/proc/sys/net/ipv4/tcp_low_latency"

# --- 8. Phase B Thermal ---
if [ "${PHASE:-A}" = "B" ]; then
    echo "Phase B: Raising thermal trips (High Heat Risk)..."
    for tz_name in sdm-skin-therm-usr quiet-therm-usr; do
        tz_path=$(grep -l "$tz_name" /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | xargs dirname 2>/dev/null)
        [ -n "$tz_path" ] || continue
        orig=$(cat "$tz_path/trip_point_0_temp" 2>/dev/null)
        [ -n "$orig" ] && [ "$orig" -gt 0 ] 2>/dev/null && \
            write_node "$((orig + 8000))" "$tz_path/trip_point_0_temp"
    done
fi

echo "--- Lockdown ON finished ---"
