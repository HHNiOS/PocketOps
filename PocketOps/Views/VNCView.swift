import SwiftUI

struct VNCView: View {
    let profile: ServerProfile?
    @StateObject private var rfb = RFBClient()
    @State private var scale: CGFloat = 1.0
    @State private var tunnel: SSHTunnel?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("VNC\(profile?.vncOverSsh == true ? " (SSH Tunnel)" : ""): \(rfb.statusText)")
                    .font(.caption.bold())
                Spacer()
                Button("Ctrl+Alt+Del") {
                    rfb.sendCtrlAltDel()
                }
                .font(.caption)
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
                .disabled(profile == nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))

            if let err = rfb.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(Color.red.opacity(0.15))
            }

            GeometryReader { geo in
                ZStack {
                    Color.black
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
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "display")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text(profile.map { "Nhấn Kết nối tới \($0.host):\($0.vncPort)" } ?? "Chưa chọn server")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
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
