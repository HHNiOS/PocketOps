import SwiftUI

@main
struct PocketOpsApp: App {
    @StateObject private var store = HostStore()
    @StateObject private var ui = UISettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(ui)
                .preferredColorScheme(.dark)
        }
    }
}
