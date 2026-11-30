import SwiftUI

struct VNCView: View {
    let profile: ServerProfile?
    @EnvironmentObject var ui: UISettings
    @StateObject private var rfb = RFBClient()
    @State private var scale: CGFloat = 1.0
    @State private var tunnel: SSHTunnel?

    @State private var isFullscreen = false
    @State private var rightClickMode = false
    @State private var showKeyboardInput = false
    @State private var typedText = ""
    @FocusState private var keyboardFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if !isFullscreen {
                HStack(spacing: 10) {
                    StatusPill(
                        text: rfb.statusText,
                        color: rfb.isConnected ? AppTheme.emerald : (rfb.errorMessage != nil ? AppTheme.red : AppTheme.amber),
                        pulsing: rfb.isConnected
                    )
                    if profile?.vncOverSsh == true {
                        Text("SSH Tunnel")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if rfb.isConnected {
                        Button {
                            enterFullscreen()
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption.bold())
                                .padding(7)
                                .background(Color(.tertiarySystemFill), in: Circle())
                        }
                    }

                    Button(rfb.isConnected ? "Ngắt" : "Kết nối") {
                        if rfb.isConnected {
                            disconnectAll()
                        } else if let profile {
                            connectRemoteVnc(profile: profile)
                        }
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(rfb.isConnected ? AppTheme.red.opacity(0.2) : ui.accent, in: Capsule())
                    .foregroundStyle(rfb.isConnected ? AppTheme.red : .black)
                    .disabled(profile == nil)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(ui.cardColor)
                .overlay(Rectangle().frame(height: 1).foregroundStyle(AppTheme.border), alignment: .bottom)
            }

            if let err = rfb.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(err).font(.caption)
                }
                .foregroundStyle(AppTheme.red)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.red.opacity(0.14))
            }

            GeometryReader { geo in
                ZStack {
                    Color.black.ignoresSafeArea()

                    if let img = rfb.frameImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(scale)
                            .gesture(
                                MagnificationGesture()
                                    .onChanged { val in scale = max(1.0, min(4.0, val)) }
                            )
                            .onTapGesture { loc in
                                let ix = Int(loc.x / geo.size.width * img.size.width)
                                let iy = Int(loc.y / geo.size.height * img.size.height)
                                let mask: UInt8 = rightClickMode ? 4 : 1
                                rfb.sendPointerEvent(x: ix, y: iy, buttonMask: mask)
                                rfb.sendPointerEvent(x: ix, y: iy, buttonMask: 0)
                            }
                    } else {
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(ui.accent.opacity(0.14))
                                    .frame(width: 72, height: 72)
                                Image(systemName: "display")
                                    .font(.system(size: 32))
                                    .foregroundStyle(ui.accent)
                            }
                            Text(profile.map { "\($0.host):\($0.vncPort)" } ?? "Chưa chọn server")
                                .font(.headline.monospaced())
                            if let profile {
                                Button {
                                    connectRemoteVnc(profile: profile)
                                } label: {
                                    Label("Kết nối VNC", systemImage: "play.fill")
                                        .font(.subheadline.bold())
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                        .background(ui.accent, in: Capsule())
                                        .foregroundStyle(.black)
                                }
                            }
                        }
                    }

                    // Floating 3-dots menu in Fullscreen (and quick keyboard bar)
                    if isFullscreen {
                        VStack {
                            HStack {
                                Spacer()
                                Menu {
                                    Button {
                                        rightClickMode.toggle()
                                    } label: {
                                        Label(
                                            rightClickMode ? "Đang bật: Chuột phải (đổi sang trái)" : "Chuột: Nhấn trái (đổi sang phải)",
                                            systemImage: "cursorarrow.click"
                                        )
                                    }

                                    Button {
                                        showKeyboardInput.toggle()
                                        keyboardFocused = showKeyboardInput
                                    } label: {
                                        Label(showKeyboardInput ? "Ẩn bàn phím" : "Bật bàn phím", systemImage: "keyboard")
                                    }

                                    Button {
                                        if let str = UIPasteboard.general.string, !str.isEmpty {
                                            rfb.sendText(str)
                                        }
                                    } label: {
                                        Label("Paste lên VNC", systemImage: "doc.on.clipboard")
                                    }

                                    Button {
                                        rfb.sendCtrlAltDel()
                                    } label: {
                                        Label("Gửi Ctrl+Alt+Del", systemImage: "command")
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        exitFullscreen()
                                    } label: {
                                        Label("Thoát toàn màn hình", systemImage: "arrow.down.right.and.arrow.up.left")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.headline.bold())
                                        .foregroundStyle(.white)
                                        .frame(width: 42, height: 42)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
                                }
                                .padding(.top, 12)
                                .padding(.trailing, 16)
                            }
                            Spacer()

                            if showKeyboardInput {
                                HStack(spacing: 8) {
                                    TextField("Nhập chữ gửi lên VNC...", text: $typedText)
                                        .textFieldStyle(.roundedBorder)
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.never)
                                        .focused($keyboardFocused)
                                        .onSubmit {
                                            if !typedText.isEmpty {
                                                rfb.sendText(typedText + "\n")
                                                typedText = ""
                                            } else {
                                                rfb.sendKeyEvent(keysym: 0xff0d, down: true)
                                                rfb.sendKeyEvent(keysym: 0xff0d, down: false)
                                            }
                                        }
                                    Button("Gửi") {
                                        if !typedText.isEmpty {
                                            rfb.sendText(typedText)
                                            typedText = ""
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(ui.accent)

                                    Button {
                                        rfb.sendKeyEvent(keysym: 0xff08, down: true)
                                        rfb.sendKeyEvent(keysym: 0xff08, down: false)
                                    } label: {
                                        Image(systemName: "delete.left")
                                    }
                                    .buttonStyle(.bordered)

                                    Button {
                                        showKeyboardInput = false
                                        keyboardFocused = false
                                    } label: {
                                        Image(systemName: "keyboard.chevron.compact.down")
                                    }
                                    .buttonStyle(.bordered)
                                }
                                .padding(10)
                                .background(.ultraThinMaterial)
                            }
                        }
                    }
                }
            }
        }
        .toolbar(isFullscreen ? .hidden : .visible, for: .tabBar)
        .statusBarHidden(isFullscreen)
        .onDisappear {
            if isFullscreen {
                OrientationHelper.setLandscape(false)
                isFullscreen = false
            }
            disconnectAll()
        }
    }

    private func enterFullscreen() {
        isFullscreen = true
        OrientationHelper.setLandscape(true)
    }

    private func exitFullscreen() {
        showKeyboardInput = false
        keyboardFocused = false
        isFullscreen = false
        OrientationHelper.setLandscape(false)
    }

    private func disconnectAll() {
        rfb.disconnect()
        tunnel?.stop()
        tunnel = nil
    }

    private func connectRemoteVnc(profile: ServerProfile) {
        if profile.vncOverSsh {
            let t = SSHTunnel()
            self.tunnel = t
            Task {
                do {
                    let localPort = try await t.start(profile: profile, targetHost: "127.0.0.1", targetPort: profile.vncPort)
                    await MainActor.run {
                        rfb.connect(host: "127.0.0.1", port: localPort, password: profile.vncPassword)
                    }
                } catch {
                    await MainActor.run {
                        rfb.errorMessage = "SSH Tunnel lỗi: \(error.localizedDescription)"
                    }
                }
            }
        } else {
            rfb.connect(host: profile.host, port: profile.vncPort, password: profile.vncPassword)
        }
    }
}
