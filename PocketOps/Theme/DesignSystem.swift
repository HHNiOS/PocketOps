import SwiftUI

enum AppTheme {
    static let bg = Color(red: 0.008, green: 0.024, blue: 0.090)        // #020617
    static let card = Color(red: 0.055, green: 0.071, blue: 0.137)      // #0E1223
    static let surface = Color(red: 0.086, green: 0.114, blue: 0.192)   // #161D31
    static let border = Color.white.opacity(0.08)

    static let cyan = Color(red: 0.133, green: 0.827, blue: 0.933)      // #22D3EE
    static let emerald = Color(red: 0.133, green: 0.773, blue: 0.369)   // #22C55E
    static let amber = Color(red: 0.961, green: 0.620, blue: 0.043)     // #F59E0B
    static let red = Color(red: 0.937, green: 0.267, blue: 0.267)       // #EF4444
    static let violet = Color(red: 0.655, green: 0.545, blue: 0.980)    // #A78BFA

    static func usageColor(_ pct: Double) -> Color {
        if pct >= 85 { return red }
        if pct >= 65 { return amber }
        return emerald
    }
}

struct OLEDCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(16)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var pulsing: Bool = false

    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .scaleEffect(pulsing && pulse ? 1.35 : 1.0)
                .opacity(pulsing && pulse ? 0.55 : 1.0)
                .animation(pulsing ? .easeInOut(duration: 1.0).repeatForever(autoreverses: true) : .default, value: pulse)
                .onAppear { if pulsing { pulse = true } }
            Text(text)
                .font(.caption2.bold())
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.28), lineWidth: 1))
    }
}

struct MetricRingGauge: View {
    let title: String
    let subtitle: String
    let percent: Double
    let color: Color
    let icon: String

    var body: some View {
        OLEDCard {
            HStack {
                Image(systemName: icon)
                    .font(.caption.bold())
                    .foregroundStyle(color)
                    .frame(width: 24, height: 24)
                    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                Text(title)
                    .font(.subheadline.bold())
                Spacer()
            }

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0, percent / 100))))
                    .stroke(
                        AngularGradient(colors: [color.opacity(0.7), color], center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.45), value: percent)

                VStack(spacing: 2) {
                    Text(String(format: "%.0f%%", percent))
                        .font(.title3.bold().monospacedDigit())
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(height: 86)
            .frame(maxWidth: .infinity)
        }
    }
}

struct HostPickerPill: View {
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings

    var body: some View {
        if ui.showTabHostPicker {
            Menu {
                if store.hosts.isEmpty {
                    Text(ui.t("Chưa có máy chủ", "No servers"))
                } else {
                    ForEach(store.hosts) { host in
                        Button {
                            store.activeHostID = host.id
                        } label: {
                            HStack {
                                Text(host.name)
                                if store.activeHostID == host.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "server.rack")
                        .font(.caption2)
                    Text(store.activeHost?.name ?? ui.t("Chọn máy", "Select"))
                        .font(.caption.bold())
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: Capsule())
                .foregroundStyle(.primary)
            }
        }
    }
}
