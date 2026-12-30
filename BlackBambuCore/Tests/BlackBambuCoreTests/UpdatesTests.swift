import XCTest
@testable import BlackBambuCore

@MainActor
final class UpdatesTests: XCTestCase {
    private final class Engine: UpdateEngine {
        var isAutomatic: Bool?
        var onFound: ((String?) -> Void)?
        private(set) var checks = 0
        func check() { checks += 1 }
    }

    private let key = Data(repeating: 7, count: 32).base64EncodedString()
    private var complete: [String: Any] { ["SUFeedURL": "https://example.com/versions.xml", "SUPublicEDKey": key] }

    /// Without an address or without a key, the engine is not created: no request can leave, and the screen has nothing to show.
    func testNothingExistsWithoutAnAddressAndAKey() {
        let incomplete: [[String: Any]] = [
            [:], ["SUFeedURL": "", "SUPublicEDKey": ""],
            ["SUFeedURL": "https://example.com/versions.xml"], ["SUFeedURL": "https://example.com/versions.xml", "SUPublicEDKey": ""],
            ["SUPublicEDKey": key], ["SUFeedURL": "", "SUPublicEDKey": key],
            ["SUFeedURL": "$(UPDATE_FEED_URL)", "SUPublicEDKey": key],
            ["SUFeedURL": "http://example.com/versions.xml", "SUPublicEDKey": key],
            ["SUFeedURL": "https://example.com/versions.xml", "SUPublicEDKey": "not a key"],
            ["SUFeedURL": "https://example.com/versions.xml", "SUPublicEDKey": Data(repeating: 7, count: 31).base64EncodedString()],
        ]
        for info in incomplete {
            XCTAssertNil(Updates(info: info) { XCTFail("engine created with \(info)"); return Engine() })
        }
        XCTAssertNotNil(Updates(info: complete) { Engine() })
        XCTAssertNotNil(UpdateFeed(info: ["SUFeedURL": "http://127.0.0.1:8000/versions.xml", "SUPublicEDKey": key]), "the trial server")
    }

    func testAnEngineThatDoesNotStartShowsNothing() { XCTAssertNil(Updates(info: complete) { nil }) }

    func testTheQuestionWaitsForAPrinterAndIsAskedOnce() throws {
        for answer in [true, false] {
            let engine = Engine(), updates = try XCTUnwrap(Updates(info: complete) { engine })
            XCTAssertFalse(updates.shouldAsk(isSetUp: false))
            XCTAssertTrue(updates.shouldAsk(isSetUp: true))
            XCTAssertFalse(updates.isAutomatic)
            XCTAssertNil(engine.isAutomatic, "nothing is decided in place of the person")
            updates.isAutomatic = answer
            XCTAssertEqual(engine.isAutomatic, answer)
            XCTAssertFalse(updates.shouldAsk(isSetUp: true))
            // At the next launch, the answer is read back.
            let next = try XCTUnwrap(Updates(info: complete) { engine })
            XCTAssertEqual(next.isAutomatic, answer)
            XCTAssertFalse(next.shouldAsk(isSetUp: true))
            XCTAssertEqual(engine.checks, 0, "answering does not search for anything by itself")
        }
    }

    func testTheVersionFoundIsShownUntilItIsGone() throws {
        let engine = Engine(), updates = try XCTUnwrap(Updates(info: complete) { engine })
        XCTAssertNil(updates.found)
        engine.onFound?("1.0.2")
        XCTAssertEqual(updates.found, "1.0.2")
        engine.onFound?(nil)
        XCTAssertNil(updates.found)
        updates.check()
        XCTAssertEqual(engine.checks, 1)
    }
}
