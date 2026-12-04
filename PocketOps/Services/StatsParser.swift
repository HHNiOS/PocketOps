import Foundation

struct DiskUsage: Identifiable {
    var id: String { mount }
    let filesystem: String
    let totalKb: Double
    let usedKb: Double
    let availKb: Double
    let percent: Double
    let mount: String
}

struct ProcessItem: Identifiable {
    var id: String { "\(pid)-\(name)" }
    let pid: String
    let name: String
    let cpu: Double
    let mem: Double
}

struct CpuSample {
    let user: Double
    let sys: Double
    let idle: Double
    let iowait: Double
    let total: Double
}

struct NetSample {
    let rxBytes: Double
    let txBytes: Double
}

struct DiskIOSample {
    let readBytes: Double
    let writeBytes: Double
}

struct ServerStats {
    var osName: String = ""
    var cores: Int = 1
    var cpuPercent: Double = 0
    var cpuUserPercent: Double = 0
    var cpuSysPercent: Double = 0
    var cpuIowaitPercent: Double = 0
    var cpuIdlePercent: Double = 100

    var memTotalKb: Double = 0
    var memFreeKb: Double = 0
    var memCachedKb: Double = 0
    var memUsedKb: Double = 0
    var memPercent: Double = 0
    var swapTotalKb: Double = 0
    var swapUsedKb: Double = 0
    var swapPercent: Double = 0

    var disks: [DiskUsage] = []
    var diskReadBytesPerSec: Double = 0
    var diskWriteBytesPerSec: Double = 0
    var totalDiskReadBytes: Double = 0
    var totalDiskWriteBytes: Double = 0

    var rxBytesPerSec: Double = 0
    var txBytesPerSec: Double = 0
    var totalRxBytes: Double = 0
    var totalTxBytes: Double = 0

    var load1: Double = 0
    var load5: Double = 0
    var load15: Double = 0
    var uptimeSec: Int = 0

    var processes: [ProcessItem] = []
}

enum StatsParser {
    static let command = [
        "OS_TYPE=$(uname -s 2>/dev/null || echo Linux)",
        "echo '===UNAME==='",
        "echo $OS_TYPE",
        "if [ \"$OS_TYPE\" = \"Darwin\" ]; then",
        "echo '===CPU==='; sysctl -n hw.ncpu 2>/dev/null || echo 1; top -l 1 -n 0 2>/dev/null | grep -i 'CPU usage' || true;",
        "echo '===MEM==='; sysctl -n hw.memsize 2>/dev/null || echo 0; vm_stat 2>/dev/null || true;",
        "echo '===DISK==='; df -kP 2>/dev/null || df -k;",
        "echo '===LOAD==='; sysctl -n vm.loadavg 2>/dev/null || uptime;",
        "echo '===OS==='; sw_vers -productName 2>/dev/null || echo iOS; sw_vers -productVersion 2>/dev/null || uname -r;",
        "else",
        "echo '===CPU==='; head -n 1 /proc/stat; nproc 2>/dev/null || echo 1;",
        "echo '===MEM==='; cat /proc/meminfo;",
        "echo '===DISK==='; df -kP;",
        "echo '===DISKIO==='; cat /proc/diskstats 2>/dev/null | head -n 20;",
        "echo '===NET==='; cat /proc/net/dev;",
        "echo '===LOAD==='; cat /proc/loadavg; cat /proc/uptime;",
        "echo '===OS==='; grep '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '\"';",
        "echo '===PROC==='; ps -eo pid,comm,%cpu,%mem --sort=-%cpu 2>/dev/null | head -n 6;",
        "fi"
    ].joined(separator: " ")

    static func parse(
        raw: String,
        prevCpu: inout CpuSample?,
        prevNet: inout NetSample?,
        prevDiskIO: inout DiskIOSample?,
        prevTimestamp: inout Date?
    ) -> ServerStats {
        var sections: [String: [String]] = [:]
        var current: String?

        for line in raw.components(separatedBy: .newlines) {
            if line.hasPrefix("===") && line.hasSuffix("===") {
                let key = line.replacingOccurrences(of: "=", with: "")
                current = key
                sections[key] = []
            } else if let key = current {
                sections[key, default: []].append(line)
            }
        }

        var stats = ServerStats()
        let now = Date()
        let dt = prevTimestamp.map { now.timeIntervalSince($0) } ?? 0
        let isDarwin = (sections["UNAME"]?.first?.trimmingCharacters(in: .whitespacesAndNewlines) == "Darwin")

        if isDarwin {
            // Darwin (iOS / macOS)
            let cpuLines = (sections["CPU"] ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if let c = cpuLines.first.flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }) {
                stats.cores = max(1, c)
            }
            if let usageLine = cpuLines.dropFirst().first {
                // "CPU usage: 12.5% user, 5.2% sys, 82.3% idle"
                let nums = usageLine.split(separator: ",").compactMap { part -> Double? in
                    let digits = part.components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted).joined()
                    return Double(digits)
                }
                if nums.count >= 3 {
                    stats.cpuUserPercent = nums[0]
                    stats.cpuSysPercent = nums[1]
                    stats.cpuIdlePercent = nums[2]
                    stats.cpuPercent = max(0, min(100, nums[0] + nums[1]))
                }
            }

            let memLines = (sections["MEM"] ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let totalBytes = Double(memLines.first?.trimmingCharacters(in: .whitespaces) ?? "0") ?? 0
            stats.memTotalKb = totalBytes / 1024
            var pageSize: Double = 16384
            var pagesActive: Double = 0
            var pagesWired: Double = 0
            var pagesFree: Double = 0
            for line in memLines.dropFirst() {
                if line.contains("page size of"), let ps = line.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap({ Double($0) }).first(where: { $0 > 0 }) {
                    pageSize = ps
                } else if line.hasPrefix("Pages active:") {
                    pagesActive = Double(line.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()) ?? 0
                } else if line.hasPrefix("Pages wired down:") {
                    pagesWired = Double(line.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()) ?? 0
                } else if line.hasPrefix("Pages free:") {
                    pagesFree = Double(line.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()) ?? 0
                }
            }
            let usedKb = ((pagesActive + pagesWired) * pageSize) / 1024
            stats.memUsedKb = min(stats.memTotalKb, usedKb)
            stats.memFreeKb = (pagesFree * pageSize) / 1024
            stats.memPercent = stats.memTotalKb > 0 ? (stats.memUsedKb / stats.memTotalKb) * 100 : 0

            stats.disks = parseDisks(sections["DISK"] ?? [])
            if let loadLine = (sections["LOAD"] ?? []).first {
                let nums = loadLine.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
                    .split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
                if nums.count >= 3 {
                    stats.load1 = nums[0]; stats.load5 = nums[1]; stats.load15 = nums[2]
                }
            }
            let osParts = (sections["OS"] ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            stats.osName = osParts.isEmpty ? "iOS / Darwin" : osParts.joined(separator: " ")
            return stats
        }

        // CPU + Cores
        let cpuLines = (sections["CPU"] ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if let cpuLine = cpuLines.first, let sample = parseCpuLine(cpuLine) {
            if let prev = prevCpu {
                let totalDelta = sample.total - prev.total
                if totalDelta > 0 {
                    let userD = max(0, sample.user - prev.user)
                    let sysD = max(0, sample.sys - prev.sys)
                    let iowD = max(0, sample.iowait - prev.iowait)
                    let idleD = max(0, sample.idle - prev.idle)
                    stats.cpuUserPercent = min(100, (userD / totalDelta) * 100)
                    stats.cpuSysPercent = min(100, (sysD / totalDelta) * 100)
                    stats.cpuIowaitPercent = min(100, (iowD / totalDelta) * 100)
                    stats.cpuIdlePercent = min(100, ((idleD + iowD) / totalDelta) * 100)
                    stats.cpuPercent = max(0, min(100, ((totalDelta - idleD - iowD) / totalDelta) * 100))
                }
            }
            prevCpu = sample
        }
        if cpuLines.count >= 2, let c = Int(cpuLines[1].trimmingCharacters(in: .whitespaces)) {
            stats.cores = max(1, c)
        }

        // Memory & Swap
        let memMap = parseMemInfo(sections["MEM"] ?? [])
        let memTotal = memMap["MemTotal"] ?? 0
        let memFree = memMap["MemFree"] ?? 0
        let memCached = (memMap["Buffers"] ?? 0) + (memMap["Cached"] ?? 0) + (memMap["SReclaimable"] ?? 0)
        let memAvail = memMap["MemAvailable"] ?? (memFree + memCached)
        let memUsed = max(0, memTotal - memAvail)

        stats.memTotalKb = memTotal
        stats.memFreeKb = memFree
        stats.memCachedKb = memCached
        stats.memUsedKb = memUsed
        stats.memPercent = memTotal > 0 ? (memUsed / memTotal) * 100 : 0

        let swapTotal = memMap["SwapTotal"] ?? 0
        let swapFree = memMap["SwapFree"] ?? 0
        let swapUsed = max(0, swapTotal - swapFree)
        stats.swapTotalKb = swapTotal
        stats.swapUsedKb = swapUsed
        stats.swapPercent = swapTotal > 0 ? (swapUsed / swapTotal) * 100 : 0

        // Disk
        stats.disks = parseDisks(sections["DISK"] ?? [])

        // Disk IO
        if let dio = parseDiskStats(sections["DISKIO"] ?? []) {
            stats.totalDiskReadBytes = dio.readBytes
            stats.totalDiskWriteBytes = dio.writeBytes
            if let prev = prevDiskIO, dt > 0 {
                stats.diskReadBytesPerSec = max(0, dio.readBytes - prev.readBytes) / dt
                stats.diskWriteBytesPerSec = max(0, dio.writeBytes - prev.writeBytes) / dt
            }
            prevDiskIO = dio
        }

        // Network
        if let netSample = parseNetDev(sections["NET"] ?? []) {
            stats.totalRxBytes = netSample.rxBytes
            stats.totalTxBytes = netSample.txBytes
            if let prev = prevNet, dt > 0 {
                stats.rxBytesPerSec = max(0, netSample.rxBytes - prev.rxBytes) / dt
                stats.txBytesPerSec = max(0, netSample.txBytes - prev.txBytes) / dt
            }
            prevNet = netSample
        }

        prevTimestamp = now

        // Load & Uptime
        let loadLines = (sections["LOAD"] ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if let first = loadLines.first {
            let parts = first.split(whereSeparator: \.isWhitespace)
            if parts.count >= 3 {
                stats.load1 = Double(parts[0]) ?? 0
                stats.load5 = Double(parts[1]) ?? 0
                stats.load15 = Double(parts[2]) ?? 0
            }
        }
        if loadLines.count >= 2 {
            let parts = loadLines[1].split(whereSeparator: \.isWhitespace)
            if let up = parts.first, let val = Double(up) {
                stats.uptimeSec = Int(val)
            }
        }

        // OS Name
        stats.osName = (sections["OS"] ?? []).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? "Linux"

        // Top Processes
        stats.processes = parseProcesses(sections["PROC"] ?? [])

        return stats
    }

    private static func parseCpuLine(_ line: String) -> CpuSample? {
        let parts = line.split(whereSeparator: \.isWhitespace)
        guard parts.first == "cpu", parts.count >= 5 else { return nil }
        let nums = parts.dropFirst().compactMap { Double($0) }
        guard nums.count >= 4 else { return nil }
        let user = nums[0] + nums[1]
        let sys = nums[2]
        let idle = nums[3]
        let iowait = nums.count > 4 ? nums[4] : 0
        let total = nums.reduce(0, +)
        return CpuSample(user: user, sys: sys, idle: idle, iowait: iowait, total: total)
    }

    private static func parseMemInfo(_ lines: [String]) -> [String: Double] {
        var map: [String: Double] = [:]
        for line in lines {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
            let valStr = parts[1].trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).first
            if let valStr, let val = Double(valStr) {
                map[key] = val
            }
        }
        return map
    }

    private static func parseDisks(_ lines: [String]) -> [DiskUsage] {
        var list: [DiskUsage] = []
        for line in lines.dropFirst() {
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 6 else { continue }
            let fs = parts[0]
            let mount = parts[5...].joined(separator: " ")
            if fs == "tmpfs" || fs == "devtmpfs" || fs == "udev" || fs.hasPrefix("/dev/loop") || mount.hasPrefix("/snap") {
                continue
            }
            let total = Double(parts[1]) ?? 0
            let used = Double(parts[2]) ?? 0
            let avail = Double(parts[3]) ?? 0
            let pct = Double(parts[4].replacingOccurrences(of: "%", with: "")) ?? (total > 0 ? (used / total) * 100 : 0)
            guard total > 0 else { continue }
            list.append(DiskUsage(filesystem: fs, totalKb: total, usedKb: used, availKb: avail, percent: pct, mount: mount))
        }
        return list.sorted { ($0.mount == "/" ? 0 : 1) < ($1.mount == "/" ? 0 : 1) }
    }

    private static func parseDiskStats(_ lines: [String]) -> DiskIOSample? {
        var readSectors: Double = 0
        var writeSectors: Double = 0
        for line in lines {
            let cols = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard cols.count >= 10 else { continue }
            let dev = cols[2]
            if dev.hasPrefix("loop") || dev.hasPrefix("ram") { continue }
            // Only count whole disks (sda, vda, nvme0n1), skip partitions like sda1 to avoid double-counting
            if dev.range(of: #"^(sd|vd|xvd|hd)[a-z]$|^nvme\d+n\d+$"#, options: .regularExpression) == nil {
                continue
            }
            readSectors += Double(cols[5]) ?? 0
            writeSectors += Double(cols[9]) ?? 0
        }
        return DiskIOSample(readBytes: readSectors * 512, writeBytes: writeSectors * 512)
    }

    private static func parseNetDev(_ lines: [String]) -> NetSample? {
        var rx: Double = 0
        var tx: Double = 0
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let iface = line[..<colon].trimmingCharacters(in: .whitespaces)
            if iface.isEmpty || iface == "lo" { continue }
            let cols = line[line.index(after: colon)...].split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
            guard cols.count >= 9 else { continue }
            rx += cols[0]
            tx += cols[8]
        }
        return NetSample(rxBytes: rx, txBytes: tx)
    }

    private static func parseProcesses(_ lines: [String]) -> [ProcessItem] {
        var list: [ProcessItem] = []
        for line in lines.dropFirst() {
            let cols = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard cols.count >= 4 else { continue }
            list.append(ProcessItem(
                pid: cols[0],
                name: cols[1],
                cpu: Double(cols[2]) ?? 0,
                mem: Double(cols[3]) ?? 0
            ))
        }
        return list
    }
}
