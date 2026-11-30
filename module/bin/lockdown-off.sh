#!/system/bin/sh
MODDIR=$(dirname "$(dirname "$0")")
B=$(ls -d "$MODDIR"/backup/stock-* 2>/dev/null | tail -1)
LOG="$MODDIR/lockdown_off.log"
exec >> "$LOG" 2>&1
echo "--- $(date) --- Lockdown OFF started ---"
pkill -f game-watch.sh 2>/dev/null

restore() {
    local stock="$1"; local target="$2"
    [ -f "$stock" ] && [ -w "$target" ] && cat "$stock" > "$target" 2>/dev/null
}

for cpu in 0 4 7; do restore "$B/cpu${cpu}_gov.stock" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"; done
restore "$B/_sys_class_kgsl_kgsl-3d0_devfreq_governor.stock" "/sys/class/kgsl/kgsl-3d0/devfreq/governor"
restore "$B/_sys_class_kgsl_kgsl-3d0_min_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/min_pwrlevel"
restore "$B/_sys_class_kgsl_kgsl-3d0_max_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"
restore "$B/lmkd_minfree.stock" "/sys/module/lowmemorykiller/parameters/minfree"
restore "$B/vm_swappiness.stock" "/proc/sys/vm/swappiness"

settings put global window_animation_scale 1 >/dev/null 2>&1
settings put global transition_animation_scale 1 >/dev/null 2>&1
settings put global animator_duration_scale 1 >/dev/null 2>&1

BLOAT_PACKAGES=(
    "com.oplus.games"
    "com.google.android.apps.tachyon" "com.google.android.videos"
    "com.google.android.apps.photos" "com.google.android.apps.youtube.music" "com.google.android.gm"
    "com.google.android.apps.maps" "com.google.android.apps.docs" "com.google.android.calendar"
    "com.realme.as.photobackup" "com.coloros.assistantscreen"
)
for pkg in "${BLOAT_PACKAGES[@]}"; do
    pm enable "$pkg" >/dev/null 2>&1
    sleep 0.3
done

for f in "$B"/*trip*.stock; do
    [ -f "$f" ] || continue
    tz=$(basename "$f" .stock | sed 's/^_sys_class_thermal_//;s/_trip.*//')
    cat "$f" > "/sys/class/thermal/$tz/trip_point_0_temp" 2>/dev/null
done

echo "--- Lockdown OFF finished ---"
