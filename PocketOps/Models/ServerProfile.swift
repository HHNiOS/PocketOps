import Foundation

struct ServerProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var sshPort: Int = 22
    var username: String = "root"
    var password: String = ""
    var privateKey: String = ""
    var vncPort: Int = 5900
    var vncPassword: String = ""
    var vncOverSsh: Bool = true
}

@MainActor
final class HostStore: ObservableObject {
    @Published var hosts: [ServerProfile] = [] {
        didSet { save() }
    }
    @Published var activeHostID: UUID?
    @Published var pendingSshCommand: String?

    private let storageKey = "pocketops_ios_hosts_v1"

    init() {
        load()
        activeHostID = hosts.first?.id
    }

    var activeHost: ServerProfile? {
        hosts.first { $0.id == activeHostID }
    }

    func add(_ profile: ServerProfile) {
        hosts.insert(profile, at: 0)
        activeHostID = profile.id
    }

    func update(_ profile: ServerProfile) {
        if let idx = hosts.firstIndex(where: { $0.id == profile.id }) {
            hosts[idx] = profile
        }
    }

    func delete(at offsets: IndexSet) {
        hosts.remove(atOffsets: offsets)
        if let active = activeHostID, !hosts.contains(where: { $0.id == active }) {
            activeHostID = hosts.first?.id
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(hosts) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([ServerProfile].self, from: data) else {
            return
        }
        hosts = decoded
    }
}
