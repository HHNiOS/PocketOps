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

struct CpuSample {
    let idle: Double
    let total: Double
}

struct NetSample {
    let rxBytes: Double
    let txBytes: Double
}

struct ServerStats {
    var cpuPercent: Double = 0
    var memTotalKb: Double = 0
    var memUsedKb: Double = 0
    var memPercent: Double = 0
    var swapTotalKb: Double = 0
    var swapUsedKb: Double = 0
    var swapPercent: Double = 0
    var disks: [DiskUsage] = []
    var rxBytesPerSec: Double = 0
    var txBytesPerSec: Double = 0
    var load1: Double = 0
    var load5: Double = 0
    var load15: Double = 0
    var uptimeSec: Int = 0
}

enum StatsParser {
    static let command = [
        "echo '===CPU==='",
        "head -n 1 /proc/stat",
        "echo '===MEM==='",
        "cat /proc/meminfo",
        "echo '===DISK==='",
        "df -kP",
        "echo '===NET==='",
        "cat /proc/net/dev",
        "echo '===LOAD==='",
        "cat /proc/loadavg",
        "cat /proc/uptime"
    ].joined(separator: "; ")

    static func parse(
        raw: String,
        prevCpu: inout CpuSample?,
        prevNet: inout NetSample?,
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

        // CPU
        if let cpuLine = sections["CPU"]?.first,
           let sample = parseCpuLine(cpuLine) {
            if let prev = prevCpu {
                let totalDelta = sample.total - prev.total
                let idleDelta = sample.idle - prev.idle
                if totalDelta > 0 {
                    stats.cpuPercent = max(0, min(100, ((totalDelta - idleDelta) / totalDelta) * 100))
                }
            }
            prevCpu = sample
        }

        // Memory & Swap
        let memMap = parseMemInfo(sections["MEM"] ?? [])
        let memTotal = memMap["MemTotal"] ?? 0
        let memAvail = memMap["MemAvailable"] ?? ((memMap["MemFree"] ?? 0) + (memMap["Buffers"] ?? 0) + (memMap["Cached"] ?? 0))
        let memUsed = max(0, memTotal - memAvail)
        stats.memTotalKb = memTotal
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

        // Network
        let now = Date()
        if let netSample = parseNetDev(sections["NET"] ?? []) {
            if let prev = prevNet, let prevTime = prevTimestamp {
                let dt = now.timeIntervalSince(prevTime)
                if dt > 0 {
                    stats.rxBytesPerSec = max(0, netSample.rxBytes - prev.rxBytes) / dt
                    stats.txBytesPerSec = max(0, netSample.txBytes - prev.txBytes) / dt
                }
            }
            prevNet = netSample
            prevTimestamp = now
        }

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

        return stats
    }

    private static func parseCpuLine(_ line: String) -> CpuSample? {
        let parts = line.split(whereSeparator: \.isWhitespace)
        guard parts.first == "cpu", parts.count >= 5 else { return nil }
        let nums = parts.dropFirst().compactMap { Double($0) }
        guard nums.count >= 4 else { return nil }
        let idle = nums[3] + (nums.count > 4 ? nums[4] : 0)
        let total = nums.reduce(0, +)
        return CpuSample(idle: idle, total: total)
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
}
