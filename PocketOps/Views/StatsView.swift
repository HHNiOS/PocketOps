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
                        HStack(spacing: 10) {
                            Circle()
                                .fill(status == "Đang theo dõi" ? Color.green : Color.orange)
                                .frame(width: 9, height: 9)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.name)
                                    .font(.subheadline.bold())
                                Text("\(profile.username)@\(profile.host)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(status)
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .padding(.horizontal, 4)

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        }

                        // CPU
                        StatCard(title: "CPU & Load", icon: "cpu", value: String(format: "%.1f%%", stats.cpuPercent), color: .cyan) {
                            ProgressView(value: stats.cpuPercent, total: 100)
                                .tint(barColor(stats.cpuPercent))
                            Text(String(format: "Load: %.2f / %.2f / %.2f · Uptime: %@", stats.load1, stats.load5, stats.load15, formatUptime(stats.uptimeSec)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        // Memory & Swap
                        StatCard(title: "Memory & Swap", icon: "memorychip", value: String(format: "%.1f%%", stats.memPercent), color: .green) {
                            VStack(alignment: .leading, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("RAM").font(.caption.bold())
                                        Spacer()
                                        Text("\(formatKb(stats.memUsedKb)) / \(formatKb(stats.memTotalKb))")
                                            .font(.caption.monospacedDigit())
                                    }
                                    ProgressView(value: stats.memPercent, total: 100)
                                        .tint(barColor(stats.memPercent))
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Swap").font(.caption.bold())
                                        Spacer()
                                        Text(stats.swapTotalKb > 0 ? "\(formatKb(stats.swapUsedKb)) / \(formatKb(stats.swapTotalKb))" : "Không có Swap")
                                            .font(.caption.monospacedDigit())
                                    }
                                    ProgressView(value: stats.swapPercent, total: 100)
                                        .tint(.purple)
                                }
                            }
                        }

                        // Network
                        StatCard(title: "Tốc độ mạng", icon: "network", value: "", color: .cyan) {
                            HStack {
                                Label(formatSpeed(stats.rxBytesPerSec), systemImage: "arrow.down.circle.fill")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.green)
                                Spacer()
                                Label(formatSpeed(stats.txBytesPerSec), systemImage: "arrow.up.circle.fill")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.cyan)
                            }
                            SmoothNetChart(rx: rxHistory, tx: txHistory)
                                .frame(height: 96)
                        }

                        // Disks
                        StatCard(title: "Disk", icon: "internaldrive", value: "\(stats.disks.count) mount", color: .orange) {
                            VStack(spacing: 10) {
                                ForEach(stats.disks) { disk in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(disk.mount)
                                                .font(.system(.caption, design: .monospaced).bold())
                                            Spacer()
                                            Text("\(formatKb(disk.usedKb)) / \(formatKb(disk.totalKb)) (\(Int(disk.percent))%)")
                                                .font(.caption.monospacedDigit())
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
                    VStack(spacing: 10) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Chọn hoặc thêm server ở tab Hosts.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 80)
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
    let icon: String
    let value: String
    let color: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                    .frame(width: 28, height: 28)
                    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                Text(title).font(.headline)
                Spacer()
                if !value.isEmpty {
                    Text(value).font(.headline.monospacedDigit()).foregroundStyle(color)
                }
            }
            content()
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct SmoothNetChart: View {
    let rx: [Double]
    let tx: [Double]

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(1024, (rx + tx).max() ?? 1024)
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.35))

                // Subtle horizontal grid lines
                VStack {
                    Divider().opacity(0.25)
                    Spacer()
                    Divider().opacity(0.25)
                    Spacer()
                    Divider().opacity(0.25)
                }
                .padding(.vertical, 8)

                // Area fills
                smoothAreaPath(data: rx, maxVal: maxVal, size: geo.size)
                    .fill(LinearGradient(colors: [.green.opacity(0.32), .green.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                smoothAreaPath(data: tx, maxVal: maxVal, size: geo.size)
                    .fill(LinearGradient(colors: [.cyan.opacity(0.28), .cyan.opacity(0.0)], startPoint: .top, endPoint: .bottom))

                // Smooth Bezier strokes
                smoothLinePath(data: rx, maxVal: maxVal, size: geo.size)
                    .stroke(.green, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                smoothLinePath(data: tx, maxVal: maxVal, size: geo.size)
                    .stroke(.cyan, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func points(data: [Double], maxVal: Double, size: CGSize) -> [CGPoint] {
        guard data.count >= 2 else { return [] }
        return data.enumerated().map { idx, val in
            let x = CGFloat(idx) / CGFloat(data.count - 1) * size.width
            let y = size.height - CGFloat(val / maxVal) * (size.height - 14) - 6
            return CGPoint(x: x, y: y)
        }
    }

    private func smoothLinePath(data: [Double], maxVal: Double, size: CGSize) -> Path {
        let pts = points(data: data, maxVal: maxVal, size: size)
        return Path { path in
            guard pts.count >= 2 else { return }
            path.move(to: pts[0])
            for i in 1..<pts.count {
                let prev = pts[i - 1]
                let curr = pts[i]
                let midX = (prev.x + curr.x) / 2
                path.addCurve(
                    to: curr,
                    control1: CGPoint(x: midX, y: prev.y),
                    control2: CGPoint(x: midX, y: curr.y)
                )
            }
        }
    }

    private func smoothAreaPath(data: [Double], maxVal: Double, size: CGSize) -> Path {
        let pts = points(data: data, maxVal: maxVal, size: size)
        return Path { path in
            guard pts.count >= 2 else { return }
            path.move(to: CGPoint(x: pts[0].x, y: size.height))
            path.addLine(to: pts[0])
            for i in 1..<pts.count {
                let prev = pts[i - 1]
                let curr = pts[i]
                let midX = (prev.x + curr.x) / 2
                path.addCurve(
                    to: curr,
                    control1: CGPoint(x: midX, y: prev.y),
                    control2: CGPoint(x: midX, y: curr.y)
                )
            }
            path.addLine(to: CGPoint(x: pts.last!.x, y: size.height))
            path.closeSubpath()
        }
    }
}
