import Foundation
import Citadel
import Crypto
import NIO
import NIOSSH

enum SSHServiceError: LocalizedError {
    case invalidAuth
    case notConnected

    var errorDescription: String? {
        switch self {
        case .invalidAuth: return "Thiếu mật khẩu hoặc Private Key hợp lệ."
        case .notConnected: return "Chưa kết nối SSH."
        }
    }
}

final class ManagedSSHConnection {
    let client: SSHClient
    private let cfTunnel: CloudflareTunnel?

    init(client: SSHClient, cfTunnel: CloudflareTunnel?) {
        self.client = client
        self.cfTunnel = cfTunnel
    }

    func close() async {
        try? await client.close()
        cfTunnel?.stop()
    }
}

enum SSHConnector {
    static func connectManaged(profile: ServerProfile) async throws -> ManagedSSHConnection {
        let authMethod: SSHAuthenticationMethod
        let key = profile.privateKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            if let edKey = try? Curve25519.Signing.PrivateKey(sshEd25519: key) {
                authMethod = .ed25519(username: profile.username, privateKey: edKey)
            } else if let rsaKey = try? Insecure.RSA.PrivateKey(sshRsa: key) {
                authMethod = .rsa(username: profile.username, privateKey: rsaKey)
            } else {
                authMethod = .passwordBased(username: profile.username, password: profile.password)
            }
        } else {
            authMethod = .passwordBased(username: profile.username, password: profile.password)
        }

        if profile.useCloudflareAccess {
            let cf = CloudflareTunnel()
            do {
                let localPort = try await cf.start(
                    hostname: profile.host,
                    clientId: profile.cfClientId,
                    clientSecret: profile.cfClientSecret
                )
                let client = try await SSHClient.connect(
                    host: "127.0.0.1",
                    port: localPort,
                    authenticationMethod: authMethod,
                    hostKeyValidator: .acceptAnything(),
                    reconnect: .never,
                    algorithms: .all
                )
                return ManagedSSHConnection(client: client, cfTunnel: cf)
            } catch {
                cf.stop()
                throw error
            }
        } else {
            let client = try await SSHClient.connect(
                host: profile.host,
                port: profile.sshPort,
                authenticationMethod: authMethod,
                hostKeyValidator: .acceptAnything(),
                reconnect: .never,
                algorithms: .all
            )
            return ManagedSSHConnection(client: client, cfTunnel: nil)
        }
    }
}
