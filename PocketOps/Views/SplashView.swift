import SwiftUI

struct SplashView: View {
    @EnvironmentObject var ui: UISettings
    @State private var scale: CGFloat = 0.82
    @State private var opacity: Double = 0.0

    var body: some View {
        ZStack {
            ui.backgroundColor.ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color(white: 0.08))
                        .frame(width: 96, height: 96)
                        .overlay(
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .stroke(ui.accent.opacity(0.45), lineWidth: 1.5)
                        )
                        .shadow(color: ui.accent.opacity(0.25), radius: 20)

                    VStack(spacing: 6) {
                        Image(systemName: "terminal.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(.white)
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(ui.accent)
                    }
                }

                VStack(spacing: 6) {
                    Text("PocketOps")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("SSH · VNC · Server Monitor")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }

                ProgressView()
                    .tint(ui.accent)
                    .padding(.top, 8)
            }
            .scaleEffect(scale)
            .opacity(opacity)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                scale = 1.0
                opacity = 1.0
            }
        }
    }
}
