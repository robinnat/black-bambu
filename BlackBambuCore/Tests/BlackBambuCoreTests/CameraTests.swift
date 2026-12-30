import BambuLAN
import ImageIO
import XCTest
@testable import BlackBambuCore

/// The camera, against a printer in memory. The images are made up: none comes from a real camera.
final class CameraTests: XCTestCase {
    /// A fake JPEG: the right markers, a size header, and noise.
    private func jpeg(_ width: Int = 1280, _ height: Int = 720, weight: Int = 9000) -> Data {
        func two(_ n: Int) -> Data { Data([UInt8(n >> 8), UInt8(n & 255)]) }
        let intro = Data([0xFF, 0xD8, 0xFF, 0xE0]) + two(16) + Data(count: 14)
        let tables = Data([0xFF, 0xC4]) + two(6) + Data([1, 2, 3, 4])   // a C4 is not an image header
        let header = Data([0xFF, 0xC0]) + two(17) + Data([8]) + two(height) + two(width) + Data(count: 10)
        return intro + tables + header + Samples.noise(weight, seed: 9) + Data([0xFF, 0xD9])
    }

    private func packet(_ image: Data, size: Int? = nil) -> Data {
        let n = size ?? image.count
        return Data((0..<4).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) }) + Data([0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]) + image
    }

    /// Gives its bytes in small pieces, then waits like a real socket until it is cut.
    private final class FakeCamera: ByteStream, @unchecked Sendable {
        private let lock = NSCondition()
        private var body: Data
        private let staysOpen: Bool, certificateIsGood: Bool
        private var isCut = false
        private(set) var isSecure = false, isClosed = false
        private(set) var written = Data()

        init(_ body: Data, staysOpen: Bool = false, certificateIsGood: Bool = true) {
            (self.body, self.staysOpen, self.certificateIsGood) = (body, staysOpen, certificateIsGood)
        }
        func secure() throws {
            guard certificateIsGood else { throw StreamError.certificate }
            isSecure = true
        }
        func write(_ data: Data) throws {
            XCTAssertTrue(isSecure, "nothing leaves before the certificate is checked")
            written += data
        }
        func read(max: Int) throws -> Data {
            lock.lock()
            defer { lock.unlock() }
            while body.isEmpty, staysOpen, !isCut { lock.wait() }
            if isCut { throw StreamError.tls(-9806) }
            let part = Data(body.prefix(min(max, 4096)))
            body = Data(body.dropFirst(part.count))
            return part
        }
        func cut() { lock.withLock { isCut = true; lock.broadcast() } }
        func close() { lock.withLock { isClosed = true } }
        var closed: Bool { lock.withLock { isClosed } }
    }

    private func camera(_ stream: FakeCamera, code: String = "12345678") -> PrinterCamera { PrinterCamera(accessCode: code) { stream } }

    @MainActor private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition())
    }

    func testLoginPacket() throws {
        let packet = try PrinterCamera.login("12345678")
        XCTAssertEqual(packet.count, 80)
        XCTAssertEqual(Data(packet.prefix(16)), Data([0x40, 0, 0, 0, 0, 0x30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
        XCTAssertEqual(Data(packet[16..<48]), Data("bblp".utf8) + Data(count: 28))
        XCTAssertEqual(Data(packet[48..<80]), Data("12345678".utf8) + Data(count: 24))
        for bad in ["", String(repeating: "1", count: 33), "é", "a\0b"] { XCTAssertThrowsError(try PrinterCamera.login(bad)) }
    }

    func testReadsImagesInSmallParts() throws {
        let stream = FakeCamera(packet(jpeg()) + packet(jpeg(1920, 1080, weight: 60_000)))
        var frames: [CameraFrame] = []
        // The end of the stream is never a normal end: the camera has none.
        XCTAssertThrowsError(try camera(stream).read(CameraTap()) { frames.append($0) }) { XCTAssertEqual($0 as? CameraError, .closed) }
        XCTAssertEqual(frames.map(\.jpeg), [jpeg(), jpeg(1920, 1080, weight: 60_000)])
        XCTAssertEqual(frames.map { $0.size?.width }, [1280, 1920])
        XCTAssertEqual(frames.map { $0.size?.height }, [720, 1080])
        XCTAssertEqual(stream.written.count, 80)   // the identification packet, and nothing else
        XCTAssertTrue(stream.closed)
    }

    func testDamagedImagesAreSkippedAndNonsenseStops() throws {
        var reader = CameraReader()
        XCTAssertEqual(try reader.add(packet(Data([1, 2, 3, 4, 5, 6])) + packet(jpeg().dropLast()) + packet(jpeg())).count, 1)
        XCTAssertEqual(reader.dropped, 2)
        XCTAssertThrowsError(try reader.add(packet(jpeg(), size: 0))) { XCTAssertEqual($0 as? CameraError, .unexpected) }
        var other = CameraReader()
        XCTAssertThrowsError(try other.add(packet(jpeg(), size: CameraReader.maxFrame + 1)))
        XCTAssertNil(CameraFrame(jpeg: Data([0xFF, 0xD8, 0xFF, 0xE0, 0xFF, 0xFF, 0xFF, 0xD9])).size)
        XCTAssertNil(CameraFrame(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9])).size)
    }

    /// Another certificate: the code does not leave.
    func testCodeStaysHereWithAnotherCertificate() {
        let stream = FakeCamera(packet(jpeg()), certificateIsGood: false)
        XCTAssertThrowsError(try camera(stream).read(CameraTap()) { _ in XCTFail("no image expected") }) { XCTAssertEqual($0 as? StreamError, .certificate) }
        XCTAssertTrue(stream.written.isEmpty)
        XCTAssertTrue(stream.closed)
    }

    /// No longer listening closes the connection, even if it is waiting for an image.
    func testStoppingClosesAtOnce() async throws {
        let stream = FakeCamera(packet(jpeg()), staysOpen: true), camera = camera(stream)
        let listening = Task {
            var count = 0
            for try await _ in camera.frames() { count += 1 }
            return count
        }
        await waitUntil { stream.written.count == 80 }
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertFalse(stream.closed)
        listening.cancel()
        await waitUntil { stream.closed }
        let count = try await listening.value
        XCTAssertEqual(count, 1)
        // Leaving the loop is enough too.
        let second = FakeCamera(packet(jpeg()), staysOpen: true)
        for try await _ in self.camera(second).frames() { break }
        await waitUntil { second.closed }
    }

    /// Stopped while connecting: closed before sending anything at all.
    func testStoppedWhileConnecting() throws {
        let stream = FakeCamera(packet(jpeg())), tap = CameraTap()
        tap.stop()
        try camera(stream).read(tap) { _ in XCTFail("no image expected") }
        XCTAssertTrue(stream.written.isEmpty)
        XCTAssertTrue(stream.closed)
    }

    // MARK: What the button shows and does

    /// A real image, drawn here: a gradient, at the size of the A1 mini.
    private func picture(_ width: Int = 1680, _ height: Int = 1080) -> Data {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
        let data = NSMutableData(), out = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(out, context.makeImage()!, nil)
        CGImageDestinationFinalize(out)
        return data as Data
    }

    @MainActor private func isLive(_ feed: CameraFeed) -> Bool { if case .live = feed.state { true } else { false } }

    /// The button only appears if the port answers, and nothing is opened or sent before the click.
    @MainActor func testButtonOnlyWithAnOpenPort() async {
        let feed = CameraFeed(), stream = FakeCamera(Data())
        XCTAssertEqual(feed.state, .hidden)
        feed.toggle()
        XCTAssertEqual(feed.state, .hidden)
        feed.offer(PrinterCamera(accessCode: "12345678", probe: { false }) { stream })
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(feed.state, .hidden)
        feed.offer(camera(stream))
        await waitUntil { feed.state == .ready }
        XCTAssertFalse(stream.isSecure)
        XCTAssertTrue(stream.written.isEmpty)
        // The port has closed since.
        feed.offer(PrinterCamera(accessCode: "12345678", probe: { false }) { stream })
        await waitUntil { feed.state == .hidden }
        feed.offer(nil)
        XCTAssertEqual(feed.state, .hidden)
    }

    /// One click shows the video, another one stops it: no more image, no more connection.
    @MainActor func testVideoOnlyWhileAsked() async {
        let feed = CameraFeed(), stream = FakeCamera(packet(picture()), staysOpen: true)
        feed.offer(camera(stream))
        await waitUntil { feed.state == .ready }
        feed.toggle()
        XCTAssertEqual(feed.state, .connecting)
        XCTAssertTrue(feed.isRunning)
        await waitUntil { self.isLive(feed) }
        guard case .live(let image) = feed.state else { return }
        // Decoded at the useful size, proportions kept.
        XCTAssertEqual(image.picture.width, 800)
        XCTAssertEqual(image.picture.height, 514)
        // A new check of the port does not stop what is running.
        feed.offer(camera(stream))
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(isLive(feed))
        feed.toggle()
        XCTAssertEqual(feed.state, .ready)
        await waitUntil { stream.closed }
    }

    @MainActor func testCancelledWhileConnecting() async {
        let feed = CameraFeed(), stream = FakeCamera(Data(), staysOpen: true)
        feed.offer(camera(stream))
        await waitUntil { feed.state == .ready }
        feed.toggle()
        await waitUntil { stream.written.count == 80 }
        feed.toggle()
        XCTAssertEqual(feed.state, .ready)
        await waitUntil { stream.closed }
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(feed.state, .ready)   // a stop asked for is not a failure
    }

    /// Nothing in time, or nothing more after an image: the same message, and the connection is cut.
    @MainActor func testSilence() async {
        for body in [Data(), packet(picture()), packet(jpeg())] {
            let feed = CameraFeed(patience: .milliseconds(250)), stream = FakeCamera(body, staysOpen: true)
            feed.offer(camera(stream))
            await waitUntil { feed.state == .ready }
            feed.toggle()
            await waitUntil { feed.state == .silent }
            await waitUntil { stream.closed }
            // The next click tries again; closing the panel clears the message.
            feed.toggle()
            XCTAssertEqual(feed.state, .connecting)
            await waitUntil { feed.state == .silent }
            feed.stop()
            XCTAssertEqual(feed.state, .ready)
        }
    }

    /// Code refused or network cut: said at once, without waiting ten seconds.
    @MainActor func testClosedByThePrinter() async {
        let feed = CameraFeed(), stream = FakeCamera(Data())
        feed.offer(camera(stream))
        await waitUntil { feed.state == .ready }
        feed.toggle()
        await waitUntil { feed.state == .silent }
        XCTAssertTrue(stream.closed)
    }

    /// The printer no longer answers: the video goes away with the button.
    @MainActor func testPrinterLost() async {
        let feed = CameraFeed(), stream = FakeCamera(packet(picture()), staysOpen: true)
        feed.offer(camera(stream))
        await waitUntil { feed.state == .ready }
        feed.toggle()
        await waitUntil { self.isLive(feed) }
        feed.offer(nil)
        XCTAssertEqual(feed.state, .hidden)
        await waitUntil { stream.closed }
    }

    /// A damaged or oversized image is ignored.
    func testBadPictures() {
        XCTAssertNil(CameraImage(CameraFrame(jpeg: jpeg())))
        XCTAssertNil(CameraImage(CameraFrame(jpeg: jpeg(9000, 9000))))
        XCTAssertNil(CameraImage(CameraFrame(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]))))
        XCTAssertNotNil(CameraImage(CameraFrame(jpeg: picture(1280, 720))))
        XCTAssertEqual("\(CameraImage(CameraFrame(jpeg: picture()))!)", "CameraImage")
    }

    func testNothingShowsInALog() {
        let camera = PrinterCamera(host: "192.168.0.2", serial: Fixtures.serial, accessCode: "87654321", pins: MemoryPinStore())
        for text in ["\(camera)", String(reflecting: camera), "\(CameraFrame(jpeg: jpeg()))"] {
            XCTAssertFalse(text.contains("87654321") || text.contains("192.168") || text.contains(Fixtures.serial), text)
        }
        var dumped = ""
        dump(camera, to: &dumped)
        XCTAssertFalse(dumped.contains("87654321"))
    }
}
