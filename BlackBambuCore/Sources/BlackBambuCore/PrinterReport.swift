import BambuCore
import Foundation

public struct Temperature: Equatable, Sendable {
    public var current: Double?
    public var target: Double?
    /// Set by `ReportState`, which knows the previous report.
    public internal(set) var trend = HeatTrend.stable
    public init(current: Double?, target: Double?) {
        self.current = current
        self.target = target
    }

    /// Recent firmware stores the current value and the target in one integer: low = current, high = target.
    init(packed: Int) { self.init(current: Double(packed & 0xFFFF), target: Double((packed >> 16) & 0xFFFF)) }
}

public enum SpeedLevel: Int, Sendable, CaseIterable {
    case silent = 1, standard, sport, ludicrous

    /// What a level is worth, in percent of Standard. The values of Bambu Lab's wiki.
    public var percent: Int {
        switch self { case .silent: 50; case .standard: 100; case .sport: 124; case .ludicrous: 166 }
    }
}

public struct Filament: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case external
        case ams(unit: Int, slot: Int)
    }

    public var material: String
    /// "RRGGBB", nil if the printer gives no colour.
    public var colorHex: String?
    public var isTransparent: Bool
    public var source: Source

    public init(material: String, colorHex: String?, isTransparent: Bool = false, source: Source) {
        self.material = material
        self.colorHex = colorHex
        self.isTransparent = isTransparent
        self.source = source
    }
}

/// Where the start time comes from.
public enum StartOrigin: Equatable, Sendable {
    /// Given by the printer (`gcode_start_time`).
    case printer
    /// Noted by the app when it saw the print start.
    case observed
}

public enum PrintPhase: Equatable, Sendable {
    case idle
    case preparing(PreparationStep?)
    case printing
    case paused(Incident?)
    case finished
    /// nil: the printer says the print stopped, without saying why.
    case failed(Incident?)
    case cancelled
    /// No state received, or a state the app does not know.
    case unknown

    /// A job is running, even paused.
    public var isWorking: Bool {
        switch self {
        case .preparing, .printing, .paused: return true
        default: return false
        }
    }
}

/// What the printer says about itself. A field missing from the report stays nil: the app shows "-".
public struct PrinterReport: Equatable, Sendable {
    /// The machine that speaks. Nil: not known.
    var model: PrinterModel?
    public var phase: PrintPhase = .unknown
    public var percent: Int?
    public var remainingMinutes: Int?
    public var layer: Int?
    public var totalLayers: Int?
    public var nozzle = Temperature(current: nil, target: nil)
    /// Diameter, material and flow of the only nozzle. On a machine with two nozzles, they are in `nozzles`.
    public var tip = NozzleTip()
    public var bed = Temperature(current: nil, target: nil)
    /// Nil on machines without a chamber sensor.
    public var chamber: Temperature?
    public var speed: SpeedLevel?
    /// The percentage of the current level: the one the printer announces (`spd_mag`), otherwise the one of the table. Nil: unknown level.
    public var speedPercent: Int?
    /// The part cooling fan, from 0 to 100. Nil if the printer does not mention it.
    public var fanPercent: Int?
    /// The light of the machine. Nil if the printer does not mention it.
    public var isLightOn: Bool?
    /// The spool to show in short: the one that feeds the nozzle, or the only one there is.
    public var filament: Filament?
    /// Where this filament comes from, even when its material is unknown or the slot empty.
    public var source: Filament.Source?
    /// Both nozzles, from left to right. Empty on a machine with one nozzle.
    public var nozzles: [NozzleFeed] = []
    /// The 6 places in the rack of the H2C. Empty on the other machines.
    public var rack: [RackPlace] = []
    /// The tool holders of the H3C and P3C, taken or stored. Empty on the other machines.
    public var toolHolders: [ToolHolder] = []
    /// Nil: not received yet. Empty: the printer says it has no AMS.
    public var amsUnits: [AMSUnit]?
    /// One spool, two on a machine with two nozzles, one per tool holder (H3C and P3C), none if the printer does not mention any.
    public var externalSpools: [ExternalSpool] = []
    /// The slot of each filament of the file: filament 1 first, nil if it is not used. Nil: the printer does not say.
    public var mapping: [SpoolPlace?]?
    /// The slot that feeds the nozzle. Nil: none, or the printer does not say.
    public var feeding: SpoolPlace?
    public var jobName: String?
    public var jobKey: String?
    /// The name of the file as the printer gives it, folder included.
    public var jobFile: String?
    /// The number of the printed plate. Nil if the printer does not say.
    public var plateNumber: Int?
    public var jobStart: Date?
    public var jobStartOrigin: StartOrigin?
    /// The measure sent by the printer.
    public var wifiDBm: Int?
    /// Worked out by the app from the measure.
    public var wifiLevel: WiFiLevel? { wifiDBm.map(WiFiLevel.init(dBm:)) }

    /// The stages planned before the first layer, by their number. Empty if the printer says nothing about them.
    public var stages: [Int] = []

    public init() {}

    /// - Parameters:
    ///   - print: the merged "print" object.
    ///   - model: the machine. Nil: not known.
    ///   - lastNozzle: on a machine with two nozzles, the last one at work, not to lose it during a change.
    ///   - stickyError: the last error seen for this job. The printer sets `print_error` back to zero
    ///     right after a cancellation, while the state stays "FAILED".
    init(print p: JSON, model: PrinterModel? = nil, lastNozzle: Int? = nil, stickyError: UInt32 = 0, now: Date = Date()) {
        self.model = model
        percent = p["mc_percent"].int.map { min(100, max(0, $0)) }
        remainingMinutes = p["mc_remaining_time"].int.flatMap { $0 >= 0 ? $0 : nil }
        layer = p["layer_num"].int
        totalLayers = p["total_layer_num"].int.flatMap { $0 > 0 ? $0 : nil }
        let working = TwoNozzles.working(p) ?? lastNozzle
        nozzle = Self.nozzle(p, working: working)
        bed = Self.bed(p)
        chamber = Self.chamber(p)
        speed = p["spd_lvl"].int.flatMap(SpeedLevel.init(rawValue:))
        speedPercent = speed.map { level in p["spd_mag"].int.flatMap { (1...999).contains($0) ? $0 : nil } ?? level.percent }
        fanPercent = Self.fanPercent(ofAirDuct: p["device"]?["airduct"]) ?? Self.fanPercent(p["cooling_fan_speed"])
        isLightOn = PrinterLight.isOn(p["lights_report"])
        let feed = Feed.from(p, nozzle: working)
        amsUnits = AMSUnit.all(p, model: model, feed: feed)
        externalSpools = ExternalSpool.all(p, feed: feed)
        (mapping, feeding) = (Self.mapping(p), feed?.place)
        let units = amsUnits ?? []
        nozzles = NozzleFeed.all(p, nozzle: working, units: units, external: externalSpools)
        rack = RackPlace.all(p)
        toolHolders = ToolHolder.all(p, units: units, external: externalSpools)
        if !toolHolders.isEmpty {
            tip = toolHolders.first { $0.isTaken == true }?.tip ?? NozzleTip()
        } else if nozzles.isEmpty {
            tip = .read(p, number: 0)
        }
        // No AMS and a single external spool: it is the one at work, whatever the report says. With an AMS, "nothing" means that nothing is loaded.
        // The one of a tool holder does not say that this tool is at work.
        let only = units.isEmpty && externalSpools.count == 1 ? externalSpools.first { !$0.isOnToolHolder } : nil
        source = feed?.source ?? (only == nil ? nil : .external)
        filament = Self.filament(feed?.spool(units: units, external: externalSpools) ?? only?.spool, source: source)
        jobName = Self.jobName(p)
        jobKey = reportedJobKey(.object(["print": p]))
        jobFile = p["gcode_file"].text
        plateNumber = Self.plateNumber(p)
        jobStart = reportedJobStart(.object(["print": p]), now: now)
        jobStartOrigin = jobStart == nil ? nil : .printer
        wifiDBm = WiFiLevel.dBm(p["wifi_signal"])
        stages = (p["stg"]?.arrayValue ?? []).compactMap { Optional($0).int }
        phase = Self.phase(p, stickyError: stickyError)
        // 100 % before it started: these numbers are still those of the previous print.
        if case .preparing = phase, let percent, percent >= 100 { (self.percent, remainingMinutes, layer, totalLayers) = (nil, nil, nil, nil) }
    }

    // MARK: State

    static func phase(_ p: JSON, stickyError: UInt32) -> PrintPhase {
        let stage = p["stg_cur"].int
        let error = p["print_error"].code
        switch p["gcode_state"].text?.uppercased() {
        case "IDLE":
            return .idle
        case "PREPARE", "SLICING", "INIT":
            if let percent = p["gcode_file_prepare_percent"].int, (1..<100).contains(percent) {
                return .preparing(.downloading(percent: percent))
            }
            return .preparing(stage.flatMap(PreparationStep.from(stage:)))
        case "RUNNING":
            // Heating, levelling, cleaning: the printer already says "RUNNING" but nothing is printing.
            // A stage the app has no name for is one too. 0 and 255 mean "no stage".
            if (p["layer_num"].int ?? 0) == 0, let stage, stage > 0, stage != 255, Incident.from(stage: stage) == nil {
                return .preparing(PreparationStep.from(stage: stage))
            }
            return .printing
        case "PAUSE":
            return .paused(Incident.from(printError: error) ?? stage.flatMap(Incident.from(stage:)))
        case "FINISH":
            return .finished
        case "FAILED":
            let code = error != 0 ? error : stickyError
            if Incident.cancelCodes.contains(code) { return .cancelled }
            return .failed(Incident.from(printError: code))
        default:
            return .unknown
        }
    }

    // MARK: Fan

    /// The printer counts from 0 to 15. Between two notches, its measure jumps from one to the other: the ten above stays stable.
    /// A value outside this scale is not guessed.
    static func fanPercent(_ value: JSON?) -> Int? {
        guard let step = value.int, (0...15).contains(step) else { return nil }
        return (step * 10 + 14) / 15 * 10
    }

    /// The machines with an air duct (P2S, X2D, H2, H3C, P3C) give a real percentage, the one their own software shows. Part 16 is this fan.
    static func fanPercent(ofAirDuct duct: JSON?) -> Int? {
        let state = duct?["parts"]?.arrayValue?.first { $0["id"].int == 16 }?["state"].int
        return state.map { $0 & 0xFF }.flatMap { (0...100).contains($0) ? $0 : nil }
    }

    // MARK: Temperatures

    static func nozzle(_ p: JSON, working: Int?) -> Temperature {
        // With two nozzles, `nozzle_temper` gives now one, now the other: do not read it.
        let two = TwoNozzles.all(p)
        if !two.isEmpty {
            return two.first { $0["id"].int == working }?["temp"].int.map(Temperature.init(packed:)) ?? Temperature(current: nil, target: nil)
        }
        let plain = Temperature(current: p["nozzle_temper"].number, target: p["nozzle_target_temper"].number)
        if plain.current == nil, let packed = p["device"]?["extruder"]?["info"]?.arrayValue?.first?["temp"].int {
            return Temperature(packed: packed)
        }
        return plain
    }

    static func bed(_ p: JSON) -> Temperature {
        if let packed = p["device"]?["bed"]?["info"]?["temp"].int { return Temperature(packed: packed) }
        return Temperature(current: p["bed_temper"].number, target: p["bed_target_temper"].number)
    }

    static func chamber(_ p: JSON) -> Temperature? {
        if let packed = p["device"]?["ctc"]?["info"]?["temp"].int { return Temperature(packed: packed) }
        // The machines without a sensor (A1, P1) always send 5: that is not a measure.
        return p["chamber_temper"].number.flatMap { $0 == 5 ? nil : Temperature(current: $0, target: nil) }
    }

    // MARK: Filament

    private static func filament(_ spool: Spool?, source: Filament.Source?) -> Filament? {
        guard let spool, let source, let material = spool.material else { return nil }
        return Filament(material: material, colorHex: spool.colorHex, isTransparent: spool.isTransparent, source: source)
    }

    // MARK: File name

    /// "/data/Metadata/plate_3.gcode", otherwise `plate_idx`, which is 0 when it is not known.
    static func plateNumber(_ p: JSON) -> Int? {
        let file = (p["gcode_file"].text.map { ($0 as NSString).lastPathComponent }) ?? ""
        if file.hasPrefix("plate_"), file.hasSuffix(".gcode"), let n = Int(file.dropFirst(6).dropLast(6)), n > 0 { return n }
        return p["plate_idx"].int.flatMap { $0 > 0 ? $0 : nil }
    }

    static func jobName(_ p: JSON) -> String? {
        if let name = p["subtask_name"].text { return name }
        guard let file = p["gcode_file"].text else { return nil }
        var name = (file as NSString).lastPathComponent
        for ending in [".gcode.3mf", ".3mf", ".gcode"] where name.lowercased().hasSuffix(ending) {
            name = String(name.dropLast(ending.count))
            break
        }
        return name.isEmpty ? nil : name
    }
}

// The reports mix numbers and texts ("240", 240, 240.0) depending on the model and the firmware.
extension Optional where Wrapped == JSON {
    var number: Double? {
        switch self {
        case .number(let d): return d.isFinite ? d : nil
        case .string(let s):
            guard let d = Double(s.trimmingCharacters(in: .whitespaces)), d.isFinite else { return nil }
            return d
        default: return nil
        }
    }

    var int: Int? {
        guard let d = number, abs(d) < 1e15 else { return nil }
        return Int(d.rounded())
    }

    /// A 32-bit error code, 0 if absent.
    var code: UInt32 {
        guard let i = int else { return 0 }
        return UInt32(truncatingIfNeeded: i)
    }

    var text: String? {
        guard case .string(let s) = self else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
