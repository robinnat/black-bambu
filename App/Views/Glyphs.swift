import BlackBambuCore
import SwiftUI

/// The label of the slot, the filament and the toolhead: 24 x 58, or 32 for a longer name.
struct FilamentGlyph: View {
    /// "1", "Ext", "HT-A", or nothing if we do not know where the filament comes from.
    let label: String?
    let paint: FilamentPaint?
    /// No filament left: label and filament dashed.
    var isEmpty = false
    /// On a machine with two nozzles, the working spool.
    var isOutlined = false
    /// Its toolhead. Nil: unknown model, the neutral toolhead.
    var machine: Machine?

    var body: some View {
        let dashed = isEmpty || paint == nil
        let width: CGFloat = (label?.count ?? 0) > 3 ? 32 : 24, middle = width / 2
        ZStack(alignment: .top) {
            Path { p in
                p.move(to: CGPoint(x: middle, y: 22))
                p.addLine(to: CGPoint(x: middle, y: 36))
            }
            .stroke(dashed ? Theme.disabled : paint!.color, style: dashed ? StrokeStyle(lineWidth: 1.8, dash: [3, 3]) : StrokeStyle(lineWidth: 2.6))
            .background {
                if !dashed, paint!.needsOutline { Rectangle().fill(Theme.disabled).frame(width: 4.6, height: 13).position(x: middle, y: 28.5) }
            }
            SmallPrintHead(machine: machine).offset(y: 34.4)
            SpoolTag(label: label, paint: paint, isDashed: dashed, isOutlined: isOutlined).frame(width: width)
        }
        .frame(width: width, height: 58, alignment: .top)
        .accessibilityHidden(true)
    }
}

/// The name of a slot on the colour of its spool, 22 high.
struct SpoolTag: View {
    let label: String?
    let paint: FilamentPaint?
    var isDashed = false
    var isOutlined = false

    private static let dash = StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3.2, 3.4])

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            if isDashed {
                shape.inset(by: 0.7).stroke(Theme.disabled, style: Self.dash)
            } else if let paint {
                shape.fill(paint.color)
                if paint.needsOutline { shape.strokeBorder(Theme.disabled, lineWidth: 1) }
            }
            if let label {
                Text(label).style(label.count > 1 ? .numberExt : .number).foregroundStyle(isDashed ? Theme.secondary : paint?.ink ?? Theme.text)
            }
        }
        .frame(height: 22)
        .overlay {
            if isOutlined { RoundedRectangle(cornerRadius: 7.5, style: .continuous).inset(by: -2.75).stroke(Theme.text, lineWidth: 1.5) }
        }
    }
}

/// The name of a place in a line of text, on the colour of its spool: 15 high.
struct PlaceTag: View, Equatable {
    let label: String
    let paint: FilamentPaint?

    init(_ state: PlaceState, in panel: PanelState) {
        (label, paint) = (panel.shortName(of: state.place), FilamentPaint(hex: state.kind.colorHex, isTransparent: state.kind.isTransparent))
    }

    nonisolated static func == (a: PlaceTag, b: PlaceTag) -> Bool { a.label == b.label && a.paint == b.paint }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Text(verbatim: label).style(.numberExt).lineLimit(1).fixedSize()
            .foregroundStyle(paint?.ink ?? Theme.text)
            .padding(.horizontal, 4.5)
            .frame(minWidth: 20, minHeight: 15, maxHeight: 15)
            .background {
                shape.fill(paint?.color ?? Theme.off)
                if paint?.needsOutline == true { shape.strokeBorder(Theme.disabled, lineWidth: 1) }
            }
    }
}

/// A spool seen from the side: ring of 50, hole of 19, in the given colour.
struct SpoolRing: View {
    enum Content: Equatable { case empty, unknown, spool(FilamentPaint?, remaining: Int?) }
    let content: Content
    var size: CGFloat = 50

    var body: some View {
        Canvas { context, _ in
            if size != 50 { context.scaleBy(x: size / 50, y: size / 50) }
            let c = CGPoint(x: 25, y: 25)
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
            switch content {
            case .empty:
                context.stroke(circle(24), with: .color(Theme.disabled), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3.54]))
                var slash = Path()
                slash.move(to: CGPoint(x: c.x + 3.4, y: c.y - 6.8))
                slash.addLine(to: CGPoint(x: c.x - 3.4, y: c.y + 6.8))
                context.stroke(slash, with: .color(Theme.disabled), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            case .unknown:
                context.stroke(circle(24), with: .color(Theme.wire), lineWidth: 1.5)
                context.stroke(circle(9.5), with: .color(Theme.wire), lineWidth: 1.5)
            case .spool(let paint, let remaining):
                let color = paint?.color ?? Theme.off
                let middle: CGFloat = (25 + 9.5) / 2, thickness: CGFloat = 25 - 9.5
                if let remaining, remaining < 100 {
                    context.stroke(circle(middle), with: .color(Theme.raised), lineWidth: thickness)
                    var arc = Path()
                    arc.addArc(center: c, radius: middle, startAngle: .degrees(-90), endAngle: .degrees(-90 + 3.6 * Double(remaining)), clockwise: false)
                    context.stroke(arc, with: .color(color), lineWidth: thickness)
                } else {
                    context.stroke(circle(middle), with: .color(color), lineWidth: thickness)
                    context.fill(Path(CGRect(x: c.x - 0.75, y: c.y - 25, width: 1.5, height: thickness)), with: .color(.black.opacity(0.22)))
                }
                context.stroke(circle(24.5), with: .color(.white.opacity(0.22)), lineWidth: 1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A small spool in a line of text or a list.
struct SpoolDot: View {
    let kind: SpoolKind
    let size: CGFloat

    var body: some View {
        let paint = FilamentPaint(hex: kind.colorHex, isTransparent: kind.isTransparent)
        let hole = (size * 0.4).rounded()
        ZStack {
            Circle().inset(by: (size - hole) / 4).stroke(paint?.color ?? Theme.off, lineWidth: (size - hole) / 2)
            Circle().strokeBorder(paint.rim, lineWidth: 1)
            if paint?.needsOutline == true { Circle().strokeBorder(Theme.disabled, lineWidth: 1).frame(width: hole + 1, height: hole + 1) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The colours of a print, in order: 4 at most, each covers the previous one a little.
struct ColorDots: View {
    private let paints: [FilamentPaint]

    init(_ materials: [JobRecord.Material]) {
        var seen: Set<String> = []
        paints = Array(materials.compactMap { m in
            FilamentPaint(hex: m.colorHex, isTransparent: m.isTransparent == true).flatMap { seen.insert("\(m.colorHex ?? "") \(m.isTransparent == true)").inserted ? $0 : nil }
        }.prefix(4))
    }

    var isEmpty: Bool { paints.isEmpty }

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(Array(paints.enumerated()), id: \.offset) { i, paint in
                Circle()
                    .fill(paint.color)
                    .overlay { Circle().strokeBorder(paint.rim, lineWidth: 1) }
                    .frame(width: 9, height: 9)
                    .background { if i > 0 { Circle().fill(Theme.card).frame(width: 12, height: 12) } }
                    .offset(x: CGFloat(i) * 6)
            }
        }
        .frame(width: 9 + 6 * CGFloat(max(0, paints.count - 1)), height: 9, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// A capsule on the home screen: the colour of a slot, a grey outline if it is empty.
struct SpoolCapsule: View {
    let isEmpty: Bool
    let paint: FilamentPaint?

    var body: some View {
        Capsule()
            .fill(isEmpty ? .clear : paint?.color ?? Theme.off)
            .overlay { Capsule().strokeBorder(isEmpty ? Theme.disabled : paint.rim, lineWidth: 1) }
            .frame(width: 11, height: 27)
            .accessibilityHidden(true)
    }
}

/// The external spool in large, at three quarters: 136 x 150. Drawn by us.
struct BigSpool: View {
    let paint: FilamentPaint?

    var body: some View {
        Canvas { context, _ in
            let back = CGPoint(x: 41.75, y: 75), front = CGPoint(x: 88, y: 75)
            let flange = CGSize(width: 31.3, height: 66.3), coil = CGSize(width: 26.2, height: 56.2)
            func ellipse(_ c: CGPoint, _ r: CGSize) -> Path { Path(ellipseIn: CGRect(x: c.x - r.width, y: c.y - r.height, width: 2 * r.width, height: 2 * r.height)) }
            /// A point of the front flange, as a fraction of its radius.
            func point(_ degrees: Double, _ r: CGFloat) -> CGPoint {
                CGPoint(x: front.x + flange.width * r * cos(degrees * .pi / 180), y: front.y - flange.height * r * sin(degrees * .pi / 180))
            }
            /// The left half of a turn.
            func turn(_ x: CGFloat) -> Path {
                var p = Path()
                p.addArc(center: .zero, radius: 1, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                return p.applying(CGAffineTransform(translationX: x, y: back.y).scaledBy(x: coil.width, y: coil.height))
            }

            context.fill(ellipse(back, flange), with: .color(Color(hex: 0x4B4B49)))
            context.stroke(ellipse(back, CGSize(width: flange.width - 0.5, height: flange.height - 0.5)), with: .color(Color(hex: 0x6E6E6C)), lineWidth: 1)

            let color = paint?.color ?? Theme.off
            var body = turn(back.x)
            body.addLine(to: CGPoint(x: front.x, y: back.y - coil.height))
            body.addLine(to: CGPoint(x: front.x, y: back.y + coil.height))
            body.closeSubpath()
            context.fill(body, with: .color(color))
            // The filament catches the light from above, like the rest.
            context.fill(body, with: .linearGradient(
                Gradient(stops: [.init(color: .white.opacity(0.24), location: 0), .init(color: .white.opacity(0.03), location: 0.32),
                                 .init(color: .black.opacity(0), location: 0.5), .init(color: .black.opacity(0.28), location: 1)]),
                startPoint: CGPoint(x: 0, y: back.y - coil.height), endPoint: CGPoint(x: 0, y: back.y + coil.height)))
            let groove: Color = (paint?.brightness ?? 74) < 70 ? .white.opacity(0.24) : .black.opacity(0.24)
            for i in 0..<8 { context.stroke(turn(back.x + 2 + 5.5 * CGFloat(i)), with: .color(groove), lineWidth: 1) }

            context.fill(ellipse(front, flange), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x9A9A98), Color(hex: 0x5C5C5A)]),
                startPoint: CGPoint(x: 0, y: front.y - flange.height), endPoint: CGPoint(x: 0, y: front.y + flange.height)))
            for center in [33.0, 153, 273] {
                var hole = Path()
                hole.addLines((0...24).map { point(center - 39 + 78 * Double($0) / 24, 0.78) } + (0...24).map { point(center + 39 - 78 * Double($0) / 24, 0.45) })
                hole.closeSubpath()
                context.fill(hole, with: .color(Color(hex: 0x0E0E0E)))
                context.fill(hole, with: .color(color))
                context.fill(hole, with: .color(.black.opacity(0.18)))
                context.stroke(hole, with: .color(.black.opacity(0.25)), lineWidth: 0.6)
            }
            context.fill(ellipse(front, CGSize(width: 7.8, height: 17.4)), with: .color(Color(hex: 0x1C1C1C)))
            context.stroke(ellipse(front, CGSize(width: flange.width - 0.5, height: flange.height - 0.5)), with: .color(Color(hex: 0xB4B4B2)), lineWidth: 1)
        }
        .frame(width: 136, height: 150)
        .accessibilityHidden(true)
    }
}
