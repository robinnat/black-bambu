import BambuCore
import Foundation

/// A place the printer pulls a filament from, numbered as it does (`snow`, `mapping`): unit x 256 + slot.
/// Units 247 to 255 are spool holders: 255 the right one, 254 the left one, or 256 - n for tool holder n.
public struct SpoolPlace: Hashable, Sendable {
    public let number: Int

    public init(unit: Int, slot: Int) { number = unit << 8 | slot }

    /// Nil: nothing. Slot 255 is the one of an empty nozzle, and 65535 a filament that is not used.
    init?(number: Int) {
        guard (0...0xFFFF).contains(number), number & 0xFF != 0xFF else { return nil }
        self.number = number
    }

    public var unit: Int { number >> 8 }
    public var slot: Int { number & 0xFF }

    /// The spool holder of a machine with one nozzle.
    public static let external = SpoolPlace(unit: 255, slot: 0)
}

/// What the printer says about a place.
enum Announcement: Equatable {
    /// It sees that the slot is empty.
    case empty
    /// Nothing usable: material or colour not received.
    case silent
    /// A new announcement, too fresh to be trusted. Set by `SpoolStore`.
    case changing(SpoolSignature)
    case spool(SpoolSignature)

    init(_ spool: Spool) { self = SpoolSignature(spool).map { .spool($0) } ?? .silent }

    var signature: SpoolSignature? {
        switch self {
        case .empty, .silent: nil
        case .changing(let signature), .spool(let signature): signature
        }
    }
}

extension ExternalSpool {
    public var place: SpoolPlace { side.place }
}

extension ExternalSpool.Side {
    var place: SpoolPlace {
        switch self {
        case .right: .external
        case .left: SpoolPlace(unit: 254, slot: 0)
        case .tool(let number): SpoolPlace(unit: 256 - number, slot: 0)
        }
    }
}

extension Feed {
    var place: SpoolPlace? {
        switch self {
        case .nothing: nil
        case .external(let side): side.place
        case .ams(let unit, let slot): SpoolPlace(unit: unit, slot: slot)
        }
    }
}

extension PrinterReport {
    /// The place of each filament of the file, in the order of its numbers. Nil if none is given: an old machine only tells it
    /// to whoever starts the print, and a recent one sets everything back to 65535 at rest.
    static func mapping(_ p: JSON) -> [SpoolPlace?]? {
        let places = (p["mapping"]?.arrayValue ?? []).map { Optional($0).int.flatMap(SpoolPlace.init(number:)) }
        return places.contains { $0 != nil } ? places : nil
    }

    /// An AMS, or several spool holders: the app counts place by place. Otherwise there is only one spool, and `SpoolSignature` is enough.
    public var hasSeveralPlaces: Bool { !(amsUnits ?? []).isEmpty || externalSpools.count > 1 || externalSpools.contains(where: \.isOnToolHolder) }

    /// What is announced at this place, whether it is used or not.
    func announcement(at place: SpoolPlace) -> Announcement {
        if let external = externalSpools.first(where: { $0.place == place }) { return Announcement(external.spool) }
        guard let slot = amsUnits?.first(where: { $0.id == place.unit })?.slots.first(where: { $0.id == place.slot }) else { return .silent }
        return slot.isEmpty == true ? .empty : Announcement(slot.spool)
    }

    /// The places where the app looks for spools. A spool holder has no sensor, it repeats an old setting: it only counts if it is used.
    /// The head of a tool holder, however, says whether it has filament: the external spool that gives it is really there, even when the holder is stored.
    var announced: [SpoolPlace: Announcement] {
        let slots = (amsUnits ?? []).flatMap { unit in unit.slots.map { SpoolPlace(unit: unit.id, slot: $0.id) } }
        let mapped = phase.isWorking ? Set((mapping ?? []).compactMap { $0 }) : []
        let loaded = Set(toolHolders.filter { $0.source == .external && $0.hasFilament == true }.map(\.externalPlace))
        let external = externalSpools.filter { $0.isInUse == true || mapped.contains($0.place) || loaded.contains($0.place) }.map(\.place)
        return Dictionary((slots + external).map { ($0, announcement(at: $0)) }) { $1 }
    }
}
