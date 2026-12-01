import Foundation

struct SavedCommand: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var command: String
    var autoEnter: Bool = true
}

@MainActor
final class CommandStore: ObservableObject {
    @Published var commands: [SavedCommand] = [] {
        didSet { save() }
    }

    private let storageKey = "pocketops_saved_commands_v1"

    init() {
        load()
    }

    func add(_ item: SavedCommand) {
        commands.append(item)
    }

    func update(_ item: SavedCommand) {
        if let idx = commands.firstIndex(where: { $0.id == item.id }) {
            commands[idx] = item
        }
    }

    func delete(at offsets: IndexSet) {
        commands.remove(atOffsets: offsets)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(commands) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([SavedCommand].self, from: data) {
            commands = decoded
        } else {
            commands = [
                SavedCommand(title: "Disk Usage", command: "df -h", autoEnter: true),
                SavedCommand(title: "Docker PS", command: "docker ps", autoEnter: true),
                SavedCommand(title: "Top / Htop", command: "htop || top", autoEnter: true)
            ]
        }
    }
}
