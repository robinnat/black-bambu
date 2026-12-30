import XCTest
@testable import BlackBambuCore

/// The six rules of the return to the home screen after a print.
final class EndedPageTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let delay = EndedPage.delay
    private var state = ReportState()
    private var page = EndedPage()

    override func setUp() { (state, page) = (ReportState(), EndedPage()) }

    private func at(_ seconds: TimeInterval) -> Date { t0 + seconds }

    private func send(_ gcodeState: String, _ more: String = "", at seconds: TimeInterval) {
        state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"\(gcodeState)\"\(more)}}"), now: at(seconds))
    }

    /// True: the home screen.
    private func isHome(at seconds: TimeInterval, open: Bool = false) -> Bool {
        page.update(homeAt: state.homeAt, isOnScreen: open && !page.isOver, now: at(seconds))
        return page.isOver
    }

    private func printThen(_ end: String, _ more: String = "") {
        state.apply(Fixtures.a1miniPrinting, now: at(0))
        send(end, more, at: 60)
    }

    // 1. Finished or cancelled: ten minutes, then the home screen.
    func testFinishedOrCancelledStaysTenMinutes() {
        XCTAssertEqual(delay, 600)
        for end in [("FINISH", ""), ("FAILED", ",\"print_error\":50348044")] {
            setUp()
            printThen(end.0, end.1)
            XCTAssertEqual(state.report.phase, end.0 == "FINISH" ? .finished : .cancelled)
            XCTAssertFalse(isHome(at: 60))
            XCTAssertFalse(isHome(at: 60 + delay - 1))
            XCTAssertTrue(isHome(at: 60 + delay))
        }
    }

    // 2. Failure: the delay only starts once it has been seen.
    func testFailureWaitsToBeSeen() {
        printThen("FAILED")
        XCTAssertFalse(isHome(at: 5 * 86_400), "a failure that was never seen does not disappear")
        XCTAssertTrue(state.markFailureSeen(at(90_000)))
        XCTAssertFalse(state.markFailureSeen(at(90_300)), "only the first opening counts")
        XCTAssertFalse(isHome(at: 90_000 + delay - 1))
        XCTAssertTrue(isHome(at: 90_000 + delay))
        // The next failure is entitled to its own delay.
        send("RUNNING", at: 100_000)
        send("FAILED", at: 100_060)
        XCTAssertNil(state.homeAt)
    }

    func testOnlyAFailureIsMarkedSeen() {
        printThen("FINISH")
        XCTAssertFalse(state.markFailureSeen(at(70)))
        XCTAssertNil(state.failureSeenAt)
    }

    // 3. An end the app did not see.
    func testUnseenEndGoesHomeAtOnce() {
        send("FINISH", at: 0)
        XCTAssertTrue(isHome(at: 0))
        // The app was away in the middle of a print.
        setUp()
        state.apply(Fixtures.a1miniPrinting, now: at(0))
        send("FINISH", at: 9000)
        XCTAssertTrue(isHome(at: 9000))
        // A failure, however, still waits to be seen.
        setUp()
        send("FAILED", at: 0)
        XCTAssertFalse(isHome(at: 90_000))
        XCTAssertTrue(state.markFailureSeen(at(90_000)))
        XCTAssertTrue(isHome(at: 90_000 + delay))
    }

    func testAnotherJobEndedWhileAway() {
        printThen("FINISH", ",\"task_id\":\"77\"")
        XCTAssertNotNil(state.observedEnd)
        send("FINISH", ",\"task_id\":\"78\"", at: 400)
        XCTAssertNil(state.observedEnd, "that time was the one of the other print")
        XCTAssertTrue(isHome(at: 400))
        setUp()
        printThen("FAILED", ",\"task_id\":\"77\"")
        _ = state.markFailureSeen(at(70))
        send("FAILED", ",\"task_id\":\"78\"", at: 9000)
        XCTAssertFalse(isHome(at: 9000), "this new failure has not been seen")
    }

    // 4. Panel open at the time of the change: nothing moves before it closes.
    func testNothingChangesUnderTheEyes() {
        printThen("FINISH")
        XCTAssertFalse(isHome(at: 60 + delay - 1, open: true))
        XCTAssertFalse(isHome(at: 60 + delay, open: true))
        XCTAssertFalse(isHome(at: 60 + delay + 500, open: true))
        XCTAssertTrue(isHome(at: 60 + delay + 501))
        XCTAssertTrue(isHome(at: 60 + delay + 502, open: true), "at the next opening, it is the home screen")
    }

    // 5. A new job takes the page back at once.
    func testANewJobTakesThePageBack() {
        for working in ["PREPARE", "RUNNING", "PAUSE"] {
            setUp()
            printThen("FINISH")
            XCTAssertTrue(isHome(at: 60 + delay))
            send(working, at: 5000)
            XCTAssertTrue(state.report.phase.isWorking)
            XCTAssertFalse(isHome(at: 5000), working)
            XCTAssertNil(state.homeAt)
            // And its own end has its ten minutes.
            send("FINISH", at: 5060)
            XCTAssertFalse(isHome(at: 5060 + delay - 1))
            XCTAssertTrue(isHome(at: 5060 + delay))
        }
    }

    // 6. The delay follows the real time, even after a restart of the app.
    func testRestartKeepsTheRealTime() throws {
        func restart() throws {
            state = try JSONDecoder().decode(ReportState.self, from: JSONEncoder().encode(state))
            page = EndedPage()
        }
        printThen("FINISH")
        try restart()
        XCTAssertFalse(isHome(at: 300))
        send("FINISH", at: 400)
        XCTAssertFalse(isHome(at: 400))
        XCTAssertTrue(isHome(at: 60 + delay))
        try restart()
        XCTAssertTrue(isHome(at: 61 + delay), "not ten more minutes")

        setUp()
        printThen("FAILED")
        _ = state.markFailureSeen(at(100))
        try restart()
        XCTAssertFalse(isHome(at: 100 + delay - 1))
        XCTAssertTrue(isHome(at: 100 + delay))
    }

    /// The app stayed closed for more than five minutes: its last report is worth nothing any more, but what it knows about the end is.
    func testLongRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = ReportCache(serial: Fixtures.serial, directory: folder)
        func restart(at seconds: TimeInterval) throws {
            cache.save(state)
            state = try XCTUnwrap(cache.load(now: at(seconds)))
            page = EndedPage()
            XCTAssertEqual(state.report.phase, .unknown, "nothing old on screen")
            XCTAssertNil(state.homeAt)
        }
        printThen("FINISH", ",\"task_id\":\"77\"")
        try restart(at: 460)
        send("FINISH", ",\"task_id\":\"77\"", at: 461)
        XCTAssertFalse(isHome(at: 461))
        XCTAssertTrue(isHome(at: 60 + delay))

        // A failure already seen does not wait a second time.
        setUp()
        printThen("FAILED", ",\"task_id\":\"78\"")
        _ = state.markFailureSeen(at(100))
        try restart(at: 9000)
        send("FAILED", ",\"task_id\":\"78\"", at: 9001)
        XCTAssertTrue(isHome(at: 9001))

        // Cancelled: the cancel code has gone meanwhile, it does not become a failure.
        setUp()
        printThen("FAILED", ",\"task_id\":\"79\",\"print_error\":50348044")
        try restart(at: 9000)
        send("FAILED", ",\"task_id\":\"79\",\"print_error\":0", at: 9001)
        XCTAssertEqual(state.report.phase, .cancelled)
        XCTAssertTrue(isHome(at: 9001))

        // Another job failed during that time: that one was not seen, and it is not a cancellation.
        try restart(at: 20_000)
        send("FAILED", ",\"task_id\":\"80\",\"print_error\":0", at: 20_001)
        XCTAssertEqual(state.report.phase, .failed(nil))
        XCTAssertFalse(isHome(at: 90_000))
    }

    func testAFadingJobNumberIsNotAnotherJob() {
        printThen("FINISH", ",\"task_id\":\"77\"")
        send("FINISH", ",\"task_id\":\"0\"", at: 120)
        XCTAssertEqual(state.observedEnd, at(60))
        send("FINISH", ",\"subtask_name\":\"Other\"", at: 180)
        XCTAssertNil(state.observedEnd)
    }

    /// A state written by the previous version can be read back.
    func testReadsAnOlderCache() throws {
        printThen("FAILED")
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        old.removeValue(forKey: "failureSeenAt")
        let read = try JSONDecoder().decode(ReportState.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(read.observedEnd, at(60))
        XCTAssertNil(read.homeAt)
    }
}
