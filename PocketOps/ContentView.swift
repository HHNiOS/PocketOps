import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: HostStore
    @EnvironmentObject var ui: UISettings
    @State private var selectedTab: Int = 4

    var body: some View {
        TabView(selection: $selectedTab) {
            StatsView(profile: store.activeHost, selectedTab: $selectedTab)
                .tabItem {
                    Label(ui.t("Trạng thái", "Status"), systemImage: "waveform.path.ecg")
                }
                .tag(0)

            SSHView(profile: store.activeHost)
                .tabItem {
                    Label("SSH", systemImage: "terminal")
                }
                .tag(1)

            VNCView(profile: store.activeHost)
                .tabItem {
                    Label("VNC", systemImage: "display")
                }
                .tag(2)

            FilesView(profile: store.activeHost, selectedTab: $selectedTab)
                .tabItem {
                    Label(ui.t("Tệp tin", "Files"), systemImage: "folder.fill")
                }
                .tag(3)

            HostsView(selectedTab: $selectedTab)
                .tabItem {
                    Label(ui.t("Máy chủ", "Hosts"), systemImage: "server.rack")
                }
                .tag(4)
        }
        .tint(ui.accent)
        .onAppear {
            LocalNetworkTrigger.requestPermissionIfNeeded()
        }
    }
}
