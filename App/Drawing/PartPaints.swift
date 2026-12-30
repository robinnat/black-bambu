import AppKit
import BlackBambuCore
import SceneKit

extension MachineCatalog {
    /// Read once, from the file shipped with the app.
    static let shared = MachineCatalog(Bundle.main.url(forResource: "parts", withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data())
}

/// The materials of a machine on screen. Those that glow without light go off with it: they are not shared.
@MainActor
final class PartPaints {
    private var made: [MachinePart.Paint: SCNMaterial] = [:]
    private var glowing: [SCNMaterial] = []

    /// 1: on.
    var glow: CGFloat = 1 { didSet { for material in glowing { material.multiply.contents = NSColor(white: glow, alpha: 1) } } }

    func material(_ paint: MachinePart.Paint) -> SCNMaterial {
        if let material = made[paint] { return material }
        let material = make(paint)
        made[paint] = material
        return material
    }

    /// 0.75 in linear light: in the middle of the spool, the colour we see is the announced colour.
    static func spool(_ spool: DrawnSpool) -> SCNMaterial {
        let k = pow(0.75, 1 / 2.2)
        guard case .color(let hex) = spool, let color = NSColor(filamentHex: hex) else { return Materials.plastic(NSColor(white: 0.78 * k, alpha: 1), roughness: 0.9) }
        return Materials.plastic(NSColor(srgbRed: color.redComponent * k, green: color.greenComponent * k, blue: color.blueComponent * k, alpha: 1), roughness: 0.9)
    }

    private func make(_ paint: MachinePart.Paint) -> SCNMaterial {
        switch paint {
        case .shell(let white, let roughness): return Materials.plastic(NSColor(white: white, alpha: 1), roughness: roughness)
        case .spool: return Self.spool(.unknown)
        case .named(let name):
            switch name {
            case .white: return Materials.white
            case .grey: return Materials.grey
            case .dark: return Materials.dark
            case .headBlock: return Materials.headBlock
            case .aluminium: return Materials.aluminium
            case .groove: return Materials.groove
            case .brass: return Materials.brass
            case .plate: return Materials.plate
            case .glass: return Materials.glass
            case .spoolSide: return Materials.spoolSide
            case .inside: return Materials.inside
            case .topGlass: return Materials.topGlass
            case .window: return Materials.window
            case .smoked: return Materials.smoked
            case .doorGlass: return Materials.doorGlass
            case .lidGlass: return Materials.lidGlass
            case .clear: return glowing(NSColor(white: 1, alpha: 0.02))
            case .sheen: return glowing(Materials.sheen)
            case .lidSheen: return glowing(Materials.lidSheen)
            case .glint: return glowing(Materials.glint)
            case .strongGlint: return glowing(Materials.strongGlint)
            case .screenText: return glowing(NSColor(white: 0.75, alpha: 1), isClear: false)
            case .screenDetail: return glowing(NSColor(white: 0.32, alpha: 1), isClear: false)
            }
        }
    }

    private func glowing(_ contents: Any, isClear: Bool = true) -> SCNMaterial {
        let material = Materials.flat(contents)
        material.writesToDepthBuffer = !isClear
        material.multiply.contents = NSColor(white: glow, alpha: 1)
        glowing.append(material)
        return material
    }
}

extension MachinePart.Paint {
    /// Drawn after the others, without a shadow.
    var isClear: Bool {
        guard case .named(let name) = self else { return false }
        return switch name {
        case .smoked, .doorGlass, .lidGlass, .clear, .sheen, .lidSheen, .glint, .strongGlint: true
        case .white, .grey, .dark, .headBlock, .aluminium, .groove, .brass, .plate, .glass, .spoolSide, .inside, .topGlass, .window, .screenText, .screenDetail: false
        }
    }
}
