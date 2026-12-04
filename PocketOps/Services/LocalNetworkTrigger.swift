import Foundation
import Network

// Triggers the iOS Local Network permission prompt so BSD sockets (SwiftNIO/Citadel)
// are allowed to reach LAN IPs (192.168.x.x / 10.x.x.x) and the app appears in Settings.
enum LocalNetworkTrigger {
    private static var browser: NWBrowser?

    static func requestPermissionIfNeeded() {
        guard browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: .bonjour(type: "_ssh._tcp", domain: nil), using: params)
        b.stateUpdateHandler = { state in
            if case .ready = state {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    b.cancel()
                }
            }
        }
        b.start(queue: .global(qos: .utility))
        browser = b
    }
}
