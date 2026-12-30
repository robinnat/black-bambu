import XCTest
@testable import BlackBambuCore

/// What the colour of a temperature says: heating, cooling, or nothing.
final class HeatTrendTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var state = ReportState()

    override func setUp() { state = ReportState() }

    private func send(_ fields: String) {
        XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\(fields)}}"), now: t0), fields)
    }

    /// Sends the series of values for the same target and returns the trend of the nozzle after each one.
    private func nozzle(_ values: [Double], target: Double) -> [HeatTrend] {
        values.map {
            send("\"nozzle_temper\":\($0),\"nozzle_target_temper\":\(target)")
            return state.report.nozzle.trend
        }
    }

    private func first(_ current: Double?, _ target: Double?, canCool: Bool = true) -> HeatTrend {
        .next(after: nil, Temperature(current: current, target: target), canCool: canCool)
    }

    // 1. A full heating, from cold to the target, small overshoot included.
    func testFullHeating() {
        XCTAssertEqual(nozzle([25, 100, 214.9, 215, 217.9, 218, 219.5, 222, 224, 220], target: 220),
                       [.heating, .heating, .heating, .heating, .heating, .stable, .stable, .stable, .stable, .stable])
    }

    // 1. During the print, the value moves around the target: never a colour, even when passing through the middle zone.
    func testWobbleAroundTheTargetStaysStable() {
        XCTAssertEqual(Set(nozzle([220, 218, 222, 219, 221, 218, 222], target: 220)), [.stable])
        XCTAssertEqual(Set(nozzle([216, 224, 215, 225, 220], target: 220)), [.stable])
    }

    // 1. A real drop during the print shows, and goes away two degrees from the target.
    func testRealDropShowsUntilSettled() {
        XCTAssertEqual(nozzle([220, 214, 216, 217, 218], target: 220), [.stable, .heating, .heating, .heating, .stable])
    }

    // 2. The target goes down: it is cooling until it gets there.
    func testCoolingTowardsALowerTarget() {
        XCTAssertEqual(nozzle([220], target: 220), [.stable])
        XCTAssertEqual(nozzle([219, 160, 145, 142.1, 142, 139, 136], target: 140),
                       [.cooling, .cooling, .cooling, .cooling, .stable, .stable, .stable])
    }

    // The middle zone keeps the previous state, but not on the other side of the target.
    func testCrossingTheTargetEndsTheTrend() {
        XCTAssertEqual(nozzle([200, 223, 224], target: 220), [.heating, .stable, .stable])
        XCTAssertEqual(nozzle([240, 217], target: 220), [.cooling, .stable])
    }

    // 3. The stop, from 220 to 30: blue down to 40, then nothing.
    func testShutdownFrom220To30() {
        XCTAssertEqual(nozzle([220], target: 220), [.stable])
        XCTAssertEqual(nozzle([220, 112, 41, 40.1, 40, 39, 30], target: 0),
                       [.cooling, .cooling, .cooling, .cooling, .stable, .stable, .stable])
        XCTAssertEqual(first(112, nil), .cooling)
        XCTAssertEqual(first(28, nil), .stable)
    }

    // 4. First report, without a previous state.
    func testFirstReport() {
        XCTAssertEqual([first(217, 220), first(215, 220), first(214.9, 220)], [.stable, .stable, .heating])
        XCTAssertEqual([first(223, 220), first(225, 220), first(225.1, 220)], [.stable, .stable, .cooling])
    }

    // 5. The chamber can heat, never cool.
    func testChamberNeverCools() {
        XCTAssertEqual([first(30, 60, canCool: false), first(70, 60, canCool: false), first(55, 0, canCool: false), first(55, nil, canCool: false)],
                       [.heating, .stable, .stable, .stable])
        send("\"chamber_temper\":52.0")
        XCTAssertEqual(state.report.chamber?.trend, .stable)
        // 30 °C, target 60, in a single integer.
        send("\"device\":{\"ctc\":{\"info\":{\"temp\":\(60 << 16 | 30)}}}")
        XCTAssertEqual(state.report.chamber?.trend, .heating)
        send("\"device\":{\"ctc\":{\"info\":{\"temp\":\(60 << 16 | 57)}}}")
        XCTAssertEqual(state.report.chamber?.trend, .heating)
        send("\"device\":{\"ctc\":{\"info\":{\"temp\":\(0 << 16 | 57)}}}")
        XCTAssertEqual(state.report.chamber?.trend, .stable)
    }

    // 6. No value, no colour.
    func testMissingValueHasNoTrend() {
        XCTAssertEqual([first(nil, 220), first(nil, 0), first(nil, nil)], [.stable, .stable, .stable])
        XCTAssertEqual(HeatTrend.next(after: .heating, Temperature(current: nil, target: 220)), .stable)
        XCTAssertEqual(ReportState().report.nozzle.trend, .stable)
    }

    /// The A1 machines only send what changes: a report without a temperature changes nothing, and each element follows its own.
    func testPartialReportsAndSeparateElements() {
        send("\"gcode_state\":\"PREPARE\",\"nozzle_temper\":148,\"nozzle_target_temper\":220,\"bed_temper\":64,\"bed_target_temper\":65")
        send("\"nozzle_temper\":217")
        send("\"wifi_signal\":\"-48dBm\"")
        XCTAssertEqual([state.report.nozzle.trend, state.report.bed.trend], [.heating, .stable])
        send("\"bed_target_temper\":0")
        XCTAssertEqual([state.report.nozzle.trend, state.report.bed.trend], [.heating, .cooling])
    }

    /// The app restarts during the heating: same colour. A cache from before this version can still be read.
    func testSurvivesARestart() throws {
        send("\"nozzle_temper\":148,\"nozzle_target_temper\":220")
        send("\"nozzle_temper\":217")
        let saved = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(ReportState.self, from: saved).report.nozzle.trend, .heating)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        XCTAssertNotNil(old.removeValue(forKey: "trends"))
        let restored = try JSONDecoder().decode(ReportState.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(restored.report.nozzle, Temperature(current: 217, target: 220))
    }
}
