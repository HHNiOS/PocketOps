import WidgetKit
import SwiftUI

struct WidgetServerSnapshot: Codable, Identifiable {
    let id: String
    let name: String
    let host: String
    let cpuPercent: Double
    let memPercent: Double
    let memText: String
    let rxSpeed: String
    let txSpeed: String
    let diskPercent: Double
    let uptime: String
    let updatedAt: Date
}

struct ServerEntry: TimelineEntry {
    let date: Date
    let servers: [WidgetServerSnapshot]
}

struct ServerTimelineProvider: TimelineProvider {
    private let appGroupID = "group.com.pocketops.app"
    private let storageKey = "pocketops_widget_snapshots_v1"

    func placeholder(in context: Context) -> ServerEntry {
        ServerEntry(date: Date(), servers: [
            WidgetServerSnapshot(
                id: "sample",
                name: "My Server",
                host: "192.168.1.10",
                cpuPercent: 18,
                memPercent: 34,
                memText: "2.6G / 8.0G",
                rxSpeed: "12K/s",
                txSpeed: "8K/s",
                diskPercent: 48,
                uptime: "5D",
                updatedAt: Date()
            )
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (ServerEntry) -> Void) {
        let list = loadSnapshots()
        completion(ServerEntry(date: Date(), servers: list.isEmpty ? placeholder(in: context).servers : list))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ServerEntry>) -> Void) {
        let list = loadSnapshots()
        let entry = ServerEntry(date: Date(), servers: list)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadSnapshots() -> [WidgetServerSnapshot] {
        let defaults = UserDefaults(suiteName: appGroupID) ?? UserDefaults.standard
        guard let data = defaults.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([WidgetServerSnapshot].self, from: data) else {
            return []
        }
        return list
    }
}

struct PocketOpsWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: ServerEntry

    private let coral = Color(red: 0.96, green: 0.36, blue: 0.24)

    var body: some View {
        if entry.servers.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "server.rack")
                    .font(.title2)
                    .foregroundStyle(coral)
                Text("PocketOps")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Mở app để cập nhật thông số")
                    .font(.caption2)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .containerBackground(Color(white: 0.05), for: .widget)
        } else if family == .systemSmall {
            smallView(entry.servers[0])
                .containerBackground(Color(white: 0.05), for: .widget)
        } else {
            mediumView(Array(entry.servers.prefix(2)))
                .containerBackground(Color(white: 0.05), for: .widget)
        }
    }

    @ViewBuilder
    private func smallView(_ s: WidgetServerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text(s.name)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("CPU")
                        .font(.caption2)
                        .foregroundStyle(.gray)
                    Spacer()
                    Text("\(Int(s.cpuPercent))%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(usageColor(s.cpuPercent))
                }
                ProgressView(value: s.cpuPercent, total: 100)
                    .tint(usageColor(s.cpuPercent))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("RAM")
                        .font(.caption2)
                        .foregroundStyle(.gray)
                    Spacer()
                    Text("\(Int(s.memPercent))%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(usageColor(s.memPercent))
                }
                ProgressView(value: s.memPercent, total: 100)
                    .tint(usageColor(s.memPercent))
            }

            Spacer(minLength: 0)

            HStack {
                Text("↓\(s.rxSpeed)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.green)
                Spacer()
                Text("↑\(s.txSpeed)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(coral)
            }
        }
    }

    @ViewBuilder
    private func mediumView(_ list: [WidgetServerSnapshot]) -> some View {
        if list.count == 1 {
            let s = list[0]
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle().fill(Color.green).frame(width: 8, height: 8)
                    Text(s.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text("· \(s.host)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.gray)
                        .lineLimit(1)
                    Spacer()
                    Text(s.uptime)
                        .font(.caption2.bold())
                        .foregroundStyle(coral)
                }

                HStack(spacing: 14) {
                    metricRing("CPU", pct: s.cpuPercent)
                    metricRing("RAM", pct: s.memPercent)
                    metricRing("Disk", pct: s.diskPercent)

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("↓ \(s.rxSpeed)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.green)
                        Text("↑ \(s.txSpeed)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(coral)
                        Text(s.memText)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.gray)
                    }
                }
            }
        } else {
            HStack(spacing: 12) {
                ForEach(list) { s in
                    smallView(s)
                        .padding(8)
                        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func metricRing(_ label: String, pct: Double) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0, pct / 100))))
                    .stroke(usageColor(pct), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(pct))%")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.gray)
        }
    }

    private func usageColor(_ pct: Double) -> Color {
        if pct >= 85 { return .red }
        if pct >= 65 { return .orange }
        return .green
    }
}

@main
struct PocketOpsWidget: Widget {
    let kind: String = "PocketOpsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ServerTimelineProvider()) { entry in
            PocketOpsWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("PocketOps Monitor")
        .description("Theo dõi CPU, RAM, Disk và tốc độ mạng server.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
