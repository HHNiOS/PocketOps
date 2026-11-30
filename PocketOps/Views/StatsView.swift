import SwiftUI
import Citadel

struct StatsView: View {
    let profile: ServerProfile?

    @State private var stats = ServerStats()
    @State private var rxHistory: [Double] = []
    @State private var txHistory: [Double] = []
    @State private var status = "Chưa kết nối"
    @State private var errorMsg: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let profile {
                    VStack(spacing: 14) {
                        HStack {
                            Text("\(profile.username)@\(profile.host)")
                                .font(.subheadline.bold())
                            Spacer()
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 4)

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        }

                        // CPU
                        StatCard(title: "CPU & Load", value: String(format: "%.1f%%", stats.cpuPercent), color: .cyan) {
                            ProgressView(value: stats.cpuPercent, total: 100)
                                .tint(barColor(stats.cpuPercent))
                            Text(String(format: "Load: %.2f / %.2f / %.2f · Uptime: %@", stats.load1, stats.load5, stats.load15, formatUptime(stats.uptimeSec)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        // Memory & Swap
                        StatCard(title: "Memory & Swap", value: String(format: "%.1f%%", stats.memPercent), color: .green) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("RAM")
                                        .font(.caption.bold())
                                    Spacer()
                                    Text("\(formatKb(stats.memUsedKb)) / \(formatKb(stats.memTotalKb))")
                                        .font(.caption)
                                }
                                ProgressView(value: stats.memPercent, total: 100)
                                    .tint(barColor(stats.memPercent))

                                HStack {
                                    Text("Swap")
                                        .font(.caption.bold())
                                    Spacer()
                                    Text(stats.swapTotalKb > 0 ? "\(formatKb(stats.swapUsedKb)) / \(formatKb(stats.swapTotalKb))" : "Không có Swap")
                                        .font(.caption)
                                }
                                ProgressView(value: stats.swapPercent, total: 100)
                                    .tint(.purple)
                            }
                        }

                        // Network
                        StatCard(title: "Tốc độ mạng", value: "", color: .cyan) {
                            HStack {
                                Label(formatSpeed(stats.rxBytesPerSec), systemImage: "arrow.down")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.green)
                                Spacer()
                                Label(formatSpeed(stats.txBytesPerSec), systemImage: "arrow.up")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.cyan)
                            }
                            NetSparkline(rx: rxHistory, tx: txHistory)
                                .frame(height: 64)
                        }

                        // Disks
                        StatCard(title: "Disk", value: "\(stats.disks.count) mount", color: .orange) {
                            VStack(spacing: 10) {
                                ForEach(stats.disks) { disk in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(disk.mount)
                                                .font(.system(.caption, design: .monospaced).bold())
                                            Spacer()
                                            Text("\(formatKb(disk.usedKb)) / \(formatKb(disk.totalKb)) (\(Int(disk.percent))%)")
                                                .font(.caption)
                                        }
                                        ProgressView(value: disk.percent, total: 100)
                                            .tint(barColor(disk.percent))
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                } else {
                    Text("Chọn hoặc thêm server ở tab Hosts.")
                        .foregroundStyle(.secondary)
                        .padding(.top, 60)
                }
            }
            .navigationTitle("Monitor")
            .task(id: profile?.id) {
                await pollLoop()
            }
        }
    }

    private func pollLoop() async {
        guard let profile else { return }
        status = "Đang kết nối..."
        errorMsg = nil
        var prevCpu: CpuSample?
        var prevNet: NetSample?
        var prevDate: Date?

        do {
            let client = try await SSHConnector.connect(profile: profile)
            status = "Đang theo dõi"
            defer { Task { try? await client.close() } }

            while !Task.isCancelled {
                let buf = try await client.executeCommand(StatsParser.command)
                let raw = String(buffer: buf)
                let parsed = StatsParser.parse(raw: raw, prevCpu: &prevCpu, prevNet: &prevNet, prevTimestamp: &prevDate)
                await MainActor.run {
                    self.stats = parsed
                    self.rxHistory = (self.rxHistory + [parsed.rxBytesPerSec]).suffix(30)
                    self.txHistory = (self.txHistory + [parsed.txBytesPerSec]).suffix(30)
                }
                try await Task.sleep(for: .seconds(2))
            }
        } catch is CancellationError {
            // Task cancelled on tab/host change
        } catch {
            status = "Lỗi"
            errorMsg = error.localizedDescription
        }
    }

    private func barColor(_ pct: Double) -> Color {
        if pct >= 85 { return .red }
        if pct >= 65 { return .orange }
        return .green
    }

    private func formatKb(_ kb: Double) -> String {
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.0f MB", mb) }
        return String(format: "%.2f GB", mb / 1024)
    }

    private func formatSpeed(_ bps: Double) -> String {
        if bps < 1024 { return String(format: "%.0f B/s", bps) }
        let kb = bps / 1024
        if kb < 1024 { return String(format: "%.1f KB/s", kb) }
        return String(format: "%.2f MB/s", kb / 1024)
    }

    private func formatUptime(_ sec: Int) -> String {
        guard sec > 0 else { return "—" }
        let d = sec / 86400
        let h = (sec % 86400) / 3600
        let m = (sec % 3600) / 60
        return d > 0 ? "\(d)d \(h)h" : "\(h)h \(m)m"
    }
}

private struct StatCard<Content: View>: View {
    let title: String
    let value: String
    let color: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if !value.isEmpty {
                    Text(value).font(.headline).foregroundStyle(color)
                }
            }
            content()
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct NetSparkline: View {
    let rx: [Double]
    let tx: [Double]

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(1024, (rx + tx).max() ?? 1024)
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.4))
                linePath(data: rx, maxVal: maxVal, size: geo.size)
                    .stroke(.green, lineWidth: 2)
                linePath(data: tx, maxVal: maxVal, size: geo.size)
                    .stroke(.cyan, lineWidth: 2)
            }
        }
    }

    private func linePath(data: [Double], maxVal: Double, size: CGSize) -> Path {
        Path { path in
            guard data.count >= 2 else { return }
            for (idx, val) in data.enumerated() {
                let x = CGFloat(idx) / CGFloat(data.count - 1) * size.width
                let y = size.height - CGFloat(val / maxVal) * (size.height - 8) - 4
                if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
        }
    }
}
