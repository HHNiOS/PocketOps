import SwiftUI

enum AccentChoice: String, CaseIterable, Identifiable {
    case coral = "Đỏ cam (ServerCat)"
    case cyan = "Xanh Cyan"
    case green = "Xanh lá"
    case blue = "Xanh dương"
    case purple = "Tím"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .coral: return Color(red: 0.96, green: 0.36, blue: 0.24)
        case .cyan: return .cyan
        case .green: return .green
        case .blue: return .blue
        case .purple: return .purple
        }
    }
}

@MainActor
final class UISettings: ObservableObject {
    @AppStorage("ui_pure_black") var pureBlackBg: Bool = true
    @AppStorage("ui_accent") var accentRaw: String = AccentChoice.coral.rawValue
    @AppStorage("ui_poll_sec") var pollIntervalSec: Double = 2.0

    @AppStorage("mon_cpu_matrix") var showCpuMatrix: Bool = true
    @AppStorage("mon_memory_cache") var showMemoryCache: Bool = true
    @AppStorage("mon_network") var showNetwork: Bool = true
    @AppStorage("mon_disk_io") var showDiskIO: Bool = true
    @AppStorage("mon_processes") var showProcesses: Bool = true

    var accent: Color {
        (AccentChoice(rawValue: accentRaw) ?? .coral).color
    }

    var backgroundColor: Color {
        pureBlackBg ? .black : Color(.systemGroupedBackground)
    }

    var cardColor: Color {
        pureBlackBg ? Color(white: 0.10) : Color(.secondarySystemGroupedBackground)
    }
}
