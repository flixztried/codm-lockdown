#!/system/bin/sh
MODDIR=${0%/*}
BACKUP_DIR="$MODDIR/backup/stock-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

backup_node() {
    local path="$1"; local name="$2"
    [ -e "$path" ] && cat "$path" > "$BACKUP_DIR/${name}.stock" 2>/dev/null
}

for cpu in 0 4 7; do
    [ -d "/sys/devices/system/cpu/cpu$cpu/cpufreq" ] && \
        backup_node "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor" "cpu${cpu}_gov"
done

for gpu in \
    "/sys/class/kgsl/kgsl-3d0/devfreq/governor" \
    "/sys/class/kgsl/kgsl-3d0/min_pwrlevel" \
    "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"; do
    [ -e "$gpu" ] && backup_node "$gpu" "$(echo "$gpu" | tr '/' '_')"
done

for blk in /sys/block/sd* /sys/block/mmcblk*; do
    [ -e "$blk/queue/scheduler" ] && \
        backup_node "$blk/queue/scheduler" "$(basename "$blk")_sched"
done
