import SwiftUI

struct HostsView: View {
    @EnvironmentObject var store: HostStore
    @Binding var selectedTab: Int
    @State private var showingAdd = false
    @State private var editingHost: ServerProfile?

    var body: some View {
        NavigationStack {
            List {
                if store.hosts.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "server.rack")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Chưa có server nào. Nhấn + để thêm.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .listRowBackground(Color.clear)
                }

                ForEach(store.hosts) { host in
                    let isActive = store.activeHostID == host.id
                    HStack(spacing: 12) {
                        Button {
                            store.activeHostID = host.id
                            selectedTab = 0
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(isActive ? Color.cyan.opacity(0.2) : Color.white.opacity(0.06))
                                        .frame(width: 40, height: 40)
                                    Image(systemName: "server.rack")
                                        .foregroundStyle(isActive ? .cyan : .secondary)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(host.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        if isActive {
                                            Text("Đang chọn")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.cyan.opacity(0.2), in: Capsule())
                                                .foregroundStyle(.cyan)
                                        }
                                    }
                                    Text("\(host.username)@\(host.host):\(host.sshPort) · VNC :\(host.vncPort)")
                                        .font(.caption)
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
                            Image(systemName: "pencil.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            editingHost = host
                        } label: {
                            Label("Sửa", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
                .onDelete(perform: store.delete)
            }
            .navigationTitle("Servers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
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

private struct HostEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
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
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    TextField("Tên gợi nhớ (vd: VPS HCM)", text: $name)
                    TextField("IP hoặc Hostname *", text: $host)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("SSH Port", text: $sshPort)
                        .keyboardType(.numberPad)
                }
                Section("Xác thực SSH") {
                    TextField("Username *", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Mật khẩu SSH", text: $password)
                    TextField("Private Key (tùy chọn)", text: $privateKey, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.system(.caption, design: .monospaced))
                }
                Section("VNC") {
                    TextField("VNC Port", text: $vncPort)
                        .keyboardType(.numberPad)
                    SecureField("Mật khẩu VNC", text: $vncPassword)
                    Toggle("Tunnel VNC qua SSH (khuyên dùng)", isOn: $vncOverSsh)
                }
            }
            .navigationTitle(existing == nil ? "Thêm Server" : "Chỉnh sửa Server")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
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
                            vncOverSsh: vncOverSsh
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
