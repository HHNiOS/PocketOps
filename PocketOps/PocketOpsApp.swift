import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .allButUpsideDown

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }
}

enum OrientationHelper {
    @MainActor
    static func setLandscape(_ landscape: Bool) {
        AppDelegate.orientationLock = landscape ? .landscape : .allButUpsideDown
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        let prefs = UIWindowScene.GeometryPreferences.iOS(
            interfaceOrientations: landscape ? .landscapeRight : .portrait
        )
        scene.requestGeometryUpdate(prefs) { _ in }
    }
}

@main
struct PocketOpsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = HostStore()
    @StateObject private var ui = UISettings()
    @State private var showSplash = true
    @State private var bgTaskID: UIBackgroundTaskIdentifier = .invalid

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showSplash {
                    SplashView()
                        .transition(.opacity)
                } else {
                    ContentView()
                        .transition(.opacity)
                }
            }
            .environmentObject(store)
            .environmentObject(ui)
            .preferredColorScheme(.dark)
            .task {
                try? await Task.sleep(for: .milliseconds(1100))
                withAnimation(.easeOut(duration: 0.35)) {
                    showSplash = false
                }
            }
            .onChange(of: scenePhase) {
                if scenePhase == .background && ui.keepAliveInBackground {
                    BackgroundKeepAlive.shared.start()
                    if bgTaskID == .invalid {
                        bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "PocketOpsKeepAlive") {
                            UIApplication.shared.endBackgroundTask(bgTaskID)
                            bgTaskID = .invalid
                        }
                    }
                } else if scenePhase == .active {
                    BackgroundKeepAlive.shared.stop()
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                        bgTaskID = .invalid
                    }
                }
            }
        }
    }
}
