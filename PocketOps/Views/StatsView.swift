import SwiftUI
import Citadel

struct StatsView: View {
    let profile: ServerProfile?
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings
    @Binding var selectedTab: Int
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if store.hosts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "server.rack")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(ui.t("Chưa có server nào. Thêm ở tab Hosts.", "No servers yet. Add one in Hosts."))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ui.backgroundColor.ignoresSafeArea())
                } else if store.hosts.count == 1 {
                    ServerDetailView(profile: store.hosts[0], embedMode: true)
                } else if !ui.autoCompactStatus {
                    ScrollView {
                        VStack(spacing: 20) {
                            ForEach(store.hosts) { host in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(host.name)
                                        .font(.title3.bold())
                                        .padding(.horizontal, 16)
                                    ServerDetailView(profile: host, embedMode: true)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .background(ui.backgroundColor.ignoresSafeArea())
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(store.hosts.enumerated()), id: \.element.id) { idx, host in
                                NavigationLink {
                                    ServerDetailView(profile: host)
                                } label: {
                                    ServerSummaryRow(
                                        profile: host,
                                        staggerIndex: idx,
                                        onOpenSSH: {
                                            store.activeHostID = host.id
                                            selectedTab = 1
                                        },
                                        onOpenVNC: {
                                            store.activeHostID = host.id
                                            selectedTab = 2
                                        }
                                    )
                                    .padding(14)
                                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                    .background(ui.backgroundColor.ignoresSafeArea())
                }
            }
            .navigationTitle(store.hosts.count == 1 ? store.hosts[0].name : ui.t("Trạng thái", "Status"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }
}

private struct ServerSummaryRow: View {
    let profile: ServerProfile
    let staggerIndex: Int
    let onOpenSSH: () -> Void
    let onOpenVNC: () -> Void
    @EnvironmentObject var ui: UISettings

    @State private var stats = ServerStats()
    @State private var isConnected = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(profile.name)
                    .font(.headline)
                Spacer()
                Text(isConnected ? ui.t("đã kết nối", "connected") : ui.t("đang kết nối", "connecting"))
                    .font(.caption2)
                    .foregroundStyle(isConnected ? .green : .secondary)

                Button(action: onOpenVNC) {
                    Image(systemName: "display")
                        .font(.caption)
                        .foregroundStyle(ui.accent)
                        .padding(6)
                        .background(ui.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)

                Button(action: onOpenSSH) {
                    Image(systemName: "terminal")
                        .font(.caption)
                        .foregroundStyle(ui.accent)
                        .padding(6)
                        .background(ui.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 14) {
                // Load Ring
                VStack(spacing: 4) {
                    MiniRing(percent: min(100, (stats.load1 / Double(max(1, stats.cores))) * 100), color: usageColor(min(100, (stats.load1 / Double(max(1, stats.cores))) * 100)), label: String(format: "%.1f", stats.load1))
                    Text(ui.t("Tải", "Load"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Mem Ring
                VStack(spacing: 4) {
                    MiniRing(percent: stats.memPercent, color: usageColor(stats.memPercent), label: "\(Int(stats.memPercent))%")
                    Text("RAM")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Net Speed
                VStack(alignment: .trailing, spacing: 3) {
                    Text("↑ \(formatCompactSpeed(stats.txBytesPerSec))")
                        .font(.caption.monospacedDigit().bold())
                    Text("↓ \(formatCompactSpeed(stats.rxBytesPerSec))")
                        .font(.caption.monospacedDigit().bold())
                    Text(ui.t("Mạng", "Net"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Disk Speed
                VStack(alignment: .trailing, spacing: 3) {
                    Text("R \(formatCompactSpeed(stats.diskReadBytesPerSec))")
                        .font(.caption.monospacedDigit().bold())
                    Text("W \(formatCompactSpeed(stats.diskWriteBytesPerSec))")
                        .font(.caption.monospacedDigit().bold())
                    Text(ui.t("Ổ đĩa", "Disk"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 6)
        .task(id: "\(profile.id)-\(ui.pollIntervalSec)") {
            await poll()
        }
    }

    private func poll() async {
        if staggerIndex > 0 {
            try? await Task.sleep(for: .milliseconds(staggerIndex * 200))
        }
        var prevCpu: CpuSample?
        var prevNet: NetSample?
        var prevDisk: DiskIOSample?
        var prevDate: Date?

        while !Task.isCancelled {
            do {
                let conn = try await SSHConnector.connectManaged(profile: profile)
                await MainActor.run { isConnected = true }
                defer { Task { await conn.close() } }
                while !Task.isCancelled {
                    let buf = try await conn.client.executeCommand(StatsParser.command)
                    let parsed = StatsParser.parse(raw: String(buffer: buf), prevCpu: &prevCpu, prevNet: &prevNet, prevDiskIO: &prevDisk, prevTimestamp: &prevDate)
                    await MainActor.run {
                        self.stats = parsed
                        WidgetSnapshotStore.save(
                            id: profile.id,
                            name: profile.name,
                            host: profile.host,
                            stats: parsed,
                            rxText: formatCompactSpeed(parsed.rxBytesPerSec),
                            txText: formatCompactSpeed(parsed.txBytesPerSec),
                            memText: "\(formatCompactBytes(parsed.memUsedKb * 1024))/\(formatCompactBytes(parsed.memTotalKb * 1024))",
                            uptimeText: formatUptime(parsed.uptimeSec)
                        )
                    }
                    try await Task.sleep(for: .seconds(ui.pollIntervalSec))
                }
            } catch is CancellationError {
                break
            } catch {
                await MainActor.run { isConnected = false }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }
}

struct ServerDetailView: View {
    let profile: ServerProfile
    var embedMode: Bool = false
    @EnvironmentObject var ui: UISettings

    @State private var stats = ServerStats()
    @State private var rxHistory: [Double] = []
    @State private var txHistory: [Double] = []
    @State private var errorMsg: String?

    var body: some View {
        Group {
            if embedMode {
                ScrollView {
                    detailContent
                }
                .background(ui.backgroundColor.ignoresSafeArea())
            } else {
                ScrollView {
                    detailContent
                }
                .background(ui.backgroundColor.ignoresSafeArea())
                .navigationTitle(profile.name)
                .navigationBarTitleDisplayMode(.large)
            }
        }
        .task(id: "\(profile.id)-\(ui.pollIntervalSec)") {
            await pollDetail()
        }
    }

    private var detailContent: some View {
            VStack(alignment: .leading, spacing: 14) {
                if !stats.osName.isEmpty {
                    Text(stats.osName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                if let errorMsg {
                    Text(errorMsg)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }

                // CPU Card (ServerCat style)
                if ui.showCpuMatrix {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Int(stats.cpuPercent))%")
                                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            Spacer()
                            CpuBreakdownItem(label: ui.t("HỆ THỐNG", "SYS"), value: stats.cpuSysPercent, color: .red)
                            CpuBreakdownItem(label: ui.t("NGƯỜI DÙNG", "USER"), value: stats.cpuUserPercent, color: .green)
                            CpuBreakdownItem(label: "IOWAIT", value: stats.cpuIowaitPercent, color: .purple)
                        }

                        // Segmented LED Dot Matrix Bar
                        LedMatrixBar(percent: stats.cpuPercent)

                        Divider()

                        HStack {
                            StatFoot(label: ui.t("NHÂN", "CORES"), value: "\(stats.cores)")
                            Spacer()
                            StatFoot(label: ui.t("RẢNH", "IDLE"), value: "\(Int(stats.cpuIdlePercent))%")
                            Spacer()
                            StatFoot(label: ui.t("HOẠT ĐỘNG", "UPTIME"), value: formatUptime(stats.uptimeSec))
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(ui.t("TẢI", "LOAD"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.1f/%.1f/%.1f", stats.load1, stats.load5, stats.load15))
                                    .font(.caption.bold().monospacedDigit())
                            }
                        }
                    }
                    .padding()
                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Memory & Page Cache & Swap Card
                if ui.showMemoryCache {
                    HStack {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 16) {
                                StatFoot(label: ui.t("TRỐNG", "FREE"), value: formatCompactBytes(stats.memFreeKb * 1024), dotColor: .green)
                                StatFoot(label: ui.t("ĐÃ DÙNG", "USED"), value: formatCompactBytes(stats.memUsedKb * 1024), dotColor: .orange)
                                StatFoot(label: ui.t("ĐỆM", "CACHE"), value: formatCompactBytes(stats.memCachedKb * 1024), dotColor: .yellow)
                            }
                            if stats.swapTotalKb > 0 {
                                Text("Swap: \(formatCompactBytes(stats.swapUsedKb * 1024)) / \(formatCompactBytes(stats.swapTotalKb * 1024)) (\(Int(stats.swapPercent))%)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        MiniRing(percent: stats.memPercent, color: usageColor(stats.memPercent), label: "\(Int(stats.memPercent))%")
                    }
                    .padding()
                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Network Card
                if ui.showNetwork {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("↓ \(formatCompactSpeed(stats.rxBytesPerSec))")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.green)
                                Text("\(ui.t("Tổng tải xuống", "Total ↓")) \(formatCompactBytes(stats.totalRxBytes))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .leading, spacing: 2) {
                                Text("↑ \(formatCompactSpeed(stats.txBytesPerSec))")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(ui.accent)
                                Text("\(ui.t("Tổng tải lên", "Total ↑")) \(formatCompactBytes(stats.totalTxBytes))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        SmoothNetChart(rx: rxHistory, tx: txHistory, txColor: ui.accent)
                            .frame(height: 80)
                    }
                    .padding()
                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Disks & Disk I/O
                if ui.showDiskIO {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(ui.t("Ổ đĩa & Tốc độ I/O", "Disk I/O"))
                                .font(.subheadline.bold())
                            Spacer()
                            Text("R \(formatCompactSpeed(stats.diskReadBytesPerSec)) · W \(formatCompactSpeed(stats.diskWriteBytesPerSec))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ForEach(stats.disks) { disk in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(disk.mount)
                                        .font(.system(.subheadline, design: .monospaced).bold())
                                    Text(disk.filesystem)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(formatCompactBytes(disk.usedKb * 1024)) / \(formatCompactBytes(disk.totalKb * 1024))")
                                        .font(.caption.monospacedDigit())
                                }
                                ProgressView(value: disk.percent, total: 100)
                                    .tint(usageColor(disk.percent))
                            }
                        }
                    }
                    .padding()
                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Top Processes
                if ui.showProcesses && !stats.processes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ui.t("Tiến trình chạy nhiều nhất", "Top Processes"))
                            .font(.subheadline.bold())
                        ForEach(stats.processes) { p in
                            HStack {
                                Text(p.name)
                                    .font(.system(.caption, design: .monospaced))
                                    .lineLimit(1)
                                Spacer()
                                Text(String(format: "CPU %.1f%% · MEM %.1f%%", p.cpu, p.mem))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding()
                    .background(ui.cardColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding()
    }

    private func pollDetail() async {
        var prevCpu: CpuSample?
        var prevNet: NetSample?
        var prevDisk: DiskIOSample?
        var prevDate: Date?

        while !Task.isCancelled {
            do {
                let conn = try await SSHConnector.connectManaged(profile: profile)
                await MainActor.run { errorMsg = nil }
                defer { Task { await conn.close() } }
                while !Task.isCancelled {
                    let buf = try await conn.client.executeCommand(StatsParser.command)
                    let parsed = StatsParser.parse(raw: String(buffer: buf), prevCpu: &prevCpu, prevNet: &prevNet, prevDiskIO: &prevDisk, prevTimestamp: &prevDate)
                    await MainActor.run {
                        self.errorMsg = nil
                        self.stats = parsed
                        self.rxHistory = (self.rxHistory + [parsed.rxBytesPerSec]).suffix(30)
                        self.txHistory = (self.txHistory + [parsed.txBytesPerSec]).suffix(30)
                        WidgetSnapshotStore.save(
                            id: profile.id,
                            name: profile.name,
                            host: profile.host,
                            stats: parsed,
                            rxText: formatCompactSpeed(parsed.rxBytesPerSec),
                            txText: formatCompactSpeed(parsed.txBytesPerSec),
                            memText: "\(formatCompactBytes(parsed.memUsedKb * 1024))/\(formatCompactBytes(parsed.memTotalKb * 1024))",
                            uptimeText: formatUptime(parsed.uptimeSec)
                        )
                    }
                    try await Task.sleep(for: .seconds(ui.pollIntervalSec))
                }
            } catch is CancellationError {
                break
            } catch {
                await MainActor.run { errorMsg = error.localizedDescription }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }
}

private struct CpuBreakdownItem: View {
    let label: String
    let value: Double
    let color: Color
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label).font(.caption2).foregroundStyle(.secondary)
            }
            Text("\(Int(value))%")
                .font(.caption.bold().monospacedDigit())
        }
    }
}

private struct StatFoot: View {
    let label: String
    let value: String
    var dotColor: Color? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if let dotColor { Circle().fill(dotColor).frame(width: 6, height: 6) }
                Text(label).font(.caption2).foregroundStyle(.secondary)
            }
            Text(value).font(.subheadline.bold().monospacedDigit())
        }
    }
}

private struct LedMatrixBar: View {
    let percent: Double
    private let cols = 28

    var body: some View {
        let filled = Int((percent / 100.0) * Double(cols))
        VStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 3) {
                    ForEach(0..<cols, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(idx < filled ? dotColor(idx) : Color.white.opacity(0.08))
                            .frame(height: 7)
                    }
                }
            }
        }
    }

    private func dotColor(_ idx: Int) -> Color {
        let ratio = Double(idx) / Double(cols)
        if ratio > 0.8 { return .red }
        if ratio > 0.6 { return .orange }
        return .green
    }
}

private struct MiniRing: View {
    let percent: Double
    let color: Color
    let label: String

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.1), lineWidth: 5)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, percent / 100))))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label)
                .font(.caption2.bold().monospacedDigit())
        }
        .frame(width: 44, height: 44)
    }
}

private struct SmoothNetChart: View {
    let rx: [Double]
    let tx: [Double]
    let txColor: Color

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(1024, (rx + tx).max() ?? 1024)
            ZStack {
                smoothLinePath(data: rx, maxVal: maxVal, size: geo.size)
                    .stroke(.green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                smoothLinePath(data: tx, maxVal: maxVal, size: geo.size)
                    .stroke(txColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func smoothLinePath(data: [Double], maxVal: Double, size: CGSize) -> Path {
        Path { path in
            guard data.count >= 2 else { return }
            let pts = data.enumerated().map { idx, val in
                CGPoint(
                    x: CGFloat(idx) / CGFloat(data.count - 1) * size.width,
                    y: size.height - CGFloat(val / maxVal) * (size.height - 8) - 4
                )
            }
            path.move(to: pts[0])
            for i in 1..<pts.count {
                let midX = (pts[i - 1].x + pts[i].x) / 2
                path.addCurve(to: pts[i], control1: CGPoint(x: midX, y: pts[i - 1].y), control2: CGPoint(x: midX, y: pts[i].y))
            }
        }
    }
}

private func usageColor(_ pct: Double) -> Color {
    if pct >= 85 { return .red }
    if pct >= 65 { return .orange }
    return .green
}

private func formatCompactBytes(_ bytes: Double) -> String {
    if bytes < 1024 { return "\(Int(bytes))B" }
    let kb = bytes / 1024
    if kb < 1024 { return String(format: "%.0fK", kb) }
    let mb = kb / 1024
    if mb < 1024 { return String(format: "%.0fM", mb) }
    let gb = mb / 1024
    if gb < 1024 { return String(format: "%.1fG", gb) }
    return String(format: "%.2fT", gb / 1024)
}

private func formatCompactSpeed(_ bps: Double) -> String {
    "\(formatCompactBytes(bps))/s"
}

private func formatUptime(_ sec: Int) -> String {
    guard sec > 0 else { return "—" }
    let d = sec / 86400
    let h = (sec % 86400) / 3600
    let m = (sec % 3600) / 60
    if d > 0 { return "\(d)D" }
    if h > 0 { return "\(h)H" }
    return "\(m)M"
}
