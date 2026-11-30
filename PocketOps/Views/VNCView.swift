import SwiftUI

struct VNCView: View {
    let profile: ServerProfile?
    @StateObject private var rfb = RFBClient()
    @State private var scale: CGFloat = 1.0
    @State private var tunnel: SSHTunnel?

    var body: some View {
        VStack(spacing: 0) {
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
                        .background(AppTheme.surface, in: Capsule())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Ctrl+Alt+Del") {
                    rfb.sendCtrlAltDel()
                }
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(AppTheme.surface, in: Capsule())
                .disabled(!rfb.isConnected)

                Button(rfb.isConnected ? "Ngắt" : "Kết nối") {
                    if rfb.isConnected {
                        rfb.disconnect()
                        tunnel?.stop()
                        tunnel = nil
                    } else if let profile {
                        connectRemoteVnc(profile: profile)
                    }
                }
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(rfb.isConnected ? AppTheme.red.opacity(0.2) : AppTheme.cyan, in: Capsule())
                .foregroundStyle(rfb.isConnected ? AppTheme.red : .black)
                .disabled(profile == nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.card)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(AppTheme.border), alignment: .bottom)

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
                    AppTheme.bg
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
                                rfb.sendPointerEvent(x: ix, y: iy, buttonMask: 1)
                                rfb.sendPointerEvent(x: ix, y: iy, buttonMask: 0)
                            }

                        if scale > 1.05 {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Button(String(format: "%.1fx · Reset", scale)) {
                                        withAnimation(.spring()) { scale = 1.0 }
                                    }
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .padding(12)
                                }
                            }
                        }
                    } else {
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(AppTheme.cyan.opacity(0.14))
                                    .frame(width: 72, height: 72)
                                Image(systemName: "display")
                                    .font(.system(size: 32))
                                    .foregroundStyle(AppTheme.cyan)
                            }
                            Text(profile.map { "\($0.host):\($0.vncPort)" } ?? "Chưa chọn server")
                                .font(.headline.monospaced())
                            if let profile {
                                Button {
                                    connectRemoteVnc(profile: profile)
                                } label: {
                                    Label("Mở màn hình VNC", systemImage: "play.fill")
                                        .font(.subheadline.bold())
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                        .background(AppTheme.cyan, in: Capsule())
                                        .foregroundStyle(.black)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onDisappear {
            rfb.disconnect()
            tunnel?.stop()
            tunnel = nil
        }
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
