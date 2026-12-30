import AppKit
import SceneKit

@MainActor
enum Materials {
    static func plastic(_ color: NSColor, roughness: CGFloat, metalness: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = metalness
        return m
    }

    static let white = plastic(NSColor(white: 0.93, alpha: 1), roughness: 0.46)
    static let grey = plastic(NSColor(white: 0.36, alpha: 1), roughness: 0.5)
    static let dark = plastic(NSColor(white: 0.10, alpha: 1), roughness: 0.5)
    /// The black parts of the toolhead and the cable: light enough not to melt into the background of the home screen.
    static let headBlock = plastic(NSColor(filamentHex: "3B3A38")!, roughness: 0.55)
    static let cable = plastic(NSColor(white: 0.3, alpha: 1), roughness: 0.5)
    static let aluminium = plastic(NSColor(white: 0.80, alpha: 1), roughness: 0.38, metalness: 0.35)
    static let groove = plastic(NSColor(white: 0.42, alpha: 1), roughness: 0.6)
    static let brass = plastic(NSColor(calibratedRed: 0.86, green: 0.68, blue: 0.36, alpha: 1), roughness: 0.35, metalness: 0.35)
    static let plate = plastic(NSColor(white: 0.13, alpha: 1), roughness: 0.72)
    static let glass = plastic(NSColor(white: 0.03, alpha: 1), roughness: 0.18)

    static let spoolSide = plastic(NSColor(white: 0.56, alpha: 1), roughness: 0.5)
    /// The back of the enclosure: almost black and matte, the part stands out against it.
    static let inside = plastic(NSColor(white: 0.03, alpha: 1), roughness: 1)
    static let topGlass = plastic(NSColor(white: 0.05, alpha: 1), roughness: 0.55)
    static let window = plastic(NSColor(white: 0.03, alpha: 1), roughness: 0.3)

    // MARK: Glass and reflections

    /// The opacity goes through the colour: with `transparency` alone, SceneKit leaves the material opaque.
    static let smoked: SCNMaterial = {
        let m = plastic(NSColor(white: 0.10, alpha: 0.83), roughness: 0.16)
        m.writesToDepthBuffer = false
        return m
    }()
    static let doorGlass = tinted(0.54)
    static let lidGlass = tinted(0.32)

    /// It multiplies what is behind it. Blended, a black glass would make the view translucent: the background of the panel would show through the machine.
    private static func tinted(_ opacity: CGFloat) -> SCNMaterial {
        let m = flat(NSColor(white: pow(1 - opacity, 1 / 2.2), alpha: 1))
        m.blendMode = .multiply
        m.writesToDepthBuffer = false
        return m
    }

    /// A glow at the top of a window.
    static let sheen = topLight(0.033)
    static let lidSheen = topLight(0.033 * 1.6)
    /// A line of light along a round lid.
    static let glint = line(0.03)
    static let strongGlint = line(0.18)

    private static func topLight(_ a: CGFloat) -> NSImage { gradient(NSSize(width: 64, height: 256), [(0, a), (0.28, a * 0.38), (0.6, 0), (1, 0)], angle: -81) }
    private static func line(_ a: CGFloat) -> NSImage { gradient(NSSize(width: 512, height: 4), [(0, 0), (0.54, 0), (0.60, a), (0.635, a), (0.71, 0), (1, 0)], angle: 0) }

    /// White, more or less transparent.
    private static func gradient(_ size: NSSize, _ stops: [(place: CGFloat, alpha: CGFloat)], angle: CGFloat) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: stops.map { NSColor(white: 1, alpha: $0.alpha) }, atLocations: stops.map(\.place), colorSpace: .sRGB)?.draw(in: rect, angle: angle)
            return true
        }
    }

    /// A colour or an image as it is, without light.
    static func flat(_ contents: Any) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = contents
        return m
    }

    static let invisible: SCNMaterial = {
        let m = flat(NSColor.clear)
        m.writesToDepthBuffer = false
        return m
    }()

    /// A photo studio drawn in code: bright ceiling, two softboxes, dark floor.
    static let studio: NSImage = NSImage(size: NSSize(width: 512, height: 256), flipped: false) { rect in
        NSGradient(colors: [NSColor(white: 0.10, alpha: 1), NSColor(white: 0.26, alpha: 1), NSColor(white: 0.62, alpha: 1), NSColor(white: 0.95, alpha: 1)],
                   atLocations: [0, 0.45, 0.72, 1], colorSpace: .sRGB)?.draw(in: rect, angle: 90)
        for (x, w) in [(60.0, 90.0), (300.0, 70.0)] {
            NSGradient(starting: NSColor(white: 1, alpha: 0.95), ending: NSColor(white: 1, alpha: 0))?
                .draw(in: NSBezierPath(roundedRect: NSRect(x: x, y: 130, width: w, height: 80), xRadius: 12, yRadius: 12), relativeCenterPosition: .zero)
        }
        return true
    }
}
