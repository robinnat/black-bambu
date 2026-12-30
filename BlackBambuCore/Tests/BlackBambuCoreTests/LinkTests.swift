import BambuCore
import BambuLAN
import XCTest
@testable import BlackBambuCore

/// A fake connection: notes what the app sends and replays what the printer would answer.
private final class FakeTransport: PrinterTransport, @unchecked Sendable {
    let events: AsyncStream<MQTTSession.Event>
    private let continuation: AsyncStream<MQTTSession.Event>.Continuation
    let verify: @Sendable (Data) -> Bool
    private(set) var published: [(topic: String, payload: Data)] = []
    private(set) var subscribed: [String] = []
    private(set) var stopped = false

    init(verify: @escaping @Sendable (Data) -> Bool) {
        self.verify = verify
        (events, continuation) = AsyncStream<MQTTSession.Event>.makeStream()
    }

    func start() {}
    func stop() { stopped = true }
    func subscribe(_ topic: String) { subscribed.append(topic) }
    /// The same message as the real connection: only the sending changes.
    func send(_ request: PrinterRequest, serial: String, sequence: String) {
        published.append((BambuMQTT.requestTopic(serial: serial), request.payload(sequence: sequence)))
    }
    func send(_ e: MQTTSession.Event) { continuation.yield(e) }
}

@MainActor
final class LinkTests: XCTestCase {
    private var transports: [FakeTransport] = []
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        suite = "black-bambu.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        transports = []
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    private func link(cache: URL? = nil) -> PrinterLink {
        PrinterLink(host: "192.168.0.2", serial: Fixtures.serial, accessCode: "x", pins: MemoryPinStore(), defaults: defaults, cacheDirectory: cache, lightPatience: .milliseconds(300)) {
            [unowned self] _, _, verify in
            let t = FakeTransport(verify: verify)
            self.transports.append(t)
            return t
        }
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(60)) }

    private func connected() async -> PrinterLink {
        let l = link()
        l.start()
        transports[0].send(.connected(leafDER: nil))
        await settle()
        return l
    }

    /// A state taken from the cache is not a change that was seen. A change received alone is one.
    func testKnowsWhichTransitionsItSaw() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        func run(_ messages: [String]) async -> [Bool] {
            transports = []
            let l = link(cache: folder)
            var seen: [Bool] = []
            l.onChange = { [unowned l] _, _ in seen.append(l.isFollowing) }
            l.start()
            transports[0].send(.connected(leafDER: nil))
            for m in messages { transports[0].send(.message(topic: "", payload: Fixtures.data("{\"print\":{\"command\":\"push_status\",\(m)}}"))) }
            await settle()
            l.stop()
            return seen
        }
        let full = "\"msg\":0,\"gcode_state\":\"RUNNING\",\"mc_percent\":40"
        var seen = await run([full, "\"msg\":1,\"mc_percent\":41"])
        XCTAssertEqual(seen, [false, true])
        // Restart, cache "printing": a change without a state proves nothing, then the full state says "pause".
        seen = await run(["\"msg\":1,\"mc_percent\":42", "\"msg\":0,\"gcode_state\":\"PAUSE\"", "\"msg\":1,\"gcode_state\":\"RUNNING\""])
        XCTAssertEqual(seen, [false, false, true])
        // Restart, and the pause arrives by itself: it has just started.
        seen = await run(["\"msg\":1,\"mc_percent\":43", "\"msg\":1,\"gcode_state\":\"PAUSE\""])
        XCTAssertEqual(seen, [false, true])
    }

    /// Without a click, the app only asks for the state.
    func testOnlyPushAllLeavesByItself() async {
        let l = await connected()
        transports[0].send(.message(topic: "", payload: Fixtures.a1miniPrinting))
        await settle()
        XCTAssertEqual(l.status, .online)
        XCTAssertEqual(l.report.percent, 42)
        XCTAssertEqual(transports[0].subscribed, ["device/\(Fixtures.serial)/report"])
        XCTAssertEqual(transports[0].published.count, 1)
        XCTAssertEqual(transports[0].published[0].topic, "device/\(Fixtures.serial)/request")
        let json = try? JSONSerialization.jsonObject(with: transports[0].published[0].payload) as? [String: [String: Any]]
        XCTAssertEqual(json?.keys.sorted(), ["pushing"])
        XCTAssertEqual(json?["pushing"]?["command"] as? String, "pushall")
    }

    func testNoSecondPushAllAfterReconnectOrRestart() async {
        let l = await connected()
        XCTAssertEqual(transports[0].published.count, 1)
        l.reconnect()
        transports[1].send(.connected(leafDER: nil))
        await settle()
        XCTAssertEqual(transports[1].published.count, 0, "less than 5 minutes after the first")

        let relaunched = link()
        relaunched.start()
        transports[2].send(.connected(leafDER: nil))
        await settle()
        XCTAssertEqual(transports[2].published.count, 0, "even after a restart of the app")
    }

    func testGate() {
        let gate = PushAllGate(serial: "s", defaults: defaults)
        let t = Date()
        XCTAssertEqual(gate.wait(now: t), 0)
        gate.markSent(now: t)
        XCTAssertEqual(gate.wait(now: t.addingTimeInterval(60)), 240, accuracy: 0.01)
        XCTAssertEqual(gate.wait(now: t.addingTimeInterval(300)), 0)
        XCTAssertEqual(gate.wait(now: t.addingTimeInterval(-9999)), 300, "clock set back")
    }

    /// A printer that is switched off is never "code refused", and the app keeps trying.
    func testPoweredOffIsUnreachable() async {
        let l = link()
        l.start()
        for i in 0..<5 {
            transports[i].send(.disconnected(reason: "timeout", beforeConnack: true))
            await settle()
            XCTAssertEqual(l.status, .unreachable)
            l.printerAnnounced(at: l.host)
        }
        XCTAssertEqual(transports.count, 6)
    }

    func testAnnouncementDoesNotRestartAnAttemptInProgress() async {
        let l = link()
        l.start()
        l.printerAnnounced(at: l.host)
        XCTAssertEqual(transports.count, 1)
        l.printerAnnounced(at: "192.168.0.9")
        XCTAssertEqual(transports.count, 2, "the printer changed address")
        XCTAssertEqual(l.host, "192.168.0.9")
    }

    func testWrongCodeStopsRetrying() async {
        let l = link()
        l.start()
        transports[0].send(.refused(5))
        transports[0].send(.disconnected(reason: nil, beforeConnack: false))
        await settle()
        XCTAssertEqual(l.status, .accessDenied)
        l.printerAnnounced(at: l.host)
        l.reconnect()
        XCTAssertEqual(transports.count, 1)
    }

    /// Some firmware versions close without answering when the code is wrong.
    func testSilentRefusalAfterHandshake() async {
        let l = link()
        l.start()
        for i in 0..<3 {
            _ = transports[i].verify(Data([1, 2, 3]))
            transports[i].send(.disconnected(reason: "closed", beforeConnack: true))
            await settle()
            if i < 2 { l.printerAnnounced(at: l.host) }
        }
        XCTAssertEqual(l.status, .accessDenied)
    }

    func testShortCutKeepsTheDisplay() async {
        let l = await connected()
        transports[0].send(.message(topic: "", payload: Fixtures.a1miniPrinting))
        await settle()
        transports[0].send(.disconnected(reason: "coupure", beforeConnack: false))
        await settle()
        XCTAssertEqual(l.status, .syncing)
        XCTAssertEqual(l.report.percent, 42)
    }

    func testCacheSurvivesARestart() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: dir) }
        let l = link(cache: dir)
        l.start()
        transports[0].send(.connected(leafDER: nil))
        transports[0].send(.message(topic: "", payload: Fixtures.a1miniPrinting))
        await settle()
        l.stop()
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(names.count, 1)
        XCTAssertFalse(names[0].contains(Fixtures.serial), "no serial number in a file name")

        let again = link(cache: dir)
        again.start()
        XCTAssertEqual(again.report.percent, 42)
        XCTAssertEqual(again.status, .syncing)
    }

    /// Deleting a printer that is not the one on screen: nothing is left of it, nothing changes for the other.
    func testForgettingAPrinterThatIsNotConnected() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: dir) }
        let pins = UserDefaultsPinStore(defaults: defaults, key: "certificats"), other = "0300BB000000000"
        for serial in [Fixtures.serial, other] {
            let l = PrinterLink(host: "192.168.0.2", serial: serial, accessCode: "x", pins: pins, defaults: defaults, cacheDirectory: dir) { [unowned self] _, _, verify in
                let t = FakeTransport(verify: verify)
                self.transports.append(t)
                return t
            }
            l.start()
            transports.last!.send(.connected(leafDER: Data(serial.utf8)))
            transports.last!.send(.message(topic: "", payload: Fixtures.a1miniPrinting))
            await settle()
            l.stop()
        }
        func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() }
        let both = try files()
        XCTAssertEqual(both.count, 2)
        let kept = pins.pin(for: Fixtures.serial)
        XCTAssertNotNil(kept)
        XCTAssertNotNil(pins.pin(for: other))

        PrinterLink.forget(serial: other, pins: pins, cacheDirectory: dir)
        let left = try files()
        XCTAssertEqual(left.count, 1)
        XCTAssertNil(pins.pin(for: other))
        XCTAssertEqual(pins.pin(for: Fixtures.serial), kept)
        let again = link(cache: dir)
        again.start()
        XCTAssertEqual(again.report.percent, 42, "the other one keeps its last state")
        XCTAssertGreaterThan(PushAllGate(serial: other, defaults: defaults).wait(), 0, "added again, it waits for its 5 minutes")

        PrinterLink.forget(serial: other, pins: pins, cacheDirectory: dir)   // already gone: nothing happens
        XCTAssertEqual(try files(), left)
    }

    func testCertificateChange() async {
        let l = link()
        l.start()
        transports[0].send(.certificateRejected)
        await settle()
        XCTAssertEqual(l.status, .certificateChanged)
    }

    // MARK: Light

    private func hear(_ body: String) async {
        transports.last!.send(.message(topic: "", payload: Fixtures.data(body)))
        await settle()
    }

    private func lamp(_ mode: String) async { await hear("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"lights_report\":[{\"node\":\"chamber_light\",\"mode\":\"\(mode)\"}]}}") }

    /// The requests sent for the light: "on" or "off", and their number.
    private var lampRequests: [(mode: String, sequence: String)] {
        transports.flatMap(\.published).compactMap {
            guard let body = (try? JSON.parse($0.payload))?["system"], let mode = body["led_mode"]?.stringValue, let sequence = body["sequence_id"]?.stringValue else { return nil }
            return (mode, sequence)
        }
    }

    func testLightFollowsTheReportOnly() async {
        let l = await connected()
        await hear("{\"print\":{\"command\":\"push_status\",\"msg\":0,\"gcode_state\":\"IDLE\"}}")
        XCTAssertNil(l.light, "the printer announces no light")
        l.switchLight()
        XCTAssertEqual(lampRequests.count, 0)

        await lamp("off")
        XCTAssertEqual(l.light, PrinterLight(isOn: false))
        l.switchLight()
        l.switchLight()   // a double click only leaves once
        XCTAssertEqual(l.light, PrinterLight(isOn: false, step: .waiting), "the state on screen is not the one that was asked for")
        XCTAssertEqual(lampRequests.map(\.mode), ["on"])
        await lamp("on")
        XCTAssertEqual(l.light, PrinterLight(isOn: true))
        l.switchLight()
        XCTAssertEqual(lampRequests.map(\.mode), ["on", "off"])
        XCTAssertEqual(Set(lampRequests.map(\.sequence)).count, 2, "one number per request")
        await lamp("off")
        XCTAssertEqual(l.light, PrinterLight(isOn: false))
        // Switched off or on by another app: nothing leaves, the state follows.
        await lamp("on")
        XCTAssertEqual(l.light, PrinterLight(isOn: true))
        XCTAssertEqual(lampRequests.count, 2)
    }

    func testLightWithoutConfirmation() async {
        let l = await connected()
        await lamp("on")
        l.switchLight()
        await hear("{\"system\":{\"command\":\"ledctrl\",\"led_node\":\"chamber_light\",\"led_mode\":\"off\",\"sequence_id\":\"\(lampRequests[0].sequence)\",\"result\":\"success\"}}")
        XCTAssertEqual(l.light, PrinterLight(isOn: true, step: .waiting), "\"success\" is not enough")
        await hear("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"nozzle_temper\":31}}")
        XCTAssertEqual(l.light?.step, .waiting)
        try? await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(l.light, PrinterLight(isOn: true, step: .silent), "back to the announced state")
        XCTAssertEqual(lampRequests.count, 1, "never sent again by itself")
        await lamp("off")
        XCTAssertEqual(l.light, PrinterLight(isOn: false), "confirmed late")
        l.switchLight()
        l.settleLight()   // panel closed
        XCTAssertEqual(l.light, PrinterLight(isOn: false))
        try? await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(l.light, PrinterLight(isOn: false), "no late message when it opens again")
    }

    func testLightRefused() async {
        func answer(_ sequence: String, _ result: String) -> String {
            "{\"system\":{\"command\":\"ledctrl\",\"sequence_id\":\"\(sequence)\",\"result\":\"\(result)\",\"reason\":\"mqtt message verify failed\",\"err_code\":84033543}}"
        }
        let l = await connected()
        await lamp("off")
        await hear(answer("20001", "failed"))
        XCTAssertEqual(l.light, PrinterLight(isOn: false), "nothing asked")
        l.switchLight()
        await hear(answer("20001", "failed"))
        XCTAssertEqual(l.light?.step, .waiting, "the answer given to another app")
        await hear(answer(lampRequests[0].sequence, "FAILED"))
        XCTAssertEqual(l.light, PrinterLight(isOn: false, step: .refused))
        try? await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(l.light, PrinterLight(isOn: false, step: .refused), "the refusal stays, without a new try")
        XCTAssertEqual(lampRequests.count, 1)
        l.switchLight()   // the person tries again
        XCTAssertEqual(l.light?.step, .waiting)
        XCTAssertEqual(lampRequests.count, 2)
    }

    /// A cut forgets the request: on the way back, nothing leaves and the announced state is shown.
    func testLightAfterACut() async {
        let l = await connected()
        await lamp("off")
        l.switchLight()
        transports[0].send(.disconnected(reason: "coupure", beforeConnack: false))
        await settle()
        XCTAssertNil(l.light, "out of reach: no button")
        l.switchLight()
        l.reconnect()
        transports[1].send(.connected(leafDER: nil))
        await lamp("off")
        XCTAssertEqual(l.light, PrinterLight(isOn: false))
        XCTAssertEqual(lampRequests.count, 1)
        XCTAssertEqual(transports[1].published.count, 0)
        l.stop()
        XCTAssertNil(l.light)
    }

    // MARK: Everything that leaves

    /// A print followed from start to end, a speed changed elsewhere, a pause, a cut: nothing leaves but the request for the state and the light.
    func testOnlyTheLightIsEverCommanded() async {
        let l = await connected()
        await lamp("off")
        for (state, level) in [("PREPARE", 2), ("RUNNING", 2), ("RUNNING", 3), ("PAUSE", 3), ("RUNNING", 1), ("FINISH", 1)] {
            await hear("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"gcode_state\":\"\(state)\",\"spd_lvl\":\(level)}}")
            XCTAssertEqual(l.report.speed?.rawValue, level, "the announced speed can still be read")
        }
        l.switchLight()
        await lamp("on")
        l.reconnect()
        let commands = transports.flatMap(\.published).compactMap { (try? JSON.parse($0.payload))?.objectValue?.values.first?["command"]?.stringValue }
        XCTAssertEqual(Set(commands), ["pushall", "ledctrl"])
        XCTAssertEqual(commands.filter { $0 == "ledctrl" }.count, 1)
    }
}
