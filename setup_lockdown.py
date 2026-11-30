import os
import stat
import subprocess
import textwrap

def write_file(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True) if os.path.dirname(path) else None
    with open(path, "w", newline="\n") as f:
        f.write(textwrap.dedent(content).lstrip())
    print(f"Created: {path}")

def make_executable(path):
    st = os.stat(path)
    os.chmod(path, st.st_mode | stat.S_IEXEC)

def main():
    print("=== Initializing Game Lockdown Project ===")

    # 1. GitHub Actions Workflow
    workflow = """
    name: Build and Release Flattened Zip
    on:
      push:
        branches: [ main ]
      workflow_dispatch:

    permissions:
      contents: write

    jobs:
      build:
        runs-on: ubuntu-latest
        steps:
          - name: Checkout Code
            uses: actions/checkout@v4

          - name: Build Flattened Zip
            run: |
              cd module
              # Flattened zip means module.prop is at the root of the zip
              zip -r ../game-lockdown.zip . -x "*.git*"

          - name: Create Release
            uses: softprops/action-gh-release@v1
            with:
              tag_name: build-${{ github.run_number }}
              name: Release build-${{ github.run_number }}
              files: game-lockdown.zip
              draft: false
              prerelease: false
            env:
              GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
    """
    write_file(".github/workflows/build.yml", workflow)

    # 2. Module Configuration
    module_prop = """
    id=game-lockdown
    name=Game Lockdown Mode
    version=v1.0
    versionCode=1
    author=You
    description=Toggleable competitive gaming lockdown for CODM on Realme 7 Pro.
    """
    write_file("module/module.prop", module_prop)

    # 3. post-fs-data.sh (Backup)
    post_fs = r"""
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
    """
    write_file("module/post-fs-data.sh", post_fs)
    make_executable("module/post-fs-data.sh")

    # 4. lockdown-on.sh
    on_script = r"""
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
    """
    write_file("module/bin/lockdown-on.sh", on_script)
    make_executable("module/bin/lockdown-on.sh")

    # 5. lockdown-off.sh
    off_script = r"""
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
    """
    write_file("module/bin/lockdown-off.sh", off_script)
    make_executable("module/bin/lockdown-off.sh")

    # 6. WebUI (index.html)
    html = """
    <!DOCTYPE html>
    <html>
    <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
            body { background: #121212; color: #eee; font-family: sans-serif; padding: 20px; text-align: center; }
            button { width: 100%; padding: 15px; margin: 10px 0; border: none; border-radius: 8px; font-size: 1.1em; font-weight: bold; }
            .on { background: #2e7d32; color: white; }
            .off { background: #c62828; color: white; }
            .phaseB { background: #ef6c00; color: white; }
            #status { padding: 15px; background: #222; border-radius: 8px; margin-bottom: 20px; font-family: monospace; }
        </style>
    </head>
    <body>
        <h2>Game Lockdown</h2>
        <div id="status">Ready</div>
        <button class="on" onclick="run('lockdown-on.sh', 'A')">Enable Phase A (Safe)</button>
        <button class="phaseB" onclick="run('lockdown-on.sh', 'B')">Enable Phase B (Thermal)</button>
        <button class="off" onclick="run('lockdown-off.sh', '')">Restore / Off</button>

        <script>
            function run(script, phase) {
                document.getElementById('status').innerText = "Executing...";
                let cmd = phase === 'B' ? `PHASE=B sh /data/adb/modules/game-lockdown/bin/${script}` : `sh /data/adb/modules/game-lockdown/bin/${script}`;
                // Standard KernelSU/APatch/FolkPatch WebUI exec
                if (typeof ksu !== 'undefined') {
                    ksu.exec(cmd, "{}", (errno, stdout, stderr) => {
                        document.getElementById('status').innerText = stdout || stderr || "Done";
                    });
                } else {
                    document.getElementById('status').innerText = "WebUI bridge not found. Use Termux.";
                }
            }
        </script>
    </body>
    </html>
    """
    write_file("module/webroot/index.html", html)

    print("\n=== Initializing Git Repository ===")
    try:
        subprocess.run(["git", "init"], check=True)
        subprocess.run(["git", "add", "."], check=True)
        subprocess.run(["git", "commit", "-m", "Initial release of Game Lockdown"], check=True)
        subprocess.run(["git", "branch", "-M", "main"], check=True)
        print("\nSUCCESS: Project created and committed to local Git.")
        print("Next steps:")
        print("1. Create a repo on GitHub.")
        print("2. Run: git remote add origin <your-github-repo-url>")
        print("3. Run: git push -u origin main")
    except Exception as e:
        print(f"Git error: {e}. You may need to configure git (user.name, user.email) or install git in Termux.")

if __name__ == "__main__":
    main()
