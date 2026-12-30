import Foundation

/// The filament colours on offer, in the order they are shown, and the name of any other one.
/// The name helps to find one's way and to listen to the screen. It is never used to recognize a spool.
public enum NamedColor: String, CaseIterable, Sendable {
    case white = "FFFFFF", lightGray = "C8CACC", gray = "84878C", black = "000000", beige = "E8D5B5", brown = "6B4429"
    case yellow = "F8D12F", gold = "C79A3B", orange = "F2722B", red = "D3302A", pink = "F29BBB", purple = "7B4FC2"
    case darkBlue = "1B2F7A", blue = "2B6FE0", lightBlue = "79C3EE", turquoise = "1FB5AD", green = "36B34A", darkGreen = "1E6B3C"

    public var hex: String { rawValue }

    private static let neutrals: [NamedColor] = [.white, .lightGray, .gray, .black]
    /// Under this saturation, a colour is a grey: only its lightness counts.
    private static let neutralChroma = 14.0

    /// The closest one. Nil if the code is not a colour.
    public init?(closestTo hex: String) {
        guard let color = Lab(hex: hex) else { return nil }
        let isNeutral = color.chroma < Self.neutralChroma
        let candidates = Self.allCases.filter { Self.neutrals.contains($0) == isNeutral }
        func gap(_ name: NamedColor) -> Double {
            guard let other = Lab(hex: name.hex) else { return .infinity }
            return isNeutral ? abs(color.l - other.l) : color.gap(to: other)
        }
        guard let closest = candidates.min(by: { gap($0) < gap($1) }) else { return nil }
        self = closest
    }

    /// Lab, white D65.
    struct Lab {
        let l, a, b: Double
        var chroma: Double { (a * a + b * b).squareRoot() }

        init?(hex: String) {
            guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
            func linear(_ shift: UInt32) -> Double {
                let c = Double(v >> shift & 0xFF) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            func f(_ v: Double) -> Double { v > 0.008856 ? cbrt(v) : 7.787 * v + 16 / 116 }
            let r = linear(16), g = linear(8), b = linear(0)
            let x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505)
            let y = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
            let z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
            (l, a, self.b) = (116 * y - 16, 500 * (x - y), 200 * (y - z))
        }

        /// The hue counts more than the lightness: a dark purple stays purple.
        func gap(to o: Lab) -> Double {
            let dl = l - o.l, dc = chroma - o.chroma
            let hue = max(0, pow(a - o.a, 2) + pow(b - o.b, 2) - dc * dc)
            return (pow(0.6 * dl, 2) + pow(0.6 * dc, 2) + 4 * hue).squareRoot()
        }
    }
}
