import SwiftUI
import SwiftTerm
import Citadel
import NIO

struct SSHView: View {
    let profile: ServerProfile?
    @StateObject private var session = SSHSessionModel()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                StatusPill(
                    text: session.status,
                    color: session.status == "Đã kết nối" ? AppTheme.emerald : (session.status == "Lỗi" ? AppTheme.red : AppTheme.amber),
                    pulsing: session.status == "Đã kết nối"
                )
                Text(profile.map { "\($0.username)@\($0.host)" } ?? "Chưa chọn server")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    dismissKeyboard()
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.subheadline)
                        .padding(6)
                        .background(AppTheme.surface, in: Circle())
                }
                Button {
                    if let profile { session.connect(profile: profile) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.bold())
                        .padding(6)
                        .background(AppTheme.cyan.opacity(0.16), in: Circle())
                        .foregroundStyle(AppTheme.cyan)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.card)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(AppTheme.border), alignment: .bottom)

            SwiftTermRepresentable(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.bg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        dismissKeyboard()
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(AppTheme.cyan)
                    }
                    KeyButton("ESC") { session.send("\u{1b}") }
                    KeyButton("TAB") { session.send("\t") }
                    KeyButton("CTRL", active: session.ctrlSticky) { session.ctrlSticky.toggle() }
                    KeyButton("↑") { session.send("\u{1b}[A") }
                    KeyButton("↓") { session.send("\u{1b}[B") }
                    KeyButton("←") { session.send("\u{1b}[D") }
                    KeyButton("→") { session.send("\u{1b}[C") }
                    KeyButton("|") { session.send("|") }
                    KeyButton("/") { session.send("/") }
                    KeyButton("~") { session.send("~") }
                    KeyButton("Ctrl+C") { session.send("\u{03}") }
                    KeyButton("Paste") {
                        if let text = UIPasteboard.general.string {
                            session.send(text)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            }
            .background(AppTheme.card)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(AppTheme.border), alignment: .top)
        }
        .background(AppTheme.bg)
        .onChange(of: profile?.id) {
            if let profile { session.connect(profile: profile) }
        }
        .onAppear {
            if let profile, !session.hasConnectedOnce {
                session.connect(profile: profile)
            }
        }
    }

    private func dismissKeyboard() {
        session.terminalView?.resignFirstResponder()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct KeyButton: View {
    let title: String
    var active: Bool = false
    let action: () -> Void

    init(_ title: String, active: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.active = active
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(active ? AppTheme.cyan : AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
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

    func connect(profile: ServerProfile) {
        hasConnectedOnce = true
        task?.cancel()
        status = "Đang kết nối..."
        terminalView?.feed(text: "\r\n\u{1b}[36mConnecting to \(profile.username)@\(profile.host)...\u{1b}[0m\r\n")

        task = Task {
            do {
                let client = try await SSHConnector.connect(profile: profile)
                status = "Đã kết nối"
                let cols = terminalView?.getTerminal().cols ?? 80
                let rows = terminalView?.getTerminal().rows ?? 24

                try await client.withPTY(
                    .init(wantReply: true, term: "xterm-256color", terminalCharacterWidth: cols, terminalRowHeight: rows, terminalPixelWidth: 0, terminalPixelHeight: 0, terminalModes: .init([:]))
                ) { inbound, outbound in
                    await MainActor.run { self.stdinWriter = outbound }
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
                try? await client.close()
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
}

private struct SwiftTermRepresentable: UIViewRepresentable {
    @ObservedObject var session: SSHSessionModel

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    func makeUIView(context: Context) -> TerminalView {
        let tv = TerminalView(frame: .zero)
        tv.terminalDelegate = context.coordinator
        tv.nativeBackgroundColor = UIColor(red: 0.008, green: 0.024, blue: 0.090, alpha: 1)
        tv.nativeForegroundColor = UIColor(red: 0.973, green: 0.980, blue: 0.988, alpha: 1)
        session.terminalView = tv
        return tv
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {}

    final class Coordinator: NSObject, TerminalViewDelegate {
        let session: SSHSessionModel
        init(session: SSHSessionModel) { self.session = session }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            if let str = String(bytes: data, encoding: .utf8) {
                Task { @MainActor in session.send(str) }
            }
        }

        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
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
