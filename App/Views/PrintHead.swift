import BlackBambuCore
import SwiftUI

/// Printers with the same toolhead share a drawing (docs/DESIGN.md).
enum HeadStyle {
    case a1, p1, p2s, x2d, h2s, h2d, h2c, tool
    /// Unknown model: a neutral, light toolhead with a round fan.
    case unknown

    init(_ machine: Machine?) {
        guard let machine else { self = .unknown; return }
        self = switch machine {
        case .a1mini, .a1, .a2l: .a1
        case .p1p, .p1s, .x1, .x1Carbon, .x1e: .p1
        case .p2s: .p2s
        case .x2d: .x2d
        case .h2s: .h2s
        case .h2d, .h2dPro: .h2d
        case .h2c: .h2c
        case .h3c, .p3c: .tool
        }
    }
}

/// The toolhead seen from the front, in the shape and colours of the printer.
/// Drawn by us on a grid of 64 x 132. Nothing turns: it would look like the real one is being watched.
struct PrintHead: View {
    var scale: CGFloat = 1
    var machine: Machine?
    /// Two tips on a machine with two nozzles. Only counts for an unknown model: the other drawings have their own.
    var nozzles = 1
    /// Where the filament enters: one entry in the middle, or one per nozzle (x 19 and 45).
    var inlets = 1

    static let grid = CGSize(width: 64, height: 132)

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            HeadPainter(context: context, line: 1 / scale, inlets: inlets > 1 ? [19, 45] : [32]).paint(HeadStyle(machine), nozzles: nozzles)
        }
        .frame(width: Self.grid.width * scale, height: Self.grid.height * scale)
        .accessibilityHidden(true)
    }
}

/// The same toolhead in 18 x 23.8, reduced to what can be read at that size. One tip: a small toolhead per nozzle.
struct SmallPrintHead: View {
    var machine: Machine?

    var body: some View {
        Canvas { context, _ in SmallHeadPainter(context: context, line: 0.5).paint(HeadStyle(machine)) }
            .frame(width: 18, height: 23.8)
            .accessibilityHidden(true)
    }
}

// MARK: - In large

private struct HeadPainter: Brush {
    let context: GraphicsContext
    let line: CGFloat
    /// The x values where the filament enters.
    let inlets: [CGFloat]

    func paint(_ style: HeadStyle, nozzles: Int) {
        switch style {
        case .a1: a1()
        case .p1: p1()
        case .p2s: p2s()
        case .x2d: x2d()
        case .h2s: h2s()
        case .h2d: h2d()
        case .h2c: h2c()
        case .tool: tool()
        case .unknown: unknown(nozzles > 1 ? [19, 45] : [32])
        }
    }

    /// A1 mini, A1, A2L. Light grey shell, round window right of the centre, two screw ears, light cheeks in the shade.
    private func a1() {
        let cheeks = pair(corners([(3.4, 90, 0), (24, 90, 0), (22, 109, 3), (15.5, 113, 4), (3.4, 113, 6)]))
        fill(cheeks, down(93, 113, [(0, hex(0x29292A)), (0.45, hex(0x7F7F82)), (1, hex(0xB4B4B7))]))
        edge(cheeks, down(93, 113, [(0, hex(0x6C6C6F)), (1, hex(0xCFCFD2))]))
        cone(32)
        holder(32, 100, 11)
        let heater = box(19, 88, 26, 20, 3)
        fill(heater, down(93, 108, [(0, hex(0x0C0C0C)), (0.3, hex(0x2E2E2D)), (1, hex(0x1D1D1D))]))
        edge(heater, down(93, 108, [(0, hex(0x1C1C1C)), (1, hex(0x6E6E6C))]))
        let ears = corners([(5, 11.5, 4.5), (59, 11.5, 4.5), (59, 28, 0), (5, 28, 0)])
        fill(ears, down(11.5, 21, [(0, hex(0xB4B4B7)), (1, hex(0x7E7E82))]))
        edge(ears, down(11.5, 21, [(0, hex(0xDCDCDE)), (1, hex(0x8E8E92))]))
        screw(10.4, 15.8, 2.9)
        screw(53.6, 15.8, 2.9)
        inlet(32)
        let post = box(23.5, 8, 17, 18, 2.5)
        fill(post, across(23.5, 40.5, [(0, hex(0x77777A)), (0.32, hex(0xD2D2D4)), (0.62, hex(0xA6A6A9)), (1, hex(0x626266))]))
        edge(post, across(23.5, 40.5, [(0, hex(0xA6A6A9)), (0.32, hex(0xF4F4F5)), (1, hex(0xA6A6A9))]))
        fill(box(5, 18.6, 54, 3, 2), flat(dark(0.3)))
        let cover = box(5, 20, 54, 74, 5)
        fill(cover, down(20, 94, [(0, hex(0xDDDDDF)), (0.5, hex(0xB7B7BA)), (1, hex(0x8C8C90))]))
        fill(cover, across(5, 59, [(0, dark(0.12)), (0.08, dark(0)), (0.08, light(0)), (0.2, light(0.18)), (0.45, light(0)), (0.45, dark(0)), (0.85, dark(0.05)), (1, dark(0.26))]))
        edge(cover, down(20, 94, [(0, hex(0xF4F4F5)), (0.35, hex(0xCACACC)), (1, hex(0x949498))]))
        fill(box(14, 20, 3, 3.4, 1), down(20, 23.4, [(0, hex(0x5C5C60)), (1, hex(0x8E8E92))]))
        fill(box(47, 20, 3, 3.4, 1), down(20, 23.4, [(0, hex(0x5C5C60)), (1, hex(0x8E8E92))]))
        fill(box(14, 90.6, 3, 3.4, 1), down(90.6, 94, [(0, hex(0x5C5C60)), (1, hex(0x8E8E92))]))
        fill(box(47, 90.6, 3, 3.4, 1), down(90.6, 94, [(0, hex(0x5C5C60)), (1, hex(0x8E8E92))]))
        fill(disc(38.6, 56.4, 17.6), radial(38.6, 56.4, 17.6, [(0.84, dark(0.16)), (1, dark(0))]))
        fill(disc(38.6, 55, 15.8), slope(31, 41, 47, 69, [(0, hex(0xF0F0F1)), (0.5, hex(0xC2C2C4)), (1, hex(0x8A8A8E))]))
        glass(38.6, 55, 12)
    }

    /// P1P, P1S, X1, X1 Carbon, X1E. Light grey cover with shoulders, black blower in the centre, black skirt with two feet.
    private func p1() {
        inlet(32)
        fill(box(16, 100, 32, 8), flat(hex(0x0E0E0E)))
        cone(32)
        holder(32, 101, 11)
        let skirt = corners([(2, 90, 0), (62, 90, 0), (62, 105, 1), (54.5, 114, 1), (48, 114, 0), (48, 104, 0), (16, 104, 0), (16, 114, 0), (9.5, 114, 1), (2, 105, 1)])
        fill(skirt, down(90, 114, [(0, hex(0x333332)), (0.5, hex(0x272726)), (1, hex(0x1C1C1B))]))
        fill(skirt, across(2, 62, [(0, dark(0.3)), (0.1, dark(0.2)), (0.1, light(0.07)), (0.3, light(0.05)), (0.6, light(0)), (0.9, light(0)), (0.9, dark(0.3)), (1, dark(0.4))]))
        edge(skirt, down(90, 114, [(0, hex(0x6A6A69)), (1, hex(0x7A7A78))]))
        let cap = corners([(2, 21, 6), (9, 12, 4), (55, 12, 4), (62, 21, 6), (62, 92, 0), (2, 92, 0)])
        fill(cap, down(12, 90, [(0, hex(0xE3E4E6)), (0.16, hex(0xC9CACD)), (0.3, hex(0xAFB0B3)), (1, hex(0x87888B))]))
        fill(cap, across(2, 62, [(0, dark(0.22)), (0.1, dark(0.1)), (0.1, dark(0)), (0.9, dark(0)), (0.9, dark(0.16)), (1, dark(0.34))]))
        let face = corners([(8, 26, 8), (56, 26, 8), (56, 92, 0), (8, 92, 0)])
        fill(face, down(26, 90, [(0, hex(0xA9AAAD)), (0.4, hex(0x9FA0A3)), (1, hex(0x8C8D90))]))
        fill(face, across(8, 56, [(0, light(0.05)), (0.25, light(0.12)), (0.6, light(0)), (0.6, dark(0)), (1, dark(0.08))]))
        edge(face, down(26, 60, [(0, light(0.3)), (1, light(0))]))
        edge(cap, down(12, 90, [(0, hex(0xF6F6F7)), (0.3, hex(0xC6C7CA)), (1, hex(0x8E8F92))]))
        fill(corners([(14, 13, 0), (50, 13, 0), (48.6, 17, 2), (15.4, 17, 2)]), down(13, 17, [(0, hex(0x6D6E71)), (1, hex(0xAEAFB2))]))
        fill(box(2, 89.4, 60, 1), flat(dark(0.55)))
        turbine(32, 62, 19, 12, hex(0x74757A), hex(0xC4C5C8), hex(0x343433))
    }

    /// P2S. Mid-grey cover, grille at the top, large blower, dark grey skirt.
    private func p2s() {
        inlet(32)
        fill(box(15, 102, 34, 8), flat(hex(0x131313)))
        cone(32)
        holder(32, 103, 11)
        let skirt = corners([(2, 92, 0), (62, 92, 0), (62, 110, 1), (59, 114, 3), (49, 114, 0), (48, 106, 1), (16, 106, 1), (15, 114, 0), (5, 114, 3), (2, 110, 1)])
        fill(skirt, down(92, 114, [(0, hex(0x4A4A4A)), (0.6, hex(0x3A3A3A)), (1, hex(0x262626))]))
        edge(skirt, down(92, 114, [(0, hex(0x6E6E6D)), (1, hex(0x7C7C7B))]))
        let cap = corners([(2, 23, 7), (11, 12, 4), (53, 12, 4), (62, 23, 7), (62, 94, 0), (2, 94, 0)])
        fill(cap, down(12, 92, [(0, hex(0xA2A2A2)), (0.2, hex(0x868686)), (1, hex(0x626262))]))
        fill(cap, across(2, 62, [(0, light(0.12)), (0.07, light(0.02)), (0.93, dark(0)), (1, dark(0.3))]))
        let face = corners([(6, 29, 7), (58, 29, 7), (58, 94, 0), (6, 94, 0)])
        fill(face, down(29, 92, [(0, hex(0x7E7E7E)), (1, hex(0x6C6C6C))]))
        fill(face, across(6, 58, [(0, light(0.1)), (0.4, light(0.03)), (1, light(0))]))
        edge(face, down(29, 60, [(0, light(0.18)), (1, light(0))]))
        edge(cap, down(12, 92, [(0, hex(0xCDCDCD)), (0.3, hex(0xA0A0A0)), (1, hex(0x7A7A7A))]))
        let grille = corners([(14, 14.4, 1), (50, 14.4, 1), (53, 20, 1), (11, 20, 1)])
        fill(grille, flat(hex(0x0E0E0E)))
        fill(box(18, 14.4, 1.2, 5.6), down(14.4, 20, [(0, hex(0x8A8A8A)), (1, hex(0x5E5E5E))]))
        fill(box(24.6, 14.4, 1.2, 5.6), down(14.4, 20, [(0, hex(0x8A8A8A)), (1, hex(0x5E5E5E))]))
        fill(box(31.2, 14.4, 1.2, 5.6), down(14.4, 20, [(0, hex(0x8A8A8A)), (1, hex(0x5E5E5E))]))
        fill(box(37.8, 14.4, 1.2, 5.6), down(14.4, 20, [(0, hex(0x8A8A8A)), (1, hex(0x5E5E5E))]))
        fill(box(44.4, 14.4, 1.2, 5.6), down(14.4, 20, [(0, hex(0x8A8A8A)), (1, hex(0x5E5E5E))]))
        edge(grille, down(14.4, 20, [(0, dark(0.4)), (1, light(0.5))]))
        fill(box(2, 91.4, 60, 1), flat(dark(0.5)))
        turbine(32, 62, 24, 14, hex(0x4E4E4E), hex(0xA6A6A6), hex(0x444444))
    }

    /// X2D. Black cover, grille, light bar under a glass, large blower, two nozzles.
    private func x2d() {
        for x in inlets { inlet(x) }
        cone(19)
        cone(45)
        holder(19, 104, 9)
        holder(45, 104, 9)
        let cap = corners([(2, 23, 7), (11, 12, 4), (53, 12, 4), (62, 23, 7), (62, 104, 8), (55, 112, 5), (9, 112, 5), (2, 104, 8)])
        fill(cap, down(12, 112, [(0, hex(0x4E4E4E)), (0.25, hex(0x3D3D3D)), (0.78, hex(0x2E2E2E)), (1, hex(0x1B1B1B))]))
        fill(cap, across(2, 62, [(0, light(0.16)), (0.09, light(0.05)), (0.5, light(0)), (0.5, dark(0)), (0.9, dark(0.08)), (1, dark(0.35))]))
        fill(box(2, 91.5, 60, 1), flat(dark(0.55)))
        fill(box(2, 92.5, 60, 1), flat(light(0.09)))
        edge(cap, down(12, 112, [(0, hex(0x9A9A9A)), (0.3, hex(0x7E7E7E)), (1, hex(0x737373))]))
        let grille = corners([(14, 14.4, 1), (50, 14.4, 1), (52, 19.4, 1), (12, 19.4, 1)])
        fill(grille, flat(hex(0x080808)))
        fill(box(19.5, 14.4, 1, 5), flat(hex(0x4A4A4A)))
        fill(box(27.5, 14.4, 1, 5), flat(hex(0x4A4A4A)))
        fill(box(35.5, 14.4, 1, 5), flat(hex(0x4A4A4A)))
        fill(box(43.5, 14.4, 1, 5), flat(hex(0x4A4A4A)))
        let lamp = box(6, 21.5, 52, 13, 2)
        fill(lamp, down(21.5, 34.5, [(0, hex(0x2B2B2B)), (0.5, hex(0x0A0A0A)), (1, hex(0x1E1E1E))]))
        edge(lamp, down(21.5, 34.5, [(0, light(0.3)), (1, light(0.08))]))
        fill(box(11, 25.5, 42, 5, 1), across(11, 53, [(0, hex(0xA2A2A2)), (0.35, hex(0xCDCDCD)), (1, hex(0x989898))]))
        turbine(32, 63.5, 24, 14, hex(0x1C1C1C), hex(0x5C5C5C), hex(0x3A3A3A))
    }

    /// H2S. Dark grey shell, oblong window: ridges on the left, the round glass on the right.
    private func h2s() {
        let cheeks = pair(corners([(3.4, 90, 0), (24, 90, 0), (22, 109, 3), (15.5, 113, 4), (3.4, 113, 6)]))
        fill(cheeks, down(93, 113, [(0, hex(0x0C0C0C)), (0.45, hex(0x1C1C1C)), (1, hex(0x2C2C2B))]))
        edge(cheeks, down(93, 113, [(0, hex(0x6A6A6A)), (1, hex(0x787878))]))
        cone(32)
        holder(32, 100, 11)
        let heater = box(19, 88, 26, 20, 3)
        fill(heater, down(93, 108, [(0, hex(0x0C0C0C)), (0.3, hex(0x2E2E2D)), (1, hex(0x1D1D1D))]))
        edge(heater, down(93, 108, [(0, hex(0x1C1C1C)), (1, hex(0x6E6E6C))]))
        let ears = corners([(5, 11.5, 4.5), (59, 11.5, 4.5), (59, 28, 0), (5, 28, 0)])
        fill(ears, down(11.5, 21, [(0, hex(0x4E4E4E)), (1, hex(0x2B2B2B))]))
        edge(ears, down(11.5, 21, [(0, hex(0x9A9A9A)), (1, hex(0x707070))]))
        screw(10.4, 15.8, 2.9)
        screw(53.6, 15.8, 2.9)
        inlet(32)
        let post = box(23.5, 8, 17, 18, 2.5)
        fill(post, across(23.5, 40.5, [(0, hex(0x262626)), (0.32, hex(0x5E5E5E)), (0.62, hex(0x3C3C3C)), (1, hex(0x1F1F1F))]))
        edge(post, across(23.5, 40.5, [(0, hex(0x3C3C3C)), (0.32, hex(0xA8A8A8)), (1, hex(0x3C3C3C))]))
        fill(box(5, 18.6, 54, 3, 2), flat(dark(0.3)))
        let cover = box(5, 20, 54, 74, 5)
        fill(cover, down(20, 94, [(0, hex(0x646464)), (0.5, hex(0x4B4B4B)), (1, hex(0x353535))]))
        fill(cover, across(5, 59, [(0, dark(0.12)), (0.08, dark(0)), (0.08, light(0)), (0.2, light(0.07)), (0.45, light(0)), (0.45, dark(0)), (0.85, dark(0.05)), (1, dark(0.26))]))
        edge(cover, down(20, 94, [(0, hex(0xA8A8A8)), (0.35, hex(0x7E7E7E)), (1, hex(0x707070))]))
        fill(box(14, 20, 3, 3.4, 1), down(20, 23.4, [(0, hex(0x1A1A1A)), (1, hex(0x3C3C3B))]))
        fill(box(47, 20, 3, 3.4, 1), down(20, 23.4, [(0, hex(0x1A1A1A)), (1, hex(0x3C3C3B))]))
        fill(box(14, 90.6, 3, 3.4, 1), down(90.6, 94, [(0, hex(0x1A1A1A)), (1, hex(0x3C3C3B))]))
        fill(box(47, 90.6, 3, 3.4, 1), down(90.6, 94, [(0, hex(0x1A1A1A)), (1, hex(0x3C3C3B))]))
        fill(box(9.4, 41, 45.2, 29, 14.5), down(40, 70, [(0, dark(0)), (1, dark(0.22))]))
        fill(box(10, 40.4, 44, 28, 14), slope(24, 40, 40, 69, [(0, hex(0x707070)), (0.5, hex(0x4F4F4F)), (1, hex(0x383838))]))
        fill(box(13.8, 44.2, 36.4, 20.4, 10.2), flat(hex(0x111111)))
        fill(box(17.3, 47.6, 13, 0.9), flat(hex(0x4A4A49)))
        fill(box(16.7, 50.2, 13, 0.9), flat(hex(0x4A4A49)))
        fill(box(16.1, 52.8, 13, 0.9), flat(hex(0x4A4A49)))
        fill(box(16.1, 55.4, 13, 0.9), flat(hex(0x4A4A49)))
        fill(box(16.7, 58, 13, 0.9), flat(hex(0x4A4A49)))
        fill(box(17.3, 60.6, 13, 0.9), flat(hex(0x4A4A49)))
        glass(40, 54.4, 10.2)
    }

    /// H2D, H2D Pro. Black glass front in a grey frame, two arms, two heater blocks.
    private func h2d() {
        let arms = pair(corners([(0, 27, 1.5), (4.4, 27, 1.5), (7.5, 48, 0), (7.5, 76, 0), (0, 56, 3)]))
        fill(arms, down(27, 76, [(0, hex(0x8E8E8C)), (0.2, hex(0x6A6A68)), (1, hex(0x474746))]))
        edge(arms, down(27, 76, [(0, hex(0xBDBDBB)), (0.3, hex(0x8A8A88)), (1, hex(0x747472))]))
        for x in inlets { inlet(x) }
        fill(box(6, 80, 52, 26), down(80, 106, [(0, hex(0x060606)), (1, hex(0x141414))]))
        let cheeks = pair(corners([(1, 82.5, 3.5), (10, 82.5, 3.5), (10, 106, 2), (8.5, 113, 2), (1, 113, 4)]))
        fill(cheeks, down(82.5, 113, [(0, hex(0x3A3A39)), (0.4, hex(0x2B2B2A)), (1, hex(0x191918))]))
        edge(cheeks, down(82.5, 113, [(0, hex(0x7E7E7C)), (1, hex(0x727270))]))
        hotend(19)
        hotend(45)
        let body = corners([(5.5, 12, 7), (58.5, 12, 7), (58.5, 82, 7), (5.5, 82, 7)])
        fill(body, down(12, 82, [(0, hex(0x7A7A78)), (0.2, hex(0x5A5A58)), (1, hex(0x3E3E3D))]))
        edge(body, down(12, 82, [(0, hex(0xB4B4B2)), (0.3, hex(0x8A8A88)), (1, hex(0x747472))]))
        let window = corners([(9.5, 17, 4), (54.5, 17, 4), (54.5, 79, 3), (9.5, 79, 3)])
        fill(window, down(17, 79, [(0, hex(0x242423)), (0.4, hex(0x171716)), (1, hex(0x0E0E0E))]))
        fill(pair(corners([(14, 33, 1), (21, 24, 1), (28.4, 21.6, 1), (28.4, 31.6, 1), (21.4, 38, 1)])), down(21, 38, [(0, hex(0x3A3A39)), (1, hex(0x222221))]))
        fill(pair(corners([(13, 43, 0.6), (17, 43, 0.6), (17, 66, 0.6), (13, 66, 0.6)])), flat(hex(0x232322)))
        fill(corners([(22, 57, 2), (42, 57, 2), (46, 66, 1), (46, 75, 1), (18, 75, 1), (18, 66, 1)]), down(57, 75, [(0, hex(0x2A2A29)), (1, hex(0x1C1C1B))]))
        screw(32, 45, 2.2)
        screw(32, 53, 2.2)
        screw(32, 63, 2.2)
        fill(box(40, 40, 2, 4.4, 0.6), flat(hex(0xF2F2F0)))
        fill(corners([(9.5, 17, 4), (36, 17, 0), (20, 79, 0), (9.5, 79, 3)]), slope(9.5, 17, 34, 58, [(0, light(0.15)), (1, light(0.02))]))
        edge(window, down(17, 79, [(0, light(0.34)), (0.4, light(0.1)), (1, light(0.16))]))
    }

    /// H2C. Solid grey plate, handle and white bar at the top, a block on the left, an interchangeable toolhead on the right.
    private func h2c() {
        let arms = pair(corners([(0, 27, 1.5), (4.4, 27, 1.5), (7.5, 48, 0), (7.5, 76, 0), (0, 56, 3)]))
        fill(arms, down(27, 76, [(0, hex(0x8E8E8C)), (0.2, hex(0x6A6A68)), (1, hex(0x474746))]))
        edge(arms, down(27, 76, [(0, hex(0xBDBDBB)), (0.3, hex(0x8A8A88)), (1, hex(0x747472))]))
        for x in inlets { inlet(x) }
        fill(box(6, 78, 52, 28), down(78, 106, [(0, hex(0x060606)), (1, hex(0x141414))]))
        let cheeks = pair(corners([(1, 84, 3.5), (10, 84, 3.5), (10, 106, 2), (8.5, 113, 2), (1, 113, 4)]))
        fill(cheeks, down(84, 113, [(0, hex(0x3A3A39)), (0.4, hex(0x2B2B2A)), (1, hex(0x191918))]))
        edge(cheeks, down(84, 113, [(0, hex(0x7E7E7C)), (1, hex(0x727270))]))
        hotend(19)
        cone(45)
        holder(45, 110, 8.4)
        fill(box(37, 82, 16, 9, 1), flat(hex(0x2C2C2B)))
        fill(box(37, 84, 16, 1), flat(hex(0x0C0C0C)))
        fill(box(37, 86, 16, 1), flat(hex(0x0C0C0C)))
        fill(box(37, 88, 16, 1), flat(hex(0x0C0C0C)))
        fill(box(41.6, 84, 6.8, 5, 0.6), flat(hex(0x4C4C4B)))
        fill(box(41.6, 90, 6.8, 21, 1), across(41.6, 48.4, [(0, hex(0x1C1C1B)), (0.35, hex(0x5A5A58)), (1, hex(0x161616))]))
        fill(box(37, 95, 3.6, 13, 1), down(95, 108, [(0, hex(0x3E3E3D)), (1, hex(0x232322))]))
        fill(box(49.4, 95, 3.6, 13, 1), down(95, 108, [(0, hex(0x3E3E3D)), (1, hex(0x232322))]))
        let handle = corners([(9.5, 12, 5), (54.5, 12, 5), (58.5, 24, 0), (5.5, 24, 0)])
        fill(handle, down(12, 24, [(0, hex(0x8A8A88)), (1, hex(0x5E5E5D))]))
        edge(handle, down(12, 24, [(0, hex(0xB8B8B6)), (1, hex(0x8A8A88))]))
        let hole = corners([(13, 14.4, 2), (51, 14.4, 2), (53, 18.6, 1), (11, 18.6, 1)])
        fill(hole, flat(hex(0x0C0C0C)))
        for x in inlets { plug(x) }
        let plate = corners([(5.5, 18, 5), (58.5, 18, 5), (58.5, 84, 2), (51, 84, 1), (47, 79, 1.5), (17, 79, 1.5), (13, 84, 1), (5.5, 84, 2)])
        fill(plate, down(18, 84, [(0, hex(0x8C8C8C)), (0.17, hex(0x797979)), (0.24, hex(0x6D6D6D)), (1, hex(0x545454))]))
        fill(plate, across(5.5, 58.5, [(0, dark(0.16)), (0.07, dark(0)), (0.07, light(0)), (0.25, light(0.08)), (0.5, light(0)), (0.5, dark(0)), (0.93, dark(0.04)), (1, dark(0.26))]))
        edge(plate, down(18, 84, [(0, hex(0xBEBEBE)), (0.3, hex(0x909090)), (1, hex(0x777777))]))
        fill(box(12, 22.4, 40, 4.4, 2.2), flat(dark(0.35)))
        fill(box(13, 23.2, 38, 2.8, 1.4), across(13, 51, [(0, hex(0xD6D6D4)), (0.4, hex(0xF4F4F2)), (1, hex(0xCCCCCA))]))
    }

    /// H3C, P3C. Two grey sides, a black tool in the middle with its orange frame, two light rods.
    private func tool() {
        fill(box(8, 88, 48, 17, 1), flat(hex(0x0D0D0D)))
        let foot = pair(corners([(3, 98, 1), (18, 98, 1), (23, 105, 1.5), (21, 111, 2), (9, 113, 3), (3, 109, 4)]))
        fill(foot, down(98, 113, [(0, hex(0x343433)), (1, hex(0x191918))]))
        edge(foot, down(98, 113, [(0, hex(0x5C5C5B)), (1, hex(0x747472))]))
        fill(box(21.5, 88, 3, 18, 0.8), across(21.5, 24.5, [(0, hex(0x77777A)), (0.4, hex(0xF0F0F1)), (1, hex(0x626266))]))
        fill(box(39.5, 88, 3, 18, 0.8), across(39.5, 42.5, [(0, hex(0x77777A)), (0.4, hex(0xF0F0F1)), (1, hex(0x626266))]))
        let flank = pair(corners([(3, 20, 2), (9.5, 13, 3), (22, 13, 1.5), (22, 97, 1), (3, 97, 2)]))
        fill(flank, down(13, 97, [(0, hex(0x8E8E8F)), (0.4, hex(0x78787A)), (1, hex(0x5A5A5B))]))
        edge(flank, down(13, 97, [(0, hex(0xC2C2C2)), (0.4, hex(0x989898)), (1, hex(0x777777))]))
        let face = pair(corners([(9.5, 13, 3), (22, 13, 1.5), (22, 97, 1), (9.5, 97, 0)]))
        fill(face, down(13, 97, [(0, dark(0.14)), (0.5, dark(0.26)), (0.52, dark(0)), (0.62, dark(0.18)), (1, dark(0.24))]))
        screw(8.6, 99, 3.8)
        screw(55.4, 99, 3.8)
        inlet(32)
        fill(box(18.5, 16, 27, 78, 2), down(16, 94, [(0, hex(0x141414)), (1, hex(0x0B0B0B))]))
        let neck = box(25, 8, 14, 20, 2)
        fill(neck, across(25, 39, [(0, hex(0x262625)), (0.34, hex(0x4A4A48)), (1, hex(0x1E1E1D))]))
        edge(neck, down(8, 28, [(0, hex(0x8A8A88)), (1, hex(0x3A3A39))]))
        let body = corners([(24, 24, 2), (40, 24, 2), (43, 31, 2), (43, 92, 1), (21, 92, 1), (21, 31, 2)])
        fill(body, down(24, 92, [(0, hex(0x3C3C3B)), (0.4, hex(0x2C2C2B)), (1, hex(0x1F1F1E))]))
        edge(body, down(24, 92, [(0, hex(0x7A7A78)), (0.5, hex(0x4E4E4D)), (1, hex(0x3A3A39))]))
        fill(box(25, 32.5, 14, 10.5, 3), flat(hex(0xB9763C)))
        fill(box(26.5, 34, 11, 7.5, 1.8), down(34, 41.5, [(0, hex(0x070707)), (1, hex(0x2C2C2B))]))
        fill(box(21, 51, 22, 1), flat(dark(0.6)))
        screw(24, 55, 1.4)
        screw(40, 55, 1.4)
        fill(box(23, 59, 6.4, 11, 1), down(59, 70, [(0, hex(0x8E8E8D)), (0.35, hex(0x5C5C5B)), (1, hex(0x3E3E3D))]))
        fill(box(34.6, 59, 6.4, 11, 1), down(59, 70, [(0, hex(0x8E8E8D)), (0.35, hex(0x5C5C5B)), (1, hex(0x3E3E3D))]))
        fill(box(30.4, 60, 3.2, 9, 1), flat(hex(0x060606)))
        fill(box(22, 76, 20, 1), flat(hex(0x575756)))
        fill(box(22, 78.4, 20, 1), flat(hex(0x575756)))
        fill(box(22, 80.8, 20, 1), flat(hex(0x575756)))
        fill(box(21.5, 84, 21, 5, 0.8), flat(hex(0x111111)))
        fill(box(24, 85.4, 3, 2.2), flat(hex(0xCFCFCD)))
        fill(box(30.6, 85.2, 2.8, 2.6), flat(hex(0xCFCFCD)))
        fill(box(36, 85.4, 4, 2.2), flat(hex(0x8E8E8C)))
        cone(32)
        holder(32, 92, 7.6)
    }

    /// The neutral toolhead: light shell, round fan with a brass hub, heater block.
    private func unknown(_ tips: [CGFloat]) {
        for x in tips { tip(x) }
        let heater = box(5, 95, 54, 21, 5), shell = box(0, 18, 64, 82, 10)
        fill(heater, down(100, 116, [(0, hex(0x232322)), (0.4, hex(0x4B4B49)), (1, hex(0x353533))]))
        fill(heater, across(5, 59, [(0, dark(0.25)), (0.14, dark(0)), (0.7, dark(0)), (1, dark(0.3))]))
        edge(heater, down(100, 116, [(0, hex(0x3A3A39)), (1, hex(0x767674))]))
        for x in inlets {
            let sleeve = box(x - 9.5, 9, 19, 14, 3)
            inlet(x)
            fill(sleeve, across(x - 9.5, x + 9.5, [(0, hex(0x6A6A68)), (0.32, hex(0xB8B8B5)), (0.6, hex(0x8E8E8B)), (1, hex(0x545452))]))
            edge(sleeve, across(x - 9.5, x + 9.5, [(0, hex(0x8A8A88)), (0.32, hex(0xD0D0CD)), (1, hex(0x767674))]))
        }
        fill(shell, down(18, 100, [(0, hex(0xD6D6D3)), (0.55, hex(0xB2B2AF)), (1, hex(0x868683))]))
        fill(shell, across(0, 64, [(0, dark(0.14)), (0.12, dark(0)), (0.12, light(0)), (0.27, light(0.16)), (0.5, light(0)), (0.5, dark(0)), (0.8, dark(0.07)), (1, dark(0.3))]))
        fill(box(0, 86 - line / 2, 64, line), across(0, 64, [(0, dark(0.1)), (0.2, dark(0.3)), (0.8, dark(0.3)), (1, dark(0.1))]))
        fill(box(0, 86 + line / 2, 64, line), across(0, 64, [(0, light(0)), (0.27, light(0.3)), (1, light(0))]))
        edge(shell, down(18, 100, [(0, hex(0xF2F2EF)), (0.35, hex(0xC6C6C3)), (1, hex(0x8E8E8B))]))
        fan()
    }

    /// Sunken: the ring is lit the opposite way to the shell.
    private func fan() {
        let c = CGPoint(x: 32, y: 50)
        /// 0 degrees on the right, counterclockwise.
        func point(_ degrees: Double, _ radius: CGFloat) -> CGPoint { CGPoint(x: c.x + radius * cos(degrees * .pi / 180), y: c.y - radius * sin(degrees * .pi / 180)) }
        fill(disc(32, 51.6, 24.5), radial(32, 51.6, 24.5, [(0.8, dark(0.13)), (1, dark(0))]))
        fill(disc(32, 50, 21), down(29, 71, [(0, hex(0x8E8E8B)), (1, hex(0xDADAD7))]))
        fill(disc(32, 50, 18.5), radial(32, 54, 20, [(0, hex(0x2A2A29)), (1, hex(0x111111))]))
        for i in 0..<7 {
            let a = 90 + Double(i) * 360 / 7
            var blade = Path()
            blade.move(to: point(a, 7))
            blade.addQuadCurve(to: point(a - 24, 17), control: point(a - 6, 12.5))
            blade.addArc(center: c, radius: 17, startAngle: .degrees(24 - a), endAngle: .degrees(52 - a), clockwise: false)
            blade.addQuadCurve(to: point(a - 30, 7), control: point(a - 40, 11))
            blade.closeSubpath()
            fill(blade, gradient(point(a - 6, 13), point(a - 46, 13), [(0, hex(0x6A6A68)), (0.5, hex(0x454543)), (1, hex(0x2C2C2B))]))
        }
        fill(disc(32, 50, 18.5), down(31.5, 60, [(0, dark(0.5)), (1, dark(0))]))
        fill(disc(32, 50, 6.5), radial(30.2, 47.4, 9.4, [(0, hex(0xEACB87)), (0.5, hex(0xC79E4F)), (1, hex(0x8A662B))]))
    }

    // MARK: Shared parts

    /// Turned brass: the light slides over the cone.
    private func tip(_ c: CGFloat) {
        var p = Path()
        p.move(to: CGPoint(x: c - 9.5, y: 114))
        p.addLine(to: CGPoint(x: c + 9.5, y: 114))
        p.addLine(to: CGPoint(x: c + 9.5, y: 115.6))
        p.addQuadCurve(to: CGPoint(x: c + 9, y: 117.8), control: CGPoint(x: c + 9.5, y: 116.8))
        p.addLine(to: CGPoint(x: c + 2.6, y: 131.2))
        p.addQuadCurve(to: CGPoint(x: c + 1.4, y: 132), control: CGPoint(x: c + 2.2, y: 132))
        p.addLine(to: CGPoint(x: c - 1.4, y: 132))
        p.addQuadCurve(to: CGPoint(x: c - 2.6, y: 131.2), control: CGPoint(x: c - 2.2, y: 132))
        p.addLine(to: CGPoint(x: c - 9, y: 117.8))
        p.addQuadCurve(to: CGPoint(x: c - 9.5, y: 115.6), control: CGPoint(x: c - 9.5, y: 116.8))
        p.closeSubpath()
        brass(p, c)
    }

    /// The same tip when a black nozzle holder covers its top: same axis, same end.
    private func cone(_ c: CGFloat) { brass(corners([(c - 8, 119.6, 0), (c + 8, 119.6, 0), (c + 2.2, 132, 1), (c - 2.2, 132, 1)]), c) }

    private func brass(_ p: Path, _ c: CGFloat) {
        fill(p, down(114, 132, [(0, hex(0xD8B061)), (1, hex(0xA17B36))]))
        fill(p, across(c - 9.5, c + 9.5, [(0, dark(0.26)), (0.2, dark(0)), (0.2, light(0)), (0.36, light(0.34)), (0.55, light(0)), (0.55, dark(0)), (1, dark(0.34))]))
    }

    /// The fitting where the filament enters. Opaque from 0 to 14: the filament stops behind it.
    private func inlet(_ c: CGFloat) {
        let ring = box(c - 5, 0, 10, 14, 2.5)
        fill(ring, across(c - 5, c + 5, [(0, hex(0x2E2E2D)), (0.34, hex(0x6A6A68)), (1, hex(0x2A2A29))]))
        edge(ring, across(c - 5, c + 5, [(0, hex(0x5A5A58)), (0.34, hex(0x8A8A88)), (1, hex(0x5A5A58))]))
    }

    /// The same one, seen through the handle of the H2C.
    private func plug(_ c: CGFloat) { fill(box(c - 3.4, 13.4, 6.8, 6, 1), across(c - 3.4, c + 3.4, [(0, hex(0x2E2E2D)), (0.34, hex(0x5A5A58)), (1, hex(0x2A2A29))])) }

    /// The black nozzle holder the tip comes out of: `top` where it starts, `w` its half width.
    private func holder(_ c: CGFloat, _ top: CGFloat, _ w: CGFloat) {
        let shape = corners([(c - w, top, 0), (c + w, top, 0), (c + w, 113, 1.5), (c + 8, 120, 0.8), (c - 8, 120, 0.8), (c - w, 113, 1.5)])
        fill(shape, across(c - w, c + w, [(0, hex(0x161616)), (0.3, hex(0x3A3A39)), (0.62, hex(0x232322)), (1, hex(0x111111))]))
        edge(shape, down(top, 120, [(0, hex(0x4A4A49)), (1, hex(0x727270))]))
    }

    /// A heater block of the H series: a label without text, a black cap, the tip.
    private func hotend(_ c: CGFloat) {
        let cap = box(c - 8.4, 90.4, 16.8, 15.6, 2.5)
        fill(box(c - 7, 80, 14, 12, 1), flat(hex(0x101010)))
        fill(box(c - 7, 84.4, 14, 4.2, 1), down(84.4, 88.6, [(0, hex(0x4A4A49)), (1, hex(0x323231))]))
        fill(box(c - 5, 85.6, 5, 1.8), flat(hex(0xD2D2D0)))
        fill(box(c + 1.4, 85.6, 3.6, 1.8), flat(hex(0x9A9A98)))
        cone(c)
        holder(c, 102, 8.4)
        fill(cap, down(90.4, 106, [(0, hex(0x474746)), (0.4, hex(0x373736)), (1, hex(0x272726))]))
        edge(cap, down(90.4, 106, [(0, hex(0x8A8A88)), (1, hex(0x727270))]))
    }

    /// A blower from the front: the sunken ring, the tight blades, the large flat hub.
    private func turbine(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hub: CGFloat, _ shade: Color, _ lit: Color, _ face: Color) {
        func tilted(_ stops: [Stop]) -> GraphicsContext.Shading { slope(x - r * 0.5, y - r * 0.87, x + r * 0.5, y + r * 0.87, stops) }
        func onHub(_ stops: [Stop]) -> GraphicsContext.Shading { slope(x - hub * 0.6, y - hub * 0.8, x + hub * 0.6, y + hub * 0.8, stops) }
        fill(disc(x, y, r), tilted([(0, shade), (1, lit)]))
        fill(disc(x, y, r - 2), flat(hex(0x0B0B0B)))
        ring(x, y, r - 3.6, 2.6, tilted([(0, hex(0x2A2A2A)), (1, hex(0x565655))]), dash: [0.7, 1.1])
        fill(disc(x, y, hub + 1.6), flat(hex(0x050505)))
        fill(disc(x, y, hub), onHub([(0, face), (1, hex(0x232323))]))
        ring(x, y, hub - 0.4, 0.8, onHub([(0, light(0.3)), (0.5, light(0.04)), (1, light(0.1))]))
    }

    private func screw(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        fill(disc(x, y, r), slope(x - r, y - r, x + r, y + r, [(0, hex(0x0C0C0C)), (1, hex(0x3C3C3B))]))
        fill(disc(x, y, r * 0.62), slope(x - r, y - r, x + r, y + r, [(0, hex(0x4C4C4B)), (1, hex(0x1A1A1A))]))
    }

    /// The black glass of the A1 and the H2S, and the wheel with brass marks behind it.
    private func glass(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        fill(disc(x, y, r), radial(x, y + r * 0.3, r, [(0, hex(0x30302F)), (1, hex(0x0B0B0B))]))
        for a in [30, 150, 270] as [Double] {
            let c = cos(a * .pi / 180), s = sin(a * .pi / 180), w = r * 0.13, l = r * 0.8
            fill(corners([(x - s * w, y + c * w, 0), (x + c * l - s * w, y + s * l + c * w, 0), (x + c * l + s * w, y + s * l - c * w, 0), (x + s * w, y - c * w, 0)]), flat(hex(0x3E3E3D)))
        }
        for a in [90, 210, 330] as [Double] { arc(x, y, r * 0.66, r * 0.13, a - 24, a + 24, flat(hex(0xC9A04E))) }
        for a in [30, 150, 270] as [Double] { fill(disc(x + r * 0.66 * cos(a * .pi / 180), y + r * 0.66 * sin(a * .pi / 180), r * 0.125), flat(hex(0xC9A04E))) }
        fill(disc(x, y, r * 0.2), radial(x - r * 0.08, y - r * 0.1, r * 0.32, [(0, hex(0xEACB87)), (0.5, hex(0xC79E4F)), (1, hex(0x8A662B))]))
        fill(disc(x - r * 0.3, y - r * 0.46, r * 0.42), radial(x - r * 0.3, y - r * 0.46, r * 0.42, [(0, light(0.62)), (1, light(0))]))
        ring(x, y, r - 0.4, 0.8, slope(x, y - r, x, y + r, [(0, dark(0.5)), (1, light(0.4))]))
    }
}

// MARK: - In small

private struct SmallHeadPainter: Brush {
    let context: GraphicsContext
    let line: CGFloat

    func paint(_ style: HeadStyle) {
        switch style {
        case .a1: a1()
        case .p1: p1()
        case .p2s: p2s()
        case .x2d: x2d()
        case .h2s: h2s()
        case .h2d: h2d()
        case .h2c: h2c()
        case .tool: tool()
        case .unknown: unknown()
        }
    }

    /// A1 mini, A1, A2L.
    private func a1() {
        let cheeks = pair(corners([(0.4, 14, 0), (7, 14, 0), (6, 18.4, 1), (3, 19.6, 1), (0.4, 19.6, 1.6)]), width: 18)
        fill(cheeks, down(15.6, 19.6, [(0, hex(0x3A3A3C)), (1, hex(0xABABAE))]))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 15, 0.4), (12.6, 15, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(15, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        fill(box(1, 1.4, 16, 6, 1.6), flat(hex(0x929296)))
        fill(disc(3.1, 3, 0.9), flat(hex(0x1C1C1C)))
        fill(disc(14.9, 3, 0.9), flat(hex(0x1C1C1C)))
        fill(box(6.2, 0, 5.6, 5, 0.8), across(6.2, 11.8, [(0, hex(0x8C8C90)), (0.35, hex(0xD6D6D8)), (1, hex(0x808084))]))
        let cover = box(1, 4.4, 16, 12, 1.8)
        fill(cover, down(4.4, 16.4, [(0, hex(0xDEDEE0)), (1, hex(0x97979B))]))
        edge(cover, down(4.4, 16.4, [(0, hex(0xF4F4F5)), (1, hex(0xA2A2A6))]))
        fill(disc(10.6, 10.2, 4.3), flat(hex(0xA2A2A6)))
        fill(disc(10.6, 10.2, 3.4), flat(hex(0x161616)))
        fill(disc(10.6, 10.2, 1.1), flat(hex(0xC9A04E)))
    }

    /// P1P, P1S, X1, X1 Carbon, X1E.
    private func p1() {
        fill(box(5, 15, 8, 4), flat(hex(0x0E0E0E)))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 16, 0.4), (12.6, 16, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(16, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        let cap = corners([(0.6, 3, 1.4), (3, 0, 0.8), (15, 0, 0.8), (17.4, 3, 1.4), (17.4, 17, 0), (0.6, 17, 0)])
        fill(cap, down(0, 16, [(0, hex(0xE3E4E6)), (0.3, hex(0xB4B5B8)), (1, hex(0x8A8B8E))]))
        edge(cap, down(0, 16, [(0, hex(0xF6F6F7)), (1, hex(0x97989B))]))
        let skirt = corners([(0.6, 14.4, 0), (17.4, 14.4, 0), (17.4, 17.6, 0.4), (15.4, 20, 0.4), (13, 20, 0), (13, 18, 0), (5, 18, 0), (5, 20, 0), (2.6, 20, 0.4), (0.6, 17.6, 0.4)])
        fill(skirt, flat(hex(0x252524)))
        edge(skirt, down(14.4, 20, [(0, hex(0x252524)), (1, hex(0x747472))]))
        fill(disc(9, 8.4, 4.6), flat(hex(0x87888B)))
        fill(disc(9, 8.4, 3.9), flat(hex(0x0E0E0E)))
        fill(disc(9, 8.4, 2.67), flat(hex(0x373736)))
    }

    /// P2S.
    private func p2s() {
        fill(box(5, 15, 8, 4), flat(hex(0x0E0E0E)))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 16, 0.4), (12.6, 16, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(16, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        let cap = corners([(0.6, 3, 1.4), (3, 0, 0.8), (15, 0, 0.8), (17.4, 3, 1.4), (17.4, 17, 0), (0.6, 17, 0)])
        fill(cap, down(0, 16, [(0, hex(0x9C9C9C)), (0.3, hex(0x7E7E7E)), (1, hex(0x666666))]))
        fill(box(4, 1.2, 10, 1.4, 0.4), flat(hex(0x141414)))
        edge(cap, down(0, 16, [(0, hex(0xCDCDCD)), (1, hex(0x808080))]))
        let skirt = corners([(0.6, 14.4, 0), (17.4, 14.4, 0), (17.4, 17.6, 0.4), (15.4, 20, 0.4), (13, 20, 0), (13, 18, 0), (5, 18, 0), (5, 20, 0), (2.6, 20, 0.4), (0.6, 17.6, 0.4)])
        fill(skirt, flat(hex(0x3C3C3C)))
        edge(skirt, down(14.4, 20, [(0, hex(0x3C3C3C)), (1, hex(0x7C7C7A))]))
        fill(disc(9, 8.6, 5.6), flat(hex(0xA4A4A4)))
        fill(disc(9, 8.6, 4.9), flat(hex(0x0E0E0E)))
        fill(disc(9, 8.6, 3.25), flat(hex(0x4A4A4A)))
    }

    /// X2D.
    private func x2d() {
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 17, 0.4), (12.6, 17, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(17, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        let cap = corners([(0.6, 3, 1.4), (3, 0, 0.8), (15, 0, 0.8), (17.4, 3, 1.4), (17.4, 17, 2), (15.6, 19, 1), (2.4, 19, 1), (0.6, 17, 2)])
        fill(cap, down(0, 19, [(0, hex(0x4A4A4A)), (0.4, hex(0x383838)), (1, hex(0x202020))]))
        edge(cap, down(0, 19, [(0, hex(0x9A9A9A)), (1, hex(0x747474))]))
        fill(box(3, 1.8, 12, 2, 0.5), flat(hex(0xD0D0D0)))
        fill(disc(9, 10.2, 5.4), flat(hex(0x646464)))
        fill(disc(9, 10.2, 4.7), flat(hex(0x0E0E0E)))
        fill(disc(9, 10.2, 3.13), flat(hex(0x484848)))
    }

    /// H2S.
    private func h2s() {
        let cheeks = pair(corners([(0.4, 14, 0), (7, 14, 0), (6, 18.4, 1), (3, 19.6, 1), (0.4, 19.6, 1.6)]), width: 18)
        fill(cheeks, down(15.6, 19.6, [(0, hex(0x161616)), (1, hex(0x2C2C2C))]))
        edge(cheeks, down(15.6, 19.6, [(0, light(0)), (1, hex(0x727272))]))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 15, 0.4), (12.6, 15, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(15, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        fill(box(1, 1.4, 16, 6, 1.6), flat(hex(0x4A4A4A)))
        fill(disc(3.1, 3, 0.9), flat(hex(0x151515)))
        fill(disc(14.9, 3, 0.9), flat(hex(0x151515)))
        fill(box(6.2, 0, 5.6, 5, 0.8), across(6.2, 11.8, [(0, hex(0x2A2A2A)), (0.35, hex(0x5E5E5E)), (1, hex(0x262626))]))
        let cover = box(1, 4.4, 16, 12, 1.8)
        fill(cover, down(4.4, 16.4, [(0, hex(0x626262)), (1, hex(0x3C3C3C))]))
        edge(cover, down(4.4, 16.4, [(0, hex(0xA8A8A8)), (1, hex(0x727272))]))
        fill(box(3, 7.2, 12, 6, 3), flat(hex(0x141414)))
        fill(box(5, 9.3, 3.4, 0.6), flat(hex(0x5E5E5E)))
        fill(box(5, 10.6, 3.4, 0.6), flat(hex(0x5E5E5E)))
        fill(disc(12, 10.2, 1.1), flat(hex(0xC9A04E)))
    }

    /// H2D, H2D Pro.
    private func h2d() {
        fill(pair(corners([(0, 4, 0.5), (1.4, 4, 0.5), (2.2, 14, 0), (0, 10, 1)]), width: 18), down(4, 14, [(0, hex(0xA0A09E)), (1, hex(0x5C5C5A))]))
        let cheeks = pair(corners([(0.4, 14.4, 1), (3.6, 14.4, 1), (3.6, 20, 0.8), (0.4, 20, 1)]), width: 18)
        fill(cheeks, flat(hex(0x2B2B2A)))
        edge(cheeks, down(14.4, 20, [(0, hex(0x4A4A49)), (1, hex(0x7A7A78))]))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 14.6, 0.4), (12.6, 14.6, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(14.6, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        let body = box(1.4, 0, 15.2, 14.6, 2.2)
        fill(body, down(0, 14.6, [(0, hex(0x7C7C7C)), (1, hex(0x484848))]))
        edge(body, down(0, 14.6, [(0, hex(0xB6B6B6)), (1, hex(0x747474))]))
        fill(box(3, 1.6, 12, 11.6, 1.2), down(1.6, 13.2, [(0, hex(0x1E1E1E)), (1, hex(0x0E0E0E))]))
        fill(corners([(3, 1.6, 1.2), (9.6, 1.6, 0), (5.6, 13.2, 0), (3, 13.2, 1.2)]), flat(light(0.12)))
        fill(box(11, 5.4, 1.1, 2, 0.3), flat(hex(0xF2F2F0)))
    }

    /// H2C.
    private func h2c() {
        fill(pair(corners([(0, 4, 0.5), (1.4, 4, 0.5), (2.2, 14, 0), (0, 10, 1)]), width: 18), down(4, 14, [(0, hex(0xA0A09E)), (1, hex(0x5C5C5A))]))
        let cheeks = pair(corners([(0.4, 14.4, 1), (3.6, 14.4, 1), (3.6, 20, 0.8), (0.4, 20, 1)]), width: 18)
        fill(cheeks, flat(hex(0x2B2B2A)))
        edge(cheeks, down(14.4, 20, [(0, hex(0x4A4A49)), (1, hex(0x7A7A78))]))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let hotend = corners([(5.4, 14, 0.4), (12.6, 14, 0.4), (12.6, 18.2, 0.6), (11.2, 20.4, 0.4), (6.8, 20.4, 0.4), (5.4, 18.2, 0.6)])
        fill(hotend, flat(hex(0x2E2E2D)))
        edge(hotend, down(14, 20.4, [(0, hex(0x5A5A59)), (1, hex(0x7A7A78))]))
        let plate = corners([(1.4, 0, 1.6), (16.6, 0, 1.6), (16.6, 15.4, 0.6), (14.4, 15.4, 0.4), (13.2, 14, 0.4), (4.8, 14, 0.4), (3.6, 15.4, 0.4), (1.4, 15.4, 0.6)])
        fill(plate, down(0, 15.4, [(0, hex(0x8E8E8E)), (0.3, hex(0x727272)), (1, hex(0x585858))]))
        edge(plate, down(0, 15.4, [(0, hex(0xC0C0C0)), (1, hex(0x7C7C7C))]))
        fill(box(3.6, 2.2, 10.8, 1.3, 0.6), flat(hex(0xF2F2F0)))
    }

    /// H3C, P3C.
    private func tool() {
        fill(pair(corners([(0.8, 15.6, 0.4), (5, 15.6, 0), (6.4, 18, 0.5), (5.6, 19.6, 0.6), (2.4, 20, 0.6), (0.8, 18.6, 1)]), width: 18), down(15.6, 20, [(0, hex(0x2A2A29)), (1, hex(0x4A4A48))]))
        let flank = pair(corners([(0.8, 3, 0.6), (2.8, 0.8, 0.8), (6.4, 0.8, 0.4), (6.4, 16, 0.3), (0.8, 16, 0.4)]), width: 18)
        fill(flank, down(0.8, 16, [(0, hex(0x929292)), (1, hex(0x5A5A5B))]))
        edge(flank, down(0.8, 16, [(0, hex(0xC2C2C2)), (1, hex(0x7C7C7C))]))
        fill(corners([(6.6, 20, 0), (11.4, 20, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        let body = corners([(6, 0, 0.8), (12, 0, 0.8), (12.6, 3, 0.6), (12.6, 16, 0.4), (11.4, 20.4, 0.4), (6.6, 20.4, 0.4), (5.4, 16, 0.4), (5.4, 3, 0.6)])
        fill(body, down(0, 20, [(0, hex(0x3A3A39)), (1, hex(0x262625))]))
        edge(body, down(15, 20.4, [(0, light(0)), (0.3, light(0.3)), (1, light(0.36))]))
        fill(box(7, 3.4, 4, 3.4, 0.9), flat(hex(0xC07B3E)))
        fill(box(7.8, 4.2, 2.4, 1.8, 0.3), flat(hex(0x141414)))
        fill(box(6.6, 9.4, 1.9, 2.6, 0.3), flat(hex(0x7A7A79)))
        fill(box(9.5, 9.4, 1.9, 2.6, 0.3), flat(hex(0x7A7A79)))
        fill(box(7, 14, 4, 0.8), flat(hex(0xCFCFCD)))
    }

    private func unknown() {
        fill(corners([(6, 19, 0), (12, 19, 0), (9.9, 23.8, 0), (8.1, 23.8, 0)]), flat(hex(0xC9A04E)))
        fill(box(2, 14, 14, 5.5, 1.5), flat(hex(0x6E6E6C)))
        fill(box(0, 0, 18, 16, 3.5), down(0, 16, [(0, hex(0xCFCFCC)), (1, hex(0x868683))]))
        fill(disc(9, 8, 4.6), flat(hex(0x1C1C1C)))
        fill(disc(9, 8, 1.4), flat(hex(0xC9A04E)))
    }
}

// MARK: - Shapes and shades

private typealias Stop = (CGFloat, Color)

private protocol Brush {
    var context: GraphicsContext { get }
    /// The thickness of the outlines in the grid: 1 point at every scale.
    var line: CGFloat { get }
}

private extension Brush {
    func fill(_ path: Path, _ shading: GraphicsContext.Shading) { context.fill(path, with: shading) }

    /// An outline drawn inside the shape.
    func edge(_ path: Path, _ shading: GraphicsContext.Shading) {
        var inside = context
        inside.clip(to: path)
        inside.stroke(path, with: shading, lineWidth: 2 * line)
    }

    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat, _ shading: GraphicsContext.Shading, dash: [CGFloat] = []) {
        context.stroke(disc(x, y, r), with: shading, style: StrokeStyle(lineWidth: width, dash: dash))
    }

    /// Degrees: 0 on the right, clockwise.
    func arc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat, _ from: Double, _ to: Double, _ shading: GraphicsContext.Shading) {
        let path = Path { $0.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) }
        context.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: corner, style: .circular)
    }

    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }

    /// A polygon in which each corner has its radius: x, y, radius.
    func corners(_ points: [(CGFloat, CGFloat, CGFloat)]) -> Path {
        Path { p in
            let last = points[points.count - 1], first = points[0]
            p.move(to: CGPoint(x: (last.0 + first.0) / 2, y: (last.1 + first.1) / 2))
            for (i, point) in points.enumerated() {
                let next = points[(i + 1) % points.count], corner = CGPoint(x: point.0, y: point.1)
                if point.2 == 0 { p.addLine(to: corner) } else { p.addArc(tangent1End: corner, tangent2End: CGPoint(x: next.0, y: next.1), radius: point.2) }
            }
            p.closeSubpath()
        }
    }

    /// The shape and its reflection on the other side of the axis.
    func pair(_ path: Path, width: CGFloat = 64) -> Path {
        var both = path
        both.addPath(path, transform: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0))
        return both
    }

    func hex(_ value: UInt32) -> Color { Color(hex: value) }
    func dark(_ opacity: Double) -> Color { .black.opacity(opacity) }
    func light(_ opacity: Double) -> Color { .white.opacity(opacity) }

    func flat(_ color: Color) -> GraphicsContext.Shading { .color(color) }
    func down(_ y0: CGFloat, _ y1: CGFloat, _ stops: [Stop]) -> GraphicsContext.Shading { slope(0, y0, 0, y1, stops) }
    func across(_ x0: CGFloat, _ x1: CGFloat, _ stops: [Stop]) -> GraphicsContext.Shading { slope(x0, 0, x1, 0, stops) }
    func slope(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ stops: [Stop]) -> GraphicsContext.Shading { gradient(CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y1), stops) }
    func gradient(_ from: CGPoint, _ to: CGPoint, _ stops: [Stop]) -> GraphicsContext.Shading { .linearGradient(colors(stops), startPoint: from, endPoint: to) }
    func radial(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ stops: [Stop]) -> GraphicsContext.Shading { .radialGradient(colors(stops), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r) }
    private func colors(_ stops: [Stop]) -> Gradient { Gradient(stops: stops.map { Gradient.Stop(color: $0.1, location: $0.0) }) }
}
