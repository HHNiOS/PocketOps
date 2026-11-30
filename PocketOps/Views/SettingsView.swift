import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var ui: UISettings

    var body: some View {
        NavigationStack {
            Form {
                Section("Giao diện (Native iOS)") {
                    Toggle("Nền đen thuần (Pure Black)", isOn: $ui.pureBlackBg)
                    Toggle("Thu gọn Status khi có ≥ 2 server", isOn: $ui.autoCompactStatus)
                    Picker("Màu nhấn", selection: $ui.accentRaw) {
                        ForEach(AccentChoice.allCases) { choice in
                            Text(choice.rawValue).tag(choice.rawValue)
                        }
                    }
                }

                Section("Tần suất cập nhật") {
                    Picker("Chu kỳ lấy thông số", selection: $ui.pollIntervalSec) {
                        Text("1 giây").tag(1.0)
                        Text("2 giây").tag(2.0)
                        Text("3 giây").tag(3.0)
                        Text("5 giây").tag(5.0)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Terminal (SSH)") {
                    Picker("Phong cách màu", selection: $ui.terminalThemeRaw) {
                        ForEach(TerminalTheme.allCases) { t in
                            Text(t.rawValue).tag(t.rawValue)
                        }
                    }
                    Picker("Kiểu chữ", selection: $ui.terminalFontName) {
                        Text("Menlo").tag("Menlo")
                        Text("Courier New").tag("CourierNewPSMT")
                        Text("SF Mono").tag("SFMono-Regular")
                    }
                    Stepper("Cỡ chữ: \(Int(ui.terminalFontSize)) pt", value: $ui.terminalFontSize, in: 10...22, step: 1)
                }

                Section("Tùy chỉnh các Monitor hiển thị") {
                    Toggle("CPU Matrix & Load (SYS / USER / IOWAIT)", isOn: $ui.showCpuMatrix)
                    Toggle("Memory, Page Cache & Swap", isOn: $ui.showMemoryCache)
                    Toggle("Network Speed & Total Traffic", isOn: $ui.showNetwork)
                    Toggle("Disk Usage & R/W Speed", isOn: $ui.showDiskIO)
                    Toggle("Top Processes (CPU / MEM)", isOn: $ui.showProcesses)
                }
            }
            .navigationTitle("Tùy chỉnh UI")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
