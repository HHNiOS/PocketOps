import Foundation
import Network
import UIKit
import CommonCrypto

@MainActor
final class RFBClient: ObservableObject {
    @Published var frameImage: UIImage?
    @Published var statusText: String = "Chưa kết nối"
    @Published var isConnected: Bool = false
    @Published var errorMessage: String?

    private var connection: NWConnection?
    private var buffer = Data()
    private var width: Int = 0
    private var height: Int = 0
    private var framebuffer: [UInt8] = []
    private var vncPassword: String = ""

    private enum State {
        case handshakeVersion
        case securityTypes
        case vncChallenge
        case securityResult
        case serverInit
        case running
    }
    private var state: State = .handshakeVersion

    func connect(host: String, port: Int, password: String) {
        disconnect()
        self.vncPassword = password
        self.errorMessage = nil
        self.statusText = "Đang kết nối..."
        self.state = .handshakeVersion
        self.buffer.removeAll()

        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            errorMessage = "Port VNC không hợp lệ"
            return
        }

        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        self.connection = conn

        conn.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor in
                guard let self else { return }
                switch newState {
                case .ready:
                    self.statusText = "Handshake..."
                    self.receiveLoop()
                case .failed(let err):
                    self.isConnected = false
                    self.statusText = "Lỗi"
                    self.errorMessage = err.localizedDescription
                case .cancelled:
                    self.isConnected = false
                    self.statusText = "Đã ngắt"
                default:
                    break
                }
            }
        }
        conn.start(queue: .global(qos: .userInteractive))
    }

    func disconnect() {
        connection?.cancel()
        connection = nil
        isConnected = false
        statusText = "Đã ngắt"
    }

    func sendPointerEvent(x: Int, y: Int, buttonMask: UInt8) {
        guard isConnected, width > 0, height > 0 else { return }
        let cx = UInt16(max(0, min(width - 1, x)))
        let cy = UInt16(max(0, min(height - 1, y)))
        var pkt = Data([5, buttonMask])
        pkt.append(contentsOf: withUnsafeBytes(of: cx.bigEndian, Array.init))
        pkt.append(contentsOf: withUnsafeBytes(of: cy.bigEndian, Array.init))
        send(pkt)
    }

    func sendKeyEvent(keysym: UInt32, down: Bool) {
        guard isConnected else { return }
        var pkt = Data([4, down ? 1 : 0, 0, 0])
        pkt.append(contentsOf: withUnsafeBytes(of: keysym.bigEndian, Array.init))
        send(pkt)
    }

    func sendText(_ text: String) {
        for scalar in text.unicodeScalars {
            let sym: UInt32
            switch scalar.value {
            case 10, 13: sym = 0xff0d // Return
            case 9:      sym = 0xff09 // Tab
            case 27:     sym = 0xff1b // Escape
            case 127:    sym = 0xff08 // Backspace
            default:     sym = scalar.value
            }
            sendKeyEvent(keysym: sym, down: true)
            sendKeyEvent(keysym: sym, down: false)
        }
    }

    func sendCtrlAltDel() {
        let ctrl: UInt32 = 0xffe3
        let alt: UInt32 = 0xffe9
        let del: UInt32 = 0xffff
        sendKeyEvent(keysym: ctrl, down: true)
        sendKeyEvent(keysym: alt, down: true)
        sendKeyEvent(keysym: del, down: true)
        sendKeyEvent(keysym: del, down: false)
        sendKeyEvent(keysym: alt, down: false)
        sendKeyEvent(keysym: ctrl, down: false)
    }

    private func send(_ data: Data) {
        connection?.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receiveLoop() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, err in
            Task { @MainActor in
                guard let self else { return }
                if let data, !data.isEmpty {
                    self.buffer.append(data)
                    self.processBuffer()
                }
                if let err {
                    self.errorMessage = err.localizedDescription
                    self.disconnect()
                    return
                }
                if isComplete {
                    self.disconnect()
                    return
                }
                self.receiveLoop()
            }
        }
    }

    private func processBuffer() {
        while true {
            switch state {
            case .handshakeVersion:
                guard buffer.count >= 12 else { return }
                consume(12)
                send(Data("RFB 003.008\n".utf8))
                state = .securityTypes

            case .securityTypes:
                guard buffer.count >= 1 else { return }
                let count = Int(byte(at: 0))
                if count == 0 {
                    errorMessage = "Server từ chối kết nối VNC"
                    disconnect()
                    return
                }
                guard buffer.count >= 1 + count else { return }
                let start = buffer.startIndex
                let types = Array(buffer[(start + 1)..<(start + 1 + count)])
                consume(1 + count)
                if types.contains(1) {
                    send(Data([1])) // None
                    state = .securityResult
                } else if types.contains(2) {
                    send(Data([2])) // VNC Auth
                    state = .vncChallenge
                } else {
                    errorMessage = "Server yêu cầu Security Type chưa hỗ trợ: \(types)"
                    disconnect()
                    return
                }

            case .vncChallenge:
                guard buffer.count >= 16 else { return }
                let challenge = Data(buffer.prefix(16))
                consume(16)
                let response = encryptVncChallenge(challenge, password: vncPassword)
                send(response)
                state = .securityResult

            case .securityResult:
                guard buffer.count >= 4 else { return }
                let result = readUInt32(at: 0)
                consume(4)
                if result != 0 {
                    errorMessage = "Sai mật khẩu VNC hoặc xác thực thất bại"
                    disconnect()
                    return
                }
                send(Data([1])) // Shared flag = 1
                state = .serverInit

            case .serverInit:
                guard buffer.count >= 24 else { return }
                let w = Int(readUInt16(at: 0))
                let h = Int(readUInt16(at: 2))
                let nameLen = Int(readUInt32(at: 20))
                guard buffer.count >= 24 + nameLen else { return }
                consume(24 + nameLen)

                self.width = w
                self.height = h
                self.framebuffer = [UInt8](repeating: 255, count: w * h * 4)

                sendSetPixelFormat()
                sendSetEncodings()
                requestFramebufferUpdate(incremental: false)

                self.isConnected = true
                self.statusText = "\(w)×\(h)"
                state = .running

            case .running:
                guard buffer.count >= 1 else { return }
                let msgType = byte(at: 0)
                if msgType == 0 {
                    // FramebufferUpdate
                    guard buffer.count >= 4 else { return }
                    let rectCount = Int(readUInt16(at: 2))
                    var offset = 4
                    for _ in 0..<rectCount {
                        guard buffer.count >= offset + 12 else { return }
                        let rx = Int(readUInt16(at: offset))
                        let ry = Int(readUInt16(at: offset + 2))
                        let rw = Int(readUInt16(at: offset + 4))
                        let rh = Int(readUInt16(at: offset + 6))
                        let enc = Int32(bitPattern: readUInt32(at: offset + 8))
                        offset += 12

                        if enc == 0 {
                            // Raw 32-bit BGRA
                            let byteLen = rw * rh * 4
                            guard buffer.count >= offset + byteLen else { return }
                            blitRaw(rx: rx, ry: ry, rw: rw, rh: rh, offset: offset)
                            offset += byteLen
                        } else if enc == -223 {
                            // DesktopSize
                            self.width = rw
                            self.height = rh
                            self.framebuffer = [UInt8](repeating: 255, count: rw * rh * 4)
                        } else {
                            // Unsupported encoding fallback
                            errorMessage = "Encoding VNC \(enc) không được hỗ trợ"
                            disconnect()
                            return
                        }
                    }
                    consume(offset)
                    renderFramebuffer()
                    requestFramebufferUpdate(incremental: true)
                } else if msgType == 1 {
                    // SetColourMapEntries
                    guard buffer.count >= 6 else { return }
                    let count = Int(readUInt16(at: 4))
                    let total = 6 + count * 6
                    guard buffer.count >= total else { return }
                    consume(total)
                } else if msgType == 2 {
                    consume(1) // Bell
                } else if msgType == 3 {
                    // ServerCutText
                    guard buffer.count >= 8 else { return }
                    let len = Int(readUInt32(at: 4))
                    guard buffer.count >= 8 + len else { return }
                    let start = buffer.startIndex + 8
                    let textData = buffer[start..<(start + len)]
                    if let str = String(data: textData, encoding: .utf8) ?? String(data: textData, encoding: .isoLatin1) {
                        UIPasteboard.general.string = str
                    }
                    consume(8 + len)
                } else {
                    consume(1)
                }
            }
        }
    }

    private func sendSetPixelFormat() {
        var pkt = Data([0, 0, 0, 0]) // type 0 + 3 padding
        pkt.append(32) // bits-per-pixel
        pkt.append(24) // depth
        pkt.append(0)  // big-endian flag = 0 (little endian)
        pkt.append(1)  // true-color flag = 1
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(255).bigEndian, Array.init)) // red max
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(255).bigEndian, Array.init)) // green max
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(255).bigEndian, Array.init)) // blue max
        pkt.append(16) // red shift
        pkt.append(8)  // green shift
        pkt.append(0)  // blue shift
        pkt.append(contentsOf: [0, 0, 0]) // padding
        send(pkt)
    }

    private func sendSetEncodings() {
        let encodings: [Int32] = [0, -223] // Raw, DesktopSize
        var pkt = Data([2, 0])
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(encodings.count).bigEndian, Array.init))
        for e in encodings {
            pkt.append(contentsOf: withUnsafeBytes(of: e.bigEndian, Array.init))
        }
        send(pkt)
    }

    private func requestFramebufferUpdate(incremental: Bool) {
        var pkt = Data([3, incremental ? 1 : 0])
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(0).bigEndian, Array.init))
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(0).bigEndian, Array.init))
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(width).bigEndian, Array.init))
        pkt.append(contentsOf: withUnsafeBytes(of: UInt16(height).bigEndian, Array.init))
        send(pkt)
    }

    private func blitRaw(rx: Int, ry: Int, rw: Int, rh: Int, offset: Int) {
        let base = buffer.startIndex
        for row in 0..<rh {
            let dstY = ry + row
            guard dstY >= 0 && dstY < height else { continue }
            for col in 0..<rw {
                let dstX = rx + col
                guard dstX >= 0 && dstX < width else { continue }
                let srcIdx = base + offset + (row * rw + col) * 4
                let dstIdx = (dstY * width + dstX) * 4
                framebuffer[dstIdx] = buffer[srcIdx]         // B
                framebuffer[dstIdx + 1] = buffer[srcIdx + 1] // G
                framebuffer[dstIdx + 2] = buffer[srcIdx + 2] // R
                framebuffer[dstIdx + 3] = 255                // A
            }
        }
    }

    private func consume(_ count: Int) {
        if count >= buffer.count {
            buffer = Data()
        } else {
            buffer = Data(buffer.dropFirst(count))
        }
    }

    private func byte(at offset: Int) -> UInt8 {
        buffer[buffer.startIndex + offset]
    }

    private func renderFramebuffer() {
        guard width > 0, height > 0 else { return }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let data = Data(framebuffer)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
              ) else { return }
        self.frameImage = UIImage(cgImage: cgImage)
    }

    private func readUInt16(at offset: Int) -> UInt16 {
        let i = buffer.startIndex + offset
        return (UInt16(buffer[i]) << 8) | UInt16(buffer[i + 1])
    }

    private func readUInt32(at offset: Int) -> UInt32 {
        let i = buffer.startIndex + offset
        return (UInt32(buffer[i]) << 24)
            | (UInt32(buffer[i + 1]) << 16)
            | (UInt32(buffer[i + 2]) << 8)
            | UInt32(buffer[i + 3])
    }

    // VNC DES auth reverses bits of each key byte
    private func encryptVncChallenge(_ challenge: Data, password: String) -> Data {
        var keyBytes = [UInt8](repeating: 0, count: 8)
        let pwdBytes = Array(password.utf8)
        for i in 0..<min(8, pwdBytes.count) {
            var b = pwdBytes[i]
            var rev: UInt8 = 0
            for _ in 0..<8 {
                rev = (rev << 1) | (b & 1)
                b >>= 1
            }
            keyBytes[i] = rev
        }

        var out = Data(count: 16)
        var outLen: size_t = 0
        _ = out.withUnsafeMutableBytes { outPtr in
            challenge.withUnsafeBytes { inPtr in
                keyBytes.withUnsafeBytes { keyPtr in
                    CCCrypt(
                        CCOperation(kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmDES),
                        CCOptions(kCCOptionECBMode),
                        keyPtr.baseAddress, 8,
                        nil,
                        inPtr.baseAddress, 16,
                        outPtr.baseAddress, 16,
                        &outLen
                    )
                }
            }
        }
        return out
    }
}
