#!/system/bin/sh
# --- Game Lockdown ON v1.5 ---
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/lockdown_on.log"
exec >> "$LOG" 2>&1 
echo "--- $(date) --- Lockdown ON started ---"

[ "$(id -u)" != "0" ] && { echo "ERROR: Need root"; exit 1; }

# --- 1. Whitelist & Kill User Apps ---
echo "Step 1: Killing non-whitelisted user apps..."
WHITELIST="com.activision.callofduty.shooter|com.android.dialer|com.android.mms|com.sohu.inputmethod.sogou|com.google.android.inputmethod.latin"
for pkg in $(pm list packages -3 2>/dev/null | cut -d: -f2); do
    if ! echo "$pkg" | grep -qE "$WHITELIST"; then
        am force-stop "$pkg" >/dev/null 2>&1
        sleep 0.1 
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
    pm disable-user --user 0 "$pkg" >/dev/null 2>&1 && echo "Disabled $pkg"
    sleep 0.3 # Longer delay to avoid binder failures
done

# --- 3. Tune LMKD & VM (for 6GB) ---
echo "Step 3: Tuning LMKD and VM..."
[ -w /sys/module/lowmemorykiller/parameters/minfree ] && \
    echo "18432,23040,27648,32256,55296,80640" > /sys/module/lowmemorykiller/parameters/minfree 2>/dev/null
[ -w /proc/sys/vm/swappiness ] && echo 60 > /proc/sys/vm/swappiness 2>/dev/null

# --- 4. CPU & GPU ---
echo "Step 4: Applying CPU/GPU settings..."
for cpu in 0 4 7; do
    dir="/sys/devices/system/cpu/cpu$cpu/cpufreq"
    [ -w "$dir/scaling_governor" ] && echo schedutil > "$dir/scaling_governor" 2>/dev/null
done

if [ "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)" = "schedutil" ]; then
    for cpu in 0 4 7; do
        dir="/sys/devices/system/cpu/cpu$cpu/cpufreq/schedutil"
        [ -d "$dir" ] && {
            [ -w "$dir/up_rate_limit_us" ] && echo 500  > "$dir/up_rate_limit_us"
            [ -w "$dir/down_rate_limit_us" ] && echo 2000 > "$dir/down_rate_limit_us"
            [ -w "$dir/hispeed_load" ] && echo 85   > "$dir/hispeed_load"
        }
    done
fi

GPU="/sys/class/kgsl/kgsl-3d0"
[ -w "$GPU/devfreq/governor" ] && echo performance > "$GPU/devfreq/governor" 2>/dev/null

# --- 5. UI, Network, I/O ---
echo "Step 5: Applying UI, Network, I/O tweaks..."
settings put global window_animation_scale 0 >/dev/null 2>&1
settings put global transition_animation_scale 0 >/dev/null 2>&1
settings put global animator_duration_scale 0 >/dev/null 2>&1

if [ -e /proc/sys/net/ipv4/tcp_available_congestion_control ]; then
    avail=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)
    case "$avail" in *bbr*) echo bbr > /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null ;; *cubic*) echo cubic > /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null ;; esac
fi
[ -w /proc/sys/net/ipv4/tcp_low_latency ] && echo 1 > /proc/sys/net/ipv4/tcp_low_latency 2>/dev/null

for blk in /sys/block/sd* /sys/block/mmcblk*; do
    [ -w "$blk/queue/scheduler" ] || continue
    avail=$(cat "$blk/queue/scheduler" 2>/dev/null)
    case "$avail" in *none*) echo none > "$blk/queue/scheduler" 2>/dev/null ;; *deadline*) echo deadline > "$blk/queue/scheduler" 2>/dev/null ;; esac
    # Only write read_ahead_kb if the file is explicitly writable by us
    [ -w "$blk/queue/read_ahead_kb" ] && echo 128 > "$blk/queue/read_ahead_kb" 2>/dev/null
done

# --- 6. Phase B Thermal ---
if [ "${PHASE:-A}" = "B" ]; then
    echo "Phase B: Raising thermal trips..."
    for tz_name in sdm-skin-therm-usr quiet-therm-usr; do
        tz_path=$(grep -l "$tz_name" /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | xargs dirname 2>/dev/null)
        [ -n "$tz_path" ] || continue
        orig=$(cat "$tz_path/trip_point_0_temp" 2>/dev/null)
        [ -n "$orig" ] && [ "$orig" -gt 0 ] 2>/dev/null && \
            echo $((orig + 8000)) > "$tz_path/trip_point_0_temp" 2>/dev/null
    done
fi

echo "--- Lockdown ON finished ---"
