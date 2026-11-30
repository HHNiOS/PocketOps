import SwiftUI

struct HostsView: View {
    @EnvironmentObject var store: HostStore
    @Binding var selectedTab: Int
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                if store.hosts.isEmpty {
                    Text("Chưa có server nào. Nhấn + để thêm server.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.hosts) { host in
                    Button {
                        store.activeHostID = host.id
                        selectedTab = 0
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(host.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("\(host.username)@\(host.host):\(host.sshPort) · VNC :\(host.vncPort)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if store.activeHostID == host.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.cyan)
                            }
                        }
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
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddHostSheet { profile in
                    store.add(profile)
                    selectedTab = 0
                }
            }
        }
    }
}

private struct AddHostSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var host = ""
    @State private var sshPort = "22"
    @State private var username = "root"
    @State private var password = ""
    @State private var privateKey = ""
    @State private var vncPort = "5900"
    @State private var vncPassword = ""
    @State private var vncOverSsh = true

    let onSave: (ServerProfile) -> Void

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
            .navigationTitle("Thêm Server")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let profile = ServerProfile(
                            name: name.isEmpty ? host : name,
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
