import XCTest
@testable import BlackBambuCore

final class NamedColorTests: XCTestCase {
    func testAPaletteColorKeepsItsOwnName() {
        XCTAssertEqual(NamedColor.allCases.count, 18)
        for color in NamedColor.allCases { XCTAssertEqual(NamedColor(closestTo: color.hex), color) }
    }

    func testOtherColorsTakeTheClosestName() {
        let expected: [String: NamedColor] = [
            "5B3A8C": .purple, "3DDC4E": .green, "EDEDEA": .white, "8A8D96": .gray, "3A3A3C": .black, "C0392B": .red, "E9763F": .orange, "3B7DD8": .blue, "f2c94c": .yellow,
        ]
        for (hex, name) in expected { XCTAssertEqual(NamedColor(closestTo: hex), name, hex) }
    }

    func testNotAColor() {
        for hex in ["", "FFF", "GGGGGG", "FFFFFFFF"] { XCTAssertNil(NamedColor(closestTo: hex)) }
    }
}
