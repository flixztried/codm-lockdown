#!/system/bin/sh
MODDIR=$(dirname "$(dirname "$0")")
B=$(ls -d "$MODDIR"/backup/stock-* 2>/dev/null | tail -1)

restore() {
    local stock="$1"; local target="$2"
    [ -f "$stock" ] && [ -e "$target" ] && cat "$stock" > "$target" 2>/dev/null
}

for cpu in 0 4 7; do
    restore "$B/cpu${cpu}_gov.stock" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"
done

restore "$B/_sys_class_kgsl_kgsl-3d0_devfreq_governor.stock" "/sys/class/kgsl/kgsl-3d0/devfreq/governor"
restore "$B/_sys_class_kgsl_kgsl-3d0_min_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/min_pwrlevel"
restore "$B/_sys_class_kgsl_kgsl-3d0_max_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"

settings put global window_animation_scale 1
settings put global transition_animation_scale 1
settings put global animator_duration_scale 1
pm enable com.coloros.gamespace 2>/dev/null
[ -e /proc/sys/kernel/printk ] && echo 4 > /proc/sys/kernel/printk 2>/dev/null
echo "Restored"
