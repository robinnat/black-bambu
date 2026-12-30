import XCTest
@testable import BlackBambuCore

final class MenuBarLeafTests: XCTestCase {
    private func leaf(_ phase: PrintPhase, _ percent: Int?, isPrint: Bool = true) -> MenuBarLeaf { MenuBarLeaf(phase: phase, percent: percent, isPrint: isPrint) }

    func testLeafFollowsThePrint() {
        XCTAssertEqual(leaf(.idle, nil, isPrint: false), .rest)
        XCTAssertEqual(leaf(.preparing(nil), nil), .printing(percent: 0))
        XCTAssertEqual(leaf(.preparing(nil), 12), .printing(percent: 0), "the preparation fills nothing")
        XCTAssertEqual(leaf(.printing, 42), .printing(percent: 42))
        XCTAssertEqual(leaf(.paused(nil), 42), .printing(percent: 42))
        XCTAssertEqual(leaf(.printing, nil), .printing(percent: 0))
        XCTAssertEqual(leaf(.printing, 99), .printing(percent: 99))
        XCTAssertEqual(leaf(.printing, 100), .done, "100% even before the printer says \"finished\"")
        XCTAssertEqual(leaf(.finished, 100), .done)
    }

    func testLeafRests() {
        XCTAssertEqual(leaf(.finished, 100, isPrint: false), .rest, "the home screen took the place of the page")
        XCTAssertEqual(leaf(.printing, 42, isPrint: false), .rest, "offline")
        for phase in [PrintPhase.failed(nil), .cancelled, .unknown] { XCTAssertEqual(leaf(phase, 42), .rest) }
    }

    func testFillEdge() throws {
        XCTAssertNil(leaf(.preparing(nil), nil).fillEdge)
        XCTAssertNil(leaf(.printing, 0).fillEdge)
        XCTAssertNil(MenuBarLeaf.done.fillEdge)
        XCTAssertEqual(try XCTUnwrap(leaf(.printing, 50).fillEdge), 19.2, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(MenuBarLeaf.printing(percent: 100).fillEdge), 29.9, accuracy: 0.001)
    }
}
