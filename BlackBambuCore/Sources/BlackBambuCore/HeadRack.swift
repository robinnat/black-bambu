import BambuCore

/// What `stat` says about a head. Written from the documentation, never seen on a real machine at fault.
enum HeadStatus {
    /// Bits 1 and 2: 0 all good, 1 at fault. Nil: the printer does not know, or does not say.
    static func isFaulty(_ head: JSON?) -> Bool? {
        switch head?["stat"].int.map({ $0 >> 1 & 0b11 }) {
        case 0: false
        case 1: true
        default: nil
        }
    }

    /// Bits 5 to 8: 5 with filament, 0 without. The other values are unknown: we do not settle it.
    static func hasFilament(_ head: JSON?) -> Bool? {
        switch head?["stat"].int.map({ $0 >> 5 & 0xF }) {
        case 5: true
        case 0: false
        default: nil
        }
    }
}

/// A place in the rack of the H2C: the right nozzle takes its heads there and puts them back.
public struct RackPlace: Equatable, Sendable, Identifiable {
    public enum Content: Equatable, Sendable {
        case head
        /// Its head is mounted on the right. It is still described here.
        case mounted
        case empty
    }

    /// From 1 to 6.
    public var number: Int
    public var content: Content
    public var tip: NozzleTip
    /// The last filament that went through this head: its profile and colour, without its material. Nil: none, or the printer does not say.
    public var lastFilament: Spool?
    /// Nil: the printer does not say.
    public var isFaulty: Bool?

    public var id: Int { number }

    public init(number: Int, content: Content, tip: NozzleTip = NozzleTip(), lastFilament: Spool? = nil, isFaulty: Bool? = nil) {
        self.number = number
        self.content = content
        self.tip = tip
        self.lastFilament = lastFilament
        self.isFaulty = isFaulty
    }

    private static let ids = 16...21

    /// Empty on a machine without a rack. The H3C and P3C use the same numbers for their tool holders.
    static func all(_ p: JSON) -> [RackPlace] {
        guard !ToolHolders.isUsed(p), let nozzle = p["device"]?["nozzle"] else { return [] }
        let list = nozzle["info"]?.arrayValue ?? []
        func head(_ id: Int) -> JSON? { list.first { $0["id"].int == id } }
        // The list can keep a removed head: `exist` settles it, when it is there.
        let exist = nozzle["exist"].int
        func isThere(_ id: Int) -> Bool { exist.map { $0 >> id & 1 == 1 } ?? (head(id) != nil) }

        let target = nozzle["tar_id"].int.flatMap { ids.contains($0) ? $0 : nil }
        guard target != nil || ids.contains(where: isThere) else { return [] }
        // During a change, the target place still has its head: the mounted one comes from the starting place.
        let mounted = [target, nozzle["src_id"].int].compactMap { $0 }.first { ids.contains($0) && !isThere($0) }

        return ids.map { id in
            let content: Content = isThere(id) ? .head : id == mounted ? .mounted : .empty
            guard content != .empty else { return RackPlace(number: id - 15, content: .empty) }
            let source = head(content == .mounted ? 0 : id)
            return RackPlace(number: id - 15, content: content, tip: NozzleTip(source), lastFilament: lastFilament(source), isFaulty: HeadStatus.isFaulty(source))
        }
    }

    private static func lastFilament(_ head: JSON?) -> Spool? {
        let profile = head?["fila_id"].text
        // "00000000" is not black: the printer has no colour to give.
        let raw = head?["color_m"].text?.uppercased() ?? ""
        let color = raw.count >= 6 && raw != "00000000" && raw.allSatisfy(\.isHexDigit) ? String(raw.prefix(6)) : nil
        guard profile != nil || color != nil else { return nil }
        return Spool(colorHex: color, isTransparent: color != nil && raw.count == 8 && raw.hasSuffix("00"), profile: profile)
    }
}

/// A tool holder of the H3C and P3C: its head, how hot it is and the spool that feeds it.
public struct ToolHolder: Equatable, Sendable, Identifiable {
    /// From 1 to 9 on the H3C, from 1 to 7 on the P3C.
    public var number: Int
    /// False: this place has no tool holder. Nil: the printer does not say.
    public var isPresent: Bool?
    /// The one the machine took to work. Nil: the printer does not let us settle it.
    public var isTaken: Bool?
    public var temperature: Temperature
    public var tip: NozzleTip
    /// Nil: nothing, or the printer does not say. `.external` is its own external spool.
    public var source: Filament.Source?
    public var spool: Spool
    /// There is filament in the head. Nil: the printer does not say.
    public var hasFilament: Bool?
    public var isFaulty: Bool?

    public var id: Int { number }

    public init(number: Int, isPresent: Bool?, isTaken: Bool? = false, temperature: Temperature = Temperature(current: nil, target: nil), tip: NozzleTip = NozzleTip(),
                source: Filament.Source? = nil, spool: Spool = Spool(), hasFilament: Bool? = nil, isFaulty: Bool? = nil) {
        self.number = number
        self.isPresent = isPresent
        self.isTaken = isTaken
        self.temperature = temperature
        self.tip = tip
        self.source = source
        self.spool = spool
        self.hasFilament = hasFilament
        self.isFaulty = isFaulty
    }

    /// Its own external spool, whether it is used or not.
    public var externalPlace: SpoolPlace { ExternalSpool.Side.tool(number).place }

    /// The place of what feeds it. Nil: nothing, or the printer does not say.
    public var place: SpoolPlace? {
        switch source {
        case .external: externalPlace
        case .ams(let unit, let slot): SpoolPlace(unit: unit, slot: slot)
        case nil: nil
        }
    }

    /// Empty on the other machines, or as long as the printer has not described them.
    static func all(_ p: JSON, units: [AMSUnit], external: [ExternalSpool]) -> [ToolHolder] {
        guard ToolHolders.isUsed(p), let nozzle = p["device"]?["nozzle"] else { return [] }
        let list = (nozzle["info"]?.arrayValue ?? []).filter { $0["addr_id"].int != nil }
        guard !list.isEmpty else { return [] }

        // `id` is 16 and up when it is stored. A partial message can announce the new one without saying the old one is back: `tar_id` decides.
        let carried = list.filter { ($0["id"].int ?? 16) < 16 }.compactMap { $0["addr_id"].int }
        let target = nozzle["tar_id"].int
        let certain = carried.count > 1 ? carried.filter { $0 + 16 == target } : carried
        func isTaken(_ address: Int) -> Bool? { certain.count == 1 ? certain[0] == address : carried.contains(address) ? nil : false }

        return (0 ..< ToolHolders.count(p)).map { address in
            let head = list.first { $0["addr_id"].int == address }
            let taken = isTaken(address)
            // The one at work is there, even if `hc` only spoke of the places of the rack.
            let present = taken == true ? true : nozzle["hc"].int.map { $0 >> address & 1 == 1 } ?? (head == nil ? nil : true)
            guard let head, present == true else { return ToolHolder(number: address + 1, isPresent: present) }
            let feed = head["snow"].int.flatMap { Feed.from(snow: $0, hasToolHolders: true) }
            return ToolHolder(
                number: address + 1,
                isPresent: true,
                isTaken: taken,
                temperature: head["temp"].int.map(Temperature.init(packed:)) ?? Temperature(current: nil, target: nil),
                tip: NozzleTip(head),
                source: feed?.source,
                spool: feed?.spool(units: units, external: external) ?? Spool(),
                hasFilament: HeadStatus.hasFilament(head),
                isFaulty: HeadStatus.isFaulty(head)
            )
        }
    }
}
