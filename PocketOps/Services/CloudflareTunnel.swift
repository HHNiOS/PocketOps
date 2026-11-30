import Foundation
import NIO

// Bridges a local TCP port on 127.0.0.1 to a Cloudflare Tunnel WebSocket endpoint (wss://<host>)
// with optional Cloudflare Access Service Token headers.
final class CloudflareTunnel: @unchecked Sendable {
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    private var serverChannel: Channel?
    private let lock = NSLock()
    private var tasks: [URLSessionWebSocketTask] = []
    private var stopped = false
    private(set) var localPort: Int = 0

    func start(hostname: String, clientId: String, clientSecret: String) async throws -> Int {
        let cleanHost = hostname
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "wss://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))

        guard !cleanHost.isEmpty, let url = URL(string: "wss://\(cleanHost)") else {
            throw URLError(.badURL)
        }

        let cid = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let csec = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(ChannelOptions.backlog, value: 8)
            .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { [weak self] localChannel in
                guard let self, !self.isStopped() else {
                    return localChannel.close()
                }
                var req = URLRequest(url: url)
                req.timeoutInterval = 20
                if !cid.isEmpty {
                    req.setValue(cid, forHTTPHeaderField: "CF-Access-Client-Id")
                }
                if !csec.isEmpty {
                    req.setValue(csec, forHTTPHeaderField: "CF-Access-Client-Secret")
                }

                let wsTask = URLSession.shared.webSocketTask(with: req)
                self.trackTask(wsTask)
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

    private func isStopped() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    private func trackTask(_ task: URLSessionWebSocketTask) {
        lock.lock()
        tasks.append(task)
        lock.unlock()
    }

    func stop() {
        lock.lock()
        stopped = true
        let allTasks = tasks
        tasks.removeAll()
        lock.unlock()

        for t in allTasks {
            t.cancel(with: .goingAway, reason: nil)
        }

        let sc = serverChannel
        serverChannel = nil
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
            guard let self, let ch = self.channel else { return }
            switch result {
            case .success(let message):
                let data: Data?
                switch message {
                case .data(let d): data = d
                case .string(let s): data = s.data(using: .utf8)
                @unknown default: data = nil
                }
                if let data, !data.isEmpty {
                    ch.eventLoop.execute {
                        guard ch.isActive else { return }
                        var buf = ch.allocator.buffer(capacity: data.count)
                        buf.writeBytes(data)
                        ch.writeAndFlush(buf, promise: nil)
                    }
                }
                self.startReceiving()
            case .failure:
                ch.eventLoop.execute {
                    ch.close(promise: nil)
                }
            }
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        var buf = unwrapInboundIn(data)
        guard let bytes = buf.readBytes(length: buf.readableBytes), !bytes.isEmpty else { return }
        let ch = context.channel
        wsTask.send(.data(Data(bytes))) { error in
            if error != nil {
                ch.eventLoop.execute {
                    ch.close(promise: nil)
                }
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
