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
    var useCloudflareAccess: Bool = false
    var cfClientId: String = ""
    var cfClientSecret: String = ""

    enum CodingKeys: String, CodingKey {
        case id, name, host, sshPort, username, password, privateKey
        case vncPort, vncPassword, vncOverSsh
        case useCloudflareAccess, cfClientId, cfClientSecret
    }

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        sshPort: Int = 22,
        username: String = "root",
        password: String = "",
        privateKey: String = "",
        vncPort: Int = 5900,
        vncPassword: String = "",
        vncOverSsh: Bool = true,
        useCloudflareAccess: Bool = false,
        cfClientId: String = "",
        cfClientSecret: String = ""
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.sshPort = sshPort
        self.username = username
        self.password = password
        self.privateKey = privateKey
        self.vncPort = vncPort
        self.vncPassword = vncPassword
        self.vncOverSsh = vncOverSsh
        self.useCloudflareAccess = useCloudflareAccess
        self.cfClientId = cfClientId
        self.cfClientSecret = cfClientSecret
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        host = try c.decode(String.self, forKey: .host)
        sshPort = try c.decodeIfPresent(Int.self, forKey: .sshPort) ?? 22
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? "root"
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
        privateKey = try c.decodeIfPresent(String.self, forKey: .privateKey) ?? ""
        vncPort = try c.decodeIfPresent(Int.self, forKey: .vncPort) ?? 5900
        vncPassword = try c.decodeIfPresent(String.self, forKey: .vncPassword) ?? ""
        vncOverSsh = try c.decodeIfPresent(Bool.self, forKey: .vncOverSsh) ?? true
        useCloudflareAccess = try c.decodeIfPresent(Bool.self, forKey: .useCloudflareAccess) ?? false
        cfClientId = try c.decodeIfPresent(String.self, forKey: .cfClientId) ?? ""
        cfClientSecret = try c.decodeIfPresent(String.self, forKey: .cfClientSecret) ?? ""
    }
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
