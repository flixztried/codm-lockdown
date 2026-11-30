#!/system/bin/sh
MODDIR=${0%/*}
BACKUP_DIR="$MODDIR/backup/stock-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

backup_node() {
    local path="$1"; local name="$2"
    [ -e "$path" ] && cat "$path" > "$BACKUP_DIR/${name}.stock" 2>/dev/null
}

# CPU Governor
for cpu in 0 4 7; do
    [ -d "/sys/devices/system/cpu/cpu$cpu/cpufreq" ] && \
        backup_node "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor" "cpu${cpu}_gov"
done

# GPU
for gpu in \
    "/sys/class/kgsl/kgsl-3d0/devfreq/governor" \
    "/sys/class/kgsl/kgsl-3d0/min_pwrlevel" \
    "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"; do
    [ -e "$gpu" ] && backup_node "$gpu" "$(echo "$gpu" | tr '/' '_')"
done

# Thermal
for tz in /sys/class/thermal/thermal_zone*; do
    [ -e "$tz/type" ] && echo "$tz $(cat "$tz/type")" >> "$BACKUP_DIR/thermal_zones.list"
done

# I/O
for blk in /sys/block/sd* /sys/block/mmcblk*; do
    [ -e "$blk/queue/scheduler" ] && \
        backup_node "$blk/queue/scheduler" "$(basename "$blk")_sched"
done

# LMKD & VM
backup_node "/sys/module/lowmemorykiller/parameters/minfree" "lmkd_minfree"
backup_node "/proc/sys/vm/swappiness" "vm_swappiness"
