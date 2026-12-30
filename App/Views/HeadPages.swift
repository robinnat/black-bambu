import BlackBambuCore
import SwiftUI

// The toolheads that change by themselves, in the Filament page (docs/DESIGN.md). Written from the documentation.

/// The rack of an H2C: its six places, in reading order.
struct RackView: View {
    let places: [RackPlace]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(places.enumerated()), id: \.offset) { i, place in
                RackTile(place: place).offset(x: CGFloat(i % 2) * 165.5, y: CGFloat(i / 2) * 102)
            }
        }
    }
}

/// A place of the rack: its number, its toolhead, and what is screwed on it. A value the printer does not give is not written.
private struct RackTile: View {
    let place: RackPlace

    var body: some View {
        let isMounted = place.content == .mounted
        ZStack(alignment: .topLeading) {
            Text(verbatim: String(place.number)).style(.number)
                .frame(minWidth: 17, minHeight: 17, maxHeight: 17)
                .background { Circle().fill(Theme.raised) }
                .offset(x: 6, y: 6)
            RackHead(content: place.content, filament: place.lastFilament.flatMap(FilamentPaint.init)).offset(x: 27, y: 11)
            VStack(alignment: .leading, spacing: 0) {
                if place.content == .empty {
                    Text("Vide").style(.body).foregroundStyle(Theme.secondary)
                } else {
                    if let diameter = place.tip.diameter { Text(verbatim: Texts.millimeters(diameter)).style(.value).lineLimit(1) }
                    Group {
                        if let material = place.tip.material { Text(verbatim: Texts.nozzleMaterial(material)).lineLimit(2) }
                        if place.tip.isHighFlow { Text("Haut débit").lineLimit(1) }
                    }
                    .style(.smallRegular).foregroundStyle(Theme.secondary)
                    if isMounted { Text("Montée").style(.small).lineLimit(1) }
                }
            }
            .minimumScaleFactor(0.85)
            .frame(width: 96, height: 96, alignment: .leading)
            .offset(x: 58)
        }
        .frame(width: 157.5, height: 96, alignment: .topLeading)
        .background { RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).fill(Theme.background) }
        .overlay {
            if isMounted { RoundedRectangle(cornerRadius: Theme.cardCorner + 0.75, style: .continuous).inset(by: -0.75).stroke(Theme.text, lineWidth: 1.5) }
        }
        .contentShape(Rectangle())
        .help(Text(verbatim: last ?? ""))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(isMounted ? .isSelected : [])
    }

    /// "Last filament: white". Its material is not said: the printer only sends its code.
    private var last: String? {
        guard place.content != .empty else { return nil }
        return place.lastFilament.flatMap { Texts.color($0.colorHex, isTransparent: $0.isTransparent) }.map { String(localized: "Dernier filament : \($0.lowercased())") }
    }

    private var spoken: String {
        let number = String(place.number)
        guard place.content != .empty else { return Texts.list(number, String(localized: "Vide")) }
        return Texts.list(number, place.tip.diameter.map(Texts.millimeters), place.tip.material.map(Texts.nozzleMaterial), place.tip.isHighFlow ? String(localized: "Haut débit") : nil,
                          place.content == .mounted ? String(localized: "Montée") : nil, last)
    }
}

/// A stored toolhead, 26 x 74. Mounted or missing, only its shape is left.
private struct RackHead: View {
    let content: RackPlace.Content
    /// A bit of the last filament sticks out at the top. Nil: the printer has no colour to give.
    let filament: FilamentPaint?

    var body: some View {
        Canvas { context, _ in
            guard content == .head else {
                let shape = Path { p in
                    p.addLines([(4.5, 10.5), (21.5, 10.5), (21.5, 26), (16.8, 26), (16.8, 46.5), (22, 46.5), (22, 61.5), (15.5, 73), (10.5, 73), (4, 61.5), (4, 46.5), (9.2, 46.5), (9.2, 26), (4.5, 26)]
                        .map { CGPoint(x: $0.0, y: $0.1) })
                    p.closeSubpath()
                }
                return context.stroke(shape, with: .color(content == .mounted ? Theme.disabled : Theme.wire), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round, dash: [3.6, 3]))
            }
            func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat = 0) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: corner, style: .circular)
            }
            func shade(_ stops: [(UInt32, CGFloat)], from start: CGPoint, to end: CGPoint) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: stops.map { .init(color: Color(hex: $0.0), location: $0.1) }), startPoint: start, endPoint: end)
            }
            func across(_ stops: [(UInt32, CGFloat)], _ x: CGFloat, _ width: CGFloat) -> GraphicsContext.Shading { shade(stops, from: CGPoint(x: x, y: 0), to: CGPoint(x: x + width, y: 0)) }
            let tube: [(UInt32, CGFloat)] = [(0x1C1C1B, 0), (0x6A6A68, 0.34), (0x1E1E1D, 1)], fin: [(UInt32, CGFloat)] = [(0x6E6E6D, 0), (0xBDBDBB, 0.34), (0x626261, 1)]

            if let filament {
                if filament.needsOutline { context.fill(box(10, 0, 6, 12), with: .color(Theme.disabled)) }
                context.fill(box(11, 0, 4, 12), with: .color(filament.color))
            }
            let tip = Path { p in
                p.addLines([CGPoint(x: 5, y: 61.5), CGPoint(x: 21, y: 61.5), CGPoint(x: 15.5, y: 72.6)])
                p.addQuadCurve(to: CGPoint(x: 14.6, y: 73.2), control: CGPoint(x: 15.2, y: 73.2))
                p.addLine(to: CGPoint(x: 11.4, y: 73.2))
                p.addQuadCurve(to: CGPoint(x: 10.5, y: 72.6), control: CGPoint(x: 10.8, y: 73.2))
                p.closeSubpath()
            }
            context.fill(tip, with: shade([(0xD8B061, 0), (0xA17B36, 1)], from: CGPoint(x: 0, y: 61.5), to: CGPoint(x: 0, y: 73.2)))
            let light = Path { p in
                p.addLines([CGPoint(x: 8.3, y: 61.5), CGPoint(x: 12.3, y: 61.5), CGPoint(x: 11.7, y: 73.2), CGPoint(x: 11.4, y: 73.2), CGPoint(x: 10.5, y: 72.6)])
                p.closeSubpath()
            }
            context.fill(light, with: .color(.white.opacity(0.2)))
            context.fill(box(9.2, 24, 7.6, 24), with: across(tube, 9.2, 7.6))
            context.fill(box(8, 10, 10, 16, 1.5), with: across(tube, 8, 10))
            for y in [10, 14.2, 18.4, 22.6] { context.fill(box(4, y, 18, 2.9, 1), with: across(fin, 4, 18)) }
            context.fill(box(3.5, 46, 19, 16, 2.5), with: shade([(0x474746, 0), (0x373736, 0.4), (0x232322, 1)], from: CGPoint(x: 0, y: 46), to: CGPoint(x: 0, y: 62)))
            context.stroke(box(4, 46.5, 18, 15, 2), with: .color(Color(hex: 0x8A8A88)), lineWidth: 1)
            context.fill(box(8, 51.5, 6, 2, 1), with: .color(Color(hex: 0xD2D2D0)))
        }
        .frame(width: 26, height: 74)
        .accessibilityHidden(true)
    }
}

/// A tool holder of an H3C or a P3C, 120 high: its number, its spool, its toolhead and its temperature.
struct ToolColumn: View {
    let tool: ToolHolder
    let machine: Machine?
    let width: CGFloat
    /// Its external spool is to be linked.
    let asks: Bool
    let isWorking: Bool
    /// What VoiceOver says about its spool.
    let spool: String?

    /// There is filament in its toolhead. Nil: the printer does not say.
    static func isLoaded(_ tool: ToolHolder) -> Bool? { tool.hasFilament ?? (tool.source == nil ? nil : true) }

    private var isAbsent: Bool { tool.isPresent == false }
    private var isTaken: Bool { tool.isTaken == true }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous), isLoaded = Self.isLoaded(tool)
        ZStack(alignment: .top) {
            Text(verbatim: String(tool.number)).style(.number).foregroundStyle(isAbsent ? Theme.disabled : isTaken ? Theme.text : Theme.secondary).padding(.top, 4)
            if !isAbsent {
                if isLoaded == false {
                    Circle().inset(by: 0.6).stroke(Theme.disabled, style: StrokeStyle(lineWidth: 1.2, dash: [3.3, 2.64])).frame(width: 22, height: 22).padding(.top, 22)
                } else {
                    SpoolRing(content: ring, size: 22).padding(.top, 22)
                    Text(verbatim: tool.spool.material ?? "-").style(.number).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 1).padding(.top, 46)
                }
                if tool.isPresent == true { SmallPrintHead(machine: machine).padding(.top, 69) }
                Text(verbatim: tool.temperature.current.map { "\(Int($0.rounded()))°" } ?? "-").style(.numberRegular)
                    .foregroundStyle(tool.temperature.color(isResting: !isTaken)).lineLimit(1).padding(.top, 99)
            }
        }
        .frame(width: width, height: 120, alignment: .top)
        .background {
            if isAbsent { shape.inset(by: 0.7).stroke(Theme.wire, style: StrokeStyle(lineWidth: 1.4, dash: [4, 3.5])) } else { shape.fill(Theme.background) }
        }
        .overlay(alignment: .topTrailing) { if asks { Circle().fill(Theme.text).frame(width: 5, height: 5).padding(4) } }
        .overlay {
            if isTaken { RoundedRectangle(cornerRadius: 7.75, style: .continuous).inset(by: -0.75).stroke(Theme.text, lineWidth: 1.5) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(isTaken ? .isSelected : [])
    }

    /// The colour of the spool only: what is left on it is in the tile of the AMS.
    private var ring: SpoolRing.Content { FilamentPaint(tool.spool).map { .spool($0, remaining: nil) } ?? .unknown }

    /// "Tool holder 3, 150 / 150 °C, 0.4 mm, PLA". A value the printer does not give is left out.
    var help: String {
        let (current, rest) = Texts.temperature(tool.temperature)
        return named(rest.isEmpty ? nil : "\(current) \(rest)")
    }

    private var spoken: String {
        Texts.list(named(tool.temperature.current == nil ? nil : Texts.spoken(tool.temperature)), isWorking ? String(localized: "travaille") : nil, spool)
    }

    private func named(_ temperature: String?) -> String {
        guard !isAbsent else { return Texts.list(Texts.toolHolder(tool.number), String(localized: "absent")) }
        return Texts.list(Texts.toolHolder(tool.number), temperature, tool.tip.diameter.map(Texts.millimeters), Self.isLoaded(tool) == true ? tool.spool.material : nil)
    }
}
