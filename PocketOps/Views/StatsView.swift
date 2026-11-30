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
            ZStack {
                AppTheme.bg.ignoresSafeArea()

                ScrollView {
                    if let profile {
                        VStack(spacing: 14) {
                            // Server Hero Banner
                            OLEDCard {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(AppTheme.cyan.opacity(0.15))
                                            .frame(width: 44, height: 44)
                                        Image(systemName: "server.rack")
                                            .font(.title3)
                                            .foregroundStyle(AppTheme.cyan)
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(profile.name)
                                            .font(.headline)
                                        Text("\(profile.username)@\(profile.host):\(profile.sshPort)")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    StatusPill(
                                        text: status,
                                        color: status == "Đang theo dõi" ? AppTheme.emerald : (status == "Lỗi" ? AppTheme.red : AppTheme.amber),
                                        pulsing: status == "Đang theo dõi"
                                    )
                                }

                                Divider().overlay(AppTheme.border)

                                HStack {
                                    Label("Uptime: \(formatUptime(stats.uptimeSec))", systemImage: "clock")
                                    Spacer()
                                    Label(String(format: "Load: %.2f · %.2f · %.2f", stats.load1, stats.load5, stats.load15), systemImage: "gauge.medium")
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }

                            if let errorMsg {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(AppTheme.red)
                                    Text(errorMsg)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.red)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(AppTheme.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.red.opacity(0.3), lineWidth: 1))
                            }

                            // 2-Column Hero Ring Gauges: CPU & RAM
                            HStack(spacing: 12) {
                                MetricRingGauge(
                                    title: "CPU",
                                    subtitle: String(format: "Load %.2f", stats.load1),
                                    percent: stats.cpuPercent,
                                    color: AppTheme.usageColor(stats.cpuPercent),
                                    icon: "cpu"
                                )
                                MetricRingGauge(
                                    title: "RAM",
                                    subtitle: formatKb(stats.memUsedKb),
                                    percent: stats.memPercent,
                                    color: AppTheme.usageColor(stats.memPercent),
                                    icon: "memorychip"
                                )
                            }

                            // Memory & Swap Detail
                            OLEDCard {
                                HStack {
                                    Image(systemName: "memorychip")
                                        .foregroundStyle(AppTheme.emerald)
                                    Text("Memory & Swap")
                                        .font(.headline)
                                    Spacer()
                                }

                                VStack(spacing: 12) {
                                    UsageBarRow(
                                        label: "RAM",
                                        detail: "\(formatKb(stats.memUsedKb)) / \(formatKb(stats.memTotalKb))",
                                        percent: stats.memPercent,
                                        color: AppTheme.usageColor(stats.memPercent)
                                    )
                                    UsageBarRow(
                                        label: "Swap",
                                        detail: stats.swapTotalKb > 0 ? "\(formatKb(stats.swapUsedKb)) / \(formatKb(stats.swapTotalKb))" : "Không có Swap",
                                        percent: stats.swapPercent,
                                        color: AppTheme.violet
                                    )
                                }
                            }

                            // Network Speed + Smooth Bezier Chart
                            OLEDCard {
                                HStack {
                                    Image(systemName: "network")
                                        .foregroundStyle(AppTheme.cyan)
                                    Text("Tốc độ mạng")
                                        .font(.headline)
                                    Spacer()
                                    Text("2s/lần")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                HStack(spacing: 12) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.down.circle.fill")
                                            .foregroundStyle(AppTheme.emerald)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Tải xuống (RX)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Text(formatSpeed(stats.rxBytesPerSec))
                                                .font(.subheadline.bold().monospacedDigit())
                                                .foregroundStyle(AppTheme.emerald)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))

                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.up.circle.fill")
                                            .foregroundStyle(AppTheme.cyan)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Tải lên (TX)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Text(formatSpeed(stats.txBytesPerSec))
                                                .font(.subheadline.bold().monospacedDigit())
                                                .foregroundStyle(AppTheme.cyan)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                                }

                                SmoothNetChart(rx: rxHistory, tx: txHistory)
                                    .frame(height: 112)
                            }

                            // Disks
                            OLEDCard {
                                HStack {
                                    Image(systemName: "internaldrive")
                                        .foregroundStyle(AppTheme.amber)
                                    Text("Ổ đĩa (Disk)")
                                        .font(.headline)
                                    Spacer()
                                    Text("\(stats.disks.count) mount")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                VStack(spacing: 12) {
                                    ForEach(stats.disks) { disk in
                                        UsageBarRow(
                                            label: disk.mount,
                                            detail: "\(formatKb(disk.usedKb)) / \(formatKb(disk.totalKb)) (\(Int(disk.percent))%)",
                                            percent: disk.percent,
                                            color: AppTheme.usageColor(disk.percent),
                                            monospacedLabel: true
                                        )
                                    }
                                }
                            }
                        }
                        .padding(16)
                    } else {
                        VStack(spacing: 14) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 44))
                                .foregroundStyle(AppTheme.cyan.opacity(0.7))
                            Text("Chưa chọn server")
                                .font(.headline)
                            Text("Chuyển sang tab Hosts để thêm hoặc chọn server.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 100)
                        .padding(.horizontal, 32)
                    }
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

private struct UsageBarRow: View {
    let label: String
    let detail: String
    let percent: Double
    let color: Color
    var monospacedLabel: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(monospacedLabel ? .system(.caption, design: .monospaced).bold() : .caption.bold())
                Spacer()
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.75), color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, min(geo.size.width, geo.size.width * CGFloat(percent / 100))))
                        .animation(.easeOut(duration: 0.35), value: percent)
                }
            }
            .frame(height: 8)
        }
    }
}

private struct SmoothNetChart: View {
    let rx: [Double]
    let tx: [Double]

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(1024, (rx + tx).max() ?? 1024)
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.bg.opacity(0.75))

                VStack {
                    Divider().overlay(Color.white.opacity(0.06))
                    Spacer()
                    Divider().overlay(Color.white.opacity(0.06))
                    Spacer()
                    Divider().overlay(Color.white.opacity(0.06))
                }
                .padding(.vertical, 10)

                smoothAreaPath(data: rx, maxVal: maxVal, size: geo.size)
                    .fill(LinearGradient(colors: [AppTheme.emerald.opacity(0.35), AppTheme.emerald.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                smoothAreaPath(data: tx, maxVal: maxVal, size: geo.size)
                    .fill(LinearGradient(colors: [AppTheme.cyan.opacity(0.30), AppTheme.cyan.opacity(0.0)], startPoint: .top, endPoint: .bottom))

                smoothLinePath(data: rx, maxVal: maxVal, size: geo.size)
                    .stroke(AppTheme.emerald, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                smoothLinePath(data: tx, maxVal: maxVal, size: geo.size)
                    .stroke(AppTheme.cyan, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AppTheme.border, lineWidth: 1))
        }
    }

    private func points(data: [Double], maxVal: Double, size: CGSize) -> [CGPoint] {
        guard data.count >= 2 else { return [] }
        return data.enumerated().map { idx, val in
            let x = CGFloat(idx) / CGFloat(data.count - 1) * size.width
            let y = size.height - CGFloat(val / maxVal) * (size.height - 16) - 8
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
                path.addCurve(to: curr, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: curr.y))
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
                path.addCurve(to: curr, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: curr.y))
            }
            path.addLine(to: CGPoint(x: pts.last!.x, y: size.height))
            path.closeSubpath()
        }
    }
}
