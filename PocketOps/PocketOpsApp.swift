import SwiftUI

@main
struct PocketOpsApp: App {
    @StateObject private var store = HostStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
