import CoreGraphics

/// The visible shape of a cropped image: for each line of pixels, the first and the last that can be seen.
public struct Silhouette: Equatable, Sendable {
    public let width: Int
    /// An empty line is nil.
    public let rows: [ClosedRange<Int>?]

    public init(width: Int, rows: [ClosedRange<Int>?]) { (self.width, self.rows) = (width, rows) }
}

/// Where to put the part on the plate of the preview: as large as possible, without coming close to its name or to the light and camera buttons
/// (docs/DESIGN.md, "The plate and the place of the part"). The silhouette counts, not its frame: a wide part with an empty corner goes under the name.
/// A long name does not shrink it: it slides a little to the right, and the end of the name is cut if that is still needed.
public struct PiecePlacement: Equatable, Sendable {
    /// Free on each side, and at the top as at the bottom.
    static let side = 24.0, margin = 14.0
    /// Between the part and what lies on the plate.
    static let air = 8.0
    /// The name and the buttons are 8 from the edges, and 8 from each other. A button is 28 high.
    static let inset = 8.0, button = 28.0
    /// The name pill: the width the part always leaves to it, and the largest one.
    public static let nameFloor = 120.0, nameWidest = 200.0
    /// How far the part moves away from the centre to let its name be read.
    static let slide = 40.0

    /// From the top left corner of the preview.
    public let frame: CGRect
    /// 1: nothing forced it to shrink.
    public let scale: Double
    /// The width of the name pill. Smaller than asked: the text is cut.
    public let nameWidth: Double

    /// - Parameters:
    ///   - name: the pill of the whole name, as it would be shown. Nil: no name.
    ///   - buttons: how many round buttons, at the top right.
    public init(_ piece: Silhouette, in size: CGSize, name: CGSize?, buttons: Int) {
        let w = Double(size.width), h = Double(size.height), wide = Double(max(1, piece.width)), tall = Double(max(1, piece.rows.count))
        let largest = min((w - 2 * Self.side) / wide, (h - 2 * Self.margin) / tall)
        let wanted = min(Double(name?.width ?? 0), Self.nameWidest), reserved = min(wanted, Self.nameFloor)
        let underName = name.map { Self.inset + Double($0.height) + Self.air } ?? -1
        let underButton = buttons > 0 ? Self.inset + Self.button + Self.air : -1, right = w - Double(buttons) * (Self.button + Self.inset) - Self.air
        var last = CGRect.zero, percent = 100
        while percent > 20 {
            let k = largest * Double(percent) / 100, x = (w - wide * k) / 2, middle = (h - tall * k) / 2
            // Moved down only if that allows this size.
            for down in 0...max(0, Int(h - Self.margin - tall * k - middle + 0.01)) {
                let y = middle + Double(down)
                last = CGRect(x: x, y: y, width: wide * k, height: tall * k)
                // What the centred part leaves to the name; and how far it can slide without touching the buttons or the edge.
                var free = Double.infinity, room = min(Self.slide, x - Self.side)
                for (i, row) in piece.rows.enumerated() {
                    guard let row else { continue }
                    let line = y + Double(i) * k
                    if line <= underName { free = min(free, x + Double(row.lowerBound) * k - Self.air - Self.inset) }
                    if line <= underButton { room = min(room, right - x - Double(row.upperBound + 1) * k) }
                }
                if room >= -0.001, free + max(0, room) >= reserved {
                    let slide = min(max(0, wanted - free), max(0, room))
                    (frame, scale, nameWidth) = (last.offsetBy(dx: slide, dy: 0), Double(percent) / 100, min(wanted, free + slide))
                    return
                }
            }
            percent -= 1
        }
        (frame, scale, nameWidth) = (last, 0.2, reserved)
    }

    /// The distance between what is visible of the part and a frame of the preview.
    public func gap(_ piece: Silhouette, to other: CGRect) -> Double {
        let k = frame.width / Double(max(1, piece.width))
        return piece.rows.enumerated().compactMap { i, row -> Double? in
            guard let row else { return nil }
            let left = frame.minX + Double(row.lowerBound) * k, right = frame.minX + Double(row.upperBound + 1) * k, top = frame.minY + Double(i) * k
            let dx = max(0, other.minX - right, left - other.maxX), dy = max(0, other.minY - top - k, top - other.maxY)
            return (dx * dx + dy * dy).squareRoot()
        }.min() ?? .infinity
    }
}
