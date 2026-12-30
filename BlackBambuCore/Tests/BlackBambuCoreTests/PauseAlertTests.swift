import XCTest
@testable import BlackBambuCore

/// One alert per pause, never for a pause asked for by hand, never when the app starts.
final class PauseAlertTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var alert = PauseAlert()
    private var phase = PrintPhase.printing

    override func setUp() { (alert, phase) = (PauseAlert(), .printing) }

    @discardableResult
    private func see(_ new: PrintPhase, at seconds: TimeInterval, isLive: Bool = true) -> PauseAlert.Action {
        defer { phase = new }
        return alert.update(from: phase, to: new, isLive: isLive, now: t0 + seconds)
    }

    func testOneAlertPerPauseThenWithdrawn() {
        see(.printing, at: 0)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 1), .show(.filamentRunout))
        for t in [2.0, 30, 4000] { XCTAssertEqual(see(.paused(.filamentRunout), at: t), .none) }
        XCTAssertEqual(see(.paused(nil), at: 4001), .none)   // the reason goes away, the pause lasts
        XCTAssertEqual(see(.printing, at: 4002), .withdraw)
        XCTAssertEqual(see(.printing, at: 4003), .none)
        // The end and the failure withdraw the alert too.
        for end in [PrintPhase.finished, .failed(.filamentRunout), .cancelled, .idle] {
            setUp()
            XCTAssertEqual(see(.paused(.frontCover), at: 1), .show(.frontCover))
            XCTAssertEqual(see(end, at: 90), .withdraw, "\(end)")
        }
    }

    func testPauseByHandIsSilent() {
        XCTAssertEqual(see(.paused(.user), at: 1), .none)
        XCTAssertEqual(see(.paused(nil), at: 60), .none)   // the printer has erased the reason
        see(.printing, at: 70)
        // The reason arrives one second after the state: still nothing.
        XCTAssertEqual(see(.paused(nil), at: 100), .wait(until: t0 + 110))
        XCTAssertEqual(see(.paused(.user), at: 101), .none)
        XCTAssertEqual(see(.paused(.user), at: 200), .none)
        // Paused by hand, then no filament left: that has to be said.
        XCTAssertEqual(see(.paused(.filamentRunout), at: 201), .show(.filamentRunout))
    }

    /// Planned in the file: the person is not necessarily there.
    func testPauseInTheFileAlerts() { XCTAssertEqual(see(.paused(.pauseInFile), at: 1), .show(.pauseInFile)) }

    func testUnknownCauseWaitsThenAlertsWithoutGuessing() {
        XCTAssertEqual(see(.paused(nil), at: 1), .wait(until: t0 + 11))
        XCTAssertEqual(see(.paused(nil), at: 5), .wait(until: t0 + 11))
        XCTAssertEqual(see(.paused(nil), at: 11), .show(nil))
        XCTAssertEqual(see(.paused(.fan), at: 12), .none)   // already warned
        XCTAssertEqual(see(.paused(.user), at: 13), .withdraw)
        setUp()
        see(.paused(nil), at: 1)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 3), .show(.filamentRunout))
        // Resumed before the end of the wait: nothing will have been shown.
        setUp()
        see(.paused(nil), at: 1)
        XCTAssertEqual(see(.printing, at: 4), .withdraw)
        XCTAssertEqual(see(.printing, at: 12), .none)
    }

    func testSameCauseRightAfterResumingIsSilent() {
        see(.paused(.spaghetti), at: 0)
        see(.printing, at: 100)
        XCTAssertEqual(see(.paused(.spaghetti), at: 159), .none)
        see(.printing, at: 170)
        XCTAssertEqual(see(.paused(.spaghetti), at: 229), .none)   // counted from the last resume
        see(.printing, at: 300)
        XCTAssertEqual(see(.paused(.spaghetti), at: 360), .show(.spaghetti))
        see(.printing, at: 400)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 410), .show(.filamentRunout))   // another cause
        // A pause by hand just before does not silence the next one.
        setUp()
        see(.paused(.user), at: 0)
        see(.printing, at: 10)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 20), .show(.filamentRunout))
    }

    /// The app starts during a pause: it did not see it begin, even if its cache said "printing".
    func testNothingAtLaunch() {
        XCTAssertEqual(see(.printing, at: 0, isLive: false), .none)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 1, isLive: false), .none)
        XCTAssertEqual(see(.paused(.filamentRunout), at: 60), .none)
        XCTAssertEqual(see(.printing, at: 61), .withdraw)   // the alert of the previous launch
        XCTAssertEqual(see(.paused(.filamentRunout), at: 62), .show(.filamentRunout))
        // Cache already paused, or state not received yet.
        for before in [PrintPhase.paused(.fan), .unknown, .idle] {
            setUp()
            phase = before
            XCTAssertEqual(see(.paused(.fan), at: 1), .none, "\(before)")
        }
        // Pause and resume during the absence: the old alert goes away with the first reliable report, once.
        setUp()
        XCTAssertEqual([see(.printing, at: 0, isLive: false), see(.printing, at: 1), see(.printing, at: 2)], [.none, .withdraw, .none])
    }

    func testAnUnknownStateChangesNothing() {
        see(.paused(.fan), at: 0)
        XCTAssertEqual(see(.unknown, at: 5), .none)
        XCTAssertEqual(see(.paused(.fan), at: 6), .none)
        XCTAssertEqual(see(.printing, at: 7), .withdraw)
    }
}
