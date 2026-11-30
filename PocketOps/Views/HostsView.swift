import SwiftUI

struct HostsView: View {
    @EnvironmentObject var store: HostStore
    @Binding var selectedTab: Int
    @State private var showingAdd = false
    @State private var editingHost: ServerProfile?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.bg.ignoresSafeArea()

                List {
                    if store.hosts.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "server.rack")
                                .font(.system(size: 42))
                                .foregroundStyle(AppTheme.cyan.opacity(0.75))
                            Text("Chưa có server nào")
                                .font(.headline)
                            Text("Nhấn nút + ở góc trên để thêm server cá nhân hoặc VPS.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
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
                                            .fill(isActive ? AppTheme.cyan.opacity(0.2) : AppTheme.surface)
                                            .frame(width: 44, height: 44)
                                        Image(systemName: "server.rack")
                                            .foregroundStyle(isActive ? AppTheme.cyan : .secondary)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(host.name)
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            if isActive {
                                                StatusPill(text: "Đang chọn", color: AppTheme.cyan)
                                            }
                                        }
                                        Text("\(host.username)@\(host.host):\(host.sshPort)")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                        HStack(spacing: 6) {
                                            Text("VNC :\(host.vncPort)")
                                            if host.vncOverSsh {
                                                Text("· SSH Tunnel")
                                                    .foregroundStyle(AppTheme.emerald)
                                            }
                                        }
                                        .font(.caption2)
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
                                Image(systemName: "slider.horizontal.3")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 36, height: 36)
                                    .background(AppTheme.surface, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isActive ? AppTheme.cyan.opacity(0.45) : AppTheme.border, lineWidth: 1)
                        )
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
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
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Servers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AppTheme.cyan)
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
                    TextField("Tên gợi nhớ (vd: Server Nhà)", text: $name)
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
                    TextField("VNC Port (5900 hoặc 5901)", text: $vncPort)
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
