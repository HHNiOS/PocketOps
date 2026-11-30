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

enum SSHConnector {
    static func connect(profile: ServerProfile) async throws -> SSHClient {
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

        return try await SSHClient.connect(
            host: profile.host,
            port: profile.sshPort,
            authenticationMethod: authMethod,
            hostKeyValidator: .acceptAnything(),
            reconnect: .never
        )
    }
}
