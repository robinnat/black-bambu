import Foundation
import Security

/// A channel of bytes. Encrypted for real, a fake one in the tests.
protocol ByteStream: AnyObject {
    /// At most `max` bytes. Empty: the other side is done.
    func read(max: Int) throws -> Data
    func write(_ data: Data) throws
    /// The TLS exchange, to do before the first byte.
    func secure() throws
    /// Wakes up a read that is waiting, from another thread. It still has to be closed afterwards.
    func cut()
    func close()
}

enum StreamError: Error, Equatable {
    case unreachable
    case timeout
    /// The certificate is not the one of the printer: nothing was sent.
    case certificate
    case tls(OSStatus)
}

protocol SecureStreamOpening {
    static func open(host: String, port: UInt16, session: Data, timeout: TimeInterval, verify: @escaping (Data) -> Bool) throws -> any ByteStream
}

/// TLS on top of an ordinary network socket, blocking reads and writes: only to be used outside the main thread.
///
/// SecureTransport is old, but it is the only part of macOS that can resume a TLS session on another port
/// (`SSLSetPeerID`), which the data channel of a printer may require. Network.framework only does it for the
/// same port, and opening the same session with another library would take a dependency.
@available(macOS, deprecated: 10.15, message: "See the comment: no recent equivalent")
final class SecureStream: ByteStream, SecureStreamOpening {
    private let socket: Int32
    private let context: SSLContext
    private let verify: (Data) -> Bool
    private var isClosed = false

    static func open(host: String, port: UInt16, session: Data, timeout: TimeInterval, verify: @escaping (Data) -> Bool) throws -> any ByteStream {
        try SecureStream(host: host, port: port, session: session, timeout: timeout, verify: verify)
    }

    private init(host: String, port: UInt16, session: Data, timeout: TimeInterval, verify: @escaping (Data) -> Bool) throws {
        guard let context = SSLCreateContext(nil, .clientSide, .streamType) else { throw StreamError.tls(errSSLInternal) }
        self.context = context
        self.verify = verify
        socket = try PlainSocket.connect(host: host, port: port, timeout: timeout)
        SSLSetIOFuncs(context, readBytes, writeBytes)
        SSLSetConnection(context, UnsafeRawPointer(bitPattern: Int(socket)))
        SSLSetProtocolVersionMin(context, .tlsProtocol12)
        // The certificate of a printer is signed by itself: `verify` judges it, before anything is sent.
        SSLSetSessionOption(context, .breakOnServerAuth, true)
        _ = session.withUnsafeBytes { SSLSetPeerID(context, $0.baseAddress!, session.count) }
    }

    /// A resumed session does not show its certificate again: it was checked when this same session was opened.
    func secure() throws {
        while true {
            let status = SSLHandshake(context)
            if status == errSecSuccess { return }
            guard status == errSSLPeerAuthCompleted else { throw Self.error(status) }
            guard let leaf = leafCertificate(), verify(leaf) else { throw StreamError.certificate }
        }
    }

    deinit { close() }

    func read(max: Int) throws -> Data {
        var data = Data(count: max), count = 0
        let status = data.withUnsafeMutableBytes { SSLRead(context, $0.baseAddress!, max, &count) }
        if count == 0 {
            switch status {
            case errSecSuccess, errSSLClosedGraceful, errSSLClosedNoNotify, errSSLClosedAbort: return Data()
            default: throw Self.error(status)
            }
        }
        return data.prefix(count)
    }

    func write(_ data: Data) throws {
        var sent = 0
        while sent < data.count {
            var count = 0
            let status = data.withUnsafeBytes { SSLWrite(context, $0.baseAddress! + sent, data.count - sent, &count) }
            guard status == errSecSuccess, count > 0 else { throw Self.error(status) }
            sent += count
        }
    }

    func cut() { shutdown(socket, SHUT_RDWR) }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        SSLClose(context)
        Darwin.close(socket)
    }

    private func leafCertificate() -> Data? {
        var trust: SecTrust?
        guard SSLCopyPeerTrust(context, &trust) == errSecSuccess, let trust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let leaf = chain.first else { return nil }
        return SecCertificateCopyData(leaf) as Data
    }

    private static func error(_ status: OSStatus) -> StreamError { status == errSSLWouldBlock ? .timeout : .tls(status) }
}

/// An ordinary network socket, before any encryption.
enum PlainSocket {
    /// Opened then closed, without a single byte.
    static func accepts(host: String, port: UInt16, timeout: TimeInterval) -> Bool {
        guard let socket = try? connect(host: host, port: port, timeout: timeout) else { return false }
        Darwin.close(socket)
        return true
    }

    static func connect(host: String, port: UInt16, timeout: TimeInterval) throws -> Int32 {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &list) == 0, let first = list else { throw StreamError.unreachable }
        defer { freeaddrinfo(list) }

        let fd = Darwin.socket(first.pointee.ai_family, SOCK_STREAM, 0)
        guard fd >= 0 else { throw StreamError.unreachable }
        var on: Int32 = 1, buffer: Int32 = 64 * 1024   // small buffer: cutting a read leaves almost nothing on the way
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &buffer, socklen_t(MemoryLayout<Int32>.size))
        var limit = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))

        // A blocking connection would wait more than a minute for a printer that is off.
        let flags = fcntl(fd, F_GETFL)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        if Darwin.connect(fd, first.pointee.ai_addr, first.pointee.ai_addrlen) != 0 {
            var waiting = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            var problem: Int32 = 0, size = socklen_t(MemoryLayout<Int32>.size)
            guard errno == EINPROGRESS, poll(&waiting, 1, Int32(timeout * 1000)) == 1,
                  getsockopt(fd, SOL_SOCKET, SO_ERROR, &problem, &size) == 0, problem == 0
            else {
                Darwin.close(fd)
                throw StreamError.unreachable
            }
        }
        _ = fcntl(fd, F_SETFL, flags)
        return fd
    }
}

private func readBytes(_ connection: SSLConnectionRef, _ data: UnsafeMutableRawPointer, _ length: UnsafeMutablePointer<Int>) -> OSStatus {
    let fd = Int32(Int(bitPattern: connection)), wanted = length.pointee
    var got = 0
    while got < wanted {
        let n = Darwin.read(fd, data + got, wanted - got)
        if n > 0 { got += n; continue }
        if n < 0, errno == EINTR { continue }
        length.pointee = got
        return n == 0 ? errSSLClosedGraceful : errno == EAGAIN ? errSSLWouldBlock : errSSLClosedAbort
    }
    return errSecSuccess
}

private func writeBytes(_ connection: SSLConnectionRef, _ data: UnsafeRawPointer, _ length: UnsafeMutablePointer<Int>) -> OSStatus {
    let fd = Int32(Int(bitPattern: connection)), wanted = length.pointee
    var sent = 0
    while sent < wanted {
        let n = Darwin.write(fd, data + sent, wanted - sent)
        if n > 0 { sent += n; continue }
        if n < 0, errno == EINTR { continue }
        length.pointee = sent
        return errno == EAGAIN ? errSSLWouldBlock : errSSLClosedAbort
    }
    return errSecSuccess
}
