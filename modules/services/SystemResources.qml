pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals
pragma ComponentBehavior: Bound

/**
 * System resource monitoring service
 * Optimized to be lightweight and avoid waking up dGPUs.
 * Samples /proc, hwmon, df, nvidia-smi and DRM sysfs with one script.
 */
Singleton {
    id: root

    // CPU metrics
    property real cpuUsage: 0.0
    property string cpuModel: ""
    property int cpuTemp: -1

    // RAM metrics
    property real ramUsage: 0.0
    property real ramTotal: 0
    property real ramUsed: 0
    property real ramAvailable: 0

    // GPU metrics
    property var gpuUsages: []
    property var gpuVendors: []
    property var gpuNames: []
    property int gpuCount: 0
    property bool gpuDetected: false
    property var gpuTemps: []

    // Legacy single GPU properties
    property real gpuUsage: gpuUsages.length > 0 ? gpuUsages[0] : 0.0
    property string gpuVendor: gpuVendors.length > 0 ? gpuVendors[0] : "unknown"
    property int gpuTemp: gpuTemps.length > 0 ? gpuTemps[0] : -1

    // Disk metrics
    property var diskUsage: ({})
    property var diskTypes: ({})
    property var validDisks: []

    // History data
    property var cpuHistory: []
    property var ramHistory: []
    property var gpuHistories: []
    property var cpuTempHistory: []
    property var gpuTempHistories: []
    property int maxHistoryPoints: 50
    property int totalDataPoints: 0

    // Update interval
    property int updateInterval: 2000


    // Subscription only lives while the dashboard Metrics tab is open,
    // preserving the original resource-saving behaviour (no dGPU polling).
    // Bar gauges (ResourceIndicator) currently shown; they keep sampling on.
    property int barConsumers: 0
    // Hack mode samples less often, unless the Metrics tab is open.
    readonly property bool metricsOpen: GlobalStates.dashboardOpen && GlobalStates.dashboardCurrentTab === 2
    readonly property bool slowSampling: Config.hackMode && !root.metricsOpen
    readonly property bool monitoringActive: (root.metricsOpen || root.barConsumers > 0) && root.validDisks.length > 0

    onMonitoringActiveChanged: {
        if (monitoringActive) activateMonitor();
        else deactivateMonitor();
    }

    onValidDisksChanged: {
        if (monitoringActive) {
            deactivateMonitor();
            Qt.callLater(() => activateMonitor());
        }
    }

    onUpdateIntervalChanged: if (monitoringActive) x11Timer.restart()

    Component.onCompleted: {
        validateDisks();
        if (monitoringActive) activateMonitor();
    }

    function activateMonitor() {
        x11Timer.restart();
        x11Sample();
    }

    function deactivateMonitor() {
        x11Timer.stop();
    }

    // ---- sampling: /proc, df, hwmon, nvidia-smi and DRM sysfs ----

    property real x11PrevTotal: 0
    property real x11PrevIdle: 0

    Timer {
        id: x11Timer
        interval: Math.max(root.slowSampling ? 5000 : 500, root.updateInterval)
        repeat: true
        onTriggered: root.x11Sample()
    }

    // Prints: CPU <total> <idle> / MEM <totalKb> <availKb> / TEMP <c> /
    // DISK<TAB><mount><TAB><usedPercent> /
    // GPU<TAB><vendor><TAB><name><TAB><usage%><TAB><temp or -1>, one line
    // each. NVIDIA through nvidia-smi, skipped while the card is powered
    // down (asking would wake it); AMD from the DRM sysfs files; Intel
    // exposes no usage there.
    readonly property string x11Script: `
read -r _ u n s i w q sq st _ < /proc/stat
echo "CPU $((u+n+s+i+w+q+sq+st)) $((i+w))"
awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print "MEM", t, a}' /proc/meminfo
for h in /sys/class/hwmon/hwmon*; do
    case "$(cat "$h/name" 2>/dev/null)" in
    coretemp|k10temp|zenpower|cpu_thermal|x86_pkg_temp|amd_energy)
        for f in "$h"/temp*_input; do
            v=$(cat "$f" 2>/dev/null) || continue
            if [ "$v" -gt 10000 ] && [ "$v" -lt 120000 ]; then echo "TEMP $((v / 1000))"; break 2; fi
        done ;;
    esac
done
for d in "$@"; do
    df -P "$d" 2>/dev/null | awk -v d="$d" 'NR==2 && $2 > 0 {printf "DISK\\t%s\\t%.2f\\n", d, ($2 - $4) * 100 / $2}'
done
for g in /proc/driver/nvidia/gpus/*; do
    [ -d "$g" ] || continue
    pci=\${g##*/}
    name=$(sed -n 's/^Model:[[:space:]]*//p' "$g/information" 2>/dev/null)
    u=0; t=-1
    if [ "$(cat "/sys/bus/pci/devices/$pci/power/runtime_status" 2>/dev/null || echo active)" = active ] && command -v nvidia-smi >/dev/null; then
        r=$(nvidia-smi -i "$pci" --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null)
        u=$(echo "$r" | cut -d, -f1 | tr -d ' '); t=$(echo "$r" | cut -d, -f2 | tr -d ' ')
    fi
    printf "GPU\\tnvidia\\t%s\\t%s\\t%s\\n" "\${name:-NVIDIA GPU}" "\${u:-0}" "\${t:--1}"
done
for c in /sys/class/drm/card[0-9]*; do
    case "\${c##*/}" in *-*) continue ;; esac
    n=\${c##*/card}
    case "$(cat "$c/device/vendor" 2>/dev/null)" in
    0x1002)
        u=$(cat "$c/device/gpu_busy_percent" 2>/dev/null || echo 0); t=-1
        for f in "$c"/device/hwmon/hwmon*/temp1_input; do [ -f "$f" ] && t=$(( $(cat "$f") / 1000 )); break; done
        printf "GPU\\tamd\\tAMD GPU %s\\t%s\\t%s\\n" "$n" "$u" "$t" ;;
    0x8086)
        printf "GPU\\tintel\\tIntel GPU %s\\t0\\t-1\\n" "$n" ;;
    esac
done`

    Process {
        id: x11Proc
        stdout: StdioCollector {
            onStreamFinished: root.x11Apply(this.text)
        }
    }

    function x11Sample() {
        if (x11Proc.running) return;
        x11Proc.command = ["sh", "-c", root.x11Script, "sh"].concat(root.validDisks);
        x11Proc.running = true;
    }

    function x11Apply(text) {
        let cpuTemp = -1;
        const disks = {};
        const gpus = [];
        for (const line of text.split("\n")) {
            if (line.startsWith("DISK\t")) {
                const f = line.split("\t");
                disks[f[1]] = parseFloat(f[2]) || 0;
                continue;
            }
            if (line.startsWith("GPU\t")) {
                const f = line.split("\t");
                gpus.push({vendor: f[1], name: f[2], usage: parseFloat(f[3]) || 0, temp: parseInt(f[4])});
                continue;
            }
            const f = line.trim().split(/\s+/);
            if (f[0] === "CPU") {
                const total = parseFloat(f[1]), idle = parseFloat(f[2]);
                const dt = total - root.x11PrevTotal, di = idle - root.x11PrevIdle;
                if (root.x11PrevTotal > 0 && dt > 0)
                    root.cpuUsage = (dt - di) * 100 / dt;
                root.x11PrevTotal = total;
                root.x11PrevIdle = idle;
            } else if (f[0] === "MEM") {
                const total = parseFloat(f[1]) || 0, avail = parseFloat(f[2]) || 0;
                root.ramTotal = total;
                root.ramAvailable = avail;
                root.ramUsed = total - avail;
                root.ramUsage = total > 0 ? (total - avail) * 100 / total : 0;
            } else if (f[0] === "TEMP") {
                cpuTemp = parseInt(f[1]);
            }
        }
        root.cpuTemp = cpuTemp;
        root.diskUsage = disks;
        root.x11ApplyGpus(gpus);
        root.updateHistory();
    }

    function x11ApplyGpus(gpus) {
        const names = gpus.map(g => g.name);
        if (JSON.stringify(names) !== JSON.stringify(root.gpuNames)) {
            root.gpuNames = names;
            root.gpuVendors = gpus.map(g => g.vendor);
            root.gpuCount = gpus.length;
            root.gpuDetected = gpus.length > 0;
        }
        root.gpuUsages = gpus.map(g => g.usage);
        root.gpuTemps = gpus.map(g => Number.isFinite(g.temp) ? g.temp : -1);
    }

    FileView {
        id: x11CpuInfo
        path: "/proc/cpuinfo"
        blockLoading: true
        onLoaded: {
            const m = x11CpuInfo.text().match(/^model name\s*:\s*(.+)$/m);
            if (m) root.cpuModel = m[1].trim();
        }
    }

    function validateDisks() {
        const configuredDisks = Config.system.disks || ["/"];
        let newValidDisks = [];
        for (let i = 0; i < configuredDisks.length; i++) {
            const disk = configuredDisks[i];
            if (disk && typeof disk === 'string' && disk.trim() !== '') {
                newValidDisks.push(disk.trim());
            }
        }
        if (newValidDisks.length === 0) newValidDisks = ["/"];
        validDisks = newValidDisks;
    }

    function updateHistory() {
        totalDataPoints++;

        // Helper to update history arrays
        const pushHistory = (arr, val) => {
            let next = arr.slice();
            next.push(val);
            if (next.length > maxHistoryPoints) next.shift();
            return next;
        };

        cpuHistory = pushHistory(cpuHistory, cpuUsage / 100);
        cpuTempHistory = pushHistory(cpuTempHistory, cpuTemp);
        ramHistory = pushHistory(ramHistory, ramUsage / 100);

        if (gpuDetected && gpuCount > 0) {
            let newGpuHistories = gpuHistories.slice();
            let newGpuTempHistories = gpuTempHistories.slice();

            while (newGpuHistories.length < gpuCount) newGpuHistories.push([]);
            while (newGpuTempHistories.length < gpuCount) newGpuTempHistories.push([]);

            for (let i = 0; i < gpuCount; i++) {
                newGpuHistories[i] = pushHistory(newGpuHistories[i], (gpuUsages[i] || 0) / 100);
                newGpuTempHistories[i] = pushHistory(newGpuTempHistories[i], (gpuTemps[i] ?? -1));
            }

            gpuHistories = newGpuHistories;
            gpuTempHistories = newGpuTempHistories;
        }
    }
}
