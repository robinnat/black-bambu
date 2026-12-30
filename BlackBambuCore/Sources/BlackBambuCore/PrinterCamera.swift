import BambuLAN
import Foundation

public enum CameraError: Error, Equatable {
    /// The printer closed. It does not say why: code refused, camera off or network cut.
    case closed
    /// What arrives is not the expected stream.
    case unexpected
    case invalidCode
}

/// A picture from the camera, as the printer sends it. Kept in memory only: nothing here knows how to write it.
public struct CameraFrame: Sendable, CustomStringConvertible, CustomReflectable {
    public let jpeg: Data

    /// Width and height announced by the file, without decoding the picture.
    public var size: (width: Int, height: Int)? {
        let bytes = [UInt8](jpeg.prefix(64 * 1024))
        var i = 2
        while i + 9 < bytes.count, bytes[i] == 0xFF {
            let marker = bytes[i + 1]
            // The image headers are C0 to CF, except three that hold something else.
            if (0xC0...0xCF).contains(marker), ![0xC4, 0xC8, 0xCC].contains(marker) {
                return (Int(bytes[i + 7]) << 8 | Int(bytes[i + 8]), Int(bytes[i + 5]) << 8 | Int(bytes[i + 6]))
            }
            i += 2 + (Int(bytes[i + 2]) << 8 | Int(bytes[i + 3]))
        }
        return nil
    }

    public var description: String { "CameraFrame" }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// The camera of an A1 or a P1, read only. A connection of its own, on its own port: no command, no setting.
///
/// Format described by OpenBambuAPI and ha-bambulab: an identification packet of 80 bytes, then JPEG pictures,
/// each preceded by 16 bytes that start with its size.
public struct PrinterCamera: Sendable, CustomStringConvertible, CustomReflectable {
    public static let port: UInt16 = 6000
    /// Without receiving anything for this long, the connection is considered dead.
    static let silence: TimeInterval = 10

    typealias Opener = @Sendable () throws -> any ByteStream
    private let accessCode: String
    private let open: Opener
    private let probe: @Sendable () -> Bool

    public init(host: String, serial: String, accessCode: String, pins: any CertificatePinStore, port: UInt16 = PrinterCamera.port) {
        self.init(accessCode: accessCode, probe: { PlainSocket.accepts(host: host, port: port, timeout: 3) }) {
            let opener: any SecureStreamOpening.Type = SecureStream.self
            return try opener.open(host: host, port: port, session: Data(UUID().uuidString.utf8), timeout: Self.silence) { der in
                // The certificate must be the one the main connection already accepted. Otherwise the code does not leave.
                pins.has(serial) && CertificateCheck.judge(der, serial: serial, pins: pins) == .accepted
            }
        }
    }

    init(accessCode: String, probe: @escaping @Sendable () -> Bool = { true }, open: @escaping Opener) {
        (self.accessCode, self.probe, self.open) = (accessCode, probe, open)
    }

    /// Does the port accept a connection? It is closed right away: nothing is sent, least of all the code.
    func isReachable() -> Bool { probe() }

    public var description: String { "PrinterCamera" }
    public var customMirror: Mirror { Mirror(self, children: []) }

    /// The pictures, only the most recent one if we do not keep up. No longer listening (or cancelling the task) closes the connection.
    public func frames() -> AsyncThrowingStream<CameraFrame, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { out in
            let tap = CameraTap()
            out.onTermination = { _ in tap.stop() }
            // A thread of its own: the read waits, sometimes for long.
            let thread = Thread {
                do {
                    try read(tap) { out.yield($0) }
                    out.finish()
                } catch { out.finish(throwing: error) }
            }
            thread.name = "Black Bambu camera"
            thread.start()
        }
    }

    /// Reads until the stop, the cut or the error. The connection is always closed on the way out.
    func read(_ tap: CameraTap, _ take: (CameraFrame) -> Void) throws {
        let login = try Self.login(accessCode), stream = try open()
        defer {
            tap.release()
            stream.close()
        }
        guard tap.hold(stream) else { return }
        do {
            try stream.secure()
            try stream.write(login)
            var reader = CameraReader()
            while !tap.isStopped {
                let part = try stream.read(max: 16 * 1024)
                guard !part.isEmpty else { throw CameraError.closed }
                for frame in try reader.add(part) where !tap.isStopped { take(frame) }
            }
        } catch {
            // Cutting makes the current read fail: that is not a fault.
            if !tap.isStopped { throw error }
        }
    }

    /// Size of the rest (64), type, two empty numbers, then the name and the code on 32 bytes each.
    static func login(_ code: String) throws -> Data {
        guard !code.isEmpty, code.utf8.count <= 32, code.utf8.allSatisfy({ (33...126).contains($0) }) else { throw CameraError.invalidCode }
        func padded(_ text: String) -> Data { Data(text.utf8) + Data(count: 32 - text.utf8.count) }
        return Data([0x40, 0, 0, 0, 0, 0x30, 0, 0]) + Data(count: 8) + padded(BambuMQTT.username) + padded(code)
    }
}

/// What it takes to stop the read from another thread, at once, even if it is waiting for a picture.
final class CameraTap: @unchecked Sendable {
    private let lock = NSLock()
    private var stream: (any ByteStream)?
    private var stopped = false

    var isStopped: Bool { lock.withLock { stopped } }

    /// False: the stop was asked during the connection.
    func hold(_ stream: any ByteStream) -> Bool {
        lock.withLock {
            if !stopped { self.stream = stream }
            return !stopped
        }
    }

    /// To call before closing: afterwards, the number of the socket can be used by another connection.
    func release() { lock.withLock { stream = nil } }

    func stop() {
        lock.withLock {
            stopped = true
            stream?.cut()
        }
    }
}

/// Splits the stream into pictures. Everything that comes from the network is checked and bounded.
struct CameraReader {
    static let headerSize = 16
    static let maxFrame = 4 * 1024 * 1024

    private var buffer = Data()
    /// Pictures announced but damaged, so thrown away.
    private(set) var dropped = 0

    mutating func add(_ part: Data) throws -> [CameraFrame] {
        buffer.append(part)
        var frames: [CameraFrame] = []
        while buffer.count >= Self.headerSize {
            let size = buffer.prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            guard size > 4, size <= Self.maxFrame else { throw CameraError.unexpected }
            guard buffer.count >= Self.headerSize + size else { break }
            let jpeg = Data(buffer.dropFirst(Self.headerSize).prefix(size))
            buffer = Data(buffer.dropFirst(Self.headerSize + size))
            if jpeg.starts(with: [0xFF, 0xD8]), jpeg.suffix(2).elementsEqual([0xFF, 0xD9]) { frames.append(CameraFrame(jpeg: jpeg)) } else { dropped += 1 }
        }
        return frames
    }
}
