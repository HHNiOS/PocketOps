import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var ui: UISettings

    var body: some View {
        NavigationStack {
            Form {
                Section(ui.t("Ngôn ngữ", "Language")) {
                    Picker(ui.t("Ngôn ngữ hiển thị", "Display Language"), selection: $ui.languageRaw) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.rawValue).tag(lang.rawValue)
                        }
                    }
                }

                Section(ui.t("Giao diện (Native iOS)", "Appearance (Native iOS)")) {
                    Toggle(ui.t("Nền đen thuần (Pure Black)", "Pure Black Background"), isOn: $ui.pureBlackBg)
                    Toggle(ui.t("Thu gọn Status khi có ≥ 2 server", "Auto-compact Status (≥ 2 servers)"), isOn: $ui.autoCompactStatus)
                    Toggle(ui.t("Giữ kết nối khi chạy ngầm", "Keep Alive in Background"), isOn: $ui.keepAliveInBackground)
                    Picker(ui.t("Màu nhấn", "Accent Color"), selection: $ui.accentRaw) {
                        ForEach(AccentChoice.allCases) { choice in
                            Text(choice.rawValue).tag(choice.rawValue)
                        }
                    }
                }

                Section(ui.t("Chọn máy chủ (Hosts)", "Server Switching")) {
                    Toggle(ui.t("Đổi máy chủ ngay trong từng tab (SSH/VNC/Tệp)", "Switch server inside each tab (SSH/VNC/Files)"), isOn: $ui.showTabHostPicker)
                    Toggle(ui.t("Chọn Active tại chỗ trong tab Máy chủ", "Select Active in-place in Hosts tab"), isOn: $ui.selectHostInPlace)
                }

                Section(ui.t("Tần suất cập nhật", "Refresh Interval")) {
                    Picker(ui.t("Chu kỳ lấy thông số", "Poll Interval"), selection: $ui.pollIntervalSec) {
                        Text(ui.t("1 giây", "1s")).tag(1.0)
                        Text(ui.t("2 giây", "2s")).tag(2.0)
                        Text(ui.t("3 giây", "3s")).tag(3.0)
                        Text(ui.t("5 giây", "5s")).tag(5.0)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Terminal (SSH)") {
                    Picker(ui.t("Phong cách màu", "Color Theme"), selection: $ui.terminalThemeRaw) {
                        ForEach(TerminalTheme.allCases) { t in
                            Text(t.rawValue).tag(t.rawValue)
                        }
                    }
                    Picker(ui.t("Kiểu chữ", "Font Family"), selection: $ui.terminalFontName) {
                        Text("Menlo").tag("Menlo")
                        Text("Courier New").tag("CourierNewPSMT")
                        Text("SF Mono").tag("SFMono-Regular")
                    }
                    Stepper(ui.t("Cỡ chữ: \(Int(ui.terminalFontSize)) pt", "Font Size: \(Int(ui.terminalFontSize)) pt"), value: $ui.terminalFontSize, in: 10...22, step: 1)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle().fill(Color.red.opacity(0.85)).frame(width: 8, height: 8)
                            Circle().fill(Color.yellow.opacity(0.85)).frame(width: 8, height: 8)
                            Circle().fill(Color.green.opacity(0.85)).frame(width: 8, height: 8)
                            Spacer()
                            Text("\(ui.terminalFontName) · \(Int(ui.terminalFontSize))pt")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.bottom, 4)

                        Text("""
weans@server:~$ uptime -p
up 12 days, 4 hours
weans@server:~$ free -h
Mem:  7.8Gi total, 1.8Gi used
weans@server:~$ █
""")
                        .font(previewFont)
                        .foregroundStyle(Color(ui.terminalTheme.fgUIColor))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(Color(ui.terminalTheme.bgUIColor), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12), lineWidth: 1))
                }

                Section(ui.t("Tùy chỉnh các Monitor hiển thị", "Visible Monitors")) {
                    Toggle("CPU Matrix & Load (SYS / USER / IOWAIT)", isOn: $ui.showCpuMatrix)
                    Toggle("Memory, Page Cache & Swap", isOn: $ui.showMemoryCache)
                    Toggle("Network Speed & Total Traffic", isOn: $ui.showNetwork)
                    Toggle("Disk Usage & R/W Speed", isOn: $ui.showDiskIO)
                    Toggle("Top Processes (CPU / MEM)", isOn: $ui.showProcesses)
                }

                Section(ui.t("Liên hệ & Tác giả", "Contact & Author")) {
                    HStack(spacing: 12) {
                        Image("AuthorAvatar")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(ui.accent.opacity(0.6), lineWidth: 1.5))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("HHNiOS")
                                .font(.headline)
                            Text("PocketOps · iOS")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)

                    Link(destination: URL(string: "https://hhnios.io.vn")!) {
                        Label("Website · hhnios.io.vn", systemImage: "globe")
                    }
                    Link(destination: URL(string: "https://github.com/HHNiOS/PocketOps")!) {
                        Label("GitHub · HHNiOS/PocketOps", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
            .navigationTitle(ui.t("Tùy chỉnh UI", "Settings"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ui.t("Xong", "Done")) { dismiss() }
                }
            }
        }
    }

    private var previewFont: Font {
        let size = CGFloat(ui.terminalFontSize)
        if ui.terminalFontName == "SFMono-Regular" {
            return .system(size: size, design: .monospaced)
        }
        return .custom(ui.terminalFontName, size: size)
    }
}
