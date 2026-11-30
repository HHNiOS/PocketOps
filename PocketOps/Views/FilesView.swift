import SwiftUI
import Citadel
import NIO

struct RemoteFileItem: Identifiable {
    var id: String { path }
    let name: String
    let path: String
    let isDirectory: Bool
    let size: UInt64
}

struct FilesView: View {
    let profile: ServerProfile?
    @EnvironmentObject var ui: UISettings

    @State private var currentPath = "/"
    @State private var items: [RemoteFileItem] = []
    @State private var isLoading = false
    @State private var errorMsg: String?
    @State private var editingFile: RemoteFileItem?
    @State private var fileText = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ZStack {
                ui.backgroundColor.ignoresSafeArea()

                VStack(spacing: 0) {
                    if let profile {
                        HStack(spacing: 10) {
                            Button {
                                goUp()
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.caption.bold())
                                    .frame(width: 30, height: 30)
                                    .background(Color(.tertiarySystemFill), in: Circle())
                            }
                            .disabled(currentPath == "/")

                            Text(currentPath)
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.head)

                            Spacer()

                            Button {
                                Task { await loadDirectory(profile: profile) }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.bold())
                                    .frame(width: 30, height: 30)
                                    .background(Color(.tertiarySystemFill), in: Circle())
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(ui.cardColor)
                        .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.white.opacity(0.08)), alignment: .bottom)

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.12))
                        }

                        if isLoading {
                            ProgressView(ui.t("Đang tải...", "Loading..."))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            List(items) { item in
                                Button {
                                    if item.isDirectory {
                                        currentPath = item.path
                                        Task { await loadDirectory(profile: profile) }
                                    } else {
                                        Task { await openFile(profile: profile, item: item) }
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: item.isDirectory ? "folder.fill" : "doc.text.fill")
                                            .foregroundStyle(item.isDirectory ? ui.accent : .secondary)
                                            .frame(width: 32, height: 32)
                                            .background(
                                                (item.isDirectory ? ui.accent : Color.white).opacity(0.10),
                                                in: RoundedRectangle(cornerRadius: 8)
                                            )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.subheadline)
                                                .foregroundStyle(.primary)
                                            if !item.isDirectory {
                                                Text(formatBytes(item.size))
                                                    .font(.caption2.monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        if item.isDirectory {
                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .listRowBackground(ui.backgroundColor)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        Task { await deleteItem(profile: profile, item: item) }
                                    } label: {
                                        Label("Xóa", systemImage: "trash")
                                    }
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                        }
                    } else {
                        Text(ui.t("Chọn hoặc thêm server ở tab Hosts.", "Select or add a server in Hosts."))
                            .foregroundStyle(.secondary)
                            .padding(.top, 80)
                    }
                }
            }
            .navigationTitle("Files (SFTP)")
            .task(id: profile?.id) {
                if let profile {
                    currentPath = "/home/\(profile.username)"
                    await loadDirectory(profile: profile)
                }
            }
            .sheet(item: $editingFile) { file in
                NavigationStack {
                    TextEditor(text: $fileText)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .navigationTitle(file.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Đóng") { editingFile = nil }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button(isSaving ? "Đang lưu..." : "Lưu") {
                                    if let profile {
                                        Task { await saveFile(profile: profile, item: file) }
                                    }
                                }
                                .disabled(isSaving)
                            }
                        }
                }
            }
        }
    }

    private func goUp() {
        guard currentPath != "/", let profile else { return }
        let url = URL(fileURLWithPath: currentPath).deletingLastPathComponent()
        currentPath = url.path.isEmpty ? "/" : url.path
        Task { await loadDirectory(profile: profile) }
    }

    private func loadDirectory(profile: ServerProfile) async {
        isLoading = true
        errorMsg = nil
        do {
            let client = try await SSHConnector.connect(profile: profile)
            defer { Task { try? await client.close() } }
            let list = try await client.withSFTP { sftp in
                try await sftp.listDirectory(atPath: currentPath)
            }
            let mapped = list.flatMap(\.components).compactMap { comp -> RemoteFileItem? in
                let name = comp.filename
                if name == "." || name == ".." { return nil }
                let full = currentPath == "/" ? "/\(name)" : "\(currentPath)/\(name)"
                let isDir = (comp.attributes.permissions ?? 0) & 0o40000 != 0
                return RemoteFileItem(name: name, path: full, isDirectory: isDir, size: comp.attributes.size ?? 0)
            }.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            await MainActor.run {
                self.items = mapped
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.errorMsg = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    private func openFile(profile: ServerProfile, item: RemoteFileItem) async {
        errorMsg = nil
        do {
            let client = try await SSHConnector.connect(profile: profile)
            defer { Task { try? await client.close() } }
            let buf = try await client.withSFTP { sftp in
                try await sftp.withFile(filePath: item.path, flags: .read) { file in
                    try await file.readAll()
                }
            }
            await MainActor.run {
                self.fileText = String(buffer: buf)
                self.editingFile = item
            }
        } catch {
            await MainActor.run { self.errorMsg = error.localizedDescription }
        }
    }

    private func saveFile(profile: ServerProfile, item: RemoteFileItem) async {
        isSaving = true
        do {
            let client = try await SSHConnector.connect(profile: profile)
            defer { Task { try? await client.close() } }
            try await client.withSFTP { sftp in
                try await sftp.withFile(filePath: item.path, flags: [.write, .create, .truncate]) { file in
                    try await file.write(ByteBuffer(string: fileText))
                }
            }
            await MainActor.run {
                self.isSaving = false
                self.editingFile = nil
            }
        } catch {
            await MainActor.run {
                self.isSaving = false
                self.errorMsg = error.localizedDescription
            }
        }
    }

    private func deleteItem(profile: ServerProfile, item: RemoteFileItem) async {
        do {
            let client = try await SSHConnector.connect(profile: profile)
            defer { Task { try? await client.close() } }
            try await client.withSFTP { sftp in
                if item.isDirectory {
                    try await sftp.rmdir(at: item.path)
                } else {
                    try await sftp.remove(at: item.path)
                }
            }
            await loadDirectory(profile: profile)
        } catch {
            await MainActor.run { self.errorMsg = error.localizedDescription }
        }
    }

    private func formatBytes(_ b: UInt64) -> String {
        if b < 1024 { return "\(b) B" }
        let kb = Double(b) / 1024
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        return String(format: "%.2f MB", kb / 1024)
    }
}
