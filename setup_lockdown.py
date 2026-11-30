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
    print("=== Initializing Game Lockdown Project v1.2 ===")

    # 1. GitHub Actions Workflow (same as before, but version bump)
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
              zip -r ../game-lockdown.zip . -x "*.git*"

          - name: Create Release
            uses: softprops/action-gh-release@v1
            with:
              tag_name: v1.2-build-${{ github.run_number }}
              name: Release v1.2 (build ${{ github.run_number }})
              files: game-lockdown.zip
              draft: false
              prerelease: false
            env:
              GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
    """
    write_file(".github/workflows/build.yml", workflow)

    # 2. Module Configuration (v1.2)
    module_prop = """
    id=game-lockdown
    name=Game Lockdown Mode
    version=v1.2
    versionCode=3
    author=You
    description=Ultimate performance lockdown for CODM. Aggressive background control, process prioritization, and verbose WebUI logging.
    """
    write_file("module/module.prop", module_prop)

    # 3. post-fs-data.sh (Backup - Now more comprehensive)
    post_fs = r"""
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
    """
    write_file("module/post-fs-data.sh", post_fs)
    make_executable("module/post-fs-data.sh")

    # 4. lockdown-on.sh (v1.2 - Aggressive)
    on_script = r"""
    #!/system/bin/sh
    # --- Game Lockdown ON v1.2 (Aggressive) ---
    MODDIR=$(dirname "$(dirname "$0")")
    LOG="$MODDIR/lockdown_on.log"
    exec >> "$LOG" 2>&1 # Redirect all output to logfile
    echo "--- $(date) --- Lockdown ON started ---"

    [ "$(id -u)" != "0" ] && { echo "ERROR: Need root"; exit 1; }

    # --- 1. Whitelist & Kill User Apps ---
    echo "Step 1: Killing non-whitelisted user apps..."
    WHITELIST="com.tencent.tmgp.kr.codm|com.android.dialer|com.android.mms|com.sohu.inputmethod.sogou|com.google.android.inputmethod.latin"
    for pkg in $(pm list packages -3 2>/dev/null | cut -d: -f2); do
        if ! echo "$pkg" | grep -qE "$WHITELIST"; then
            am force-stop "$pkg" 2>/dev/null
        fi
    done

    # --- 2. Disable Safe System Bloatware ---
    echo "Step 2: Disabling safe system bloatware..."
    # Only includes packages known to be safe to disable during gaming.
    # Gamespace is excluded as it may not exist, but we try to disable it.
    BLOAT_PACKAGES=(
        "com.coloros.gamespace"
        "com.google.android.apps.tachyon" # Google Duo
        "com.google.android.videos"
        "com.google.android.apps.photos"
        "com.google.android.apps.youtube.music"
        "com.google.android.gm" # Gmail
        "com.google.android.apps.maps"
        "com.google.android.apps.docs"
        "com.google.android.calendar"
        "com.realme.as.photobackup"
        "com.coloros.assistantscreen"
    )
    for pkg in "${BLOAT_PACKAGES[@]}"; do
        pm disable-user --user 0 "$pkg" 2>/dev/null && echo "Disabled $pkg"
    done

    # --- 3. Tune LMKD & VM (for 6GB) ---
    echo "Step 3: Tuning LMKD and VM..."
    if [ -e /sys/module/lowmemorykiller/parameters/minfree ]; then
        # Aggressive minfree (in pages) for 6GB device
        echo "18432,23040,27648,32256,55296,80640" > /sys/module/lowmemorykiller/parameters/minfree
    fi
    echo 60 > /proc/sys/vm/swappiness 2>/dev/null

    # --- 4. CPU & GPU ---
    echo "Step 4: Applying CPU/GPU settings..."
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

    GPU="/sys/class/kgsl/kgsl-3d0"
    [ -d "$GPU" ] && echo performance > "$GPU/devfreq/governor" 2>/dev/null

    # --- 5. UI, Network, I/O ---
    echo "Step 5: Applying UI, Network, I/O tweaks..."
    settings put global window_animation_scale 0
    settings put global transition_animation_scale 0
    settings put global animator_duration_scale 0

    if [ -e /proc/sys/net/ipv4/tcp_available_congestion_control ]; then
        avail=$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)
        case "$avail" in *bbr*) echo bbr > /proc/sys/net/ipv4/tcp_congestion_control ;; *cubic*) echo cubic > /proc/sys/net/ipv4/tcp_congestion_control ;; esac
    fi
    echo 1 > /proc/sys/net/ipv4/tcp_low_latency

    for blk in /sys/block/sd* /sys/block/mmcblk*; do
        [ -e "$blk/queue/scheduler" ] || continue
        avail=$(cat "$blk/queue/scheduler" 2>/dev/null)
        case "$avail" in *none*) echo none > "$blk/queue/scheduler" ;; *deadline*) echo deadline > "$blk/queue/scheduler" ;; esac
        echo 128 > "$blk/queue/read_ahead_kb"
    done

    # --- 6. Prioritize Game (if running) ---
    echo "Step 6: Attempting to prioritize game process..."
    GAME_PKG="com.tencent.tmgp.kr.codm"
    GAME_PID=$(pidof "$GAME_PKG")
    if [ -n "$GAME_PID" ]; then
        renice -n -20 -p "$GAME_PID" 2>/dev/null
        echo -17 > "/proc/$GAME_PID/oom_score_adj" 2>/dev/null
        echo "Prioritized game PID $GAME_PID"
    fi

    # --- 7. Phase B Thermal ---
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
    """
    write_file("module/bin/lockdown-on.sh", on_script)
    make_executable("module/bin/lockdown-on.sh")

    # 5. lockdown-off.sh (Restore from backup)
    off_script = r"""
    #!/system/bin/sh
    MODDIR=$(dirname "$(dirname "$0")")
    B=$(ls -d "$MODDIR"/backup/stock-* 2>/dev/null | tail -1)
    LOG="$MODDIR/lockdown_off.log"
    exec >> "$LOG" 2>&1
    echo "--- $(date) --- Lockdown OFF started ---"

    restore() {
        local stock="$1"; local target="$2"
        [ -f "$stock" ] && [ -e "$target" ] && cat "$stock" > "$target" 2>/dev/null
    }

    # Restore CPU/GPU/I/O/VM
    for cpu in 0 4 7; do restore "$B/cpu${cpu}_gov.stock" "/sys/devices/system/cpu/cpu$cpu/cpufreq/scaling_governor"; done
    restore "$B/_sys_class_kgsl_kgsl-3d0_devfreq_governor.stock" "/sys/class/kgsl/kgsl-3d0/devfreq/governor"
    restore "$B/_sys_class_kgsl_kgsl-3d0_min_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/min_pwrlevel"
    restore "$B/_sys_class_kgsl_kgsl-3d0_max_pwrlevel.stock" "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"
    restore "$B/lmkd_minfree.stock" "/sys/module/lowmemorykiller/parameters/minfree"
    restore "$B/vm_swappiness.stock" "/proc/sys/vm/swappiness"

    # Restore UI
    settings put global window_animation_scale 1
    settings put global transition_animation_scale 1
    settings put global animator_duration_scale 1

    # Re-enable all packages
    BLOAT_PACKAGES=(
        "com.coloros.gamespace" "com.google.android.apps.tachyon" "com.google.android.videos"
        "com.google.android.apps.photos" "com.google.android.apps.youtube.music" "com.google.android.gm"
        "com.google.android.apps.maps" "com.google.android.apps.docs" "com.google.android.calendar"
        "com.realme.as.photobackup" "com.coloros.assistantscreen"
    )
    for pkg in "${BLOAT_PACKAGES[@]}"; do
        pm enable "$pkg" 2>/dev/null
    done

    # Restore thermal trips
    for f in "$B"/*trip*.stock; do
        [ -f "$f" ] || continue
        tz=$(basename "$f" .stock | sed 's/^_sys_class_thermal_//;s/_trip.*//')
        cat "$f" > "/sys/class/thermal/$tz/trip_point_0_temp" 2>/dev/null
    done

    echo "--- Lockdown OFF finished ---"
    """
    write_file("module/bin/lockdown-off.sh", off_script)
    make_executable("module/bin/lockdown-off.sh")

    # 6. WebUI (v1.2 - Robust & Verbose)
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
            #status { padding: 15px; background: #222; border-radius: 8px; margin-bottom: 20px; font-family: monospace; text-align: left; white-space: pre-wrap; word-wrap: break-word; }
        </style>
    </head>
    <body>
        <h2>Game Lockdown v1.2</h2>
        <div id="status">Ready. Awaiting command...</div>
        <button class="on" onclick="run('lockdown-on.sh', 'A')">Enable Phase A (Safe)</button>
        <button class="phaseB" onclick="run('lockdown-on.sh', 'B')">Enable Phase B (Thermal)</button>
        <button class="off" onclick="run('lockdown-off.sh', '')">Restore / Off</button>

        <script>
            const statusDiv = document.getElementById('status');
            function updateStatus(msg) {
                console.log("WebUI Status:", msg);
                statusDiv.innerText = msg;
            }

            function run(script, phase) {
                updateStatus(`Executing ${script}...`);
                let cmd = phase === 'B' ? `PHASE=B sh /data/adb/modules/game-lockdown/bin/${script}` : `sh /data/adb/modules/game-lockdown/bin/${script}`;

                if (typeof ksu !== 'undefined' && typeof ksu.exec === 'function') {
                    try {
                        ksu.exec(cmd, "{}", (errno, stdout, stderr) => {
                            if (errno !== 0) {
                                updateStatus(`ERROR (code ${errno}):\\n${stderr || 'No stderr output.'}`);
                            } else {
                                updateStatus(`SUCCESS:\\n${stdout || 'Script executed.'}`);
                            }
                        });
                    } catch (e) {
                        updateStatus(`EXCEPTION: ${e.message}`);
                    }
                } else if (typeof exec !== 'undefined' && typeof exec === 'function') {
                     try {
                        exec(cmd, (errno, stdout, stderr) => {
                            if (errno !== 0) {
                                updateStatus(`ERROR (code ${errno}):\\n${stderr || 'No stderr output.'}`);
                            } else {
                                updateStatus(`SUCCESS:\\n${stdout || 'Script executed.'}`);
                            }
                        });
                    } catch (e) {
                        updateStatus(`EXCEPTION: ${e.message}`);
                    }
                } else {
                    updateStatus("FATAL: WebUI bridge (ksu.exec or exec) not found.");
                }
            }
        </script>
    </body>
    </html>
    """
    write_file("module/webroot/index.html", html)

    print("\n=== Initializing Git Repository ===")
    try:
        # Check if .git exists, if not, init
        if not os.path.exists(".git"):
            subprocess.run(["git", "init"], check=True)
            subprocess.run(["git", "branch", "-M", "main"], check=True)
        
        subprocess.run(["git", "add", "."], check=True)
        subprocess.run(["git", "commit", "-m", "Initial release v1.2: Aggressive lockdown & robust WebUI"], check=True)
        print("\nSUCCESS: Project v1.2 created and committed to local Git.")
    except Exception as e:
        print(f"Git error: {e}")

if __name__ == "__main__":
    main()
