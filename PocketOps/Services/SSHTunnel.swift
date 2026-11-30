import Foundation
@preconcurrency import Citadel
import NIO
import NIOSSH

// Opens a local TCP listener on 127.0.0.1:<ephemeralPort> on iPhone and
// forwards traffic over the SSH connection to targetHost:targetPort on the remote server.
final class SSHTunnel: @unchecked Sendable {
    private var managedConn: ManagedSSHConnection?
    private var serverChannel: Channel?
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    private(set) var localPort: Int = 0

    func start(profile: ServerProfile, targetHost: String = "127.0.0.1", targetPort: Int) async throws -> Int {
        let conn = try await SSHConnector.connectManaged(profile: profile)
        self.managedConn = conn
        let client = conn.client

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(ChannelOptions.backlog, value: 16)
            .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { localChannel in
                self.bridgeChannel(localChannel: localChannel, sshClient: client, targetHost: targetHost, targetPort: targetPort)
            }

        let bound = try await bootstrap.bind(host: "127.0.0.1", port: 0).get()
        self.serverChannel = bound
        self.localPort = bound.localAddress?.port ?? 0
        return self.localPort
    }

    private func bridgeChannel(localChannel: Channel, sshClient: SSHClient, targetHost: String, targetPort: Int) -> EventLoopFuture<Void> {
        let promise = localChannel.eventLoop.makePromise(of: Void.self)
        Task {
            do {
                let origin = try SocketAddress(ipAddress: "127.0.0.1", port: 0)
                let remoteStream = try await sshClient.createDirectTCPIPChannel(
                    using: SSHChannelType.DirectTCPIP(
                        targetHost: targetHost,
                        targetPort: targetPort,
                        originatorAddress: origin
                    )
                ) { proxyChannel in
                    proxyChannel.pipeline.addHandler(TunnelGlueHandler(peer: localChannel))
                }
                try await localChannel.pipeline.addHandler(TunnelGlueHandler(peer: remoteStream)).get()
                promise.succeed(())
            } catch {
                localChannel.close(promise: nil)
                promise.fail(error)
            }
        }
        return promise.futureResult
    }

    func stop() {
        let sc = serverChannel
        let conn = managedConn
        serverChannel = nil
        managedConn = nil
        Task {
            try? await sc?.close()
            await conn?.close()
            try? await group.shutdownGracefully()
        }
    }
}

private final class TunnelGlueHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer

    private weak var peer: Channel?

    init(peer: Channel) {
        self.peer = peer
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let buf = unwrapInboundIn(data)
        peer?.writeAndFlush(buf, promise: nil)
    }

    func channelInactive(context: ChannelHandlerContext) {
        peer?.close(promise: nil)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        context.close(promise: nil)
        peer?.close(promise: nil)
    }
}
