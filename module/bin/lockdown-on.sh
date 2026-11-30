#!/system/bin/sh
MODDIR=$(dirname "$(dirname "$0")")
LOG="$MODDIR/lockdown_on.log"; : > "$LOG"
log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG"; }

[ "$(id -u)" != "0" ] && { echo "Need root"; exit 1; }

# 1. Kill background apps
for pkg in $(pm list packages -3 2>/dev/null | cut -d: -f2); do
    case "$pkg" in
        *codm*|*tmgp*|*inputmethod*|*dialer*|*mms*) continue ;;
    esac
    am force-stop "$pkg" 2>/dev/null
done
pm disable-user --user 0 com.coloros.gamespace 2>/dev/null

# 2. CPU Governor (schedutil confirmed)
for cpu in 0 4 7; do
    dir="/sys/devices/system/cpu/cpu$cpu/cpufreq"
    [ -d "$dir" ] && echo schedutil > "$dir/scaling_governor" 2>/dev/null
done

if [ "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)" = "schedutil" ]; then
    for cpu in 0 4 7; do
        dir="/sys/devices/system/cpu/cpu$cpu/cpufreq/schedutil"
        [ -d "$dir" ] && {
            echo 500  > "$dir/up_rate_limit_us"
            echo 2000 > "$dir/down_rate_limit_us"
            echo 85   > "$dir/hispeed_load"
        }
    done
fi

# 3. GPU
GPU="/sys/class/kgsl/kgsl-3d0"
if [ -d "$GPU" ]; then
    echo performance > "$GPU/devfreq/governor" 2>/dev/null
    if [ "${PHASE:-A}" = "B" ]; then
        echo 0 > "$GPU/min_pwrlevel" 2>/dev/null
        echo 0 > "$GPU/max_pwrlevel" 2>/dev/null
    fi
fi

# 4. UI & Debug
settings put global window_animation_scale 0
settings put global transition_animation_scale 0
settings put global animator_duration_scale 0
[ -e /proc/sys/kernel/printk ] && echo 0 > /proc/sys/kernel/printk 2>/dev/null

# 5. I/O
for blk in /sys/block/sd* /sys/block/mmcblk*; do
    [ -e "$blk/queue/scheduler" ] || continue
    avail=$(cat "$blk/queue/scheduler" 2>/dev/null)
    case "$avail" in *none*) echo none > "$blk/queue/scheduler" ;; *deadline*) echo deadline > "$blk/queue/scheduler" ;; esac
    echo 128 > "$blk/queue/read_ahead_kb"
done

# 6. Network
if [ -e /proc/sys/net/ipv4/tcp_available_congestion_control ]; then
    avail=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)
    case "$avail" in *bbr*) echo bbr > /proc/sys/net/ipv4/tcp_congestion_control ;; *cubic*) echo cubic > /proc/sys/net/ipv4/tcp_congestion_control ;; esac
fi
echo 1 > /proc/sys/net/ipv4/tcp_low_latency

# 7. RAM (6GB aggressive)
sync; echo 3 > /proc/sys/vm/drop_caches
if [ -e /sys/module/lowmemorykiller/parameters/minfree ]; then
    echo "18432,23040,27648,32256,55296,80640" > /sys/module/lowmemorykiller/parameters/minfree
fi

# 8. Phase B Thermal (sdm-skin-therm-usr / quiet-therm-usr)
if [ "${PHASE:-A}" = "B" ]; then
    for tz_name in sdm-skin-therm-usr quiet-therm-usr; do
        tz_path=$(grep -l "$tz_name" /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | xargs dirname 2>/dev/null)
        [ -n "$tz_path" ] || continue
        orig=$(cat "$tz_path/trip_point_0_temp" 2>/dev/null)
        [ -n "$orig" ] && [ "$orig" -gt 0 ] 2>/dev/null && \
            echo $((orig + 8000)) > "$tz_path/trip_point_0_temp" 2>/dev/null
    done
fi
echo "Done"
