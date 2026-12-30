/// The name of a slot, as the screen of the printer writes it. The same in every language.
public enum SlotNames {
    /// "1" with a single unit, "B2" with several, "HT-A" for an AMS HT, "7" for a built-in AMS.
    public static func slot(_ slot: Int, of id: Int, in units: [AMSUnit]) -> String {
        if isHT(id) { return "HT-" + letter(id - 128) }
        let isBuiltIn = units.first { $0.id == id }?.kind?.isBuiltIn == true
        return (units.count > 1 && !isBuiltIn ? unit(id, in: units) : "") + String(slot + 1)
    }

    /// "A", "B"... by rank: two units numbered 1 and 16 are A and B. Neither AMS HT nor built-in AMS units take a letter.
    static func unit(_ id: Int, in units: [AMSUnit]) -> String {
        letter(units.filter { !isHT($0.id) && $0.kind?.isBuiltIn != true }.firstIndex { $0.id == id } ?? 0)
    }

    public static func isHT(_ id: Int) -> Bool { id >= 128 }
    static func letter(_ rank: Int) -> String { String(UnicodeScalar(UInt8(65 + min(max(rank, 0), 25)))) }
}

extension AMSUnit.Kind {
    /// The one of an H3C or a P3C: its slots have a number, without a letter.
    var isBuiltIn: Bool { self == .rack3H || self == .rack3P }
}

/// Four spools at most, shown together on the Filament page.
public struct SpoolGroup: Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        public var unit: AMSUnit
        public var slot: AMSSlot
        public var source: Filament.Source { .ams(unit: unit.id, slot: slot.id) }
    }

    /// "A", "5-8", "HT E-H", "AMS". Nil: the external spools.
    public var name: String?
    /// Empty for the external spools.
    public var places: [Place]

    public var kind: AMSUnit.Kind? { places.first?.unit.kind }
    public var isHT: Bool { places.first.map { SlotNames.isHT($0.unit.id) } ?? false }
    /// The nozzle the whole group feeds. Empty: unknown, or it depends on the slot.
    public var nozzles: Set<NozzleSide> {
        let first = places.first?.unit.nozzles ?? []
        return places.allSatisfy { $0.unit.nozzles == first } ? first : []
    }

    public func contains(_ source: Filament.Source) -> Bool { source == .external ? name == nil : places.contains { $0.source == source } }

    /// One group per unit, the AMS HT together, and four slots at most per group.
    /// - Parameter hasExternal: the external spools have their group, the last one.
    public static func all(_ units: [AMSUnit], hasExternal: Bool) -> [SpoolGroup] {
        func split(_ places: [Place]) -> [[Place]] { stride(from: 0, to: places.count, by: 4).map { Array(places[$0..<min($0 + 4, places.count)]) } }
        func range(_ first: String, _ last: String) -> String { first == last ? first : "\(first)-\(last)" }

        let ordinary = units.filter { !SlotNames.isHT($0.id) }
        var groups = ordinary.flatMap { unit -> [SpoolGroup] in
            let parts = split(unit.slots.map { Place(unit: unit, slot: $0) })
            let letter = unit.kind?.isBuiltIn == true ? "" : SlotNames.unit(unit.id, in: units)
            return parts.map { part in
                let numbers = range(String(part[0].slot.id + 1), String(part[part.count - 1].slot.id + 1))
                return SpoolGroup(name: letter.isEmpty || parts.count > 1 ? letter + numbers : letter, places: part)
            }
        }
        // Alone next to the external spools, "A" would say nothing.
        if units.count == 1, groups.count == 1, units[0].kind?.isBuiltIn != true { groups[0].name = "AMS" }

        let dried = split(units.filter { SlotNames.isHT($0.id) }.flatMap { unit in unit.slots.map { Place(unit: unit, slot: $0) } })
        groups += dried.map { part in
            SpoolGroup(name: dried.count == 1 ? "HT" : "HT " + range(SlotNames.letter(part[0].unit.id - 128), SlotNames.letter(part[part.count - 1].unit.id - 128)), places: part)
        }
        return groups + (hasExternal ? [SpoolGroup(name: nil, places: [])] : [])
    }
}

extension AMSUnit {
    /// The four slots to show on the home screen: those that contain the active slot, otherwise the first ones.
    public var shownSlots: ArraySlice<AMSSlot> {
        let start = (slots.firstIndex { $0.isInUse == true } ?? 0) / 4 * 4
        return slots[start..<min(start + 4, slots.count)]
    }
}

extension Machine {
    /// Left and right. The rack of the H2C is not a third one.
    public var hasTwoNozzles: Bool {
        switch self {
        case .x2d, .h2d, .h2dPro, .h2c: true
        default: false
        }
    }
}
