pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Simple polled resource usage service with RAM, Swap, CPU, Disk and GPU usage.
 */
Singleton {
    id: root
    property real memoryTotal: 1
    property real memoryFree: 0
    property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
    property real swapFree: 0
    property real swapUsed: swapTotal - swapFree
    property real swapUsedPercentage: swapTotal > 0 ? (swapUsed / swapTotal) : 0
    property real cpuUsage: 0
    property var previousCpuStats

    property string maxAvailableMemoryString: kbToGbString(ResourceUsage.memoryTotal)
    property string maxAvailableSwapString: kbToGbString(ResourceUsage.swapTotal)
    property string maxAvailableCpuString: "--"

    readonly property int historyLength: Config?.options.resources.historyLength ?? 60
    property list<real> cpuUsageHistory: []
    property list<real> memoryUsageHistory: []
    property list<real> swapUsageHistory: []

    property real cpuTemp: 0

    property int diskTick: 0
    property int consumers: 0
    property real diskTotal: 1
    property real diskUsed: 0
    property real diskFree: 0
    property real diskUsedPercentage: diskTotal > 0 ? diskUsed / diskTotal : 0
    property list<real> diskUsageHistory: []
    property var gpuUsageHistories: ({})   // gpu key -> list of usage (0-1)
    property list<real> netDownHistory: []   // bytes/s
    property string maxAvailableDiskString: kbToGbString(diskTotal)

    property string thermalPath: ""

    // network, all interfaces but loopback (bytes per second)
    property real netDown: 0
    property real netUp: 0
    property var previousNet: null

    Process {
        id: findThermalPathProc
        running: true
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do [ -d \"$h\" ] || continue; for l in \"$h\"/temp*_label; do [ -f \"$l\" ] || continue; if grep -qE 'Package id 0|Tctl|Tdie' \"$l\" 2>/dev/null; then inp=\"${l%_label}_input\"; [ -f \"$inp\" ] && echo \"$inp\" && exit 0; fi; done; done; for z in /sys/class/thermal/thermal_zone*; do [ -d \"$z\" ] || continue; type=$(cat \"$z/type\" 2>/dev/null); case \"$type\" in x86_pkg_temp|cpu*|TCPU) [ -f \"$z/temp\" ] && echo \"$z/temp\" && exit 0;; esac; done; for t in /sys/class/hwmon/hwmon*/temp1_input /sys/class/thermal/thermal_zone0/temp; do [ -f \"$t\" ] && echo \"$t\" && exit 0; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const foundPath = text.trim();
                if (foundPath.length > 0) {
                    root.thermalPath = foundPath;
                    fileTemp.reload();
                }
            }
        }
    }

    FileView {
        id: fileTemp
        path: root.thermalPath
        printErrors: false
        onLoaded: {
            const raw = parseFloat(fileTemp.text().trim());
            if (!isNaN(raw) && raw > 0) {
                root.cpuTemp = raw > 200 ? Math.round(raw / 100) / 10 : raw;
            }
        }
    }

    Process {
        id: tempProcFallback
        command: ["bash", "-c", "sensors 2>/dev/null | grep -E 'Package id 0|Tctl|Tdie' | grep -oP '\\+\\K[0-9.]+(?=°C)' | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = parseFloat(text.trim());
                if (!isNaN(parsed) && parsed > 0) {
                    root.cpuTemp = parsed;
                }
            }
        }
    }

    Process {
        id: diskProc
        command: ["df", "-k", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length >= 2) {
                    const parts = lines[1].trim().split(/\s+/).map(Number);
                    if (parts.length >= 4) {
                        root.diskTotal = parts[1];
                        root.diskUsed  = parts[2];
                        root.diskFree  = parts[3];
                    }
                }
            }
        }
    }

    // GPUs, discrete (NVIDIA) first: [{ key, name, short, icon, usage (0-1), temp (°C), vramUsed, vramTotal (KB) }]
    readonly property var gpus: [...nvidiaGpus, ...amdGpus]
    property var nvidiaGpus: []
    property var amdGpus: []
    property var amdDevices: []   // [{ key, name, short, files: [busy, vram used, vram total, temp] }]

    Process {
        id: findGpusProc
        running: true
        command: ["sh", "-c", "for d in /sys/class/drm/card*; do case ${d##*/} in *-*) continue;; esac; v=$d/device; [ -r $v/gpu_busy_percent ] || continue; t=$(ls $v/hwmon/hwmon*/temp1_input 2>/dev/null | head -n1); printf 'amd\t%s\t%s\t%s\n' ${d##*/} $v ${t:-none}; done; command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu=index,name --format=csv,noheader 2>/dev/null | sed 's/^/nvidia\t/; s/, /\t/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const amd = [], nv = [];
                for (const line of text.trim().split("\n")) {
                    const f = line.split("\t");
                    if (f[0] === "amd" && f.length === 4)
                        amd.push({ key: "amd-" + f[1], name: "Radeon", short: "AMD", icon: "developer_board",
                            files: ["gpu_busy_percent", "mem_info_vram_used", "mem_info_vram_total"].map(n => `${f[2]}/${n}`).concat([f[3]]) });
                    else if (f[0] === "nvidia" && f.length === 3)
                        nv.push({ key: "nvidia-" + f[1], name: f[2].replace(/^NVIDIA (GeForce )?/, "").replace(/ Laptop GPU$/, ""), short: "NV", icon: "videogame_asset", usage: 0, temp: 0, vramUsed: 0, vramTotal: 0 });
                }
                root.amdDevices = amd;
                root.amdGpus = amd.map(d => ({ key: d.key, name: d.name, short: d.short, icon: d.icon, usage: 0, temp: 0, vramUsed: 0, vramTotal: 0 }));
                root.nvidiaGpus = nv;
            }
        }
    }

    Process {
        id: amdProc
        command: ["sh", "-c", "for f; do cat \"$f\" 2>/dev/null || echo 0; done", "sh", ...root.amdDevices.reduce((a, d) => a.concat(d.files), [])]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split("\n").map(Number);
                if (v.length < root.amdDevices.length * 4) return;
                root.amdGpus = root.amdDevices.map((d, i) => ({ key: d.key, name: d.name, short: d.short, icon: d.icon,
                    usage: v[i * 4] / 100, vramUsed: v[i * 4 + 1] / 1024, vramTotal: v[i * 4 + 2] / 1024, temp: v[i * 4 + 3] / 1000 }));
            }
        }
    }

    // shortcut: nvidia-smi keeps the device open, which would stop an idle dGPU from powering down; Hyprland holds it
    // open here anyway. Read /sys/.../power/runtime_status first if that ever matters.
    Process {
        running: root.consumers > 0 && root.nvidiaGpus.length > 0
        command: ["nvidia-smi", "--query-gpu=index,utilization.gpu,temperature.gpu,memory.used,memory.total",
            "--format=csv,noheader,nounits", "-lms", String(Config.options?.resources?.updateInterval ?? 3000)]
        stdout: SplitParser {
            onRead: line => {
                const f = line.split(",").map(x => parseFloat(x));
                const i = root.nvidiaGpus.findIndex(g => g.key === "nvidia-" + f[0]);
                if (i < 0 || f.length < 5) return;
                const list = root.nvidiaGpus.slice();
                list[i] = Object.assign({}, list[i], { usage: (f[1] || 0) / 100, temp: f[2] || 0, vramUsed: (f[3] || 0) * 1024, vramTotal: (f[4] || 0) * 1024 });
                root.nvidiaGpus = list;
            }
        }
    }

    function kbToGbString(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB"
    }

    function updateMemoryUsageHistory() {
        memoryUsageHistory = [...memoryUsageHistory, memoryUsedPercentage]
        if (memoryUsageHistory.length > historyLength) memoryUsageHistory.shift()
    }
    function updateSwapUsageHistory() {
        swapUsageHistory = [...swapUsageHistory, swapUsedPercentage]
        if (swapUsageHistory.length > historyLength) swapUsageHistory.shift()
    }
    function updateCpuUsageHistory() {
        cpuUsageHistory = [...cpuUsageHistory, cpuUsage]
        if (cpuUsageHistory.length > historyLength) cpuUsageHistory.shift()
    }
    function updateDiskUsageHistory() {
        diskUsageHistory = [...diskUsageHistory, diskUsedPercentage]
        if (diskUsageHistory.length > historyLength) diskUsageHistory.shift()
    }
    function updateHistories() {
        updateMemoryUsageHistory()
        updateSwapUsageHistory()
        updateCpuUsageHistory()
        updateDiskUsageHistory()
        const gh = {}
        for (const g of gpus) gh[g.key] = [...(gpuUsageHistories[g.key] ?? []), g.usage].slice(-historyLength)
        gpuUsageHistories = gh
        netDownHistory = [...netDownHistory, netDown].slice(-historyLength)
    }

    Timer {
        interval: 1
        running: root.consumers > 0
        repeat: true
        onTriggered: {
            fileMeminfo.reload()
            fileStat.reload()
            fileNetDev.reload()

            if (root.thermalPath.length > 0) {
                fileTemp.reload()
                const raw = parseFloat(fileTemp.text().trim())
                if (!isNaN(raw) && raw > 0) {
                    root.cpuTemp = raw > 200 ? Math.round(raw / 100) / 10 : raw
                }
            } else if (!findThermalPathProc.running) {
                tempProcFallback.running = false
                tempProcFallback.running = true
            }

            if (root.diskTick % 10 === 0) {
                diskProc.running = false
                diskProc.running = true
            }
            root.diskTick++
            if (root.amdDevices.length > 0) {
                amdProc.running = false
                amdProc.running = true
            }

            const textMeminfo = fileMeminfo.text()
            memoryTotal = Number(textMeminfo.match(/MemTotal: *(\d+)/)?.[1] ?? 1)
            memoryFree  = Number(textMeminfo.match(/MemAvailable: *(\d+)/)?.[1] ?? 0)
            swapTotal   = Number(textMeminfo.match(/SwapTotal: *(\d+)/)?.[1] ?? 1)
            swapFree    = Number(textMeminfo.match(/SwapFree: *(\d+)/)?.[1] ?? 0)

            const textStat = fileStat.text()
            const cpuLine  = textStat.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
            if (cpuLine) {
                const stats = cpuLine.slice(1).map(Number)
                const total = stats.reduce((a, b) => a + b, 0)
                const idle  = stats[3]
                if (previousCpuStats) {
                    const totalDiff = total - previousCpuStats.total
                    const idleDiff  = idle  - previousCpuStats.idle
                    cpuUsage = totalDiff > 0 ? (1 - idleDiff / totalDiff) : 0
                }
                previousCpuStats = { total, idle }
            }

            const net = fileNetDev.text().split("\n").slice(2).filter(l => !l.trim().startsWith("lo:"))
                .reduce((a, l) => { const f = l.split(":")[1]?.trim().split(/\s+/).map(Number); return f ? [a[0] + f[0], a[1] + f[8]] : a; }, [0, 0])
            const now = Date.now()
            if (previousNet && now > previousNet.t) {
                netDown = Math.max(0, (net[0] - previousNet.rx) * 1000 / (now - previousNet.t))
                netUp = Math.max(0, (net[1] - previousNet.tx) * 1000 / (now - previousNet.t))
            }
            previousNet = { rx: net[0], tx: net[1], t: now }

            root.updateHistories()
            interval = Config.options?.resources?.updateInterval ?? 3000
        }
    }

    FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat;    path: "/proc/stat" }
    FileView { id: fileNetDev;  path: "/proc/net/dev" }

    Process {
        id: findCpuMaxFreqProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        command: ["bash", "-c", "lscpu | grep 'CPU max MHz' | awk '{print $4}'"]
        running: true
        stdout: StdioCollector {
            id: outputCollector
            onStreamFinished: {
                root.maxAvailableCpuString = (parseFloat(outputCollector.text) / 1000).toFixed(0) + " GHz"
            }
        }
    }
}
