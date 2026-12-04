import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Citadel
import NIO

struct RemoteFileItem: Identifiable, Equatable {
    var id: String { path }
    let name: String
    let path: String
    let isDirectory: Bool
    let size: UInt64
}

struct ImagePreviewItem: Identifiable {
    let id = UUID()
    let name: String
    let image: UIImage
}

struct FilesView: View {
    let profile: ServerProfile?
    @Binding var selectedTab: Int
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings

    @State private var currentPath = "/"
    @State private var items: [RemoteFileItem] = []
    @State private var scrollMemory: [String: String] = [:]
    @State private var pendingScrollTarget: String?
    @State private var isLoading = false
    @State private var errorMsg: String?
    @State private var statusBanner: String?

    @State private var editingFile: RemoteFileItem?
    @State private var fileText = ""
    @State private var isSaving = false
    @State private var previewImage: ImagePreviewItem?

    @State private var showingImporter = false
    @State private var showingNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var showingNewFileAlert = false
    @State private var newFileName = ""
    @State private var renamingItem: RemoteFileItem?
    @State private var renameText = ""
    @State private var showingRenameAlert = false

    private let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff"]

    var body: some View {
        NavigationStack {
            ZStack {
                ui.backgroundColor.ignoresSafeArea()

                VStack(spacing: 0) {
                    if let profile {
                        HStack(spacing: 8) {
                            HostPickerPill()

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

                            Menu {
                                Button {
                                    showingImporter = true
                                } label: {
                                    Label(ui.t("Tải file lên (Upload)", "Upload File"), systemImage: "square.and.arrow.up")
                                }
                                Button {
                                    newFileName = ""
                                    showingNewFileAlert = true
                                } label: {
                                    Label(ui.t("Tạo file mới", "New File"), systemImage: "doc.badge.plus")
                                }
                                Button {
                                    newFolderName = ""
                                    showingNewFolderAlert = true
                                } label: {
                                    Label(ui.t("Tạo thư mục mới", "New Folder"), systemImage: "folder.badge.plus")
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.caption.bold())
                                    .frame(width: 30, height: 30)
                                    .background(ui.accent.opacity(0.18), in: Circle())
                                    .foregroundStyle(ui.accent)
                            }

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

                        if let statusBanner {
                            Text(statusBanner)
                                .font(.caption)
                                .foregroundStyle(.green)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.green.opacity(0.12))
                        }

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.12))
                        }

                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 0) {
                                    ForEach(items) { item in
                                        VStack(spacing: 0) {
                                            Button {
                                                if item.isDirectory {
                                                    scrollMemory[currentPath] = item.id
                                                    currentPath = item.path
                                                    Task { await loadDirectory(profile: profile) }
                                                } else if isImageFile(item.name) {
                                                    Task { await openImage(profile: profile, item: item) }
                                                } else {
                                                    Task { await openFile(profile: profile, item: item) }
                                                }
                                            } label: {
                                                HStack(spacing: 12) {
                                                    Image(systemName: iconName(for: item))
                                                        .foregroundStyle(item.isDirectory ? ui.accent : (isImageFile(item.name) ? .purple : .secondary))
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
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 10)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .contextMenu {
                                                if item.isDirectory {
                                                    Button {
                                                        cdIntoFolder(item.path)
                                                    } label: {
                                                        Label(ui.t("cd vào thư mục này", "cd into this folder"), systemImage: "terminal")
                                                    }
                                                } else {
                                                    if isImageFile(item.name) {
                                                        Button {
                                                            Task { await openImage(profile: profile, item: item) }
                                                        } label: {
                                                            Label(ui.t("Xem ảnh", "View Image"), systemImage: "photo")
                                                        }
                                                    }
                                                    Button {
                                                        Task { await openFile(profile: profile, item: item) }
                                                    } label: {
                                                        Label(ui.t("Sửa file", "Edit File"), systemImage: "pencil")
                                                    }
                                                }
                                                Button {
                                                    renamingItem = item
                                                    renameText = item.name
                                                    showingRenameAlert = true
                                                } label: {
                                                    Label(ui.t("Đổi tên", "Rename"), systemImage: "character.cursor.ibeam")
                                                }
                                                Button(role: .destructive) {
                                                    Task { await deleteItem(profile: profile, item: item) }
                                                } label: {
                                                    Label(ui.t("Xóa", "Delete"), systemImage: "trash")
                                                }
                                            }
                                            Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 58)
                                        }
                                        .id(item.id)
                                    }
                                }
                            }
                            .overlay {
                                if isLoading {
                                    ProgressView(ui.t("Đang tải...", "Loading..."))
                                        .padding(16)
                                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                                }
                            }
                            .onChange(of: items) {
                                if let target = pendingScrollTarget {
                                    pendingScrollTarget = nil
                                    DispatchQueue.main.async {
                                        proxy.scrollTo(target, anchor: .center)
                                    }
                                }
                            }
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
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                guard let profile, case .success(let urls) = result, let url = urls.first else { return }
                Task { await uploadFile(profile: profile, localURL: url) }
            }
            .alert(ui.t("Tạo thư mục mới", "New Folder"), isPresented: $showingNewFolderAlert) {
                TextField(ui.t("Tên thư mục", "Folder name"), text: $newFolderName)
                Button(ui.t("Hủy", "Cancel"), role: .cancel) {}
                Button(ui.t("Tạo", "Create")) {
                    if let profile, !newFolderName.trimmingCharacters(in: .whitespaces).isEmpty {
                        Task { await createFolder(profile: profile, name: newFolderName.trimmingCharacters(in: .whitespaces)) }
                    }
                }
            }
            .alert(ui.t("Tạo file mới", "New File"), isPresented: $showingNewFileAlert) {
                TextField(ui.t("Tên file (vd: note.txt)", "File name (e.g. note.txt)"), text: $newFileName)
                Button(ui.t("Hủy", "Cancel"), role: .cancel) {}
                Button(ui.t("Tạo & Sửa", "Create & Edit")) {
                    let clean = newFileName.trimmingCharacters(in: .whitespaces)
                    if !clean.isEmpty {
                        let full = currentPath == "/" ? "/\(clean)" : "\(currentPath)/\(clean)"
                        fileText = ""
                        editingFile = RemoteFileItem(name: clean, path: full, isDirectory: false, size: 0)
                    }
                }
            }
            .alert(ui.t("Đổi tên", "Rename"), isPresented: $showingRenameAlert) {
                TextField(ui.t("Tên mới", "New name"), text: $renameText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(ui.t("Hủy", "Cancel"), role: .cancel) {}
                Button(ui.t("Đổi tên", "Rename")) {
                    let clean = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let profile, let target = renamingItem, !clean.isEmpty, clean != target.name {
                        Task { await renameItem(profile: profile, item: target, newName: clean) }
                    }
                }
            }
            .sheet(item: $previewImage) { item in
                ImagePreviewSheet(item: item, ui: ui)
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
                                Button(ui.t("Đóng", "Close")) { editingFile = nil }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button(isSaving ? ui.t("Đang lưu...", "Saving...") : ui.t("Lưu", "Save")) {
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

    private func isImageFile(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return imageExts.contains(ext)
    }

    private func iconName(for item: RemoteFileItem) -> String {
        if item.isDirectory { return "folder.fill" }
        if isImageFile(item.name) { return "photo.fill" }
        return "doc.text.fill"
    }

    private func cdIntoFolder(_ path: String) {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        store.pendingSshCommand = "cd '\(escaped)'\n"
        selectedTab = 1
    }

    private func goUp() {
        guard currentPath != "/", let profile else { return }
        let url = URL(fileURLWithPath: currentPath).deletingLastPathComponent()
        let parent = url.path.isEmpty ? "/" : url.path
        pendingScrollTarget = scrollMemory[parent] ?? currentPath
        currentPath = parent
        Task { await loadDirectory(profile: profile) }
    }

    private func loadDirectory(profile: ServerProfile) async {
        isLoading = true
        errorMsg = nil
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            var mapped: [RemoteFileItem] = []
            do {
                let list = try await conn.client.withSFTP { sftp in
                    try await sftp.listDirectory(atPath: currentPath)
                }
                mapped = list.flatMap(\.components).compactMap { comp -> RemoteFileItem? in
                    let name = comp.filename
                    if name == "." || name == ".." { return nil }
                    let full = currentPath == "/" ? "/\(name)" : "\(currentPath)/\(name)"
                    let isDir = (comp.attributes.permissions ?? 0) & 0o40000 != 0
                    return RemoteFileItem(name: name, path: full, isDirectory: isDir, size: comp.attributes.size ?? 0)
                }
            } catch {
                // Fallback to SSH exec (ls -la) when SFTP subsystem is missing (e.g. jailbroken iOS)
                let escaped = currentPath.replacingOccurrences(of: "'", with: "'\\''")
                let buf = try await conn.client.executeCommand("ls -laL '\(escaped)' 2>/dev/null || ls -la '\(escaped)'")
                mapped = parseLsOutput(String(buffer: buf), basePath: currentPath)
            }
            let sorted = mapped.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            await MainActor.run {
                self.items = sorted
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.errorMsg = "\(error.localizedDescription) (\(String(describing: error)))"
                self.isLoading = false
            }
        }
    }

    private func parseLsOutput(_ output: String, basePath: String) -> [RemoteFileItem] {
        var result: [RemoteFileItem] = []
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("total ") { continue }
            let parts = trimmed.split(maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count >= 9 else { continue }
            let perms = String(parts[0])
            let size = UInt64(parts[4]) ?? 0
            let name = String(parts[8])
            if name == "." || name == ".." { continue }
            let cleanName = name.components(separatedBy: " -> ").first ?? name
            let full = basePath == "/" ? "/\(cleanName)" : "\(basePath)/\(cleanName)"
            let isDir = perms.hasPrefix("d")
            result.append(RemoteFileItem(name: cleanName, path: full, isDirectory: isDir, size: size))
        }
        return result
    }

    private func openImage(profile: ServerProfile, item: RemoteFileItem) async {
        isLoading = true
        errorMsg = nil
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            let buf: ByteBuffer
            do {
                buf = try await conn.client.withSFTP { sftp in
                    try await sftp.withFile(filePath: item.path, flags: .read) { file in
                        try await file.readAll()
                    }
                }
            } catch {
                let escaped = item.path.replacingOccurrences(of: "'", with: "'\\''")
                buf = try await conn.client.executeCommand("cat '\(escaped)'")
            }
            let data = Data(buf.readableBytesView)
            await MainActor.run {
                self.isLoading = false
                if let img = UIImage(data: data) {
                    self.previewImage = ImagePreviewItem(name: item.name, image: img)
                } else {
                    self.errorMsg = ui.t("Không thể đọc định dạng ảnh này.", "Unable to decode image.")
                }
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.errorMsg = error.localizedDescription
            }
        }
    }

    private func uploadFile(profile: ServerProfile, localURL: URL) async {
        let accessed = localURL.startAccessingSecurityScopedResource()
        defer { if accessed { localURL.stopAccessingSecurityScopedResource() } }
        errorMsg = nil
        statusBanner = ui.t("Đang tải file lên...", "Uploading...")
        do {
            let data = try Data(contentsOf: localURL)
            let remotePath = currentPath == "/" ? "/\(localURL.lastPathComponent)" : "\(currentPath)/\(localURL.lastPathComponent)"
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            try await conn.client.withSFTP { sftp in
                try await sftp.withFile(filePath: remotePath, flags: [.write, .create, .truncate]) { file in
                    try await file.write(ByteBuffer(bytes: data))
                }
            }
            await MainActor.run {
                self.statusBanner = ui.t("Đã tải lên: \(localURL.lastPathComponent)", "Uploaded: \(localURL.lastPathComponent)")
            }
            await loadDirectory(profile: profile)
        } catch {
            await MainActor.run {
                self.statusBanner = nil
                self.errorMsg = error.localizedDescription
            }
        }
    }

    private func createFolder(profile: ServerProfile, name: String) async {
        let remotePath = currentPath == "/" ? "/\(name)" : "\(currentPath)/\(name)"
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            try await conn.client.withSFTP { sftp in
                try await sftp.createDirectory(atPath: remotePath)
            }
            await loadDirectory(profile: profile)
        } catch {
            await MainActor.run { self.errorMsg = error.localizedDescription }
        }
    }

    private func openFile(profile: ServerProfile, item: RemoteFileItem) async {
        errorMsg = nil
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            let buf: ByteBuffer
            do {
                buf = try await conn.client.withSFTP { sftp in
                    try await sftp.withFile(filePath: item.path, flags: .read) { file in
                        try await file.readAll()
                    }
                }
            } catch {
                let escaped = item.path.replacingOccurrences(of: "'", with: "'\\''")
                buf = try await conn.client.executeCommand("cat '\(escaped)'")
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
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            try await conn.client.withSFTP { sftp in
                try await sftp.withFile(filePath: item.path, flags: [.write, .create, .truncate]) { file in
                    try await file.write(ByteBuffer(string: fileText))
                }
            }
            await MainActor.run {
                self.isSaving = false
                self.editingFile = nil
            }
            await loadDirectory(profile: profile)
        } catch {
            await MainActor.run {
                self.isSaving = false
                self.errorMsg = error.localizedDescription
            }
        }
    }

    private func deleteItem(profile: ServerProfile, item: RemoteFileItem) async {
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            try await conn.client.withSFTP { sftp in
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

    private func renameItem(profile: ServerProfile, item: RemoteFileItem, newName: String) async {
        let newPath = currentPath == "/" ? "/\(newName)" : "\(currentPath)/\(newName)"
        do {
            let conn = try await SSHConnector.connectManaged(profile: profile)
            defer { Task { await conn.close() } }
            try await conn.client.withSFTP { sftp in
                try await sftp.rename(at: item.path, to: newPath)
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

private struct ImagePreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: ImagePreviewItem
    let ui: UISettings
    @State private var scale: CGFloat = 1.0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                Image(uiImage: item.image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { val in scale = max(1.0, min(5.0, val)) }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring()) { scale = scale > 1.1 ? 1.0 : 2.5 }
                    }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ui.t("Đóng", "Close")) { dismiss() }
                }
            }
        }
    }
}
