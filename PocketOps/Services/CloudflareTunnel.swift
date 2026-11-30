import Foundation
import NIO

// Bridges a local TCP port on 127.0.0.1 to a Cloudflare Tunnel WebSocket endpoint (wss://<host>)
// with Cloudflare Access Service Token headers (CF-Access-Client-Id / CF-Access-Client-Secret).
final class CloudflareTunnel: @unchecked Sendable {
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    private var serverChannel: Channel?
    private var activeTask: URLSessionWebSocketTask?
    private(set) var localPort: Int = 0

    func start(hostname: String, clientId: String, clientSecret: String) async throws -> Int {
        let cleanHost = hostname
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "wss://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))

        guard let url = URL(string: "wss://\(cleanHost)") else {
            throw URLError(.badURL)
        }

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(ChannelOptions.backlog, value: 8)
            .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { localChannel in
                var req = URLRequest(url: url)
                req.timeoutInterval = 20
                let cid = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
                let csec = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cid.isEmpty {
                    req.setValue(cid, forHTTPHeaderField: "CF-Access-Client-Id")
                }
                if !csec.isEmpty {
                    req.setValue(csec, forHTTPHeaderField: "CF-Access-Client-Secret")
                }

                let wsTask = URLSession.shared.webSocketTask(with: req)
                self.activeTask = wsTask
                wsTask.resume()

                let handler = CFWebSocketGlueHandler(wsTask: wsTask, channel: localChannel)
                handler.startReceiving()
                return localChannel.pipeline.addHandler(handler)
            }

        let bound = try await bootstrap.bind(host: "127.0.0.1", port: 0).get()
        self.serverChannel = bound
        self.localPort = bound.localAddress?.port ?? 0
        return self.localPort
    }

    func stop() {
        let ws = activeTask
        let sc = serverChannel
        activeTask = nil
        serverChannel = nil
        ws?.cancel(with: .goingAway, reason: nil)
        Task {
            try? await sc?.close()
            try? await group.shutdownGracefully()
        }
    }
}

private final class CFWebSocketGlueHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer

    private let wsTask: URLSessionWebSocketTask
    private weak var channel: Channel?

    init(wsTask: URLSessionWebSocketTask, channel: Channel) {
        self.wsTask = wsTask
        self.channel = channel
    }

    func startReceiving() {
        wsTask.receive { [weak self] result in
            guard let self, let channel = self.channel else { return }
            switch result {
            case .success(let message):
                let data: Data?
                switch message {
                case .data(let d): data = d
                case .string(let s): data = s.data(using: .utf8)
                @unknown default: data = nil
                }
                if let data, !data.isEmpty {
                    channel.eventLoop.execute {
                        var buf = channel.allocator.buffer(capacity: data.count)
                        buf.writeBytes(data)
                        channel.writeAndFlush(buf, promise: nil)
                    }
                }
                self.startReceiving()
            case .failure:
                channel.close(promise: nil)
            }
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        var buf = unwrapInboundIn(data)
        guard let bytes = buf.readBytes(length: buf.readableBytes), !bytes.isEmpty else { return }
        wsTask.send(.data(Data(bytes))) { error in
            if error != nil {
                context.close(promise: nil)
            }
        }
    }

    func channelInactive(context: ChannelHandlerContext) {
        wsTask.cancel(with: .normalClosure, reason: nil)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        wsTask.cancel(with: .abnormalClosure, reason: nil)
        context.close(promise: nil)
    }
}
