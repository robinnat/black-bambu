import XCTest
@testable import BlackBambuCore

@MainActor
final class HistoryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func report(_ phase: PrintPhase, key: String? = "Vase", percent: Int? = 10, remaining: Int? = 60, start: Date? = nil, color: String = "101010") -> PrinterReport {
        var r = PrinterReport()
        r.phase = phase
        r.jobKey = key
        r.jobName = key
        r.percent = percent
        r.remainingMinutes = remaining
        r.jobStart = start
        r.filament = Filament(material: "PLA", colorHex: color, source: .external)
        return r
    }

    private func feed(_ h: JobHistory, _ r: PrinterReport, at seconds: TimeInterval, end: Date? = nil) {
        h.update(serial: Fixtures.serial, report: r, observedEnd: end, now: t0.addingTimeInterval(seconds))
    }

    func testWholeJob() throws {
        let h = JobHistory(directory: directory)
        feed(h, report(.idle, key: nil), at: 0)
        XCTAssertEqual(h.records, [])
        feed(h, report(.preparing(nil), percent: 0, start: t0), at: 1)
        feed(h, report(.printing, start: t0), at: 60)
        feed(h, report(.printing, percent: 50, start: t0, color: "FFFFFF"), at: 600)
        XCTAssertEqual(h.records.count, 1)
        XCTAssertEqual(h.records[0].result, .running)
        let end = t0.addingTimeInterval(3600)
        feed(h, report(.finished, percent: 100, start: t0), at: 3600, end: end)
        let job = try XCTUnwrap(h.records.first)
        XCTAssertEqual(job.name, "Vase")
        XCTAssertEqual(job.result, .finished)
        XCTAssertEqual(job.start, t0)
        XCTAssertEqual(job.end, end)
        XCTAssertEqual(job.duration, 3600)
        XCTAssertEqual(job.materials, [.init(name: "PLA", colorHex: "101010"), .init(name: "PLA", colorHex: "FFFFFF")])
        // The same file started again is another print.
        feed(h, report(.preparing(nil), percent: 0), at: 4000)
        XCTAssertEqual(h.records.map(\.result), [.finished, .running])
        XCTAssertEqual(h.past(serial: Fixtures.serial), [job], "the current one is not there")
        XCTAssertEqual(h.past(serial: "0300BB000000000"), [], "each printer has its own")
    }

    /// Seen on a real A1 mini: the progress of the previous print stays for 4 to 28 seconds.
    func testLeftoverProgressIsNotAnotherJob() throws {
        for resent in [false, true] {
            let h = JobHistory(directory: nil)
            var state = ReportState()
            func send(_ fields: String, at seconds: TimeInterval) {
                state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\(fields)}}"), now: t0 + seconds)
                feed(h, state.report, at: seconds, end: state.observedEnd)
            }
            send("\"gcode_state\":\"FINISH\",\"mc_percent\":100,\"mc_remaining_time\":0,\"layer_num\":195,\"total_layer_num\":195,\"task_id\":\"77\",\"subtask_name\":\"Frame\"", at: 0)
            // Either the printer does not mention it, or it repeats the old number itself.
            send("\"gcode_state\":\"PREPARE\",\"task_id\":\"78\",\"subtask_name\":\"Vase\"" + (resent ? ",\"mc_percent\":100,\"layer_num\":195" : ""), at: 10)
            XCTAssertNil(state.report.percent)
            XCTAssertNil(state.report.layer)
            XCTAssertNil(state.report.remainingMinutes)
            send("\"nozzle_temper\":80", at: 38)
            send("\"mc_percent\":0,\"layer_num\":0,\"mc_remaining_time\":20", at: 42)
            XCTAssertEqual(state.report.percent, 0)
            send("\"gcode_state\":\"RUNNING\",\"mc_percent\":1", at: 200)
            send("\"mc_percent\":99", at: 1200)
            send("\"gcode_state\":\"FINISH\",\"mc_percent\":100", at: 1260)
            XCTAssertEqual(h.records.count, 1)
            XCTAssertEqual(h.records.first?.result, .finished)
            XCTAssertEqual(h.records.first?.start, t0 + 10)
        }
        // Even if the old number arrives once the print has started.
        let h = JobHistory(directory: nil)
        feed(h, report(.printing, percent: 100), at: 0)
        feed(h, report(.printing, percent: 0), at: 28)
        XCTAssertEqual(h.records.count, 1)
        // Much later, a progress that drops is another print of the same file.
        feed(h, report(.printing, percent: 60), at: 900)
        feed(h, report(.printing, percent: 2), at: 930)
        XCTAssertEqual(h.records.map(\.result), [.unknown, .running])
    }

    func testDoublesWrittenBeforeAreRemoved() throws {
        func record(_ key: String?, _ start: Date?, _ result: JobRecord.Result, _ printer: String = "a") -> JobRecord {
            var r = JobRecord(printer: printer, firstSeen: t0)
            (r.key, r.start, r.result) = (key, start, result)
            return r
        }
        let all = [record("1", t0, .unknown), record("9", t0, .running, "b"), record("1", t0, .finished),   // the same one, noted twice
                   record("2", t0, .unknown), record("2", t0 + 60, .finished),                               // started again: two real ones
                   record(nil, nil, .unknown), record(nil, nil, .finished), record("3", t0, .unknown)]
        XCTAssertEqual(JobHistory.withoutDoubles(all), Array(all[1...]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(all).write(to: directory.appendingPathComponent("historique.json"))
        XCTAssertEqual(JobHistory(directory: directory).records.count, 7)
    }

    func testFailedAndCancelled() {
        for (phase, result) in [(PrintPhase.failed(nil), JobRecord.Result.failed), (.cancelled, .cancelled)] {
            let h = JobHistory(directory: nil)
            feed(h, report(.printing), at: 0)
            feed(h, report(phase), at: 60, end: t0.addingTimeInterval(60))
            XCTAssertEqual(h.records.map(\.result), [result])
            XCTAssertNil(h.records[0].duration, "start never seen")
        }
    }

    /// The app was closed at the end: the time is not guessed.
    func testEndNotSeen() {
        let h = JobHistory(directory: nil)
        feed(h, report(.printing, start: t0), at: 0)
        feed(h, report(.finished, start: t0), at: 9000, end: nil)
        XCTAssertEqual(h.records[0].result, .finished, "the printer still speaks of the same job")
        XCTAssertNil(h.records[0].end)
        XCTAssertNil(h.records[0].duration)

        for other in [report(.idle, key: nil), report(.finished, key: "Other")] {
            let h = JobHistory(directory: nil)
            feed(h, report(.printing), at: 0)
            feed(h, other, at: 9000, end: t0)
            XCTAssertEqual(h.records[0].result, .unknown)
            XCTAssertNil(h.records[0].end)
        }
    }

    func testAnotherJobStartedWhileAway() {
        // Another file.
        var h = JobHistory(directory: nil)
        feed(h, report(.printing), at: 0)
        feed(h, report(.printing, key: "Other"), at: 5000)
        XCTAssertEqual(h.records.map(\.result), [.unknown, .running])
        // Same file, progress gone backwards.
        h = JobHistory(directory: nil)
        feed(h, report(.printing, percent: 80), at: 0)
        feed(h, report(.printing, percent: 5), at: 5000)
        XCTAssertEqual(h.records.map(\.result), [.unknown, .running])
        // Same file, further on, but the absence is longer than what was left.
        h = JobHistory(directory: nil)
        feed(h, report(.printing, percent: 20, remaining: 60), at: 0)
        feed(h, report(.printing, percent: 40, remaining: 45), at: 20_000)
        XCTAssertEqual(h.records.map(\.result), [.unknown, .running])
        // Same absence, but the print was paused: it is the same one.
        h = JobHistory(directory: nil)
        feed(h, report(.paused(nil), percent: 20, remaining: 60), at: 0)
        feed(h, report(.printing, percent: 21, remaining: 59), at: 20_000)
        XCTAssertEqual(h.records.map(\.result), [.running])
        // A plausible absence: it is the same one.
        h = JobHistory(directory: nil)
        feed(h, report(.printing, percent: 20, remaining: 60), at: 0)
        feed(h, report(.printing, percent: 50, remaining: 35), at: 1500)
        XCTAssertEqual(h.records.map(\.result), [.running])
    }

    func testNameArrivingLate() {
        let h = JobHistory(directory: nil)
        feed(h, report(.preparing(nil), key: "Old", percent: 0), at: 0)
        feed(h, report(.preparing(nil), key: "Vase", percent: 0), at: 3)
        XCTAssertEqual(h.records.map(\.name), ["Vase"])
    }

    func testSurvivesARestartWithoutTheSerial() throws {
        let h = JobHistory(directory: directory)
        feed(h, report(.printing, percent: 20, start: t0), at: 0)
        let again = JobHistory(directory: directory)
        XCTAssertEqual(again.records, h.records)
        XCTAssertEqual(again.records.first?.start, t0)
        feed(again, report(.printing, percent: 25), at: 300)
        XCTAssertEqual(again.records.count, 1)
        let file = try String(contentsOf: directory.appendingPathComponent("historique.json"), encoding: .utf8)
        XCTAssertFalse(file.contains(Fixtures.serial))
    }

    /// The printer speaks every second: the disk does not have to follow.
    func testProgressIsNotWrittenEverySecond() throws {
        let h = JobHistory(directory: directory)
        let file = directory.appendingPathComponent("historique.json")
        feed(h, report(.printing, percent: 20, start: t0), at: 0)
        let first = try Data(contentsOf: file)
        feed(h, report(.printing, percent: 21, start: t0), at: 5)
        XCTAssertEqual(try Data(contentsOf: file), first)
        feed(h, report(.printing, percent: 22, start: t0), at: 90)
        XCTAssertNotEqual(try Data(contentsOf: file), first)
    }

    func testUnreadableFileIsKeptAside() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("damaged".utf8).write(to: directory.appendingPathComponent("historique.json"))
        let h = JobHistory(directory: directory)
        XCTAssertEqual(h.records, [])
        feed(h, report(.printing), at: 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), ["historique.illisible.json", "historique.json"])
    }
}
