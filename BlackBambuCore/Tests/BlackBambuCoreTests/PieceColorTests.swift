import CoreGraphics
import XCTest
@testable import BlackBambuCore

/// The part in the printed colour. All the images are made here.
final class PieceColorTests: XCTestCase {
    private typealias RGB = PieceColor.RGB

    // MARK: The images

    /// One ball or several, lit like in Bambu Studio: the colour x 0.54 to 0.94, softened edges, transparent background.
    private func picture(_ colors: [String], size: Int = 64, relief: Double = 0.2, isOpaque: Bool = false) -> CGImage {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let w = Double(size) / Double(colors.count), radius = min(w, Double(size)) / 2 - 2
        for y in 0..<size {
            for x in 0..<size {
                // The black of Bambu Studio is never fully black: measured from 26 to 48.
                let k = min(colors.count - 1, Int(Double(x) / w)), base = RGB(hex: colors[k] == "000000" ? "323232" : colors[k])!
                let dx = Double(x) + 0.5 - (Double(k) + 0.5) * w, dy = Double(y) + 0.5 - Double(size) / 2
                let alpha = isOpaque ? 1 : min(1, max(0, radius - (dx * dx + dy * dy).squareRoot()))
                let light = 0.74 - relief * (dx + dy) / (1.414 * radius), i = (y * size + x) * 4
                for (c, v) in [base.r, base.g, base.b].enumerated() { pixels[i + c] = UInt8(min(255, v * light) * alpha + 0.5) }
                pixels[i + 3] = UInt8(alpha * 255 + 0.5)
            }
        }
        return context(size, size, &pixels).makeImage()!
    }

    private func context(_ w: Int, _ h: Int, _ pixels: UnsafeMutableRawPointer?) -> CGContext {
        CGContext(data: pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private func pixels(_ image: CGImage) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        context(image.width, image.height, &pixels).draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels
    }

    private func solid(_ image: CGImage) -> [RGB] {
        let p = pixels(image)
        return stride(from: 0, to: p.count, by: 4).filter { p[$0 + 3] == 255 }.map { RGB(Double(p[$0]), Double(p[$0 + 1]), Double(p[$0 + 2])) }
    }

    private func alpha(_ image: CGImage) -> [UInt8] {
        let p = pixels(image)
        return stride(from: 3, to: p.count, by: 4).map { p[$0] }
    }

    private func paint(_ image: CGImage, file: [String], real: String) -> CGImage? {
        PieceColor(file: file.map { RGB(hex: $0)! }, real: RGB(hex: real)!).paint(image)
    }

    /// Each solid pixel is a shade of the wanted colour, and there is a gap between light and dark.
    private func check(_ image: CGImage?, is hex: String, line: UInt = #line) throws {
        let image = try XCTUnwrap(image, line: line), base = RGB(hex: hex)!.lit, colors = solid(image)
        for color in colors {
            let light = color.dot(base) / base.dot(base), gap = max(abs(color.r - base.r * light), abs(color.g - base.g * light), abs(color.b - base.b * light))
            // At the lightest, a channel that is already full goes no higher.
            guard gap <= 2 || color.r > 253 || color.g > 253 || color.b > 253 else { return XCTFail("\(color) is not a shade of \(hex)", line: line) }
        }
        let (dark, light) = relief(image), full = base.luma
        XCTAssertGreaterThan(light, full * 0.85, line: line)
        XCTAssertLessThan(light, full * 1.12, line: line)
        XCTAssertLessThan(dark, light * 0.85, "no relief", line: line)
        XCTAssertGreaterThan(dark, full * 0.24, "too dark", line: line)
    }

    /// The 5th and the 95th percentile of the brightness.
    private func relief(_ image: CGImage) -> (dark: Double, light: Double) {
        let lights = solid(image).map(\.luma).sorted()
        return (lights[lights.count / 20], lights[lights.count * 19 / 20])
    }

    // MARK: The calculation

    func testShapeAndTransparencyAreKept() throws {
        for (file, real) in [("FFFFFF", "000000"), ("000000", "FFFFFF"), ("00AE42", "FF6A13"), ("FFFFFF", "0A2CA5")] {
            let before = picture([file]), after = try XCTUnwrap(paint(before, file: [file], real: real))
            XCTAssertEqual([before.width, before.height], [after.width, after.height])
            XCTAssertEqual(alpha(before), alpha(after))
            XCTAssertTrue(alpha(before).contains { $0 > 0 && $0 < 255 })   // softened edges, otherwise the test says nothing
        }
    }

    func testOneColorBecomesAnother() throws {
        try check(paint(picture(["FFFFFF"]), file: ["FFFFFF"], real: "FF6A13"), is: "FF6A13")
        try check(paint(picture(["00AE42"]), file: ["00AE42"], real: "FF6A13"), is: "FF6A13")
        try check(paint(picture(["00AE42"]), file: ["00AE42"], real: "FFFFFF"), is: "FFFFFF")
        try check(paint(picture(["FFFFFF"]), file: ["FFFFFF"], real: "0000FF"), is: "0000FF")
    }

    /// Black is not a hole, and does not get lost in its shadow.
    func testBlackKeepsItsRelief() throws {
        for file in ["FFFFFF", "000000", "D32F2F"] {
            let black = try XCTUnwrap(paint(picture([file]), file: [file], real: "000000"))
            try check(black, is: "000000")
            let (dark, light) = relief(black)
            XCTAssertGreaterThan(dark, 15)
            XCTAssertGreaterThan(light - dark, 15)
            XCTAssertLessThan(light, 60)
        }
    }

    /// White is not a blot: its light faces can be told apart, and its shades stay lighter than the plate.
    func testWhiteKeepsItsRelief() throws {
        for file in ["000000", "FFFFFF", "00AE42"] {
            let white = try XCTUnwrap(paint(picture([file]), file: [file], real: "FFFFFF"))
            try check(white, is: "FFFFFF")
            let (dark, light) = relief(white)
            XCTAssertGreaterThan(dark, 138)
            XCTAssertGreaterThan(light - dark, 40)
        }
    }

    /// Same part, same printed colour: the same light, whatever the colour of the file, the right one included.
    func testTheFileColorDoesNotMatter() throws {
        let all = try ["FFFFFF", "FF6A13", "808080", "000000"].map { relief(try XCTUnwrap(paint(picture([$0]), file: [$0], real: "FF6A13"))) }
        for one in all {
            XCTAssertEqual(one.dark, all[0].dark, accuracy: 6)
            XCTAssertEqual(one.light, all[0].light, accuracy: 6)
        }
    }

    /// An image without any shading: the right colour, under a light that fades towards the bottom.
    func testFlatImage() throws {
        let flat = try XCTUnwrap(paint(picture(["FFFFFF"], relief: 0), file: ["FFFFFF"], real: "00AE42"))
        let (dark, light) = relief(flat)
        XCTAssertGreaterThan(light - dark, 10)
        XCTAssertGreaterThan(dark, RGB(hex: "00AE42")!.luma * 0.8)
    }

    /// No halo: the edge has the same shade as what is right next to it.
    func testNoHaloAtTheEdge() throws {
        let image = try XCTUnwrap(paint(picture(["FFFFFF"], relief: 0), file: ["FFFFFF"], real: "FFFFFF")), p = pixels(image), w = image.width
        let y = image.height / 2, row = (0..<w).filter { p[(y * w + $0) * 4 + 3] == 255 }
        XCTAssertEqual(Double(p[(y * w + row[0]) * 4]), Double(p[(y * w + row[4]) * 4]), accuracy: 3)
    }

    func testSeveralFileColorsBecomeOne() throws {
        let file = ["FFFFFF", "D32F2F", "000000"], before = picture(file, size: 192)
        let after = try XCTUnwrap(paint(before, file: file, real: "00AE42"))
        try check(after, is: "00AE42")
        XCTAssertEqual(alpha(before), alpha(after))
        // The three balls are equal: none keeps the light or the dark of its old colour. Only the light fades to the right.
        let p = pixels(after), means = (0..<3).map { k -> Double in
            let greens = (0..<192 * 192).filter { $0 % 192 / 64 == k && p[$0 * 4 + 3] == 255 }.map { Double(p[$0 * 4 + 1]) }
            return greens.reduce(0, +) / Double(greens.count)
        }
        XCTAssertLessThan(means.max()! - means.min()!, 14)
    }

    /// An old print: the colour of the file was not noted.
    func testUnknownFileColorUsesTheImage() throws {
        for file in ["FFFFFF", "808080", "D32F2F", "000000"] {
            try check(paint(picture([file]), file: [], real: "00AE42"), is: "00AE42")
        }
    }

    /// The file announces one colour, the image shows another: the image is right about the lighting.
    func testFileColorThatTheImageContradicts() throws {
        try check(paint(picture(["FFFFFF"]), file: ["404040"], real: "00AE42"), is: "00AE42")
    }

    /// The colours of the table in the spec: only the mid grey needs a darker plate.
    func testOnlyMiddleGreysNeedADarkPlate() {
        func isDark(_ hex: String) -> Bool { PieceColor(file: [], real: RGB(hex: hex)!).needsDarkPlate }
        for grey in ["84878C", "8E9089", "8A8D96", "707070", "B8B8B8"] { XCTAssertTrue(isDark(grey), grey) }
        for other in ["000000", "FFFFFF", "3A3A3C", "D0D0D0", "2B6FE0", "F2722B", "1E6B3C", "D3302A", "C0A080"] { XCTAssertFalse(isDark(other), other) }
    }

    func testImageWithoutTransparencyIsLeftAlone() {
        XCTAssertNil(paint(picture(["FFFFFF"], isOpaque: true), file: ["FFFFFF"], real: "FF6A13"))
        XCTAssertNil(paint(picture(["FFFFFF"], isOpaque: true), file: [], real: "FF6A13"))
    }

    // MARK: The rule

    private func job(_ materials: [JobRecord.Material], file: [String?]? = ["FFFFFF"], shares: [SpoolKind]? = nil) -> JobRecord {
        var job = JobRecord(name: "Vase", start: nil, end: nil, result: .finished, materials: materials)
        job.usage = file.map { PlateUsage(grams: 10, filaments: $0.map { .init(id: nil, type: "PLA", colorHex: $0, grams: nil) }) }
        job.shares = shares?.map { SpoolShare(kind: $0, since: 0, countedSince: 0) }
        return job
    }

    private func pla(_ hex: String?, isTransparent: Bool = false) -> JobRecord.Material { .init(name: "PLA", colorHex: hex, isTransparent: isTransparent) }

    func testTheRealColorIsTheOneThePrinterGave() {
        XCTAssertEqual(PieceColor(job([pla("FF6A13")])), PieceColor(file: [RGB(hex: "FFFFFF")!], real: RGB(hex: "FF6A13")!))
        XCTAssertEqual(PieceColor(job([pla("FF6A13")], file: nil)), PieceColor(file: [], real: RGB(hex: "FF6A13")!))
        XCTAssertEqual(PieceColor(job([pla("FF6A13")], file: [nil])), PieceColor(file: [], real: RGB(hex: "FF6A13")!))
        // Two materials of the same colour: the part has only one colour.
        XCTAssertNotNil(PieceColor(job([pla("FF6A13"), .init(name: "PETG", colorHex: "FF6A13")])))
    }

    func testUnknownTransparentOrSeveralColorsLeaveTheImage() {
        XCTAssertNil(PieceColor(job([])))
        XCTAssertNil(PieceColor(job([pla(nil)])))
        XCTAssertNil(PieceColor(job([pla("FF6A13"), pla(nil)])))
        XCTAssertNil(PieceColor(job([pla("FF6A13", isTransparent: true)])))
        XCTAssertNil(PieceColor(job([pla("FF6A13"), pla("000000")])))
        XCTAssertNil(PieceColor(job([pla("FF6A13")], shares: [SpoolKind(material: "PLA", colorHex: "FF6A13", isTransparent: true)])))
    }

    func testSeveralFileColorsNeedTheExternalSpool() {
        let file = ["FFFFFF", "D32F2F"], external = SpoolKind(material: "PLA", colorHex: "00AE42")
        XCTAssertEqual(PieceColor(job([pla("00AE42")], file: file, shares: [external]))?.file.count, 2)
        // An AMS, or a print from before 2.1: other colours may have been used without the app seeing them.
        XCTAssertNil(PieceColor(job([pla("00AE42")], file: file, shares: [])))
        XCTAssertNil(PieceColor(job([pla("00AE42")], file: file)))
    }

    /// During the preparation, nothing is printed yet, but the spool in place is known.
    func testSpoolInPlaceBeforeThePrintStarts() {
        XCTAssertEqual(PieceColor(job([], shares: [SpoolKind(material: "PLA", colorHex: "00AE42")]))?.real, RGB(hex: "00AE42"))
    }

    // MARK: The time

    /// An image of 512 x 512, the largest in Bambu Studio. Generous: the debug build is much slower than the app.
    func testTime() {
        let image = picture(["FFFFFF"], size: 512), start = ContinuousClock.now
        for _ in 0..<10 { XCTAssertNotNil(paint(image, file: [], real: "FF6A13")) }
        let each = (ContinuousClock.now - start) / 10
        print("colour of an image of 512 x 512:", each)
        XCTAssertLessThan(each, .seconds(1))
    }
}
