import SwiftUI
import SwiftTerm
import Citadel
import NIO

struct SSHTabItem: Identifiable {
    let id = UUID()
    var title: String
    let session: SSHSessionModel
}

struct SSHView: View {
    let profile: ServerProfile?
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings
    @StateObject private var commandStore = CommandStore()
    @State private var tabs: [SSHTabItem] = [SSHTabItem(title: "#1", session: SSHSessionModel())]
    @State private var activeTabID: UUID?
    @State private var showingSnippets = false
    @State private var selectableBufferText: SelectableBuffer?

    private var activeTab: SSHTabItem? {
        tabs.first { $0.id == activeTabID } ?? tabs.first
    }

    var body: some View {
        VStack(spacing: 0) {
            // Multi-Tab Bar + Host Picker + Reconnect
            HStack(spacing: 8) {
                HostPickerPill()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tabs) { tab in
                            let isSelected = tab.id == activeTab?.id
                            HStack(spacing: 6) {
                                Button {
                                    activeTabID = tab.id
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(tab.session.status == "Đã kết nối" ? Color.green : Color.orange)
                                            .frame(width: 6, height: 6)
                                        Text(tab.title)
                                            .font(.caption.bold().monospaced())
                                    }
                                }
                                .buttonStyle(.plain)

                                if tabs.count > 1 {
                                    Button {
                                        closeTab(tab.id)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isSelected ? ui.accent.opacity(0.22) : Color(.tertiarySystemFill), in: Capsule())
                            .overlay(
                                Capsule().stroke(isSelected ? ui.accent.opacity(0.6) : Color.clear, lineWidth: 1)
                            )
                        }

                        Button {
                            addTab()
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.bold())
                                .padding(7)
                                .background(Color(.tertiarySystemFill), in: Circle())
                        }
                    }
                }

                Button {
                    if let profile, let tab = activeTab {
                        tab.session.connect(profile: profile)
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.bold())
                        .padding(6)
                        .background(ui.accent.opacity(0.16), in: Circle())
                        .foregroundStyle(ui.accent)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(ui.cardColor)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.white.opacity(0.08)), alignment: .bottom)

            // Keep all terminal views alive in ZStack so switching tabs preserves state
            ZStack {
                ForEach(tabs) { tab in
                    let isSelected = tab.id == activeTab?.id
                    SwiftTermRepresentable(
                        session: tab.session,
                        ui: ui,
                        onLongPressSelect: { openNativeSelector() }
                    )
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .background(Color(ui.terminalTheme.bgUIColor))

            // Single Bottom Quick-Key Bar (only 1 Hide Keyboard button)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        dismissKeyboard()
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(ui.accent)
                    }
                    Button {
                        showingSnippets = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "bolt.fill")
                            Text(ui.t("Lệnh lưu", "Snippets"))
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(ui.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(ui.accent)
                    }
                    KeyButton("ESC", accent: ui.accent) { activeTab?.session.send("\u{1b}") }
                    KeyButton("TAB", accent: ui.accent) { activeTab?.session.send("\t") }
                    KeyButton("CTRL", active: activeTab?.session.ctrlSticky ?? false, accent: ui.accent) {
                        activeTab?.session.ctrlSticky.toggle()
                    }
                    KeyButton("↑", accent: ui.accent) { activeTab?.session.send("\u{1b}[A") }
                    KeyButton("↓", accent: ui.accent) { activeTab?.session.send("\u{1b}[B") }
                    KeyButton("←", accent: ui.accent) { activeTab?.session.send("\u{1b}[D") }
                    KeyButton("→", accent: ui.accent) { activeTab?.session.send("\u{1b}[C") }
                    KeyButton("|", accent: ui.accent) { activeTab?.session.send("|") }
                    KeyButton("/", accent: ui.accent) { activeTab?.session.send("/") }
                    KeyButton("~", accent: ui.accent) { activeTab?.session.send("~") }
                    KeyButton("Ctrl+C", accent: ui.accent) { activeTab?.session.send("\u{03}") }
                    KeyButton(ui.t("Chọn chữ", "Select"), accent: ui.accent) {
                        openNativeSelector()
                    }
                    KeyButton("Paste", accent: ui.accent) {
                        if let text = UIPasteboard.general.string {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            activeTab?.session.send(text)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            }
            .background(ui.cardColor)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.white.opacity(0.08)), alignment: .top)
        }
        .background(ui.backgroundColor)
        .onChange(of: profile?.id) {
            if let profile, let tab = activeTab {
                tab.session.connect(profile: profile)
            }
        }
        .onChange(of: store.pendingSshCommand) {
            flushPendingCommand()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                dismissKeyboard()
                activeTab?.session.terminalView?.setNeedsLayout()
            }
        }
        .onAppear {
            if activeTabID == nil { activeTabID = tabs.first?.id }
            if let profile, let tab = activeTab, !tab.session.hasConnectedOnce {
                tab.session.connect(profile: profile)
            }
            flushPendingCommand()
        }
        .sheet(isPresented: $showingSnippets) {
            SavedCommandsSheet(commandStore: commandStore, ui: ui) { cmd in
                let payload = cmd.autoEnter ? "\(cmd.command)\n" : cmd.command
                activeTab?.session.send(payload)
            }
        }
        .sheet(item: $selectableBufferText) { item in
            NativeSelectSheet(text: item.text, ui: ui)
        }
    }

    private func openNativeSelector() {
        guard let tv = activeTab?.session.terminalView else { return }
        let data = tv.getTerminal().getBufferAsData(kind: .normal, encoding: .utf8)
        let str = String(data: data, encoding: .utf8) ?? ""
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        selectableBufferText = SelectableBuffer(text: str)
    }

    private func addTab() {
        let nextNum = tabs.count + 1
        let newTab = SSHTabItem(title: "#\(nextNum)", session: SSHSessionModel())
        tabs.append(newTab)
        activeTabID = newTab.id
        if let profile {
            newTab.session.connect(profile: profile)
        }
    }

    private func closeTab(_ id: UUID) {
        if let idx = tabs.firstIndex(where: { $0.id == id }) {
            tabs[idx].session.disconnect()
            tabs.remove(at: idx)
            if activeTabID == id {
                activeTabID = tabs.last?.id
            }
        }
    }

    private func flushPendingCommand() {
        guard let cmd = store.pendingSshCommand, !cmd.isEmpty, let tab = activeTab else { return }
        tab.session.sendOrQueue(cmd)
        store.pendingSshCommand = nil
    }

    private func dismissKeyboard() {
        _ = activeTab?.session.terminalView?.resignFirstResponder()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct KeyButton: View {
    let title: String
    var active: Bool = false
    let accent: SwiftUI.Color
    let action: () -> Void

    init(_ title: String, active: Bool = false, accent: SwiftUI.Color, action: @escaping () -> Void) {
        self.title = title
        self.active = active
        self.accent = accent
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(active ? accent : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(active ? .black : .primary)
    }
}

@MainActor
final class SSHSessionModel: ObservableObject {
    @Published var status = "Chưa kết nối"
    @Published var ctrlSticky = false
    var hasConnectedOnce = false

    weak var terminalView: TerminalView?
    private var task: Task<Void, Never>?
    private var stdinWriter: TTYStdinWriter?
    private var queuedCommand: String?

    func sendOrQueue(_ cmd: String) {
        if stdinWriter != nil {
            send(cmd)
        } else {
            queuedCommand = cmd
        }
    }

    func disconnect() {
        task?.cancel()
        task = nil
        stdinWriter = nil
        status = "Đã ngắt"
    }

    func connect(profile: ServerProfile) {
        hasConnectedOnce = true
        task?.cancel()
        status = "Đang kết nối..."
        terminalView?.feed(text: "\r\n\u{1b}[36mConnecting to \(profile.username)@\(profile.host)...\u{1b}[0m\r\n")

        task = Task {
            do {
                let conn = try await SSHConnector.connectManaged(profile: profile)
                status = "Đã kết nối"
                let cols = terminalView?.getTerminal().cols ?? 80
                let rows = terminalView?.getTerminal().rows ?? 24

                try await conn.client.withPTY(
                    .init(wantReply: true, term: "xterm-256color", terminalCharacterWidth: cols, terminalRowHeight: rows, terminalPixelWidth: 0, terminalPixelHeight: 0, terminalModes: .init([:]))
                ) { inbound, outbound in
                    await MainActor.run {
                        self.stdinWriter = outbound
                        if let q = self.queuedCommand {
                            self.queuedCommand = nil
                            self.send(q)
                        }
                    }
                    if let tvCols = await MainActor.run(body: { self.terminalView?.getTerminal().cols }),
                       let tvRows = await MainActor.run(body: { self.terminalView?.getTerminal().rows }) {
                        try? await outbound.changeSize(cols: max(10, tvCols), rows: max(5, tvRows), pixelWidth: 0, pixelHeight: 0)
                    }
                    for try await chunk in inbound {
                        switch chunk {
                        case .stdout(let buf), .stderr(let buf):
                            let bytes = Array(buf.readableBytesView)
                            await MainActor.run {
                                self.terminalView?.feed(byteArray: bytes[...])
                            }
                        }
                    }
                }
                await MainActor.run { self.status = "Đã ngắt" }
                await conn.close()
            } catch {
                await MainActor.run {
                    self.status = "Lỗi"
                    self.terminalView?.feed(text: "\r\n\u{1b}[31m[Error] \(error.localizedDescription)\u{1b}[0m\r\n")
                }
            }
        }
    }

    func send(_ text: String) {
        guard let writer = stdinWriter else { return }
        var out = text
        if ctrlSticky, out.count == 1, let scalar = out.uppercased().unicodeScalars.first {
            if scalar.value >= 64 && scalar.value <= 95 {
                out = String(UnicodeScalar(scalar.value - 64)!)
            }
            ctrlSticky = false
        }
        Task {
            try? await writer.write(ByteBuffer(string: out))
        }
    }

    func resize(cols: Int, rows: Int) {
        guard let writer = stdinWriter else { return }
        Task {
            try? await writer.changeSize(
                cols: max(10, cols),
                rows: max(5, rows),
                pixelWidth: 0,
                pixelHeight: 0
            )
        }
    }
}

private struct SwiftTermRepresentable: UIViewRepresentable {
    @ObservedObject var session: SSHSessionModel
    @ObservedObject var ui: UISettings
    var onLongPressSelect: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, onLongPressSelect: onLongPressSelect)
    }

    func makeUIView(context: Context) -> TerminalView {
        let tv = TerminalView(frame: .zero)
        tv.terminalDelegate = context.coordinator
        tv.contentInsetAdjustmentBehavior = .never
        tv.clipsToBounds = true
        tv.inputAccessoryView = nil

        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.55
        tv.addGestureRecognizer(longPress)

        let twoFingerTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerTap(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        tv.addGestureRecognizer(twoFingerTap)

        applyStyle(to: tv)
        session.terminalView = tv
        return tv
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {
        context.coordinator.onLongPressSelect = onLongPressSelect
        applyStyle(to: uiView)
    }

    private func applyStyle(to tv: TerminalView) {
        let theme = ui.terminalTheme
        tv.nativeBackgroundColor = theme.bgUIColor
        tv.nativeForegroundColor = theme.fgUIColor
        let size = CGFloat(ui.terminalFontSize)
        if let custom = UIFont(name: ui.terminalFontName, size: size) {
            tv.font = custom
        } else {
            tv.font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }
    }

    final class Coordinator: NSObject, TerminalViewDelegate {
        let session: SSHSessionModel
        var onLongPressSelect: (() -> Void)?

        init(session: SSHSessionModel, onLongPressSelect: (() -> Void)?) {
            self.session = session
            self.onLongPressSelect = onLongPressSelect
        }

        @objc func handleLongPress(_ gr: UILongPressGestureRecognizer) {
            guard gr.state == .began else { return }
            Task { @MainActor in onLongPressSelect?() }
        }

        @objc func handleTwoFingerTap(_ gr: UITapGestureRecognizer) {
            guard gr.state == .ended else { return }
            if let text = UIPasteboard.general.string, !text.isEmpty {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { @MainActor in session.send(text) }
            }
        }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            if let str = String(bytes: data, encoding: .utf8) {
                Task { @MainActor in session.send(str) }
            }
        }

        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            Task { @MainActor in
                session.resize(cols: newCols, rows: newRows)
                source.scroll(toPosition: 1.0)
            }
        }
        func setTerminalTitle(source: TerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String : String]) {
            if let url = URL(string: link),
               let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                UIApplication.shared.open(url)
            }
        }
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
        func clipboardCopy(source: TerminalView, content: Data) {
            if let str = String(data: content, encoding: .utf8) {
                UIPasteboard.general.string = str
            }
        }
    }
}

private struct SavedCommandsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var commandStore: CommandStore
    @ObservedObject var ui: UISettings
    let onRun: (SavedCommand) -> Void

    @State private var showingAdd = false
    @State private var editingCmd: SavedCommand?

    var body: some View {
        NavigationStack {
            List {
                ForEach(commandStore.commands) { item in
                    HStack {
                        Button {
                            onRun(item)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(item.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    if item.autoEnter {
                                        Text("↵")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(ui.accent.opacity(0.18), in: Capsule())
                                            .foregroundStyle(ui.accent)
                                    }
                                }
                                Text(item.command)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            editingCmd = item
                        } label: {
                            Image(systemName: "pencil")
                                .foregroundStyle(.secondary)
                                .padding(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onDelete(perform: commandStore.delete)
            }
            .navigationTitle(ui.t("Lệnh đã lưu", "Saved Commands"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ui.t("Đóng", "Close")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                CommandEditorSheet(existing: nil, ui: ui) { newItem in
                    commandStore.add(newItem)
                }
            }
            .sheet(item: $editingCmd) { item in
                CommandEditorSheet(existing: item, ui: ui) { updated in
                    commandStore.update(updated)
                }
            }
        }
    }
}

private struct SelectableBuffer: Identifiable {
    let id = UUID()
    let text: String
}

private struct NativeSelectSheet: View {
    @Environment(\.dismiss) private var dismiss
    let text: String
    @ObservedObject var ui: UISettings
    @State private var copiedAll = false

    var body: some View {
        NavigationStack {
            NativeSelectableTextView(text: text, ui: ui)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(ui.t("Chọn & Copy", "Select & Copy"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ui.t("Đóng", "Close")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(copiedAll ? ui.t("Đã Copy", "Copied") : ui.t("Copy tất cả", "Copy All")) {
                            UIPasteboard.general.string = text
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            copiedAll = true
                        }
                    }
                }
        }
    }
}

private struct NativeSelectableTextView: UIViewRepresentable {
    let text: String
    @ObservedObject var ui: UISettings

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.alwaysBounceVertical = true
        tv.backgroundColor = ui.terminalTheme.bgUIColor
        tv.textColor = ui.terminalTheme.fgUIColor
        tv.tintColor = UIColor(ui.accent)
        let size = CGFloat(ui.terminalFontSize)
        tv.font = UIFont(name: ui.terminalFontName, size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        tv.text = text
        DispatchQueue.main.async {
            if tv.text.count > 0 {
                tv.scrollRangeToVisible(NSRange(location: tv.text.count - 1, length: 1))
            }
        }
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {}
}

private struct CommandEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: SavedCommand?
    @ObservedObject var ui: UISettings
    let onSave: (SavedCommand) -> Void

    @State private var title: String
    @State private var command: String
    @State private var autoEnter: Bool

    init(existing: SavedCommand?, ui: UISettings, onSave: @escaping (SavedCommand) -> Void) {
        self.existing = existing
        self.ui = ui
        self.onSave = onSave
        _title = State(initialValue: existing?.title ?? "")
        _command = State(initialValue: existing?.command ?? "")
        _autoEnter = State(initialValue: existing?.autoEnter ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(ui.t("Tên gợi nhớ (vd: Restart Nginx)", "Title (e.g. Restart Nginx)"), text: $title)
                TextField(ui.t("Câu lệnh", "Command"), text: $command, axis: .vertical)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .lineLimit(2...5)
                Toggle(ui.t("Tự động nhấn Enter", "Auto press Enter"), isOn: $autoEnter)
            }
            .navigationTitle(existing == nil ? ui.t("Thêm lệnh", "New Command") : ui.t("Sửa lệnh", "Edit Command"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ui.t("Hủy", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ui.t("Lưu", "Save")) {
                        let cleanCmd = command.trimmingCharacters(in: .newlines)
                        let item = SavedCommand(
                            id: existing?.id ?? UUID(),
                            title: title.trimmingCharacters(in: .whitespaces).isEmpty ? cleanCmd : title.trimmingCharacters(in: .whitespaces),
                            command: cleanCmd,
                            autoEnter: autoEnter
                        )
                        onSave(item)
                        dismiss()
                    }
                    .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct SelectableBuffer: Identifiable {
    let id = UUID()
    let text: String
}

private struct NativeSelectSheet: View {
    @Environment(\.dismiss) private var dismiss
    let text: String
    @ObservedObject var ui: UISettings
    @State private var copiedAll = false

    var body: some View {
        NavigationStack {
            NativeSelectableTextView(text: text, ui: ui)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(ui.t("Chọn & Copy", "Select & Copy"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ui.t("Đóng", "Close")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(copiedAll ? ui.t("Đã Copy", "Copied") : ui.t("Copy tất cả", "Copy All")) {
                            UIPasteboard.general.string = text
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            copiedAll = true
                        }
                    }
                }
        }
    }
}

private struct NativeSelectableTextView: UIViewRepresentable {
    let text: String
    @ObservedObject var ui: UISettings

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.alwaysBounceVertical = true
        tv.backgroundColor = ui.terminalTheme.bgUIColor
        tv.textColor = ui.terminalTheme.fgUIColor
        tv.tintColor = UIColor(ui.accent)
        let size = CGFloat(ui.terminalFontSize)
        tv.font = UIFont(name: ui.terminalFontName, size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        tv.text = text
        DispatchQueue.main.async {
            if tv.text.count > 0 {
                tv.scrollRangeToVisible(NSRange(location: tv.text.count - 1, length: 1))
            }
        }
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {}
}
