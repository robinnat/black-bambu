import CoreGraphics
import Foundation

/// The image of the file, in the colour the part really came out in (docs/DESIGN.md, "The part in its real colour").
///
/// The image says how the part is lit: each pixel is compared to the light side of its colour in the file. That shadow is laid on the
/// printed colour, under a single soft light. The shape and the transparency do not change.
public struct PieceColor: Hashable, Sendable {
    // MARK: Settings

    /// The colour in full light. Any darker, a black has no relief left; any lighter, a white has none.
    static let darkest = 50.0, lightest = 240.0
    /// What is left of the colour in the deepest shadow, for a black, and what a white keeps on top of that.
    static let shadow = 0.30, whiteShadow = 0.42
    /// The deepest shadow of the image, relative to its light side, between these two bounds. Beyond them, the shadow is stretched or held back.
    static let deepest = 0.30...0.75
    /// Less difference than this between light and dark: the image has no relief there.
    static let flat = 4
    static let midtones = 0.75
    /// Soft transitions: the share of the neighbourhood, and its size relative to the part. Beyond this, a small raised text can no longer be read on a black part.
    static let softness = 0.30, softRadius = 0.02
    /// The light comes from above, slightly from the left, and fades towards the bottom.
    static let topLight = 1.10, lightFall = 0.24, lightTilt = 0.35

    /// The colours of the file. Empty: unknown, the image is enough.
    let file: [RGB]
    let real: RGB

    init(file: [RGB], real: RGB) { (self.file, self.real) = (file, real) }

    /// Nil if the printed colour is not known for certain, or if there are several: the image of the file then stays as it is.
    public init?(_ job: JobRecord) {
        let printed = job.filaments
        guard let real = printed.first?.colorHex.flatMap(RGB.init), printed.allSatisfy({ $0.colorHex == printed[0].colorHex && $0.isTransparent != true })
        else { return nil }
        let colors = (job.usage?.filaments ?? []).map { $0.colorHex.flatMap(RGB.init) }, known = colors.compactMap { $0 }
        let file = known.count == colors.count ? Array(Set(known).sorted { $0.hex < $1.hex }.prefix(32)) : []
        // Several planned filaments and an AMS: the other colours can still come, or have gone through while the app was closed.
        if colors.count > 1, job.isByFilament { return nil }
        self.init(file: file, real: real)
    }

    /// A mid grey blends into the plate: behind it only, the plate is darker.
    public var needsDarkPlate: Bool {
        guard let lab = NamedColor.Lab(hex: String(format: "%06X", real.hex)) else { return false }
        return lab.chroma < 20 && (110...185).contains(real.luma)
    }

    // MARK: Colours

    struct RGB: Hashable, Sendable {
        var r, g, b: Double

        init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
        init?(hex: String) {
            guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
            self.init(Double(v >> 16 & 0xFF), Double(v >> 8 & 0xFF), Double(v & 0xFF))
        }

        var hex: Int { Int(r) << 16 | Int(g) << 8 | Int(b) }
        /// What the eye sees as light or dark.
        var luma: Double { 0.299 * r + 0.587 * g + 0.114 * b }

        func dot(_ o: RGB) -> Double { r * o.r + g * o.g + b * o.b }

        /// No darker than what an image can show: slicers also lighten black in their previews.
        var lifted: RGB {
            let lift = max(0, darkest - luma)
            return RGB(min(255, r + lift), min(255, g + lift), min(255, b + lift))
        }

        /// The printed colour in full light, with its hue kept.
        var lit: RGB {
            let c = lifted, k = min(1, lightest / c.luma)
            return RGB(c.r * k, c.g * k, c.b * k)
        }
    }

    // MARK: The image

    /// Nil: an image without transparency, or nothing to see.
    public func paint(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = UnsafeMutableBufferPointer(start: data.bindMemory(to: UInt8.self, capacity: w * h * 4), count: w * h * 4)
        return paint(pixels, width: w) ? context.makeImage() : nil
    }

    /// - Parameter pixels: 8-bit RGBA, colours already multiplied by the transparency. The first line is at the top.
    /// - Returns: false if nothing was changed.
    func paint(_ pixels: UnsafeMutableBufferPointer<UInt8>, width w: Int) -> Bool {
        // The black of the file is compared as the image shows it: otherwise its light faces would pass for the shadow of another colour.
        let file = file.map(\.lifted), sources = file.map { (color: $0, square: $0.dot($0)) }
        let n = pixels.count / 4, h = n / w
        // What is visible, and the file colour of each pixel.
        var luma = [Float](repeating: 0, count: n), inside = [Float](repeating: 0, count: n), owner = [UInt8](repeating: 0, count: n)
        var counts = [[Int]](repeating: [Int](repeating: 0, count: 256), count: max(1, file.count))
        var isCutOut = false, (left, right, top, bottom) = (w, -1, h, -1)
        for i in 0..<n {
            let alpha = pixels[4 * i + 3]
            if alpha < 250 { isCutOut = true }
            guard alpha > 8 else { continue }
            let k = 255 / Double(alpha), p = RGB(Double(pixels[4 * i]) * k, Double(pixels[4 * i + 1]) * k, Double(pixels[4 * i + 2]) * k), y = p.luma
            if sources.count > 1 { owner[i] = UInt8(Self.owner(p, sources)) }
            (luma[i], inside[i]) = (Float(y), 1)
            if alpha > 249 { counts[Int(owner[i])][min(255, Int(y + 0.5))] += 1 }
            (left, right, top, bottom) = (min(left, i % w), max(right, i % w), min(top, i / w), max(bottom, i / w))
        }
        guard isCutOut, right >= left else { return false }

        // The shadow of each pixel, relative to the light side of its colour, then to the one of the whole part: the image says how it is lit.
        let isFlat = counts.map { Self.percentile($0, 0.95) - Self.percentile($0, 0.05) < Self.flat }
        let full = counts.enumerated().map { k, count in Float(max(1, Double(Self.percentile(count, 0.95)), file.isEmpty ? 0 : file[k].luma)) }
        var lights = [Int](repeating: 0, count: 512)
        for i in 0..<n where pixels[4 * i + 3] > 249 && !isFlat[Int(owner[i])] { lights[min(511, Int(luma[i] / full[Int(owner[i])] * 256 + 0.5))] += 1 }
        let bright = Double(max(1, Self.percentile(lights, 0.95))) / 256
        let deep = Float(min(Self.deepest.upperBound, max(Self.deepest.lowerBound, Double(Self.percentile(lights, 0.05)) / 256 / bright)))
        var shade = [Float](repeating: 0, count: n)
        for i in 0..<n where inside[i] > 0 {
            shade[i] = isFlat[Int(owner[i])] ? 1 : pow(min(1, max(0, (luma[i] / full[Int(owner[i])] / Float(bright) - deep) / (1 - deep))), Float(Self.midtones))
        }

        // Soft transitions, inside the part only: the void does not bleed onto the edge.
        let radius = max(1, Int((Self.softRadius * Double(max(right - left, bottom - top))).rounded()))
        var around = shade, weight = inside
        for _ in 0..<2 { Self.blur(&around, w, h, radius); Self.blur(&weight, w, h, radius) }

        let target = real.lit, low = Self.shadow + Self.whiteShadow * target.luma / 255
        for i in 0..<n where inside[i] > 0 {
            let x = Double(i % w - left) / Double(max(1, right - left)), y = Double(i / w - top) / Double(max(1, bottom - top))
            let t = Double(shade[i]) + Self.softness * Double(around[i] / weight[i] - shade[i])
            let light = (low + (1 - low) * t) * (Self.topLight - Self.lightFall * (Self.lightTilt * x + (1 - Self.lightTilt) * y))
            // The colour goes back under its transparency: no channel can go past it.
            let alpha = Double(pixels[4 * i + 3])
            pixels[4 * i] = UInt8(min(255, target.r * light) * alpha / 255 + 0.5)
            pixels[4 * i + 1] = UInt8(min(255, target.g * light) * alpha / 255 + 0.5)
            pixels[4 * i + 2] = UInt8(min(255, target.b * light) * alpha / 255 + 0.5)
        }
        return true
    }

    /// Which colour of the file this pixel comes from: the closest one, leaving the shadow aside.
    private static func owner(_ p: RGB, _ sources: [(color: RGB, square: Double)]) -> Int {
        var best = 0, smallest = Double.infinity
        for (k, source) in sources.enumerated() {
            let c = source.color, light = min(1.1, max(deepest.lowerBound, p.dot(c) / source.square))
            let gap = RGB(p.r - c.r * light, p.g - c.g * light, p.b - c.b * light), distance = gap.dot(gap)
            if distance < smallest { (best, smallest) = (k, distance) }
        }
        return best
    }

    private static func percentile(_ counts: [Int], _ q: Double) -> Int {
        let target = q * Double(counts.reduce(0, +))
        var sum = 0
        for (i, count) in counts.enumerated() {
            sum += count
            if Double(sum) >= target { return i }
        }
        return counts.count - 1
    }

    /// Moving average, by line then by column. Done twice, it looks like a soft blur.
    private static func blur(_ values: inout [Float], _ w: Int, _ h: Int, _ radius: Int) {
        var line = [Float](repeating: 0, count: max(w, h))
        func pass(_ lines: Int, _ length: Int, _ start: (Int) -> Int, _ step: Int) {
            for k in 0..<lines {
                let o = start(k)
                for i in 0..<length { line[i] = values[o + i * step] }
                var sum: Float = 0
                for i in 0..<min(radius, length) { sum += line[i] }
                for i in 0..<length {
                    if i + radius < length { sum += line[i + radius] }
                    if i > radius { sum -= line[i - radius - 1] }
                    values[o + i * step] = sum / Float(2 * radius + 1)
                }
            }
        }
        pass(h, w, { $0 * w }, 1)
        pass(w, h, { $0 }, w)
    }
}
