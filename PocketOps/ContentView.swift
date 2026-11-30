import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: HostStore
    @State private var selectedTab: Int = 4

    var body: some View {
        TabView(selection: $selectedTab) {
            StatsView(profile: store.activeHost)
                .tabItem {
                    Label("Stats", systemImage: "waveform.path.ecg")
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

            FilesView(profile: store.activeHost)
                .tabItem {
                    Label("Files", systemImage: "folder.fill")
                }
                .tag(3)

            HostsView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Hosts", systemImage: "server.rack")
                }
                .tag(4)
        }
        .tint(.cyan)
    }
}
