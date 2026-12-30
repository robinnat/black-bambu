import BlackBambuCore
import Foundation

/// Two nozzles and several AMS units: invented states, none of them comes from a real printer.
extension DemoStates {
    private static let hardened = NozzleTip(diameter: 0.4, material: .hardened), highFlow = NozzleTip(diameter: 0.4, material: .hardened, isHighFlow: true)
    private static let red = "C8102E", white = "FFFFFF", grey9 = "9EA2A5", navy = "1F4E9E", black = "000000", orange = "E8743B"

    private static func unit(_ id: Int, _ kind: AMSUnit.Kind, _ spools: [(String, String)?], active: Int? = nil, humidity: Humidity? = nil, drying: Drying? = nil, _ nozzles: Set<NozzleSide> = []) -> AMSUnit {
        AMSUnit(id: id, kind: kind, slots: spools.enumerated().map { i, spool in
            AMSSlot(id: i, isEmpty: spool == nil, spool: Spool(material: spool?.0, colorHex: spool?.1), isInUse: active == i)
        }, humidity: humidity, drying: drying, nozzles: nozzles)
    }

    private static func dried(_ rank: Int, _ material: String, _ color: String, _ percent: Int, _ side: NozzleSide, drying: Drying? = nil) -> AMSUnit {
        unit(128 + rank, .ht, [(material, color)], humidity: Humidity(level: 5, percent: percent), drying: drying, [side])
    }

    private static func externals(_ left: (String, String)? = ("PVA", "F5F5DC"), _ right: (String, String)? = ("TPU", grey9)) -> [ExternalSpool] {
        [ExternalSpool(side: .right, spool: Spool(material: right?.0, colorHex: right?.1), isInUse: false), ExternalSpool(side: .left, spool: Spool(material: left?.0, colorHex: left?.1), isInUse: false)]
    }

    @MainActor private static func double(_ machine: Machine, _ name: String, _ units: [AMSUnit], _ external: [ExternalSpool], left: NozzleFeed, right: NozzleFeed, bed: Temperature, chamber: Temperature, fan: Int,
                                          _ color: String) -> PanelState {
        with(piece(Pieces.box, color, "Screw box")) {
            ($0.machine, $0.printerName) = (machine, name)
            $0.report.jobName = "Screw box"
            ($0.report.amsUnits, $0.report.externalSpools, $0.report.nozzles) = (units, external, [left, right])
            ($0.report.bed, $0.report.chamber, $0.report.fanPercent) = (bed, chamber, fan)
            ($0.report.percent, $0.report.remainingMinutes, $0.report.layer, $0.report.totalLayers) = (42, 72, 120, 286)
            let working = left.isWorking ? left : right
            ($0.report.source, $0.report.nozzle) = (working.source, working.temperature)
        }
    }

    private static func feed(_ side: NozzleSide, _ source: Filament.Source?, _ material: String?, _ color: String?, _ current: Double, _ target: Double?, _ tip: NozzleTip = hardened, isWorking: Bool = false) -> NozzleFeed {
        NozzleFeed(side: side, source: source, spool: Spool(material: material, colorHex: color), temperature: Temperature(current: current, target: target), tip: tip, isWorking: isWorking)
    }

    // MARK: X2D and H2D

    @MainActor static let x2d = double(.x2d, "X2D", [unit(0, .pro2, [("PLA", white), ("PLA", red), nil, nil], active: 1, humidity: Humidity(level: 4, percent: 14), [.left])], externals(("PLA", red), ("PVA", "F5F5DC")),
                                       left: feed(.left, .ams(unit: 0, slot: 1), "PLA", red, 220, 220, isWorking: true), right: feed(.right, .external, "PVA", "F5F5DC", 151, 170, NozzleTip(diameter: 0.6, material: .stainless)),
                                       bed: Temperature(current: 60, target: 60), chamber: Temperature(current: 44, target: 50), fan: 70, red)

    private static let petg: [(String, String)?] = [nil, nil, ("PETG", black), nil]
    @MainActor private static func h2d(_ units: [AMSUnit]) -> PanelState {
        double(.h2d, "H2D", units, externals(), left: feed(.left, .ams(unit: 128, slot: 0), "PLA", white, 180, 180, highFlow), right: feed(.right, .ams(unit: 0, slot: 2), "PETG", black, 255, 255, isWorking: true),
               bed: Temperature(current: 70, target: 70), chamber: Temperature(current: 36, target: nil), fan: 100, "0B0B0B")
    }

    @MainActor static let h2d = h2d([unit(0, .pro2, petg, active: 2, humidity: Humidity(level: 4, percent: 18), [.right]), dried(0, "PLA", white, 9, .left)])

    /// The fullest one: four AMS and eight AMS HT.
    @MainActor static let h2dFull = h2d([
        unit(0, .pro2, [("PLA", red), ("PLA", navy), ("PETG", black), ("PLA", orange)], active: 2, humidity: Humidity(level: 4, percent: 18), [.right]),
        unit(1, .pro2, petg, humidity: Humidity(level: 4, percent: 21), [.right]), unit(2, .pro2, petg, humidity: Humidity(level: 3, percent: 30), [.left]), unit(3, .pro2, petg, humidity: nil, []),
        dried(0, "PLA", white, 9, .left), dried(1, "PA6-GF", grey9, 12, .right), dried(2, "PETG", navy, 20, .right, drying: Drying(.drying, remaining: 310)), dried(3, "PC", black, 11, .left),
        dried(4, "PLA", white, 9, .left), dried(5, "PLA", red, 9, .left), dried(6, "ABS", navy, 9, .left, drying: Drying(.failed)), dried(7, "ABS", black, 9, .left),
    ])

    @MainActor private static func resting(_ state: PanelState) -> PanelState {
        with(state) {
            $0.report.phase = .idle
            $0.report.nozzles[0].temperature = Temperature(current: 31, target: 0)
            $0.report.nozzles[1].temperature = Temperature(current: 29, target: 0)
            ($0.report.bed, $0.report.chamber) = (Temperature(current: 25, target: 0), nil)
        }
    }

    // MARK: H2C and H3C

    @MainActor static let h2c = with(plugged(.h2c, "H2C", [unit(0, .pro2, [("PLA", red), ("PLA", white), nil, nil], humidity: Humidity(level: 4, percent: 16), [.left])])) {
        $0.report.nozzles = [feed(.left, .ams(unit: 0, slot: 0), "PLA", red, 27, 0, isWorking: true), feed(.right, nil, nil, nil, 31, 0)]
        ($0.report.bed, $0.report.externalSpools) = (Temperature(current: 25, target: 0), externals(nil, nil))
        $0.report.rack = [
            place(1, .head, 0.4, .hardened, white), place(2, .head, 0.4, .hardened, isHighFlow: true), place(3, .head, 0.6, .hardened),
            place(4, .head, 0.2, .stainless), place(5, .mounted, 0.4, .hardened, red), place(6, .head, 0.8, .hardened),
        ]
        ($0.camera, $0.light) = (.hidden, nil)
    }
    private static func place(_ number: Int, _ content: RackPlace.Content, _ diameter: Double? = nil, _ material: NozzleTip.Material? = nil, _ last: String? = nil, isHighFlow: Bool = false) -> RackPlace {
        RackPlace(number: number, content: content, tip: NozzleTip(diameter: diameter, material: material, isHighFlow: isHighFlow), lastFilament: last.map { Spool(colorHex: $0) })
    }
    /// The widest one: four AMS, eight AMS HT, and texts on two lines.
    @MainActor static let h2cFull = with(h2dFull) {
        ($0.machine, $0.printerName) = (.h2c, "H2C")
        $0.report.rack = [
            place(1, .head, 0.4, .tungsten, black, isHighFlow: true), place(2, .head, 0.6, .hardened, navy, isHighFlow: true), place(3, .empty),
            place(4, .head, 0.2, .stainless, orange), place(5, .mounted, 0.4, .hardened, red), place(6, .head, 0.8, .tungsten, "F5F5DC", isHighFlow: true),
        ]
    }
    @MainActor static let h2cHeating = with(h2c) {
        $0.report.nozzles[0].temperature = Temperature(current: 151, target: 170)
        $0.report.nozzles[1].temperature = Temperature(current: 212, target: 300)
        $0.report.bed = Temperature(current: 100, target: 110)
    }

    private static let rack3H: AMSUnit = {
        var all = unit(32, .rack3H, [("PLA", white), ("PLA", red), nil, nil, nil, nil, ("PLA", orange), nil, nil], active: 6)
        all.zones = [.init(slots: [0, 1, 2, 3, 4, 6, 8], humidity: Humidity(level: 3, percent: 35)), .init(slots: [5, 7], humidity: Humidity(level: 5, percent: 8), drying: Drying(.drying, remaining: 95))]
        return all
    }()
    @MainActor static let h3c = with(printing) {
        ($0.machine, $0.printerName) = (.h3c, "H3C")
        ($0.report.amsUnits, $0.report.source, $0.report.tip) = ([rack3H], .ams(unit: 32, slot: 6), hardened)
        $0.report.filament = Filament(material: "PLA", colorHex: orange, source: .ams(unit: 32, slot: 6))
        $0.report.nozzle = Temperature(current: 221, target: 220)
        $0.report.externalSpools = [ExternalSpool(side: .tool(1), spool: Spool(), isInUse: false), ExternalSpool(side: .tool(2), spool: Spool(material: "TPU", colorHex: "8A8D96"), isInUse: false)]
        $0.report.toolHolders = holders(9, taken: 7, .ams(unit: 32, slot: 6), "PLA", orange, Temperature(current: 221, target: 220), others: [1: ("PLA", white, .ams(unit: 32, slot: 0)), 2: ("PLA", red, .ams(unit: 32, slot: 1))])
    }

    /// The tool holders of an H3C or a P3C. Those about which nothing is said are fitted, without filament.
    private static func holders(_ count: Int, taken: Int, _ source: Filament.Source, _ material: String, _ color: String, _ temperature: Temperature, others: [Int: (String, String, Filament.Source)] = [:],
                                warm: [Int: Temperature] = [:], absent: ClosedRange<Int>? = nil) -> [ToolHolder] {
        (1...count).map { number in
            if absent?.contains(number) == true { return ToolHolder(number: number, isPresent: false) }
            let isTaken = number == taken, other = others[number]
            return ToolHolder(number: number, isPresent: true, isTaken: isTaken, temperature: isTaken ? temperature : warm[number] ?? Temperature(current: 27, target: 0),
                              tip: number == 4 && !isTaken ? NozzleTip(diameter: 0.6, material: .hardened, isHighFlow: true) : hardened, source: isTaken ? source : other?.2,
                              spool: isTaken ? Spool(material: material, colorHex: color) : Spool(material: other?.0, colorHex: other?.1), hasFilament: isTaken || other != nil)
        }
    }

    /// Tool holder 2 works with its own external spool.
    @MainActor private static let h3cToolsUnknown = with(h3c) {
        ($0.jobGrams, $0.report.amsUnits) = (46, [{
            var all = unit(32, .rack3H, [("PLA", white), nil, ("PLA", navy), nil, nil, nil, nil, nil, nil])
            all.zones = rack3H.zones
            return all
        }()])
        ($0.report.source, $0.report.filament, $0.report.feeding) = (.external, Filament(material: "PLA", colorHex: orange, source: .external), slot(254, 0))
        ($0.report.bed, $0.report.chamber, $0.report.fanPercent) = (Temperature(current: 60, target: 60), Temperature(current: 33, target: nil), 100)
        $0.report.externalSpools = (1...9).map { number in
            let spool = switch number {
            case 1: Spool(material: "PETG", colorHex: "2E7D32")   // an old setting: this tool holder draws from the AMS
            case 2: Spool(material: "PLA", colorHex: orange)
            case 8: Spool(material: "TPU", colorHex: grey9)
            default: Spool()
            }
            return ExternalSpool(side: .tool(number), spool: spool, isInUse: number == 2)
        }
        $0.report.toolHolders = holders(9, taken: 2, .external, "PLA", orange, Temperature(current: 221, target: 220),
                                        others: [1: ("PLA", white, .ams(unit: 32, slot: 0)), 3: ("PLA", navy, .ams(unit: 32, slot: 2)), 8: ("TPU", grey9, .external)],
                                        warm: [1: Temperature(current: 28, target: 0), 3: Temperature(current: 150, target: 150), 8: Temperature(current: 26, target: 0)])
    }
    @MainActor static let h3cTools = known(h3cToolsUnknown, [slot(32, 0): 850, slot(32, 2): 410, slot(254, 0): 640])
    /// The spool of another tool holder lacks filament, or the one of the working one, or an external one that waits.
    @MainActor static let h3cSlotShort = known(h3cToolsUnknown, [slot(32, 0): 850, slot(32, 2): 120, slot(254, 0): 640], uses: [.init(place: slot(254, 0), grams: 46), .init(place: slot(32, 2), grams: 160, missing: 40)])
    @MainActor static let h3cToolsShort = known(h3cToolsUnknown, [slot(32, 0): 850, slot(32, 2): 410, slot(254, 0): 120], uses: [.init(place: slot(254, 0), grams: 160, missing: 40)])
    @MainActor static let h3cOtherShort = known(h3cToolsUnknown, [slot(32, 0): 850, slot(32, 2): 410, slot(254, 0): 640, slot(248, 0): 120], uses: [.init(place: slot(254, 0), grams: 46), .init(place: slot(248, 0), grams: 260, missing: 140)])
    /// At rest, with tool holder 2 still on the machine.
    @MainActor static let h3cToolsIdle = with(h3cTools) {
        ($0.report.phase, $0.report.nozzle) = (.idle, Temperature(current: 29, target: 0))
        $0.report.toolHolders[1].temperature = Temperature(current: 29, target: 0)
        $0.report.toolHolders[2].temperature = Temperature(current: 27, target: 0)
    }
    /// No tool holder on the machine.
    @MainActor static let h3cToolsStored = with(h3cToolsIdle) {
        $0.report.toolHolders[1].isTaken = false
        ($0.report.source, $0.report.filament, $0.report.tip) = (nil, nil, NozzleTip())
        $0.report.externalSpools[1].isInUse = false
    }
    /// A change: 3 is heating, 2 is cooling, and the printer does not say everything about the others.
    @MainActor static let h3cToolsHeating = with(h3cTools) {
        $0.report.toolHolders[1].temperature = Temperature(current: 205, target: 150)
        $0.report.toolHolders[2].temperature = Temperature(current: 168, target: 220)
        $0.report.nozzle = $0.report.toolHolders[1].temperature
        $0.report.toolHolders[4] = ToolHolder(number: 5, isPresent: true)
        $0.report.toolHolders[5] = ToolHolder(number: 6, isPresent: nil)
        let two = $0.places.firstIndex { $0.place == slot(254, 0) }!
        ($0.places[two].link, $0.places[two].asks) = (.unsaved(isLater: false), true)
    }
    @MainActor static let p3cTools = known(with(h3c) {
        ($0.machine, $0.printerName) = (.p3c, "P3C")
        $0.report.amsUnits = [unit(33, .rack3P, [("PLA", white), ("PLA", black), ("PLA", red), ("PLA", navy), nil, nil, nil], active: 3)]
        ($0.report.source, $0.report.filament) = (.ams(unit: 33, slot: 3), Filament(material: "PLA", colorHex: navy, source: .ams(unit: 33, slot: 3)))
        ($0.report.nozzle, $0.report.externalSpools) = (Temperature(current: 220, target: 220), (1...7).map { ExternalSpool(side: .tool($0), spool: Spool(), isInUse: false) })
        $0.report.toolHolders = holders(7, taken: 4, .ams(unit: 33, slot: 3), "PLA", navy, Temperature(current: 220, target: 220),
                                        others: [1: ("PLA", white, .ams(unit: 33, slot: 0)), 2: ("PLA", black, .ams(unit: 33, slot: 1)), 3: ("PLA", red, .ams(unit: 33, slot: 2))],
                                        warm: [1: Temperature(current: 26, target: 0), 2: Temperature(current: 26, target: 0), 3: Temperature(current: 26, target: 0), 5: Temperature(current: 26, target: 0)], absent: 6...7)
    }, [slot(33, 0): 640, slot(33, 1): 850, slot(33, 2): 120, slot(33, 3): 410])
    @MainActor static let p3cBare = with(p3cTools) {
        ($0.report.amsUnits, $0.report.source, $0.report.filament) = ([], .external, Filament(material: "ABS", colorHex: red, source: .external))
        $0.report.nozzle = Temperature(current: 240, target: 240)
        $0.report.externalSpools[2] = ExternalSpool(side: .tool(3), spool: Spool(material: "ABS", colorHex: red), isInUse: true)
        $0.report.toolHolders = holders(7, taken: 3, .external, "ABS", red, Temperature(current: 240, target: 240))
        $0.report.toolHolders[3].tip = hardened
        $0 = known($0, [slot(253, 0): 640])
    }
    @MainActor static let h3cIdle = with(plugged(.h3c, "H3C", [rack3H])) {
        ($0.report.nozzle, $0.report.bed) = (Temperature(current: 28, target: 0), Temperature(current: 25, target: 0))
        ($0.camera, $0.light) = (.hidden, nil)
    }

    // MARK: One nozzle

    @MainActor private static func single(_ machine: Machine, _ name: String, _ units: [AMSUnit], _ source: Filament.Source, _ current: Double, _ external: [ExternalSpool] = [ExternalSpool(spool: Spool(), isInUse: false)]) -> PanelState {
        with(printing) {
            ($0.machine, $0.printerName) = (machine, name)
            ($0.report.amsUnits, $0.report.source, $0.report.tip) = (units, source, machine == .a2l ? NozzleTip(diameter: 0.4, material: .stainless) : hardened)
            ($0.report.nozzle, $0.report.externalSpools) = (Temperature(current: current, target: current), external)
        }
    }

    @MainActor static let x1c = single(.x1Carbon, "X1 Carbon", [
        unit(0, .ams, [("PLA", white), ("PLA", red), nil, nil], humidity: Humidity(level: 4)),
        unit(1, .pro2, [("PETG", navy), ("PETG", "2E7D32"), nil, nil], humidity: Humidity(level: 5, percent: 8), drying: Drying(.drying, remaining: 310)),
        unit(128, .ht, [("PC", "C1C1C1")], active: 0, humidity: Humidity(level: 5, percent: 12)),
    ], .ams(unit: 128, slot: 0), 250)
    @MainActor static let p1s = single(.p1s, "P1S", [unit(0, .ams, [("PLA", white), ("PLA", navy), nil, ("PETG", black)], active: 1, humidity: Humidity(level: 3))], .ams(unit: 0, slot: 1), 220)
    @MainActor static let a2l = single(.a2l, "A2L", [
        unit(0, .ams, [("PLA", white), nil, nil, nil], humidity: Humidity(level: 5)), unit(16, .lite, [nil, ("PLA", orange), ("PLA", navy), nil], active: 2),
    ], .ams(unit: 16, slot: 2), 220)

    // MARK: The spool of each place

    /// What the app knows about the occupied places.
    /// - Parameter grams: those that are linked, and their weight. The others are to be saved.
    private static func known(_ state: PanelState, _ grams: [SpoolPlace: Double], names: [SpoolPlace: String] = [:], several: Set<SpoolPlace> = [], uses: [SpoolShelf.Use] = []) -> PanelState {
        with(state) { state in
            let slots = (state.report.amsUnits ?? []).flatMap { unit in unit.slots.map { (SpoolPlace(unit: unit.id, slot: $0.id), $0.spool) } }
            let loaded = state.report.toolHolders.filter { $0.source == .external && $0.hasFilament == true }.map(\.externalPlace)
            state.places = (slots + state.report.externalSpools.filter { !$0.isOnToolHolder || loaded.contains($0.place) }
                .sorted { $0.isOnToolHolder ? $0.place.number > $1.place.number : $0.place.number < $1.place.number }.map { ($0.place, $0.spool) }).compactMap { place, spool in
                guard let material = spool.material, let color = spool.colorHex else { return nil }
                let kind = SpoolKind(material: material, colorHex: color), isExternal = state.report.externalSpools.contains { $0.place == place && $0.isInUse != true && !$0.isOnToolHolder }
                let link: SpoolShelf.InPlace = grams[place].map { .one(DemoStates.spool(names[place], kind, $0)) } ?? (several.contains(place) ? .several : .unsaved(isLater: false))
                return PlaceState(place: place, kind: kind, link: link, asks: link.spool == nil && !isExternal, use: uses.first { $0.place == place })
            }
        }
    }

    /// All linked, with example weights: what one sees once the spools are saved.
    static func linked(_ state: PanelState) -> PanelState {
        guard state.report.hasSeveralPlaces, state.places.isEmpty else { return state }
        let weights = [640.0, 850, 410, 120], places = known(state, [:]).places.map(\.place)
        return known(state, Dictionary(uniqueKeysWithValues: places.enumerated().map { ($1, weights[$0 % 4]) }))
    }

    private static func slot(_ unit: Int, _ slot: Int) -> SpoolPlace { SpoolPlace(unit: unit, slot: slot) }

    @MainActor private static let p2sBare = with(piece(Pieces.box, red, "Screw box", name: "P2S")) {
        ($0.machine, $0.camera, $0.isPreparationMissing) = (.p2s, .hidden, true)
        $0.report.jobName = "Screw box"
        ($0.report.nozzle, $0.report.tip) = (Temperature(current: 220, target: 220), highFlow)
        ($0.report.bed, $0.report.chamber, $0.report.fanPercent) = (Temperature(current: 60, target: 60), Temperature(current: 38, target: nil), 90)
    }
    @MainActor private static let p2sUnknown = with(p2sBare) {
        $0.report.amsUnits = [unit(0, .pro2, [("PLA", white), ("PLA", red), nil, nil], active: 1, humidity: Humidity(level: 4, percent: 16))]
        $0.report.source = .ams(unit: 0, slot: 1)
        $0.report.filament = Filament(material: "PLA", colorHex: red, source: .ams(unit: 0, slot: 1))
        $0.report.externalSpools = [ExternalSpool(spool: Spool(material: "PLA", colorHex: black), isInUse: false)]
        $0.spool = .unknown
    }
    /// A spool to link, the working one.
    @MainActor static let p2s = known(p2sUnknown, [slot(0, 0): 640, .external: 120])
    @MainActor static let p2sLinked = with(known(p2sUnknown, [slot(0, 0): 640, slot(0, 1): 850, .external: 120], names: [slot(0, 1): "Christmas red"], uses: [.init(place: slot(0, 1), grams: 46)])) { $0.places[1].isBack = true }
    /// Two filaments, and the other one is about to run out.
    @MainActor static let p2sShort = known(p2sUnknown, [slot(0, 0): 120, slot(0, 1): 850, .external: 120], uses: [.init(place: slot(0, 1), grams: 46), .init(place: slot(0, 0), grams: 160, missing: 40)])
    @MainActor static let p2sExternal = with(p2sBare) {
        $0.report.external("PLA", black, isInUse: true)
        ($0.spool, $0.jobGrams, $0.hasSameMaterial) = (.one(usedBlack), 46, true)
    }
    @MainActor static let h2dShort = known(h2d, [slot(0, 2): 120, slot(128, 0): 640], uses: [.init(place: slot(0, 2), grams: 160, missing: 40), .init(place: slot(128, 0), grams: 12)])
    @MainActor static let h2dHalfKnown: PanelState = {
        var grams: [SpoolPlace: Double] = [slot(128, 0): 640, slot(129, 0): 850, slot(131, 0): 120]
        for place in [slot(0, 0), slot(0, 1), slot(0, 2), slot(0, 3), slot(2, 2), slot(3, 2), slot(132, 0), slot(133, 0), slot(135, 0)] { grams[place] = 410 }
        return known(h2dFull, grams, several: [slot(130, 0)])
    }()
    /// My spools: four in an AMS, one in an AMS HT, two on the spool holders.
    @MainActor static let h2dList = known(with(h2dFull) {
        $0.report.amsUnits = [$0.report.amsUnits![0], $0.report.amsUnits![4]]
        $0.report.externalSpools = externals(("PLA", black), ("TPU", grey9))
    }, [slot(0, 0): 850, slot(0, 1): 640, slot(0, 3): 410, slot(254, 0): 120, .external: 300], several: [slot(0, 2)])
    /// Never linked to anything: what someone who installs the app sees.
    @MainActor static let p1sFirst = with(known(p1s, [:])) { $0.report.phase = .idle; $0.report.nozzle = Temperature(current: 29, target: 0) }

    private static func missing(_ name: String, daysAgo: Int, minutes: Int, _ result: JobRecord.Result, _ material: String, _ color: String, isMissing: Bool = true, grams: Double? = nil, cost: Double? = nil) -> JobRecord {
        let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Calendar.current.date(bySettingHour: 14, minute: 5, second: 0, of: Date())!)!
        var job = JobRecord(name: name, start: start, end: start.addingTimeInterval(Double(minutes) * 60), result: result, materials: [.init(name: material, colorHex: color)], grams: grams, cost: cost)
        job.isFileMissing = isMissing ? true : nil
        return job
    }
    static let jobsWithoutFile = [
        missing("Screw box", daysAgo: 0, minutes: 124, .finished, "PETG", black), missing("Headphone stand", daysAgo: 1, minutes: 124, .finished, "PLA", orange, isMissing: false, grams: 64, cost: 1.28),
        missing("Twisted vase", daysAgo: 3, minutes: 14, .cancelled, "PLA", navy), missing("Cable clips", daysAgo: 4, minutes: 52, .finished, "PLA", white, isMissing: false, grams: 12, cost: 0.24),
    ]

    /// What the home screen and the print page show.
    @MainActor static let double: [(name: String, state: PanelState)] = [
        ("print-p2s-sign", with(p2s) { $0.asksForALink = true }), ("print-p2s-missing", p2sShort), ("print-h2d-missing", h2dShort),
        ("print-h3c", h3cTools), ("print-h3c-missing", h3cSlotShort), ("print-h3c-missing-2", h3cToolsShort), ("print-h3c-missing-8", h3cOtherShort), ("print-h3c-place-7", h3c), ("print-p3c-no-ams", p3cBare),
        ("print-h2d-not-found", with(h2d) { ($0.preview, $0.isFileMissing) = (nil, true) }),
        ("print-x2d", x2d), ("print-h2d", h2d), ("print-h2d-pause", with(h2d) { $0.report.phase = .paused(.user); $0.estimatedEnd = nil }),
        ("print-h2d-empty-spool", with(h2d) { $0.report.phase = .paused(.filamentRunout); $0.estimatedEnd = nil }),
        ("print-h2d-compact", with(h2d) { $0.preview = nil }), ("print-h2d-compact-pause", with(h2d) { $0.preview = nil; $0.report.phase = .paused(.user); $0.estimatedEnd = nil }),
        ("print-x2d-no-measure", with(x2d) { $0.report.nozzles = []; $0.report.chamber = nil; $0.report.source = nil }),
        ("home-h2c", h2c), ("home-h2c-heating", h2cHeating), ("home-h2c-unreachable", with(h2c) { $0.status = .unreachable }), ("home-h3c", h3cIdle),
        ("home-h2c-buttons", with(h2cHeating) { $0.light = PrinterLight(isOn: true) }),
        ("home-x2d", with(resting(x2d)) { $0.report.nozzles[1].temperature = Temperature(current: 28, target: 0) }), ("home-h2d-full", resting(h2dFull)),
    ]

    /// The Filament page. `picks`: the group opened by hand.
    @MainActor static let slots: [(name: String, state: PanelState, height: CGFloat, pick: Int?)] = {
        let print = Theme.printHeight, home = Theme.homeHeight
        let tungsten = with(h2d) {
            ($0.machine, $0.printerName) = (.h2c, "H2C")
            for i in 0...1 { $0.report.nozzles[i].tip = NozzleTip(diameter: 0.4, material: .tungsten, isHighFlow: true) }
        }
        let bare = with(x2d) { $0.report.amsUnits = []; $0.report.nozzles[0].source = .external }
        return [
            ("filament-p2s", p2s, print, nil), ("filament-p2s-488", with(p2s) { $0.report.phase = .idle; $0.report.nozzle = Temperature(current: 29, target: 0) }, home, nil), ("filament-p2s-linked", p2sLinked, print, nil),
            ("filament-p2s-missing", p2sShort, print, nil), ("filament-p2s-external", p2sExternal, print, nil), ("filament-p2s-external-488", p2sExternal, home, nil), ("filament-p1s-first", p1sFirst, home, nil),
            ("filament-p2s-external-missing", with(p2sExternal) { ($0.jobGrams, $0.missingGrams, $0.spool) = (160, 40, .one(oldBlack)) }, home, nil),
            ("filament-h2d-missing", h2dShort, print, nil), ("filament-h2d-link", h2dHalfKnown, print, 4),
            ("filament-x2d", x2d, print, nil), ("filament-h2d", h2d, print, nil), ("filament-h2d-ht", h2d, print, 1), ("filament-h2d-full", h2dFull, print, 4), ("filament-h2d-full-a", h2dFull, print, nil),
            ("filament-h2d-full-488", resting(h2dFull), home, 4), ("filament-h2d-ext", h2dFull, print, 6), ("filament-h2d-error", h2dFull, print, 5), ("filament-h2d-unknown", h2dFull, print, 3),
            ("filament-h2c-tungsten", tungsten, print, nil), ("filament-two-externals-x2d", bare, print, nil), ("filament-two-externals-x2d-488", resting(bare), home, nil),
            ("filament-x1c", x1c, print, nil), ("filament-x1c-drying", x1c, print, 1), ("filament-x1c-drying-488", with(x1c) { $0.report.phase = .idle }, home, 1), ("filament-x1c-level", x1c, print, 0),
            ("filament-p1s", p1s, print, nil), ("filament-p1s-488", with(p1s) { $0.report.phase = .idle; $0.report.nozzle = Temperature(current: 29, target: 0) }, home, nil),
            ("filament-a2l", a2l, print, nil), ("filament-h3c-places", h3c, print, nil), ("filament-h3c-9", h3c, print, 2),
            ("filament-h2c-rack", with(h2c) { $0.report.phase = .printing }, print, 2), ("filament-h2c-rack-488", h2c, home, 2), ("filament-h2c-rack-wide", h2cFull, print, 7), ("filament-h2c-wide", h2cFull, print, nil),
            ("filament-h3c-tools", h3cTools, print, nil), ("filament-h3c-tools-488", h3cToolsIdle, home, nil), ("filament-h3c-tools-none", h3cToolsStored, home, 3),
            ("filament-h3c-tools-heating", h3cToolsHeating, print, nil), ("filament-h3c-tools-missing", h3cToolsShort, print, nil), ("filament-h3c-elsewhere", h3cTools, print, 0),
            ("filament-p3c-tools", p3cTools, print, 2), ("filament-p3c-no-ams", p3cBare, print, nil), ("filament-p3c-no-ams-488", with(p3cBare) { $0.report.phase = .idle }, home, nil),
        ]
    }()
}
