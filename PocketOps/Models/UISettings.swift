import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case vi = "Tiếng Việt"
    case en = "English"

    var id: String { rawValue }
}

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

enum TerminalTheme: String, CaseIterable, Identifiable {
    case pureBlack = "Đen thuần (Pure Black)"
    case ubuntu = "Ubuntu"
    case matrix = "Matrix Green"
    case amber = "Amber CRT"
    case dracula = "Dracula Dark"
    case solarized = "Solarized Dark"

    var id: String { rawValue }

    var bgUIColor: UIColor {
        switch self {
        case .pureBlack, .matrix, .amber: return .black
        case .ubuntu: return UIColor(red: 0.188, green: 0.039, blue: 0.141, alpha: 1) // #300A24
        case .dracula: return UIColor(red: 0.11, green: 0.11, blue: 0.15, alpha: 1)
        case .solarized: return UIColor(red: 0.0, green: 0.169, blue: 0.212, alpha: 1)
        }
    }

    var fgUIColor: UIColor {
        switch self {
        case .pureBlack, .ubuntu: return UIColor(white: 0.96, alpha: 1)
        case .matrix: return UIColor(red: 0.15, green: 0.95, blue: 0.45, alpha: 1)
        case .amber: return UIColor(red: 1.0, green: 0.72, blue: 0.15, alpha: 1)
        case .dracula: return UIColor(red: 0.97, green: 0.97, blue: 0.95, alpha: 1)
        case .solarized: return UIColor(red: 0.576, green: 0.631, blue: 0.631, alpha: 1)
        }
    }
}

@MainActor
final class UISettings: ObservableObject {
    @AppStorage("ui_pure_black") var pureBlackBg: Bool = true
    @AppStorage("ui_accent") var accentRaw: String = AccentChoice.coral.rawValue
    @AppStorage("ui_poll_sec") var pollIntervalSec: Double = 2.0
    @AppStorage("status_auto_compact") var autoCompactStatus: Bool = true
    @AppStorage("bg_keep_alive") var keepAliveInBackground: Bool = false
    @AppStorage("host_tab_picker") var showTabHostPicker: Bool = true
    @AppStorage("host_select_in_place") var selectHostInPlace: Bool = true
    @AppStorage("app_lang") var languageRaw: String = AppLanguage.vi.rawValue

    var language: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .vi
    }

    func t(_ vi: String, _ en: String) -> String {
        language == .vi ? vi : en
    }

    @AppStorage("mon_cpu_matrix") var showCpuMatrix: Bool = true
    @AppStorage("mon_memory_cache") var showMemoryCache: Bool = true
    @AppStorage("mon_network") var showNetwork: Bool = true
    @AppStorage("mon_disk_io") var showDiskIO: Bool = true
    @AppStorage("mon_processes") var showProcesses: Bool = true

    @AppStorage("term_theme") var terminalThemeRaw: String = TerminalTheme.pureBlack.rawValue
    @AppStorage("term_font_size") var terminalFontSize: Double = 13.0
    @AppStorage("term_font_name") var terminalFontName: String = "Menlo"

    var terminalTheme: TerminalTheme {
        TerminalTheme(rawValue: terminalThemeRaw) ?? .pureBlack
    }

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
