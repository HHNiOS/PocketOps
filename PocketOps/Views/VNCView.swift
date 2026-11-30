import SwiftUI
import UIKit

struct VNCView: View {
    let profile: ServerProfile?
    @EnvironmentObject var ui: UISettings
    @StateObject private var rfb = RFBClient()
    @State private var scale: CGFloat = 1.0
    @State private var tunnel: SSHTunnel?

    @State private var isFullscreen = false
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

                    Button(rfb.isConnected ? ui.t("Ngắt", "Disconnect") : ui.t("Kết nối", "Connect")) {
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
                .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.white.opacity(0.08)), alignment: .bottom)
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
                        ZStack {
                            Image(uiImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .scaleEffect(scale)

                            VNCTouchOverlay(
                                viewSize: geo.size,
                                imageSize: img.size,
                                scale: $scale,
                                onLeftClick: { x, y in
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 1)
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 0)
                                },
                                onDoubleLeftClick: { x, y in
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 1)
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 0)
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 1)
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 0)
                                },
                                onRightClick: { x, y in
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 4)
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: 0)
                                },
                                onDrag: { x, y, active in
                                    rfb.sendPointerEvent(x: x, y: y, buttonMask: active ? 1 : 0)
                                }
                            )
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
                            Text(profile.map { "\($0.host):\($0.vncPort)" } ?? ui.t("Chưa chọn server", "No server selected"))
                                .font(.headline.monospaced())
                            if let profile {
                                Button {
                                    connectRemoteVnc(profile: profile)
                                } label: {
                                    Label(ui.t("Kết nối VNC", "Connect VNC"), systemImage: "play.fill")
                                        .font(.subheadline.bold())
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                        .background(ui.accent, in: Capsule())
                                        .foregroundStyle(.black)
                                }
                            }
                        }
                    }

                    // Floating 3-dots menu in Fullscreen
                    if isFullscreen {
                        VStack {
                            HStack {
                                Spacer()
                                Menu {
                                    Button {
                                        showKeyboardInput.toggle()
                                        keyboardFocused = showKeyboardInput
                                    } label: {
                                        Label(showKeyboardInput ? ui.t("Ẩn bàn phím", "Hide Keyboard") : ui.t("Bật bàn phím", "Show Keyboard"), systemImage: "keyboard")
                                    }

                                    Button {
                                        if let str = UIPasteboard.general.string, !str.isEmpty {
                                            rfb.sendText(str)
                                        }
                                    } label: {
                                        Label(ui.t("Paste lên VNC", "Paste to VNC"), systemImage: "doc.on.clipboard")
                                    }

                                    Button {
                                        rfb.sendCtrlAltDel()
                                    } label: {
                                        Label(ui.t("Gửi Ctrl+Alt+Del", "Send Ctrl+Alt+Del"), systemImage: "command")
                                    }

                                    Button {
                                        scale = 1.0
                                    } label: {
                                        Label("Reset Zoom (1.0x)", systemImage: "arrow.counterclockwise")
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        exitFullscreen()
                                    } label: {
                                        Label(ui.t("Thoát toàn màn hình", "Exit Fullscreen"), systemImage: "arrow.down.right.and.arrow.up.left")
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

private struct VNCTouchOverlay: UIViewRepresentable {
    let viewSize: CGSize
    let imageSize: CGSize
    @Binding var scale: CGFloat
    let onLeftClick: (Int, Int) -> Void
    let onDoubleLeftClick: (Int, Int) -> Void
    let onRightClick: (Int, Int) -> Void
    let onDrag: (Int, Int, Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)

        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.45

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))

        view.addGestureRecognizer(doubleTap)
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(longPress)
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject {
        var parent: VNCTouchOverlay
        private var startScale: CGFloat = 1.0

        init(parent: VNCTouchOverlay) {
            self.parent = parent
        }

        private func mapPoint(_ pt: CGPoint) -> (Int, Int)? {
            let vw = parent.viewSize.width
            let vh = parent.viewSize.height
            let iw = parent.imageSize.width
            let ih = parent.imageSize.height
            guard vw > 0, vh > 0, iw > 0, ih > 0 else { return nil }

            let fitScale = min(vw / iw, vh / ih) * parent.scale
            let renderedW = iw * fitScale
            let renderedH = ih * fitScale
            let originX = (vw - renderedW) / 2
            let originY = (vh - renderedH) / 2

            let x = Int(((pt.x - originX) / renderedW) * iw)
            let y = Int(((pt.y - originY) / renderedH) * ih)
            return (max(0, min(Int(iw) - 1, x)), max(0, min(Int(ih) - 1, y)))
        }

        @objc func handleSingleTap(_ gr: UITapGestureRecognizer) {
            if let (x, y) = mapPoint(gr.location(in: gr.view)) {
                parent.onLeftClick(x, y)
            }
        }

        @objc func handleDoubleTap(_ gr: UITapGestureRecognizer) {
            if let (x, y) = mapPoint(gr.location(in: gr.view)) {
                parent.onDoubleLeftClick(x, y)
            }
        }

        @objc func handleLongPress(_ gr: UILongPressGestureRecognizer) {
            guard gr.state == .began else { return }
            if let (x, y) = mapPoint(gr.location(in: gr.view)) {
                parent.onRightClick(x, y)
            }
        }

        @objc func handlePan(_ gr: UIPanGestureRecognizer) {
            guard let (x, y) = mapPoint(gr.location(in: gr.view)) else { return }
            switch gr.state {
            case .began, .changed:
                parent.onDrag(x, y, true)
            case .ended, .cancelled:
                parent.onDrag(x, y, false)
            default:
                break
            }
        }

        @objc func handlePinch(_ gr: UIPinchGestureRecognizer) {
            if gr.state == .began {
                startScale = parent.scale
            } else if gr.state == .changed {
                parent.scale = max(1.0, min(4.0, startScale * gr.scale))
            }
        }
    }
}
