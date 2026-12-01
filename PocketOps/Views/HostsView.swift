import SwiftUI

struct HostsView: View {
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings
    @Binding var selectedTab: Int
    @State private var showingAdd = false
    @State private var editingHost: ServerProfile?

    var body: some View {
        NavigationStack {
            Group {
                if store.hosts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "server.rack")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(ui.t("Chưa có server nào. Nhấn + để thêm.", "No servers yet. Tap + to add one."))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ui.backgroundColor.ignoresSafeArea())
                } else {
                    List {
                        ForEach(store.hosts) { host in
                    let isActive = store.activeHostID == host.id
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Button {
                                store.activeHostID = host.id
                                if !ui.selectHostInPlace {
                                    selectedTab = 0
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isActive ? ui.accent : .secondary)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(host.name)
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            if isActive && ui.selectHostInPlace {
                                                Text("Active")
                                                    .font(.caption2.bold())
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(ui.accent.opacity(0.2), in: Capsule())
                                                    .foregroundStyle(ui.accent)
                                            }
                                        }
                                        Text("\(host.username)@\(host.host):\(host.sshPort) · VNC :\(host.vncPort)")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                editingHost = host
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding(8)
                            }
                            .buttonStyle(.plain)
                        }

                        if isActive && ui.selectHostInPlace {
                            HStack(spacing: 8) {
                                QuickJumpPill(title: ui.t("Trạng thái", "Status"), icon: "waveform.path.ecg", accent: ui.accent) {
                                    selectedTab = 0
                                }
                                QuickJumpPill(title: "SSH", icon: "terminal", accent: ui.accent) {
                                    selectedTab = 1
                                }
                                QuickJumpPill(title: "VNC", icon: "display", accent: ui.accent) {
                                    selectedTab = 2
                                }
                                QuickJumpPill(title: ui.t("Tệp tin", "Files"), icon: "folder.fill", accent: ui.accent) {
                                    selectedTab = 3
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(ui.cardColor)
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                editingHost = host
                            } label: {
                                Label(ui.t("Sửa", "Edit"), systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                    .onDelete(perform: store.delete)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(ui.backgroundColor.ignoresSafeArea())
                }
            }
            .navigationTitle("Hosts")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                HostEditorSheet(existing: nil) { profile in
                    store.add(profile)
                    selectedTab = 0
                }
            }
            .sheet(item: $editingHost) { host in
                HostEditorSheet(existing: host) { updated in
                    store.update(updated)
                }
            }
        }
    }
}

private struct QuickJumpPill: View {
    let title: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.caption2.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(accent.opacity(0.15), in: Capsule())
            .foregroundStyle(accent)
        }
        .buttonStyle(.plain)
    }
}

private struct HostEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var ui: UISettings
    let existing: ServerProfile?
    let onSave: (ServerProfile) -> Void

    @State private var name: String
    @State private var host: String
    @State private var sshPort: String
    @State private var username: String
    @State private var password: String
    @State private var privateKey: String
    @State private var vncPort: String
    @State private var vncPassword: String
    @State private var vncOverSsh: Bool
    @State private var useCloudflareAccess: Bool
    @State private var cfClientId: String
    @State private var cfClientSecret: String

    init(existing: ServerProfile?, onSave: @escaping (ServerProfile) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _host = State(initialValue: existing?.host ?? "")
        _sshPort = State(initialValue: String(existing?.sshPort ?? 22))
        _username = State(initialValue: existing?.username ?? "root")
        _password = State(initialValue: existing?.password ?? "")
        _privateKey = State(initialValue: existing?.privateKey ?? "")
        _vncPort = State(initialValue: String(existing?.vncPort ?? 5900))
        _vncPassword = State(initialValue: existing?.vncPassword ?? "")
        _vncOverSsh = State(initialValue: existing?.vncOverSsh ?? true)
        _useCloudflareAccess = State(initialValue: existing?.useCloudflareAccess ?? false)
        _cfClientId = State(initialValue: existing?.cfClientId ?? "")
        _cfClientSecret = State(initialValue: existing?.cfClientSecret ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(ui.t("Server", "Server")) {
                    TextField(ui.t("Tên gợi nhớ (vd: Server Nhà)", "Display Name (e.g. Home Server)"), text: $name)
                    TextField(ui.t("IP hoặc Hostname *", "IP or Hostname *"), text: $host)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("SSH Port", text: $sshPort)
                        .keyboardType(.numberPad)
                }
                Section(ui.t("Xác thực SSH", "SSH Authentication")) {
                    TextField("Username *", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(ui.t("Mật khẩu SSH", "SSH Password"), text: $password)
                    TextField(ui.t("Private Key (tùy chọn)", "Private Key (optional)"), text: $privateKey, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.system(.caption, design: .monospaced))
                }
                Section("VNC") {
                    TextField(ui.t("VNC Port (5900 hoặc 5901)", "VNC Port (5900 or 5901)"), text: $vncPort)
                        .keyboardType(.numberPad)
                    SecureField(ui.t("Mật khẩu VNC", "VNC Password"), text: $vncPassword)
                    Toggle(ui.t("Tunnel VNC qua SSH (khuyên dùng)", "Tunnel VNC over SSH (recommended)"), isOn: $vncOverSsh)
                }
                Section("Cloudflare Access (Zero Trust)") {
                    Toggle(ui.t("Kết nối qua Cloudflare Tunnel", "Connect via Cloudflare Tunnel"), isOn: $useCloudflareAccess)
                    if useCloudflareAccess {
                        TextField("CF-Access-Client-Id", text: $cfClientId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.caption, design: .monospaced))
                        SecureField("CF-Access-Client-Secret", text: $cfClientSecret)
                        Text(ui.t("Nhập hostname Cloudflare Tunnel (vd: ssh.domain.com) ở mục IP/Hostname phía trên.", "Enter your Cloudflare Tunnel hostname (e.g. ssh.domain.com) in IP/Hostname above."))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(existing == nil ? ui.t("Thêm Server", "Add Server") : ui.t("Chỉnh sửa Server", "Edit Server"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ui.t("Hủy", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ui.t("Lưu", "Save")) {
                        let profile = ServerProfile(
                            id: existing?.id ?? UUID(),
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? host : name.trimmingCharacters(in: .whitespacesAndNewlines),
                            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                            sshPort: Int(sshPort) ?? 22,
                            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                            password: password,
                            privateKey: privateKey,
                            vncPort: Int(vncPort) ?? 5900,
                            vncPassword: vncPassword,
                            vncOverSsh: vncOverSsh,
                            useCloudflareAccess: useCloudflareAccess,
                            cfClientId: cfClientId,
                            cfClientSecret: cfClientSecret
                        )
                        onSave(profile)
                        dismiss()
                    }
                    .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
