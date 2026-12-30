import BlackBambuCore
import SwiftUI

/// The card of the Filament page with an AMS, or with two nozzles: four spools at a time, their filaments, and the toolhead (docs/DESIGN.md).
/// One more entry at the end: the rack of an H2C, or the tool holders of an H3C and a P3C (docs/DESIGN.md).
struct SlotsPage: View {
    let state: PanelState
    let height: CGFloat
    /// The entry chosen by hand: a group of spools, or the one after. Nil: the one of the working spool.
    @State var picked: Int?
    var onPlace: (PlaceState) -> Void = { _ in }

    private static let center = Theme.width / 2
    private static let scale: CGFloat = 0.75
    /// The filament enters the ring of the toolhead and disappears behind it.
    static let inlet: CGFloat = 3
    /// The only external spool of a machine with one nozzle, on the right of the toolhead.
    private static let externalX: CGFloat = 312

    /// The heights, from top to bottom.
    private struct Rows {
        let line, tiles, rail, externalRail, head, tag: CGFloat
        /// "External spool", under its tile.
        let caption: CGFloat

        init(isTall: Bool, isDouble: Bool, hasPicker: Bool) {
            (line, tiles) = hasPicker ? (80, 102) : (57, 82)
            externalRail = isTall ? 277 : hasPicker ? 252 : 242
            caption = !isTall && hasPicker ? 124 : 128
            if isDouble {
                (rail, head, tag) = isTall ? (252, 334, 282) : (240, 296, 254)
            } else {
                (rail, head, tag) = isTall ? (245, 322, 288) : hasPicker ? (234, 272, 248) : (225, 266, 248)
            }
        }
    }

    /// A filament, from the tile to an entry of the toolhead.
    private struct Route { let x: CGFloat, rail: CGFloat, side: NozzleSide? }

    private var isDouble: Bool { state.hasTwoNozzles }
    /// On the right of the toolhead. Those of a machine with two nozzles have their group, those of the tool holders are not drawn.
    private var external: ExternalSpool? { isDouble ? nil : state.externalSpools.first { !$0.isOnToolHolder } }

    /// What comes after the spools in the picker.
    private enum Extra { case rack, tools }
    private var extra: Extra? { !state.rack.isEmpty ? .rack : !state.tools.isEmpty ? .tools : nil }

    var body: some View {
        let groups = state.spoolGroups, loaded = state.loaded, count = groups.count + (extra == nil ? 0 : 1)
        let active = loaded.first(where: \.isActive) ?? loaded.first
        let home = extra == .tools && state.isToolSpoolActive ? groups.count : active.flatMap { spool in groups.firstIndex { $0.contains(spool.source) } } ?? 0
        let shown = min(picked ?? home, count - 1), rows = Rows(isTall: height > 500, isDouble: isDouble, hasPicker: count > 1)
        ZStack(alignment: .topLeading) {
            if count > 1 { picker(groups, shown).placed(x: 22, y: 55, width: 323, height: 20, alignment: .leading) }
            if shown < groups.count {
                spools(groups[shown], of: groups, rows, loaded)
            } else if extra == .rack {
                line(Texts.list(String(localized: "Râtelier"), Texts.nozzles([.right])), rows)
                RackView(places: state.rack).placed(x: 26, y: rows.tiles)
            } else {
                line(String(localized: "Porte-outils"), rows)
                tools(rows)
            }
        }
    }

    @ViewBuilder private func spools(_ group: SpoolGroup, of groups: [SpoolGroup], _ rows: Rows, _ loaded: [PanelState.Loaded]) -> some View {
        let xs = centers(count: group.name == nil ? state.externalSpools.count : group.places.count)
        let elsewhere = loaded.filter { !group.contains($0.source) && ($0.source != .external || external == nil) }
        ModuleLine(group: group).placed(x: 26, y: rows.line, width: 321, height: 16)
        wires(group, xs, rows, loaded, elsewhere)
        tiles(group, xs, y: rows.tiles)
        if let external {
            button(SpoolTile(label: SlotName.external(nil), content: .init(external.spool), material: external.spool.material ?? "-", isActive: state.activeExternalSide == external.side), external.place)
                .placed(x: Self.externalX - 37, y: rows.head)
            Text("Bobine externe").style(.smallRegular).foregroundStyle(Theme.secondary).fixedSize()
                .placed(x: Self.externalX - 50, y: rows.head + rows.caption, width: 100, alignment: .top)
        }
        ForEach(elsewhere, id: \.side) { spool in
            tag(spool, y: rows.tag) {
                if let i = groups.firstIndex(where: { $0.contains(spool.source) }) { picked = i } else if extra == .tools, state.isToolSpoolActive { picked = groups.count }
            }
        }
        head(rows)
        nozzles(y: rows.head + (isDouble ? 21 : 61))
    }

    private func head(_ rows: Rows) -> some View {
        PrintHead(scale: Self.scale, machine: state.machine, nozzles: isDouble ? 2 : 1, inlets: isDouble ? 2 : 1).placed(x: Self.center - PrintHead.grid.width * Self.scale / 2, y: rows.head)
    }

    /// The grey line under the picker, when it is not a module.
    private func line(_ text: String, _ rows: Rows) -> some View {
        Text(verbatim: text).style(.smallRegular).foregroundStyle(Theme.secondary).lineLimit(1).placed(x: 26, y: rows.line, width: 321, height: 16, alignment: .leading)
    }

    private func centers(count: Int) -> [CGFloat] { (0..<count).map { Self.center + (CGFloat($0) - CGFloat(count - 1) / 2) * 83 } }

    // MARK: Picker

    private struct Entry {
        let name, spoken: String
        /// A place to link.
        let asks: Bool
    }

    private func entries(_ groups: [SpoolGroup]) -> [Entry] {
        let all = groups.map { Entry(name: $0.name ?? SlotName.external(nil), spoken: $0.name.map { [kind = $0.kind] in "\(SlotName.kind(kind)) \($0)" } ?? String(localized: "Bobines externes"), asks: asks($0)) }
        return switch extra {
        case .rack: all + [Entry(name: String(localized: "Râtelier"), spoken: String(localized: "Râtelier"), asks: false)]
        case .tools: all + [Entry(name: String(localized: "Outils"), spoken: String(localized: "Porte-outils"), asks: state.tools.contains(where: asks))]
        case nil: all
        }
    }

    /// With a rack behind four AMS and eight AMS HT, the entries tighten a little.
    private func picker(_ groups: [SpoolGroup], _ shown: Int) -> some View {
        let entries = entries(groups)
        return ViewThatFits(in: .horizontal) {
            picker(entries, shown, margin: 9, least: 28)
            picker(entries, shown, margin: 7, least: 24)
        }
    }

    private func picker(_ entries: [Entry], _ shown: Int, margin: CGFloat, least: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(entries.enumerated()), id: \.offset) { i, entry in
                Button { picked = i } label: {
                    Text(verbatim: entry.name)
                        .style(.small)
                        .foregroundStyle(i == shown ? Theme.text : Theme.secondary)
                        .padding(.horizontal, margin)
                        .frame(minWidth: least, minHeight: 20)
                        .background { if i == shown { Capsule().fill(Theme.raised) } }
                        // A place to link in a group that is not on screen. It takes no room.
                        .overlay(alignment: .topTrailing) { if i != shown, entry.asks { Circle().fill(Theme.text).frame(width: 5, height: 5).padding(2) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(Text(verbatim: Texts.list(entry.spoken, i != shown && entry.asks ? String(localized: "bobine non enregistrée") : nil)))
                .accessibilityAddTraits(i == shown ? .isSelected : [])
            }
        }
        .fixedSize()
    }

    private func asks(_ group: SpoolGroup) -> Bool { places(group).contains { state.state(of: $0)?.asks == true } }

    private func places(_ group: SpoolGroup) -> [SpoolPlace] {
        group.name == nil ? state.externalSpools.map(\.place) : group.places.map { SpoolPlace(unit: $0.unit.id, slot: $0.slot.id) }
    }

    // MARK: Tiles

    @ViewBuilder private func tiles(_ group: SpoolGroup, _ xs: [CGFloat], y: CGFloat) -> some View {
        if group.name == nil {
            ForEach(Array(sideSpools.enumerated()), id: \.offset) { i, one in
                button(SpoolTile(label: SlotName.external(one.side), content: .init(one.spool.spool), material: one.spool.spool.material ?? "-",
                                 isActive: state.loaded.contains { $0.isActive && $0.source == .external && $0.side == one.side }), one.spool.place)
                    .placed(x: xs[i] - 37, y: y)
            }
        } else {
            let notes = group.places.map(SpoolTile.Note.init), places = places(group)
            // The air of a place and the weight of its spool: four lines, in the same tile.
            let isTight = notes.contains { $0 != nil } && places.contains { state.state(of: $0).flatMap { SpoolTile.Line($0, in: state) } != nil }
            ForEach(Array(group.places.enumerated()), id: \.offset) { i, place in
                let slot = place.slot, isEmpty = slot.isEmpty == true
                button(SpoolTile(label: group.isHT ? SlotName.short(place.source, in: state.units) : String(slot.id + 1),
                                 content: isEmpty ? .empty : .init(slot.spool), material: isEmpty ? nil : slot.spool.material ?? "-",
                                 isActive: state.loaded.contains { $0.isActive && $0.source == place.source },
                                 note: notes[i], nozzle: group.isHT ? Texts.nozzles(place.unit.nozzles) : nil, isTight: isTight), places[i])
                    .placed(x: xs[i] - 37, y: y)
            }
        }
    }

    /// The whole tile opens the page of its spool, or asks which one it is. Nothing to say about it: it is not a button.
    @ViewBuilder private func button(_ tile: SpoolTile, _ place: SpoolPlace) -> some View {
        if let known = state.state(of: place), let line = SpoolTile.Line(known, in: state) {
            Button { onPlace(known) } label: { tile.with(line).contentShape(Rectangle()) }
                .buttonStyle(QuietButtonStyle())
                .help(Text(verbatim: line.help))
        } else {
            tile
        }
    }

    /// The external spools of two nozzles: the left one on the left.
    private var sideSpools: [(side: NozzleSide, spool: ExternalSpool)] {
        state.externalSpools.map { ($0.side == .left ? .left : .right, $0) }.sorted { $0.0 == .left && $1.0 == .right }
    }

    /// A loaded spool that is not in the group on screen: the active spool always stays visible. A click opens its group.
    private func tag(_ spool: PanelState.Loaded, y: CGFloat, action: @escaping () -> Void) -> some View {
        let isRight = spool.side == .right
        let label = state.shortName(of: spool.source, spool.side), paint = FilamentPaint(spool.spool)
        let name = Text(verbatim: spool.spool.material ?? "-").style(.smallRegular).foregroundStyle(Theme.secondary).lineLimit(1)
        return Button(action: action) {
            HStack(spacing: 9) {
                if !isRight { name }
                Text(verbatim: label).style(label.count > 1 ? .numberExt : .number).lineLimit(1).fixedSize().padding(.horizontal, 5).frame(minWidth: 24, minHeight: 22).hidden()
                    .overlay { SpoolTag(label: label, paint: paint, isDashed: paint == nil, isOutlined: spool.isActive) }
                if isRight { name }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel(Text(verbatim: Texts.list(label, spool.spool.material, spool.side.map { Texts.nozzles([$0]) } ?? nil)))
        .accessibilityAddTraits(spool.isActive ? .isSelected : [])
        .placed(x: isRight ? 233 : 26, y: y, width: isRight ? 114 : 116, height: 22, alignment: isRight ? .leading : .trailing)
    }

    // MARK: Tool holders

    /// Only the external spool of a tool holder is linked here: an AMS spool is linked in its tile.
    private func asks(_ tool: ToolHolder) -> Bool { tool.source == .external && state.state(of: tool.externalPlace)?.asks == true }

    /// A single row, without grey filaments: each tool holder has its own toolhead, there is no shared filament.
    @ViewBuilder private func tools(_ rows: Rows) -> some View {
        let tools = state.tools, gap: CGFloat = 3, width = (323 - gap * CGFloat(tools.count - 1)) / CGFloat(tools.count)
        let x: (Int) -> CGFloat = { 26 + CGFloat($0) * (width + gap) }
        let taken = state.takenTool
        if let taken, let i = tools.firstIndex(of: taken), ToolColumn.isLoaded(taken) == true {
            let route = Route(x: x(i) + width / 2, rail: rows.rail, side: nil)
            ThreadView(path: path([route], from: rows.tiles + 120, to: rows.head + Self.inlet), paint: FilamentPaint(taken.spool), width: 3, unknown: Theme.text)
        }
        ForEach(Array(tools.enumerated()), id: \.offset) { i, tool in
            let known = tool.place.flatMap(state.state(of:)), line = known.flatMap { SpoolTile.Line($0, in: state) }
            let column = ToolColumn(tool: tool, machine: state.machine, width: width, asks: asks(tool), isWorking: tool.isTaken == true && state.report.phase.isWorking, spool: line?.spoken)
            Group {
                if let known, line != nil {
                    Button { onPlace(known) } label: { column.contentShape(Rectangle()) }.buttonStyle(QuietButtonStyle())
                } else {
                    column
                }
            }
            .help(Text(verbatim: column.help))
            .placed(x: x(i), y: rows.tiles)
        }
        head(rows)
        nozzles(y: rows.head + 61, temperature: taken?.temperature ?? Temperature(current: nil, target: nil))
        if let taken, ToolColumn.isLoaded(taken) == true { feed(taken).placed(x: 220, y: rows.head + 61, width: 127, alignment: .topTrailing) }
    }

    /// Facing the taken tool holder, what feeds it: the place, the material, and what the app knows about this spool.
    @ViewBuilder private func feed(_ tool: ToolHolder) -> some View {
        let known = tool.place.flatMap(state.state(of:)), line = known.flatMap { SpoolTile.Line($0, in: state) }
        let place = tool.source == .external ? String(localized: "Bobine externe") : tool.place.map(state.longName(of:)) ?? "-"
        let text = VStack(alignment: .trailing, spacing: 0) {
            Text(verbatim: place).style(.body).foregroundStyle(Theme.secondary).frame(height: 18)
            Text(verbatim: tool.spool.material ?? "-").style(.value).frame(height: 20, alignment: .top)
            if let line {
                Text(verbatim: line.text).style(line.isAction ? .small : .smallRegular).foregroundStyle(line.isAction ? Theme.text : line.isShort ? Theme.amber : Theme.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(place, tool.spool.material, line?.spoken)))
        if let known, let line {
            Button { onPlace(known) } label: { text.contentShape(Rectangle()) }.buttonStyle(QuietButtonStyle()).help(Text(verbatim: line.help))
        } else {
            text
        }
    }

    // MARK: Filaments

    private func inletX(_ side: NozzleSide?) -> CGFloat {
        switch side {
        case .left: Self.center - 13 * Self.scale
        case .right: Self.center + 13 * Self.scale
        case nil: Self.center
        }
    }

    @ViewBuilder private func wires(_ group: SpoolGroup, _ xs: [CGFloat], _ rows: Rows, _ loaded: [PanelState.Loaded], _ elsewhere: [PanelState.Loaded]) -> some View {
        let end = rows.head + Self.inlet, start = rows.tiles + 120
        // AMS HT units that do not all feed the same nozzle: a shared line for each, at two heights.
        let isMixed = isDouble && group.name != nil && group.nozzles.isEmpty && group.places.contains { !$0.unit.nozzles.isEmpty }
        let rail: (NozzleSide?) -> CGFloat = { rows.rail + (isMixed ? ($0 == .left ? -5 : 5) : 0) }
        let routes: [Route] = group.name == nil
            ? sideSpools.enumerated().map { Route(x: xs[$0.offset], rail: rail(nil), side: $0.element.side) }
            : group.places.enumerated().flatMap { i, place -> [Route] in
                guard isDouble else { return [Route(x: xs[i], rail: rail(nil), side: nil)] }
                return [NozzleSide.left, .right].filter(place.unit.nozzles.contains).map { Route(x: xs[i], rail: rail($0), side: $0) }
            }
        // First the grey lines. A line that crosses another goes in front, with a little of the card around it.
        let first = path(routes.filter { $0.side != .right }, from: start, to: end), second = path(routes.filter { $0.side == .right }, from: start, to: end)
        ZStack(alignment: .topLeading) {
            first.stroke(Theme.wire, lineWidth: 1.6)
            if isMixed { second.stroke(Theme.card, lineWidth: 6) }
            second.stroke(Theme.wire, lineWidth: 1.6)
            if external != nil { externalPath(rows, to: end).stroke(Theme.wire, lineWidth: 1.6) }
        }
        .accessibilityHidden(true)
        // Then the filament that is in the toolhead, the working one on top.
        ForEach(loaded.sorted { !$0.isActive && $1.isActive }, id: \.side) { spool in
            let isTagged = elsewhere.contains(spool)
            let x = group.name == nil ? sideSpools.firstIndex { $0.side == spool.side }.map { xs[$0] } : group.places.firstIndex { $0.source == spool.source }.map { xs[$0] }
            Group {
                if isTagged {
                    thread(tagPath(spool.side, y: rows.tag + 11, to: end), spool)
                } else if external != nil, spool.source == .external {
                    thread(externalPath(rows, to: end), spool)
                } else if let x {
                    thread(path([Route(x: x, rail: rail(spool.side), side: spool.side)], from: start, to: end), spool)
                }
            }
        }
    }

    private func thread(_ path: Path, _ spool: PanelState.Loaded) -> some View {
        ThreadView(path: path, paint: FilamentPaint(spool.spool), width: 3, unknown: Theme.text)
    }

    private func path(_ routes: [Route], from start: CGFloat, to end: CGFloat) -> Path {
        Path { p in for route in routes { bend(&p, CGPoint(x: route.x, y: start), rail: route.rail, to: CGPoint(x: inletX(route.side), y: end)) } }
    }

    /// The external spool is at the height of the toolhead: its filament goes up before coming down.
    private func externalPath(_ rows: Rows, to end: CGFloat) -> Path {
        Path { bend(&$0, CGPoint(x: Self.externalX, y: rows.head), rail: rows.externalRail, to: CGPoint(x: Self.center, y: end)) }
    }

    /// From the label above the toolhead, then straight into it.
    private func tagPath(_ side: NozzleSide?, y: CGFloat, to end: CGFloat) -> Path {
        Path { p in
            let x = inletX(side)
            p.move(to: CGPoint(x: side == .right ? 233 : 142, y: y))
            p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x, y: end), radius: 6)
            p.addLine(to: CGPoint(x: x, y: end))
        }
    }

    /// To the shared line (`rail`), then to the toolhead, with bends of 6.
    private func bend(_ p: inout Path, _ start: CGPoint, rail: CGFloat, to end: CGPoint) {
        p.move(to: start)
        let gap = abs(start.x - end.x), radius = min(6, gap / 2)
        if gap > 1 {
            p.addArc(tangent1End: CGPoint(x: start.x, y: rail), tangent2End: CGPoint(x: end.x, y: rail), radius: radius)
            p.addArc(tangent1End: CGPoint(x: end.x, y: rail), tangent2End: end, radius: radius)
        }
        p.addLine(to: end)
    }

    // MARK: Nozzles

    /// - Parameter temperature: the one of the only nozzle.
    @ViewBuilder private func nozzles(y: CGFloat, temperature: Temperature? = nil) -> some View {
        if isDouble {
            ForEach(state.nozzles, id: \.side) { nozzle in
                let isRight = nozzle.side == .right
                NozzleText(name: Texts.nozzle(nozzle.side), temperature: nozzle.temperature, tip: nozzle.tip, role: state.role(nozzle), alignment: isRight ? .trailing : .leading)
                    .placed(x: isRight ? 220 : 28, y: y, width: 127, alignment: isRight ? .topTrailing : .topLeading)
            }
        } else {
            let isLive = state.hasLiveData, tool = state.takenTool
            NozzleText(name: tool.map { Texts.toolHolder($0.number) } ?? String(localized: "Buse"), temperature: temperature ?? (isLive ? state.report.nozzle : Temperature(current: nil, target: nil)),
                       tip: isLive ? state.report.tip : NozzleTip(), role: tool != nil && state.report.phase.isWorking ? .working : .plain, isNameBright: tool != nil, alignment: .leading)
                .placed(x: 28, y: y, width: 127, alignment: .topLeading)
        }
    }
}

/// The name of the nozzle, its temperature, then what is screwed on it. A line the printer does not give is left out; standard flow is never written.
private struct NozzleText: View {
    let name: String
    let temperature: Temperature
    let tip: NozzleTip
    let role: PanelState.NozzleRole
    /// The number of the tool holder the machine has taken, even at rest.
    var isNameBright = false
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(verbatim: name).style(.body).foregroundStyle(role == .working || isNameBright ? Theme.text : Theme.secondary).frame(height: 18)
            TemperatureText(temperature: temperature, isResting: role == .resting).frame(height: 20, alignment: .top)
            Group {
                Text(verbatim: tip.diameter.map(Texts.millimeters) ?? "-")
                if let material = tip.material { Text(verbatim: Texts.nozzleMaterial(material)) }
                if tip.isHighFlow { Text("Haut débit") }
            }
            .style(.smallRegular)
            .foregroundStyle(Theme.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(name, role == .working ? String(localized: "travaille") : nil, Texts.spoken(temperature), tip.diameter.map(Texts.millimeters),
                                                      tip.material.map(Texts.nozzleMaterial), tip.isHighFlow ? String(localized: "Haut débit") : nil)))
    }
}

/// "AMS 2 Pro, right nozzle" on the left, and on the right its drying, otherwise its humidity.
private struct ModuleLine: View {
    let group: SpoolGroup

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(name(isFull: true))
            line(name(isFull: false))   // the lines already say the nozzle
        }
        .accessibilityElement(children: .combine)
    }

    private func name(isFull: Bool) -> String {
        guard group.name != nil else { return String(localized: "Bobines externes") }
        return Texts.list(SlotName.kind(group.kind), isFull ? Texts.nozzles(group.nozzles) : nil)
    }

    private func line(_ name: String) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: name).foregroundStyle(Theme.secondary)
            Spacer(minLength: 10)
            // Those that measure or dry place by place say it in their tiles.
            if !group.isHT, let unit = group.places.first?.unit { air(unit) }
        }
        .style(.smallRegular)
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func air(_ unit: AMSUnit) -> some View {
        if let drying = unit.drying {
            HStack(spacing: 4) {
                IconView(icon: .drying, size: 14)
                Text(Texts.drying(drying))
            }
            .foregroundStyle(drying.step == .failed ? Theme.amber : Theme.secondary)
        } else if let humidity = unit.air {
            HStack(spacing: 4) {
                IconView(icon: .humidity, size: 14)
                Text(Texts.humidity(humidity))
            }
            .foregroundStyle(Theme.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: Texts.list(String(localized: "humidité"), String(Texts.humidity(humidity).characters))))
        }
    }
}

/// A tile of 74 x 120: number, spool, material, and under the material the drying or humidity of this place, then the weight of its spool.
struct SpoolTile: View {
    struct Note: Equatable {
        var icon: Icon
        var text: String?
        var isAlert = false
        var spoken: String

        @MainActor init?(_ place: SpoolGroup.Place) {
            if let drying = place.unit.drying(of: place.slot.id) {
                (icon, text, isAlert) = (.drying, drying.remaining.map(Texts.clock), drying.step == .failed)
                spoken = Texts.spoken(drying)
            } else if SlotNames.isHT(place.unit.id), let humidity = place.unit.humidity {
                let value = humidity.percent.map(Texts.percent) ?? humidity.level.map { String(localized: "\($0) sur 5") }
                (icon, text) = (.humidity, value)
                spoken = Texts.list(String(localized: "humidité"), String(Texts.humidity(humidity).characters))
            } else {
                return nil
            }
        }
    }

    /// What the app knows about the spool: its weight, or what to do. In the same place, at the same size.
    struct Line: Equatable {
        var text: String
        var isAction = false
        var isShort = false
        /// "about" does not fit in the tile: it is here.
        var help = ""
        var spoken: String

        /// Nil: the announcement is too new to be trusted.
        init?(_ place: PlaceState, in state: PanelState) {
            switch place.link {
            case .one(let spool):
                let missing = state.shortage(at: place)
                (text, isShort) = (Texts.grams(Grams.remaining(spool.remaining)), missing != nil)
                help = Texts.list(Texts.title(spool), Texts.weight(spool))
                spoken = Texts.list(Texts.spoken(spool), missing.map(MissingText.spoken))
            case .several:
                (text, isAction) = (String(localized: "Choisir"), true)
                spoken = Texts.list(String(localized: "laquelle est en place ?"), text)
            case .unsaved:
                (text, isAction) = (String(localized: "Enregistrer"), true)
                spoken = Texts.list(String(localized: "bobine non enregistrée"), text)
            case .unknown:
                return nil
            }
        }
    }

    let label: String
    let content: SpoolRing.Content
    /// Nil: the slot is empty.
    let material: String?
    let isActive: Bool
    var note: Note?
    /// For VoiceOver, when the line of the module does not say it.
    var nozzle: String?
    /// A spool of 40: a tile of the same group has four lines.
    var isTight = false
    var line: Line?

    func with(_ line: Line) -> SpoolTile {
        var tile = self
        tile.line = line
        return tile
    }

    var body: some View {
        ZStack(alignment: .top) {
            SpoolRing(content: content, size: isTight ? 40 : 50).padding(.top, isTight ? 24 : 27)
            Text(material ?? String(localized: "Vide"))
                .style(material == nil ? .body : .tile)
                .foregroundStyle(material == nil ? Theme.secondary : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .padding(.top, isTight ? 66 : 84)
            if let note {
                HStack(spacing: 1.5) {
                    IconView(icon: note.icon, size: 12).foregroundStyle(note.isAlert ? Theme.amber : Theme.secondary)
                    if let text = note.text { Text(verbatim: text).style(.smallRegular).foregroundStyle(note.icon == .drying ? Theme.text : Theme.secondary) }
                }
                .lineLimit(1)
                .frame(height: 16)
                .padding(.top, isTight ? 84 : 101)
            }
            if let line {
                Text(verbatim: line.text)
                    .style(line.isAction ? .small : .smallRegular)
                    .foregroundStyle(line.isAction ? Theme.text : line.isShort ? Theme.amber : Theme.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: 68, height: 16)
                    .padding(.top, isTight && note == nil ? 84 : 101)
            }
        }
        .frame(width: 74, height: 120, alignment: .top)
        .background { RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).fill(Theme.background) }
        .overlay(alignment: .topLeading) {
            Text(label)
                .style(label.count > 1 ? .numberExt : .number)
                .padding(.horizontal, label.count > 1 ? 5 : 0)
                .frame(minWidth: 17, minHeight: 17, maxHeight: 17)
                .background { Capsule().fill(Theme.raised) }
                .offset(x: 5, y: 5)
        }
        .overlay {
            if isActive { RoundedRectangle(cornerRadius: Theme.cardCorner + 0.75, style: .continuous).inset(by: -0.75).stroke(Theme.text, lineWidth: 1.5) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(label, material ?? String(localized: "Vide"), nozzle, note?.spoken, line?.spoken)))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

extension SpoolRing.Content {
    init(_ spool: Spool) { self = FilamentPaint(spool).map { .spool($0, remaining: spool.remaining) } ?? .unknown }
}
