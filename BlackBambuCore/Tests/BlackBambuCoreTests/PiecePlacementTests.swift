@testable import BlackBambuCore
import CoreGraphics
import XCTest

final class PiecePlacementTests: XCTestCase {
    private let ordinary = CGSize(width: 347, height: 140), banner = CGSize(width: 347, height: 118)
    /// "Frame", a name that takes all the reserved room, and a file name that is far too long.
    private let short = 60.0, long = 120.0, longest = 480.0

    private func full(_ width: Int, _ height: Int) -> Silhouette { Silhouette(width: width, rows: Array(repeating: 0...(width - 1), count: height)) }
    /// A diamond: all its corners are empty.
    private func diamond(_ width: Int, _ height: Int) -> Silhouette {
        Silhouette(width: width, rows: (0..<height).map { y in
            let half = Int(Double(width) / 2 * (1 - abs(Double(y) + 0.5 - Double(height) / 2) / (Double(height) / 2)))
            return max(0, width / 2 - half)...min(width - 1, width / 2 + half)
        })
    }

    private func check(_ piece: Silhouette, _ size: CGSize, _ name: Double?, tall: Double = 28, buttons: Int = 1, file: StaticString = #filePath, line: UInt = #line) -> PiecePlacement {
        let p = PiecePlacement(piece, in: size, name: name.map { CGSize(width: $0, height: tall) }, buttons: buttons)
        XCTAssertGreaterThanOrEqual(p.frame.midX, 173.49, "centred, or a little to the right", file: file, line: line)
        XCTAssertLessThanOrEqual(p.frame.midX, 213.51, file: file, line: line)
        XCTAssertLessThanOrEqual(p.frame.maxX, 323.01, file: file, line: line)
        XCTAssertEqual(p.frame.width / p.frame.height, Double(piece.width) / Double(piece.rows.count), accuracy: 0.001, "never distorted", file: file, line: line)
        XCTAssertGreaterThanOrEqual(p.frame.minX, 23.99, file: file, line: line)
        XCTAssertGreaterThanOrEqual(p.frame.minY, 13.99, file: file, line: line)
        XCTAssertLessThanOrEqual(p.frame.maxY, size.height - 13.98, file: file, line: line)
        if let name {
            XCTAssertGreaterThanOrEqual(p.gap(piece, to: CGRect(x: 8, y: 8, width: p.nameWidth, height: tall)), 7.99, "too close to the name", file: file, line: line)
            XCTAssertLessThanOrEqual(p.nameWidth, min(name, 200), file: file, line: line)
            XCTAssertGreaterThanOrEqual(p.nameWidth, min(name, 120), "the name always keeps some room", file: file, line: line)
        }
        for i in 0..<buttons {
            XCTAssertGreaterThanOrEqual(p.gap(piece, to: CGRect(x: 311 - i * 36, y: 8, width: 28, height: 28)), 7.99, "too close to a button", file: file, line: line)
        }
        if buttons > 0 { XCTAssertLessThanOrEqual(8 + p.nameWidth + 8, 311 - Double(buttons - 1) * 36, "the name touches a button", file: file, line: line) }
        return p
    }

    func testNothingInTheWay() {
        let p = check(full(100, 100), ordinary, short)
        XCTAssertEqual(p.scale, 1)
        XCTAssertEqual(p.frame.width, 112, accuracy: 0.001)
        XCTAssertEqual(p.frame.minY, 14, accuracy: 0.001)
        XCTAssertEqual(check(full(100, 100), banner, short).frame.height, 90, accuracy: 0.001)
    }

    func testTallPiece() {
        let p = check(full(42, 100), ordinary, long)
        XCTAssertEqual(p.scale, 1)
        XCTAssertEqual(p.frame.height, 112, accuracy: 0.001)
    }

    /// The name of a file is often long: the name is what gets cut, the part keeps the size it has with an average name.
    func testLongestNameNeverShrinksThePiece() {
        for piece in [full(42, 100), full(100, 100), full(150, 112), full(300, 112), diamond(150, 112), diamond(299, 112)] {
            for size in [ordinary, banner] {
                for tall in [28.0, 42] {
                    XCTAssertEqual(check(piece, size, longest, tall: tall).scale, check(piece, size, long, tall: tall).scale)
                }
            }
        }
    }

    func testNameTakesTheRoomLeft() {
        // A narrow part, centred, leaves 134 on the left: 8 from the edge, 8 from the part. A longer name makes it slide, by 40 at most.
        let left = 173.5 - 112 * 0.42 / 2 - 16, narrow = full(42, 100)
        XCTAssertEqual(check(narrow, ordinary, left).frame.midX, 173.5, accuracy: 0.001)
        let named = check(narrow, ordinary, 151)
        XCTAssertEqual(named.nameWidth, 151, "the name is whole")
        XCTAssertEqual(named.frame.midX, 173.5 + 151 - left, accuracy: 0.001)
        XCTAssertEqual(check(narrow, ordinary, longest).frame.midX, 213.5, accuracy: 0.001)
        XCTAssertEqual(check(narrow, ordinary, longest).nameWidth, left + 40, accuracy: 0.001)
        // A very low part does not come near it: the pill goes up to 200, never more.
        XCTAssertEqual(check(full(600, 60), ordinary, longest).nameWidth, 200)
        XCTAssertEqual(check(full(42, 100), ordinary, short).nameWidth, short, "a short name is not stretched")
        XCTAssertEqual(PiecePlacement(full(42, 100), in: ordinary, name: nil, buttons: 1).nameWidth, 0)
    }

    /// The name of the plate adds a line: the part moves away from that one too.
    func testTwoLines() {
        let one = check(full(180, 112), ordinary, long), two = check(full(180, 112), ordinary, long, tall: 42)
        XCTAssertLessThanOrEqual(two.scale, one.scale)
        XCTAssertEqual(check(diamond(100, 112), ordinary, long, tall: 42).scale, 1)
    }

    func testWidePiece() {
        // A solid bar fits between the name and the bottom, over the whole allowed width.
        let bar = check(full(600, 60), ordinary, long)
        XCTAssertEqual(bar.frame.width, 299, accuracy: 0.01)
        XCTAssertGreaterThan(bar.frame.minY, 44)
        // A wide and high plate has to shrink, and go down.
        let slab = check(full(300, 112), ordinary, long)
        XCTAssertLessThan(slab.scale, 1)
        XCTAssertGreaterThan(slab.frame.midY, 70)
    }

    func testEmptyCornersPassUnderTheName() {
        // The same frame: the diamond stays in the centre, the rectangle has to move away.
        XCTAssertEqual(check(diamond(200, 112), ordinary, short).frame.midX, 173.5, accuracy: 0.001)
        XCTAssertGreaterThan(check(full(200, 112), ordinary, short).frame.midX, 173.5)
    }

    func testLongNameMovesThePieceAside() {
        let box = diamond(150, 112), a = check(box, ordinary, short), b = check(box, ordinary, 151), c = check(box, banner, 151)
        XCTAssertEqual([a.scale, b.scale, c.scale], [1, 1, 1])
        XCTAssertEqual(a.frame.midX, 173.5, accuracy: 0.001, "a short name does not move it")
        XCTAssertGreaterThan(b.frame.midX, 173.5)
        XCTAssertEqual(b.nameWidth, 151)
        XCTAssertEqual(c.nameWidth, 151)
    }

    func testFreeCornerWithoutCamera() {
        let piece = Silhouette(width: 299, rows: Array(repeating: 150...298, count: 100))   // all the way to the right
        XCTAssertLessThan(check(piece, ordinary, short).scale, 1)
        XCTAssertEqual(check(piece, ordinary, short, buttons: 0).scale, 1)
        XCTAssertEqual(check(full(299, 112), ordinary, nil, buttons: 0).scale, 1)
    }

    /// The light next to the camera: the part and the name stay 8 away from both buttons, and a part that does not come near them does not move.
    func testTwoButtons() {
        for piece in [full(42, 100), full(100, 100), full(150, 112), full(300, 112), full(600, 60), diamond(150, 112), diamond(299, 112)] {
            for size in [ordinary, banner, CGSize(width: 347, height: 194)] {
                for name in [nil, short, long, longest] {
                    let one = check(piece, size, name), two = check(piece, size, name, buttons: 2)
                    XCTAssertLessThanOrEqual(two.scale, one.scale)
                    XCTAssertGreaterThan(two.scale, 0.5)
                }
            }
        }
        XCTAssertEqual(check(full(100, 100), ordinary, short, buttons: 2), check(full(100, 100), ordinary, short))
        XCTAssertEqual(check(diamond(200, 112), ordinary, short, buttons: 2), check(diamond(200, 112), ordinary, short))
    }

    /// The largest size: 1% more fits nowhere.
    func testLargestPossible() {
        let piece = full(200, 112), p = check(piece, ordinary, long), k = p.frame.width * (p.scale + 0.01) / p.scale / 200
        for y in stride(from: (140 - 112 * k) / 2, through: 126 - 112 * k, by: 1) {
            XCTAssertTrue(y <= 44 && (347 - 200 * k) / 2 < 8 + long + 8, "it could have been larger")
        }
    }

    func testStrangeImages() {
        XCTAssertEqual(PiecePlacement(Silhouette(width: 10, rows: [nil, 0...9, nil]), in: ordinary, name: CGSize(width: short, height: 28), buttons: 1).frame.isNull, false)
        XCTAssertFalse(PiecePlacement(Silhouette(width: 0, rows: []), in: ordinary, name: CGSize(width: short, height: 28), buttons: 1).frame.width.isNaN)
        XCTAssertGreaterThan(check(full(1, 2000), ordinary, long).frame.height, 100)
    }
}
