import Foundation
import WidgetKit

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

enum WidgetSnapshotStore {
    static let appGroupID = "group.com.pocketops.app"
    static let storageKey = "pocketops_widget_snapshots_v1"

    static func save(
        id: UUID,
        name: String,
        host: String,
        stats: ServerStats,
        rxText: String,
        txText: String,
        memText: String,
        uptimeText: String
    ) {
        var list = loadAll()
        let diskPct = stats.disks.first?.percent ?? 0
        let snap = WidgetServerSnapshot(
            id: id.uuidString,
            name: name,
            host: host,
            cpuPercent: stats.cpuPercent,
            memPercent: stats.memPercent,
            memText: memText,
            rxSpeed: rxText,
            txSpeed: txText,
            diskPercent: diskPct,
            uptime: uptimeText,
            updatedAt: Date()
        )
        if let idx = list.firstIndex(where: { $0.id == snap.id }) {
            list[idx] = snap
        } else {
            list.append(snap)
        }
        if let data = try? JSONEncoder().encode(list) {
            let defaults = UserDefaults(suiteName: appGroupID) ?? UserDefaults.standard
            defaults.set(data, forKey: storageKey)
            WidgetCenter.shared.reloadTimelines(ofKind: "PocketOpsWidget")
        }
    }

    static func loadAll() -> [WidgetServerSnapshot] {
        let defaults = UserDefaults(suiteName: appGroupID) ?? UserDefaults.standard
        guard let data = defaults.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([WidgetServerSnapshot].self, from: data) else {
            return []
        }
        return list
    }
}
