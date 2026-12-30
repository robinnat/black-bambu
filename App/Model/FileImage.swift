import BlackBambuCore
import CoreGraphics
import Foundation
import ImageIO

/// The image of the printed file, ready to lie on the plate: transparent edges cropped, nothing else changed.
struct FileImage: Equatable {
    let image: CGImage
    /// What is visible of the part. Nil without transparency: the image is placed whole.
    let silhouette: Silhouette?
    /// The part is painted in a grey that would blend into the ordinary plate.
    let needsDarkPlate: Bool
    var isCutOut: Bool { silhouette != nil }

    init?(_ source: CGImage) {
        guard source.width > 0, source.height > 0, source.width <= 4096, source.height <= 4096 else { return nil }
        guard let box = Self.visibleBox(source) else { return nil }   // entirely empty image
        let full = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        guard let silhouette = box.silhouette else { self.init(source, nil); return }
        guard let cropped = box.rect == full ? source : source.cropping(to: box.rect) else { return nil }
        self.init(cropped, silhouette)
    }

    /// A PNG from an archive: its dimensions are read before it is decoded.
    init?(png data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = size[kCGImagePropertyPixelWidth] as? Int, let h = size[kCGImagePropertyPixelHeight] as? Int, w <= 4096, h <= 4096,
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        self.init(image)
    }

    private init(_ image: CGImage, _ silhouette: Silhouette?, needsDarkPlate: Bool = false) {
        (self.image, self.silhouette, self.needsDarkPlate) = (image, silhouette, needsDarkPlate)
    }

    /// The same part in another colour, or as it is if there is nothing to change.
    func painted(_ color: PieceColor) -> FileImage {
        guard isCutOut, let image = color.paint(image) else { return self }
        return FileImage(image, silhouette, needsDarkPlate: color.needsDarkPlate)
    }

    static func == (a: FileImage, b: FileImage) -> Bool { a.image === b.image }

    /// The part that is not transparent, and its shape if the image has transparency. Nil if there is nothing to see.
    private static func visibleBox(_ source: CGImage) -> (rect: CGRect, silhouette: Silhouette?)? {
        let w = source.width, h = source.height
        var alpha = [UInt8](repeating: 0, count: w * h)
        let drawn = alpha.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var (left, right, top, bottom, clear) = (w, -1, h, -1, 0), rows = [ClosedRange<Int>?](repeating: nil, count: h)
        for y in 0..<h {
            var (first, last) = (w, -1)
            for x in 0..<w {
                let a = alpha[y * w + x]
                if a < 250 { clear += 1 }
                guard a > 8 else { continue }
                first = min(first, x); last = x
            }
            guard last >= 0 else { continue }
            rows[y] = first...last
            left = min(left, first); right = max(right, last)
            top = min(top, y); bottom = y
        }
        guard right >= left else { return nil }
        let silhouette = Silhouette(width: right - left + 1, rows: rows[top...bottom].map { row in row.map { $0.lowerBound - left ... $0.upperBound - left } })
        return (CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1), clear == 0 ? nil : silhouette)
    }
}
