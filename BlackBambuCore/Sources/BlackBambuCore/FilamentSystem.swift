import BambuCore
import Foundation

/// What a slot or a spool holder contains, as the printer describes it.
public struct Spool: Equatable, Sendable {
    /// "PLA", "PETG". Nil: the printer does not say (spool without a chip, never set).
    public var material: String?
    /// "RRGGBB", nil if the printer gives no colour.
    public var colorHex: String?
    public var isTransparent: Bool
    /// The filament profile set on the printer, for example "GFA19". Nil: not received.
    public var profile: String?
    /// What is left, from 1 to 100 %. Nil if unknown.
    public var remaining: Int?

    public init(material: String? = nil, colorHex: String? = nil, isTransparent: Bool = false, profile: String? = nil, remaining: Int? = nil) {
        self.material = material
        self.colorHex = colorHex
        self.isTransparent = isTransparent
        self.profile = profile
        self.remaining = remaining
    }

    init(_ tray: JSON?) {
        self.init()
        guard let type = tray?["tray_type"].text, type.lowercased() != "empty" else { return }
        material = type
        profile = tray?["tray_info_idx"].text
        // Without a chip, the printer sends -1, 100 (A1) or 0 (external spool): none of them means anything.
        if let chip = tray?["tag_uid"].text, chip.contains(where: { $0 != "0" }) {
            remaining = tray?["remain"].int.flatMap { (1...100).contains($0) ? $0 : nil }
        }
        // Without a material, the colour is always "00000000": that is not black, it is nothing.
        let raw = tray?["tray_color"].text?.uppercased() ?? ""
        guard raw.count >= 6, raw.allSatisfy(\.isHexDigit) else { return }
        colorHex = String(raw.prefix(6))
        isTransparent = raw.count == 8 && raw.hasSuffix("00")
    }
}

public struct AMSSlot: Equatable, Sendable, Identifiable {
    /// The number given by the printer, from 0.
    public var id: Int
    /// Nil: the printer did not say whether there is a spool.
    public var isEmpty: Bool?
    public var spool: Spool
    /// The slot that feeds the nozzle. Nil: the printer did not say.
    public var isInUse: Bool?

    public init(id: Int, isEmpty: Bool?, spool: Spool = Spool(), isInUse: Bool? = nil) {
        self.id = id
        self.isEmpty = isEmpty
        self.spool = spool
        self.isInUse = isInUse
    }
}

public struct Humidity: Equatable, Sendable {
    /// Bambu's index, from 1 to 5. In every report read, 5 goes with the driest air.
    public var level: Int?
    public var percent: Int?

    public init(level: Int? = nil, percent: Int? = nil) {
        self.level = level
        self.percent = percent
    }

    /// Nil when nothing is measured. An AMS without a sensor (AMS lite) still sends an index of "5",
    /// with 0.0 °C and no percentage: showing it would be inventing a measure. An old AMS also sends 0.0 °C, but its index is real.
    init?(_ source: JSON, from kind: AMSUnit.Kind?) {
        guard kind != .lite else { return nil }
        percent = source["humidity_raw"].int.flatMap { (1...100).contains($0) ? $0 : nil }
        let measured = kind != nil || percent != nil || (source["temp"].number ?? 0) > 0
        level = measured ? source["humidity"].int.flatMap { (1...5).contains($0) ? $0 : nil } : nil
        if level == nil, percent == nil { return nil }
    }
}

/// An AMS is drying its spools. The app reads it and never starts it.
public struct Drying: Equatable, Sendable {
    public enum Step: Equatable, Sendable { case drying, ending, failed }
    public var step: Step
    /// In minutes. Nil if the printer does not say, or once it no longer dries.
    public var remaining: Int?

    public init(_ step: Step, remaining: Int? = nil) {
        self.step = step
        self.remaining = remaining
    }

    /// Bits 4 to 7 of `info`: 1 checking, 2 drying, 3 cooling, 4 stopping, 5 error. Nil: nothing, or an unknown state.
    init?(_ source: JSON) {
        switch source["info"].hex.map({ $0 >> 4 & 0xF }) {
        case 1, 2: self.init(.drying, remaining: source["dry_time"].int.flatMap { $0 > 0 ? $0 : nil })
        case 3, 4: self.init(.ending)
        case 5: self.init(.failed)
        default: return nil
        }
    }
}

public struct AMSUnit: Equatable, Sendable, Identifiable {
    /// A part of the slots with its own measure (built-in AMS of the H3C and P3C).
    public struct Zone: Equatable, Sendable {
        public var slots: [Int]
        public var humidity: Humidity?
        public var drying: Drying?

        public init(slots: [Int], humidity: Humidity?, drying: Drying? = nil) {
            self.slots = slots
            self.humidity = humidity
            self.drying = drying
        }
    }

    public enum Kind: Equatable, Sendable { case ams, lite, pro2, ht, rack3H, rack3P }

    /// The number given by the printer: 0 to 3, 128 and up for an AMS HT.
    public var id: Int
    /// Nil: the printer does not say which one it is.
    public var kind: Kind?
    /// The announced slots, never filled up to 4.
    public var slots: [AMSSlot]
    /// The measure of the whole unit. Nil if it gives none, or if it measures by zone.
    public var humidity: Humidity?
    public var zones: [Zone]
    /// The drying of the whole unit. Nil if it is not drying, or if it dries by zone.
    public var drying: Drying?
    /// The nozzles it feeds, on a machine that has two. Empty: a single nozzle, or the printer does not say.
    public var nozzles: Set<NozzleSide>

    public init(id: Int, kind: Kind? = nil, slots: [AMSSlot], humidity: Humidity? = nil, zones: [Zone] = [], drying: Drying? = nil, nozzles: Set<NozzleSide> = []) {
        self.id = id
        self.kind = kind
        self.slots = slots
        self.humidity = humidity
        self.zones = zones
        self.drying = drying
        self.nozzles = nozzles
    }

    /// The air of the unit. By zone: the one that is not drying, since the other is heated on purpose.
    public var air: Humidity? { zones.isEmpty ? humidity : zones.first { $0.drying == nil }?.humidity }

    /// The drying of a single slot, when it has its own: an AMS HT, or a zone of a built-in AMS.
    public func drying(of slot: Int) -> Drying? { SlotNames.isHT(id) ? drying : zones.first { $0.slots.contains(slot) }?.drying }
}

public enum NozzleSide: Hashable, Sendable { case left, right }

public struct ExternalSpool: Equatable, Sendable {
    public enum Side: Equatable, Sendable {
        /// The one of the only nozzle, or of the right nozzle on a machine that has two. On the X2D, that is the auxiliary nozzle.
        case right
        case left
        /// The tool holder it feeds, from 1 (H3C and P3C).
        case tool(Int)
    }

    public var side: Side
    /// What was set on the printer: the spool holder has no sensor.
    public var spool: Spool
    /// Nil: the printer did not say.
    public var isInUse: Bool?

    public init(side: Side = .right, spool: Spool, isInUse: Bool? = nil) {
        self.side = side
        self.spool = spool
        self.isInUse = isInUse
    }

    public var isOnToolHolder: Bool { if case .tool = side { true } else { false } }
}

/// Both nozzles of a machine that has two.
enum TwoNozzles {
    /// Empty on a machine with one nozzle.
    static func all(_ p: JSON) -> [JSON] {
        let all = p["device"]?["extruder"]?["info"]?.arrayValue ?? []
        return all.count > 1 ? all : []
    }

    /// The number of the one at work: 0 on the right, 1 on the left. Nil during a change (the printer answers 15), or if it does not say.
    static func working(_ p: JSON) -> Int? {
        guard let state = p["device"]?["extruder"]?["state"].int else { return nil }
        let number = (state >> 4) & 0xF
        return all(p).contains { $0["id"].int == number } ? number : nil
    }
}

/// The machines that change tools (H3C and P3C): each tool holder has its external spool.
enum ToolHolders {
    static func isUsed(_ p: JSON) -> Bool { places(p) != nil || externals(p) > 2 }

    /// How many the machine can store. When `info2` does not say: as many as external spools.
    static func count(_ p: JSON) -> Int { places(p) ?? min(externals(p), 9) }

    /// 9 on the H3C, 7 on the P3C. Nil: another machine, or it does not say.
    private static func places(_ p: JSON) -> Int? {
        switch p["device"]?["holder"]?["info2"].int.map({ $0 >> 1 & 0xF }) {
        case 1: 9
        case 2: 7
        default: nil
        }
    }

    private static func externals(_ p: JSON) -> Int { (p["vir_slot"]?.arrayValue ?? []).count }

    /// 255 is the external spool of tool holder 1, 254 the one of 2, 247 the one of 9.
    static func number(_ id: Int) -> Int? { (247...255).contains(id) ? 256 - id : nil }
}

/// Where the filament of the active nozzle comes from.
enum Feed: Equatable {
    case nothing
    case external(ExternalSpool.Side)
    case ams(unit: Int, slot: Int)

    /// Nil when the printer does not say.
    /// - Parameter nozzle: on a machine with two nozzles, the one at work.
    static func from(_ p: JSON, nozzle: Int?) -> Feed? {
        // With two nozzles, `tray_now` gives the slot without the right unit: only `snow` is correct.
        let two = TwoNozzles.all(p)
        if !two.isEmpty { return two.first { $0["id"].int == nozzle }?["snow"].int.flatMap { from(snow: $0) } }
        let snow = p["device"]?["extruder"]?["info"]?.arrayValue?.first?["snow"].int
        // Nine possible external spools: without `snow`, nothing says which.
        if ToolHolders.isUsed(p) { return snow.flatMap { from(snow: $0, hasToolHolders: true) } }
        if let snow { return from(snow: snow) }

        let now = p["ams"]?["tray_now"].int
        switch now {
        case .some(254):
            return .external(.right)
        case .some(let tray) where (80..<254).contains(tray):
            return .ams(unit: tray, slot: 0)   // AMS HT: the number of the unit, which has only one slot
        case .some(let tray) where (0..<80).contains(tray):
            return .ams(unit: tray / 4, slot: tray % 4)
        default:
            guard let units = AMSUnit.announced(p) else { return nil }
            if !units.isEmpty { return now == 255 ? .nothing : nil }
            // Without an AMS, 255 does not settle it: the filament sensor of the toolhead answers.
            return p["hw_switch_state"].int.map { $0 != 0 ? .external(.right) : .nothing }
        }
    }

    /// `snow`: unit x 256 + slot. Unit 255 = external spool, 254 = the left one, except with tool holders: each has its own.
    static func from(snow: Int, hasToolHolders: Bool = false) -> Feed? {
        guard snow != 0xFF else { return .nothing }
        let unit = (snow >> 8) & 0xFF, slot = snow & 0xFF
        guard slot != 0xFF else { return .nothing }
        if let tool = ToolHolders.number(unit) {
            if hasToolHolders { return .external(.tool(tool)) }
            return switch unit { case 0xFF: .external(.right); case 0xFE: .external(.left); default: nil }
        }
        return .ams(unit: unit, slot: slot)
    }

    var source: Filament.Source? {
        switch self {
        case .nothing: return nil
        case .external: return .external
        case .ams(let unit, let slot): return .ams(unit: unit, slot: slot)
        }
    }

    func spool(units: [AMSUnit], external: [ExternalSpool]) -> Spool? {
        switch self {
        case .nothing: return nil
        case .external(let side): return external.first { $0.side == side }?.spool
        case .ams(let unit, let slot): return units.first { $0.id == unit }?.slots.first { $0.id == slot }?.spool
        }
    }
}

extension AMSUnit {
    /// Nil: no report has mentioned an AMS yet. Empty: the printer says there is none.
    static func announced(_ p: JSON) -> [JSON]? {
        p["ams"]?["ams"]?.arrayValue ?? (p["ams"]?["ams_exist_bits"].hex == 0 ? [] : nil)
    }

    static func all(_ p: JSON, model: PrinterModel?, feed: Feed?) -> [AMSUnit]? {
        guard let units = announced(p) else { return nil }
        let filled = p["ams"]?["tray_exist_bits"].hex
        let hasTwoNozzles = !TwoNozzles.all(p).isEmpty
        // Printer setting "update remaining capacity". When it is off, the last value no longer moves.
        let tracksRemaining = p["home_flag"].int.map { $0 & 0x80 != 0 } ?? true
        return units.compactMap { unit -> AMSUnit? in
            guard let id = unit["id"].int else { return nil }
            let kind = kind(unit, model: model)
            let slots = (unit["tray"]?.arrayValue ?? []).compactMap { tray -> AMSSlot? in
                guard let slot = tray["id"].int else { return nil }
                let isEmpty = isEmpty(tray, slot: slot, of: unit, filled: filled)
                var spool = isEmpty == true ? Spool() : Spool(tray)
                if !tracksRemaining { spool.remaining = nil }
                return AMSSlot(
                    id: slot,
                    isEmpty: isEmpty,
                    spool: spool,
                    isInUse: feed.map { $0 == .ams(unit: id, slot: slot) }
                )
            }
            let zones = (unit["zone_info"]?.arrayValue ?? []).map {
                Zone(slots: ($0["zone_slots"]?.arrayValue ?? []).compactMap { Optional($0).int }.sorted(), humidity: Humidity($0, from: kind), drying: Drying($0))
            }
            return AMSUnit(
                id: id,
                kind: kind,
                slots: slots.sorted { $0.id < $1.id },
                humidity: zones.isEmpty ? Humidity(unit, from: kind) : nil,
                zones: zones,
                drying: zones.isEmpty ? Drying(unit) : nil,
                nozzles: hasTwoNozzles ? nozzles(unit) : []
            )
        }
        .sorted { $0.id < $1.id }
    }

    /// The first 4 bits of `info`, sent by recent firmware: 2 is the AMS lite of the A1 series, 5 the one of the A2L.
    private static func type(_ unit: JSON) -> UInt64? { unit["info"].hex.map { $0 & 0xF } }

    /// Bits 8 to 11 of `info`: 0 the right one, 1 the left one, 14 either (with the Track Switch).
    private static func nozzles(_ unit: JSON) -> Set<NozzleSide> {
        switch unit["info"].hex.map({ $0 >> 8 & 0xF }) {
        case 0: [.right]
        case 1: [.left]
        case 14: [.left, .right]
        default: []
        }
    }

    private static func kind(_ unit: JSON, model: PrinterModel?) -> Kind? {
        switch type(unit) {
        case 1: return .ams
        case 2, 5: return .lite
        case 3: return .pro2
        case 4: return .ht
        case 6: return .rack3H
        case 7: return .rack3P
        case .some: return nil
        case nil: break
        }
        guard let model, model.isMadeForLiteAMS else { return .ams }
        // An A1 also accepts an AMS: the lite is the only one without a sensor, it announces 0.0 °C and no humidity percentage.
        return unit["temp"].number == 0 && unit["humidity_raw"].int == nil ? .lite : nil
    }

    private static func isEmpty(_ tray: JSON, slot: Int, of unit: JSON, filled: UInt64?) -> Bool? {
        if let filled, let bit = existBit(slot: slot, of: unit) { return filled >> bit & 1 == 0 }
        // Bit 0 of `state`: a spool is there.
        if let state = tray["state"].int { return state & 1 == 0 }
        if Spool(tray).material != nil { return false }
        // A slot reduced to its "id" is empty. With other fields but no material, we do not know.
        return (tray.objectValue?.count ?? 0) <= 1 ? true : nil
    }

    /// The place of a slot in `tray_exist_bits`: it depends on the kind of unit. Nil: unknown kind or slot, nothing is deduced from it.
    static func existBit(slot: Int, of unit: JSON) -> Int? {
        guard let id = unit["id"].int else { return nil }
        switch type(unit) {
        case nil, 1, 2, 3, 4:
            if (128...135).contains(id) { return slot == 0 ? 16 + id - 128 : nil }
            return (0...3).contains(id) && (0...3).contains(slot) ? id * 4 + slot : nil
        case 5: return (0...3).contains(slot) ? 24 + slot : nil
        case 6: return (0...8).contains(slot) ? 28 + slot : nil
        case 7: return (0...6).contains(slot) ? 37 + slot : nil
        default: return nil
        }
    }

    /// The place of a unit in `ams_exist_bits`. Same rule.
    static func existBit(of unit: JSON) -> Int? {
        guard let id = unit["id"].int else { return nil }
        switch type(unit) {
        case nil, 1, 2, 3, 4:
            if (128...135).contains(id) { return 4 + id - 128 }
            return (0...3).contains(id) ? id : nil
        case 5: return 12
        case 6: return 13
        case 7: return 14
        default: return nil
        }
    }
}

extension ExternalSpool {
    static func all(_ p: JSON, feed: Feed?) -> [ExternalSpool] {
        func make(_ tray: JSON, _ side: Side) -> ExternalSpool {
            ExternalSpool(side: side, spool: Spool(tray), isInUse: feed.map { $0 == .external(side) })
        }
        // Recent firmware lists the spool holders in `vir_slot`, the others only have `vt_tray`.
        let listed = p["vir_slot"]?.arrayValue ?? []
        if ToolHolders.isUsed(p) {
            return listed.compactMap { tray in tray["id"].int.flatMap(ToolHolders.number).map { ($0, tray) } }
                .sorted { $0.0 < $1.0 }
                .map { make($1, .tool($0)) }
        }
        let right = listed.first { $0["id"].int == 255 }
        let left = listed.first { $0["id"].int == 254 }
        guard let right else {
            return (left ?? p["vt_tray"]).map { [make($0, .right)] } ?? []
        }
        let extruders = p["device"]?["extruder"]?["info"]?.arrayValue
        guard let left, extruders.map({ $0.count > 1 }) ?? true else { return [make(right, .right)] }
        return [make(right, .right), make(left, .left)]
    }
}

/// What is screwed on the toolhead.
public struct NozzleTip: Equatable, Sendable {
    public enum Material: Equatable, Sendable { case stainless, hardened, tungsten }

    /// In millimetres.
    public var diameter: Double?
    /// Nil: the printer does not say, or the app does not know this code.
    public var material: Material?
    /// False when unknown too: standard flow is never written.
    public var isHighFlow: Bool

    public init(diameter: Double? = nil, material: Material? = nil, isHighFlow: Bool = false) {
        self.diameter = diameter
        self.material = material
        self.isHighFlow = isHighFlow
    }

    /// An element of `device.nozzle.info`.
    init(_ head: JSON?) { self.init(diameter: head?["diameter"], type: head?["type"]) }

    private init(diameter: JSON?, type: JSON?) {
        self.init(diameter: diameter.number.flatMap { (0.05...5).contains($0) ? $0 : nil })
        switch type.text?.lowercased() {
        case "stainless_steel": material = .stainless
        case "hardened_steel": material = .hardened
        case "tungsten_carbide": material = .tungsten
        case let code?: read(Array(code.uppercased()))
        case nil: break
        }
    }

    /// "HH01-0.4": an H, the flow, the material. An unknown letter: only the diameter is kept.
    private mutating func read(_ code: [Character]) {
        guard code.count >= 4, code[0] == "H" else { return }
        switch code[1] {
        case "S", "A", "X", "T": isHighFlow = false
        case "H", "E", "U", "B": isHighFlow = true
        default: return
        }
        switch String(code[2...3]) {
        case "00": material = .stainless
        case "01": material = .hardened
        case "05": material = .tungsten
        default: break
        }
    }

    /// - Parameter number: 0, or 1 for the left one of a machine with two nozzles. 16 and up are stored in a rack.
    static func read(_ p: JSON, number: Int) -> NozzleTip {
        if let list = p["device"]?["nozzle"]?["info"]?.arrayValue {
            return NozzleTip(list.first { $0["id"].int == number })
        }
        // The old fields describe only one, without saying which.
        return TwoNozzles.all(p).isEmpty ? NozzleTip(diameter: p["nozzle_diameter"], type: p["nozzle_type"]) : NozzleTip()
    }
}

/// A nozzle of a machine that has two, and what feeds it.
public struct NozzleFeed: Equatable, Sendable {
    public var side: NozzleSide
    /// Nil: nothing, or the printer does not say. `.external` is the spool holder of the same side.
    public var source: Filament.Source?
    public var spool: Spool
    public var temperature: Temperature
    public var tip: NozzleTip
    /// The one at work. During a nozzle change, the last one known.
    public var isWorking: Bool

    public init(side: NozzleSide, source: Filament.Source?, spool: Spool, temperature: Temperature = Temperature(current: nil, target: nil), tip: NozzleTip = NozzleTip(), isWorking: Bool = false) {
        self.side = side
        self.source = source
        self.spool = spool
        self.temperature = temperature
        self.tip = tip
        self.isWorking = isWorking
    }

    static func all(_ p: JSON, nozzle: Int?, units: [AMSUnit], external: [ExternalSpool]) -> [NozzleFeed] {
        let two = TwoNozzles.all(p)
        guard two.count == 2 else { return [] }
        return [(1, NozzleSide.left), (0, .right)].map { id, side in
            let entry = two.first { $0["id"].int == id }
            let feed = entry?["snow"].int.flatMap { Feed.from(snow: $0) }
            return NozzleFeed(side: side, source: feed?.source, spool: feed?.spool(units: units, external: external) ?? Spool(),
                              temperature: entry?["temp"].int.map(Temperature.init(packed:)) ?? Temperature(current: nil, target: nil), tip: .read(p, number: id), isWorking: id == nozzle)
        }
    }
}

/// The signal in 3 levels. Worked out by the app: the printer only sends the measure in dBm.
public enum WiFiLevel: Int, Sendable, CaseIterable {
    case weak = 1, medium, strong

    public init(dBm: Int) {
        switch dBm {
        case (-60)...: self = .strong
        case (-70)...: self = .medium
        default: self = .weak
        }
    }

    /// "-48dBm". Nil if the value is not a possible measure.
    static func dBm(_ value: JSON?) -> Int? {
        let text = value.text?.lowercased().replacingOccurrences(of: "dbm", with: "").trimmingCharacters(in: .whitespaces)
        guard let measure = text.flatMap(Int.init) ?? value.int, (-120 ..< 0).contains(measure) else { return nil }
        return measure
    }
}

extension Optional where Wrapped == JSON {
    /// A bit field written in hexadecimal: "1f".
    var hex: UInt64? { text.flatMap { UInt64($0, radix: 16) } }
}
