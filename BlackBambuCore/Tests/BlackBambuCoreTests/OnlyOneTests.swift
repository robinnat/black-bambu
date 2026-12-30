import XCTest
@testable import BlackBambuCore

final class OnlyOneTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testASecondOneIsRefusedUntilTheFirstStops() {
        var first = OnlyOne(directory: folder)
        XCTAssertNotNil(first)
        XCTAssertNil(OnlyOne(directory: folder))
        XCTAssertNil(OnlyOne(directory: folder), "a refusal does not release the lock of the other")
        first = nil
        XCTAssertNotNil(OnlyOne(directory: folder))
    }

    /// The file stays on the disk after a brutal stop: it alone must not block the app.
    func testAFileLeftBehindDoesNotBlock() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("ouverte.verrou"))
        XCTAssertNotNil(OnlyOne(directory: folder))
    }

    func testAnUnusableFolderDoesNotBlock() {
        XCTAssertNotNil(OnlyOne(directory: URL(fileURLWithPath: "/dev/null/impossible")))
    }
}
