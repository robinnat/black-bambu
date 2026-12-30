import AppKit
import BlackBambuCore
import SceneKit
import SwiftUI

/// Example data: captures, previews and DEBUG mode. This file is not compiled in the normal app.
/// The names are also those of the captures.
enum DemoStates {
    @MainActor static let all: [(name: String, state: PanelState)] = [
        ("print-external", real), ("idle-external", realIdle), ("print-external-compact", with(real) { $0.preview = nil; $0.plateName = nil }),
        ("print", withButtons(printing)), ("print-compact", with(printing) { $0.preview = nil }),
        ("pause", withButtons(paused(.filamentRunout))), ("failed", withButtons(failed(nil))), ("preparing", withButtons(preparing(nil))),
        ("finished", withButtons(finished)), ("idle", withButtons(idle)), ("unreachable", offline(.unreachable)), ("no-printer", .empty),
        ("code-refused", offline(.accessDenied)), ("no-answer", offline(.silent)), ("other-printer", offline(.serialMismatch)),
        ("certificate-changed", offline(.certificateChanged)), ("connecting", offline(.syncing)), ("syncing", with(printing) { $0.status = .syncing }),
        ("preparing-stage", with(preparing(.levelling)) { $0.preview = nil }), ("pause-manual", with(paused(.user)) { $0.preview = nil }),
        ("pause-code", paused(.code("0300-8004"))), ("failed-known", withButtons(failed(.nozzleClogged))), ("cancelled", withButtons(cancelled)), ("unknown", unknown),
        ("idle-no-history", with(realIdle) { $0.lastJob = nil }), ("idle-after-print", justOver), ("idle-heating", heating), ("idle-a1-heating", with(heating) { $0.machine = .a1; $0.printerName = "A1"; $0.report.nozzle = Temperature(current: 212, target: 300); $0.report.bed = Temperature(current: 100, target: 100) }), ("idle-enclosed-heating", with(heating) { $0.machine = .p1s; $0.printerName = "P1S"; $0.report.nozzle = Temperature(current: 212, target: 300); $0.report.bed = Temperature(current: 100, target: 110) }), ("idle-a1", with(idle) { $0.machine = .a1; $0.printerName = "A1" }), ("idle-enclosed", with(idle) { $0.machine = .p1s; $0.printerName = "P1S" }),
        ("filament-white", with(printing) { $0.report.color("FFFFFF"); $0.preview = nil }), ("filament-grey", with(printing) { $0.report.color("8E9089"); $0.preview = nil }),
        ("filament-black", with(printing) { $0.report.color("000000"); $0.preview = nil }),
        ("print-a1", with(printing) { $0.machine = .a1; $0.printerName = "A1"; $0.preview = nil }), ("print-enclosed", enclosed), ("two-nozzles", twoNozzles),
        ("print-wide-part", piece(Pieces.rail, "FFFFFF", "Cable rail")), ("print-tall-part", piece(Pieces.vase, "84878C", "Twisted vase")),
        ("print-long-name", piece(Pieces.box, "2B6FE0", longName)), ("print-long-name-pause", with(piece(Pieces.box, "000000", longName)) { $0.report.phase = .paused(.user); $0.estimatedEnd = nil }),
        ("print-very-long-name", piece(Pieces.rail, "F2722B", longName, plate: "Bottom plate, with the small parts", name: "Printer in the back workshop, left of the window")),
        ("print-plate", piece(Pieces.box, "2B6FE0", "Screw box", plate: "Bottom parts")), ("print-plate-pause", with(piece(Pieces.box, "000000", longName, plate: "Bottom parts")) { $0.report.phase = .paused(.user); $0.estimatedEnd = nil }),
        ("print-no-name", with(piece(Pieces.stand, "3DDC4E", "")) { $0.report.jobName = nil }), ("print-enclosed-long-name", with(enclosed) { $0.report.jobName = longName; $0.plateName = "Bottom parts" }),
        ("print-no-fan", with(piece(Pieces.stand, "3DDC4E", "Stand")) { $0.report.fanPercent = nil }), ("print-opaque-image", with(piece(Pieces.opaque, "000000", "Photo")) { _ in }),
        ("print-missing", short), ("print-sign", asked), ("home-sign", askedIdle),
        ("camera-button", with(real) { $0.camera = .ready }), ("camera-loading", with(real) { $0.camera = .connecting }),
        ("camera-missing", with(real) { $0.camera = .silent }), ("camera-video", with(real) { $0.camera = FakeCamera.stand }),
        ("camera-video-pause", with(real) { $0.report.phase = .paused(.filamentRunout); $0.report.percent = 42; $0.report.remainingMinutes = 175; $0.report.layer = 89; $0.report.totalLayers = 212; $0.estimatedEnd = nil; $0.report.jobName = "Screw box"; $0.plateName = nil; $0.camera = FakeCamera.box }),
        ("camera-missing-pause", with(paused(.filamentRunout)) { $0.camera = .silent }),
        ("home-camera-button", with(realIdle) { $0.camera = .ready }), ("home-camera-loading", with(realIdle) { $0.camera = .connecting }),
        ("home-camera-missing", with(realIdle) { $0.camera = .silent }), ("home-camera-video", with(realIdle) { $0.camera = FakeCamera.empty }),
        ("light-off", with(real) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false)) }),
        ("light-on", with(real) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: true)) }),
        ("light-waiting", with(real) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false, step: .waiting)) }),
        ("light-missing", with(real) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false, step: .silent)) }),
        ("light-refused-pause", with(paused(.filamentRunout)) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: true, step: .refused)) }),
        ("light-video", with(real) { ($0.camera, $0.light) = (FakeCamera.stand, PrinterLight(isOn: true)) }),
        ("light-no-camera", with(real) { $0.light = PrinterLight(isOn: true) }),
        ("home-light-off", with(realIdle) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false)) }),
        ("home-light-on", with(realIdle) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: true)) }),
        ("home-light-refused", with(realIdle) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false, step: .refused)) }),
        ("home-light-video", with(realIdle) { ($0.camera, $0.light) = (FakeCamera.empty, PrinterLight(isOn: true)) }),
        ("home-light-a1", with(heating) { ($0.machine, $0.printerName, $0.camera, $0.light) = (.a1, "A1", .ready, PrinterLight(isOn: true)) }),
        ("home-light-enclosed", with(heating) { ($0.machine, $0.printerName, $0.light) = (.x1Carbon, "X1 Carbon", PrinterLight(isOn: true)) }),
        ("home-light-p1", with(heating) { ($0.machine, $0.printerName, $0.camera, $0.light) = (.p1s, "P1S", .ready, PrinterLight(isOn: false)) }),
        ("print-light-enclosed", with(printing) { ($0.machine, $0.printerName, $0.preview, $0.camera, $0.light) = (.p1s, "P1S", nil, .ready, PrinterLight(isOn: true)) }),
        ("idle-open", with(heating) { ($0.machine, $0.printerName) = (.p1p, "P1P") }),
        ("print-open", with(printing) { ($0.machine, $0.printerName, $0.preview) = (.p1p, "P1P", nil) }),
        ("idle-no-drawing", with(realIdle) { ($0.machine, $0.printerName) = (nil, "N8") }),
        ("print-no-drawing", with(printing) { ($0.machine, $0.printerName, $0.preview) = (nil, "N8", nil) }),
        // The drawings with what is plugged in: standing on top, standing next to it, two together, or built in.
        ("home-p2s", plugged(.p2s, "P2S", [])),
        ("home-ams-p1s", plugged(.p1s, "P1S", [manyUnits[1]])), ("home-ams-p1s-unreachable", with(plugged(.p1s, "P1S", [manyUnits[1]])) { $0.status = .unreachable }),
        ("home-ams-a1", plugged(.a1, "A1", [manyUnits[1]])), ("home-ams-h2d", plugged(.h2d, "H2D", [manyUnits[1], manyUnits[2]])),
        ("home-ams-h3c", plugged(.h3c, "H3C", [rack])), ("print-ams-h3c", with(printing) { ($0.machine, $0.printerName, $0.preview, $0.report.amsUnits, $0.report.source, $0.report.externalSpools) = (.h3c, "H3C", nil, [rack], .ams(unit: 32, slot: 3), []) }),
        ("print-p2s", with(enclosed) { ($0.machine, $0.printerName) = (.p2s, "P2S") }),
        ("home-camera-a1", with(heating) { $0.machine = .a1; $0.printerName = "A1"; $0.camera = .ready }),
    ] + double

    @MainActor static func named(_ name: String) -> PanelState? { all.first { $0.name == name }?.state }

    static func with(_ state: PanelState, _ change: (inout PanelState) -> Void) -> PanelState {
        var s = state
        change(&s)
        // As in the app: no camera button on a model whose image it cannot read.
        if !PrinterModel(name: s.machine?.rawValue, family: .enclosed).hasJPEGCamera { s.camera = .hidden }
        s.report.followFromScratch()
        return s
    }

    /// A real A1 mini that is connected shows both buttons, at rest as well as during and after a print. The light does not follow the print.
    @MainActor static func withButtons(_ state: PanelState) -> PanelState { with(state) { ($0.camera, $0.light) = (.ready, PrinterLight(isOn: false)) } }

    private static func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date())!
    }

    // MARK: Spools

    private static func slot(_ id: Int, _ material: String?, _ color: String?, active: Bool, remaining: Int? = nil) -> AMSSlot {
        AMSSlot(id: id, isEmpty: material == nil, spool: Spool(material: material, colorHex: color, remaining: remaining), isInUse: active)
    }

    static func lite(active: Int?) -> AMSUnit {
        AMSUnit(id: 0, kind: .lite, slots: [
            slot(0, "PLA", "E8743B", active: active == 0), slot(1, "PLA", "ECEDE8", active: active == 1),
            slot(2, "PETG", "3B7BD8", active: active == 2), slot(3, nil, nil, active: false),
        ])
    }

    static let grey = ExternalSpool(spool: Spool(material: "TPU", colorHex: "8A8D96"), isInUse: false)

    // MARK: Print

    private static func report(_ phase: PrintPhase, active: Bool = true) -> PrinterReport {
        var r = PrinterReport()
        r.phase = phase
        r.nozzle = Temperature(current: 219.4, target: 220)
        r.tip = NozzleTip(diameter: 0.4, material: .stainless)
        r.bed = Temperature(current: 60.1, target: 60)
        (r.speed, r.speedPercent) = (.standard, 100)
        r.fanPercent = 70
        r.source = .ams(unit: 0, slot: 0)
        r.filament = Filament(material: "PLA", colorHex: "E8743B", source: .ams(unit: 0, slot: 0))
        r.amsUnits = [lite(active: active ? 0 : nil)]
        r.externalSpools = [grey]
        r.percent = 42
        r.remainingMinutes = 72
        r.layer = 120
        r.totalLayers = 286
        r.jobName = "Headphone stand"
        r.jobStart = at(14, 5)
        r.wifiDBm = -48
        return r
    }

    @MainActor private static func state(_ report: PrinterReport, end: Date? = nil) -> PanelState {
        var report = report
        report.followFromScratch()
        return PanelState(printerName: "A1 mini", machine: .a1mini, status: .online, report: report, estimatedEnd: end, preview: image(jobs[0]), lastJob: jobs[0], lastImage: image(jobs[0]))
    }

    @MainActor static let printing = state(report(.printing), end: at(16, 9))
    @MainActor static func paused(_ incident: Incident?) -> PanelState { state(report(.paused(incident))) }

    @MainActor static func preparing(_ step: PreparationStep?) -> PanelState {
        var r = report(.preparing(step))
        r.nozzle = Temperature(current: 148, target: 220)
        r.bed = Temperature(current: 52, target: 60)
        r.fanPercent = 0
        r.percent = 0
        r.remainingMinutes = 124
        r.layer = 0
        return state(r, end: at(16, 9))
    }

    @MainActor static let finished: PanelState = {
        var r = report(.finished)
        r.nozzle = Temperature(current: 112, target: 0)
        r.bed = Temperature(current: 48, target: 0)
        r.fanPercent = 0
        r.percent = 100
        r.remainingMinutes = 0
        r.layer = 286
        var s = state(r)
        s.finishedAt = at(16, 9)
        s.duration = 124 * 60
        return s
    }()

    /// Ten minutes later: the home screen, with a nozzle still lukewarm.
    @MainActor static let justOver = with(finished) {
        $0.isOver = true
        $0.report.nozzle = Temperature(current: 58, target: 0)
        $0.report.bed = Temperature(current: 34, target: 0)
    }

    @MainActor static func failed(_ incident: Incident?) -> PanelState {
        var r = report(.failed(incident))
        r.nozzle = Temperature(current: 96, target: 0)
        r.bed = Temperature(current: 41, target: 0)
        r.fanPercent = 0
        return state(r)
    }

    @MainActor static let cancelled = with(failed(nil)) { $0.report.phase = .cancelled }

    // MARK: Home

    @MainActor static let idle: PanelState = {
        var r = report(.idle, active: false)
        r.nozzle = Temperature(current: 27.8, target: 0)
        r.bed = Temperature(current: 24.6, target: 0)
        r.percent = 0
        r.remainingMinutes = 0
        r.jobName = nil
        r.jobStart = nil
        r.source = nil
        r.filament = nil
        return state(r)
    }()

    @MainActor static let unknown = with(idle) { $0.report.phase = .unknown }
    @MainActor static func offline(_ status: LinkStatus) -> PanelState { PanelState(printerName: "A1 mini", machine: .a1mini, status: status, lastJob: jobs[0], lastImage: image(jobs[0])) }

    @MainActor static let heating = with(realIdle) {
        $0.report.nozzle = Temperature(current: 148, target: 220)
        $0.report.bed = Temperature(current: 41, target: 65)
    }

    // MARK: The simplest setup: external spool of black PLA, no AMS, long file name

    @MainActor static let real: PanelState = {
        var r = report(.printing)
        r.nozzle = Temperature(current: 220, target: 220)
        r.bed = Temperature(current: 65, target: 65)
        r.fanPercent = 100
        r.jobName = longName
        r.jobStart = at(16, 40)
        r.percent = 98
        r.remainingMinutes = 1
        r.layer = 187
        r.totalLayers = 190
        r.external("PLA", "000000", isInUse: true)
        var s = state(r, end: at(18, 20))
        s.preview = image(jobs[1])
        s.plateName = "Bottom parts"
        s.spool = .one(usedBlack)
        s.jobGrams = 46
        return s
    }()

    // MARK: Example spools, never offered as real ones in the app

    static let blue = SpoolKind(material: "PETG", colorHex: "2B6FE0"), blackSpool = SpoolKind(material: "PLA", colorHex: "000000")
    static let blueSpool = spool("Workshop blue", blue, 860), usedBlack = spool(nil, blackSpool, 640), oldBlack = spool(nil, blackSpool, 120, isRecent: false)
    static let redSpool = spool("Christmas red", SpoolKind(material: "PLA", colorHex: "D3302A"), 850), whiteSpool = spool(nil, SpoolKind(material: "PLA", colorHex: "FFFFFF"), 120, isRecent: false)
    static let orangeSpool = spool("Bright orange for workshop parts", SpoolKind(material: "TPU", colorHex: "F2722B"), 410, isRecent: false)
    static let darkBlueSpool = spool("Workshop blue", SpoolKind(material: "PETG", colorHex: "1B2F7A"), 860)
    static let emptyGreen = spool("Fir green", SpoolKind(material: "PETG", colorHex: "1E6B3C"), 0, isRecent: false), emptyYellow = spool("End of spool", SpoolKind(material: "PLA", colorHex: "F8D12F"), 0, isRecent: false)
    static let library = [blueSpool, redSpool, usedBlack, whiteSpool, orangeSpool]
    static let longLibrary = library + [spool(nil, SpoolKind(material: "PLA", colorHex: "84878C"), 500, isRecent: false), emptyYellow, emptyGreen]

    static func spool(_ name: String?, _ kind: SpoolKind, _ grams: Double, isRecent: Bool = true) -> FilamentSpool {
        let year = Calendar.current.component(.year, from: Date())
        let date = isRecent ? Date().addingTimeInterval(-86400) : Calendar.current.date(from: DateComponents(year: year, month: 12, day: 12))
        return FilamentSpool(kind: kind, name: name, remaining: grams, full: 1000, price: 20, lastUsed: date)
    }

    /// A single external spool, at rest or during a print.
    @MainActor static func loaded(_ kind: SpoolKind, _ place: SpoolShelf.InPlace, isPrinting: Bool = false, isBack: Bool = false, identical: Int = 0, hasSameMaterial: Bool = true) -> PanelState {
        with(isPrinting ? real : realIdle) {
            $0.report.external(kind.material, kind.colorHex, isInUse: true)
            if !isPrinting { $0.report.filament = nil }
            ($0.spool, $0.isSpoolBack, $0.identicalSpools, $0.hasSameMaterial) = (place, isBack, identical, hasSameMaterial)
        }
    }

    @MainActor static let asked = with(loaded(blue, .unsaved(isLater: false), isPrinting: true)) {
        ($0.report.jobName, $0.plateName, $0.estimatedEnd, $0.preview, $0.report.jobStart) = ("Screw box", nil, at(16, 9), Pieces.box?.painted("2B6FE0"), at(14, 5))
        ($0.report.percent, $0.report.remainingMinutes, $0.report.layer, $0.report.totalLayers) = (42, 72, 120, 286)
        ($0.report.nozzle, $0.report.bed, $0.camera) = (Temperature(current: 219, target: 220), Temperature(current: 60, target: 60), .ready)
    }
    @MainActor static let askedIdle = with(loaded(blue, .unsaved(isLater: false))) { $0.camera = .ready }

    /// A part, its colour, and its name laid next to it.
    @MainActor static func piece(_ piece: FileImage?, _ color: String, _ job: String, plate: String? = nil, name: String = "A1 mini") -> PanelState {
        with(asked) {
            $0.report.external("PLA", color, isInUse: true)
            ($0.printerName, $0.report.jobName, $0.plateName, $0.preview, $0.spool) = (name, job, plate, piece?.painted(color), .one(usedBlack))
        }
    }

    /// A large part, and not enough filament to finish it.
    @MainActor static let short = with(real) {
        ($0.report.jobName, $0.plateName, $0.estimatedEnd, $0.preview) = ("Screw box", nil, at(23, 7), Pieces.box?.painted("000000"))
        ($0.report.percent, $0.report.remainingMinutes, $0.report.layer, $0.report.totalLayers) = (4, 290, 9, 212)
        ($0.spool, $0.jobGrams, $0.missingGrams, $0.camera) = (.one(oldBlack), 160, 40, .ready)
    }

    @MainActor static let realIdle = with(idle) {
        $0.report.external("PLA", "000000", isInUse: true)
        $0.report.filament = nil
        $0.lastJob = JobRecord(name: longName, start: at(16, 40), end: at(18, 20), result: .finished, materials: [black])
        $0.lastImage = image(jobs[1])
        $0.spool = .one(usedBlack)
    }

    private static let longName = "Folding cookbook stand with a ledge at the front"

    // MARK: History

    private static let black = JobRecord.Material(name: "PLA", colorHex: "000000"), orange = JobRecord.Material(name: "PLA", colorHex: "E8743B")

    private static func job(_ name: String, daysAgo: Int, from hour: Int, _ minute: Int, lasting minutes: Int?, _ result: JobRecord.Result, _ materials: [JobRecord.Material],
                            percent: Int = 0, grams: Double? = nil, cost: Double? = nil) -> JobRecord {
        let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: at(hour, minute))!
        return JobRecord(name: name, start: start, end: minutes.map { start.addingTimeInterval(Double($0) * 60) }, result: result, materials: materials,
                         percent: percent, grams: grams, cost: cost)
    }

    static let jobs = [
        job("Headphone stand", daysAgo: 0, from: 14, 5, lasting: 124, .finished, [orange], grams: 64, cost: 1.28),
        job(longName, daysAgo: 1, from: 16, 40, lasting: 100, .finished, [black], grams: 46, cost: 0.92),
        job("Screw box", daysAgo: 1, from: 11, 20, lasting: 38, .failed, [.init(name: "PETG", colorHex: "3B7BD8")], percent: 30, grams: 46, cost: 0.28),
        job("Cable clips", daysAgo: 2, from: 20, 10, lasting: 52, .finished, [.init(name: "PLA", colorHex: "ECEDE8")], grams: 12),
        job("Twisted vase", daysAgo: 3, from: 9, 41, lasting: 14, .cancelled, [.init(name: "PLA", colorHex: "F2722B"), .init(name: "PLA", colorHex: "EDEDEA")], percent: 10, grams: 50, cost: 0.1),
        job("Door hook", daysAgo: 4, from: 18, 0, lasting: nil, .unknown, [orange]),
        job("Cable rail", daysAgo: 5, from: 15, 30, lasting: 71, .finished, ["8E9089", "3B7BD8", "000000", "F2C94C", "C0392B"].map { .init(name: "PLA", colorHex: $0) }, grams: 118.4, cost: 3.18),
        job("Key ring", daysAgo: 400, from: 10, 0, lasting: 25, .finished, []),
    ]

    // MARK: Prints not counted

    private static func uncounted(_ name: String, daysAgo: Int, _ grams: Double, _ result: JobRecord.Result = .finished, isBefore: Bool = false) -> UncountedPrint {
        UncountedPrint(job: job(name, daysAgo: daysAgo, from: 11, 20, lasting: 38, result, [.init(name: "PETG", colorHex: "2B6FE0")], percent: 30, grams: grams), grams: grams, isBeforeEntry: isBefore)
    }

    static let uncounted = [uncounted("Screw box", daysAgo: 0, 28), uncounted("Cable clips", daysAgo: 1, 21), uncounted("Door hook", daysAgo: 2, 12)]
    /// A long name and "about", then the same one with the longest mention.
    static let longEstimate = uncounted(longName, daysAgo: 1, 146, .cancelled), longEstimateBefore = uncounted(longName, daysAgo: 400, 1146, .failed, isBefore: true)
    static let longUncounted = [
        uncounted[0], uncounted("Twisted vase", daysAgo: 1, 14, .failed), uncounted(longName, daysAgo: 2, 46), uncounted("Headphone stand", daysAgo: 5, 64, isBefore: true),
        uncounted("Cable rail", daysAgo: 6, 18, .failed, isBefore: true), uncounted("Door hook", daysAgo: 8, 12, isBefore: true), uncounted("Screw box", daysAgo: 9, 28, isBefore: true),
    ]
    // MARK: History of a spool

    private static func note(_ kind: SpoolNote.Kind, _ grams: Double, daysAgo: Int, _ hour: Int = 15) -> SpoolEvent {
        SpoolEvent(SpoolNote(kind, grams, date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: at(hour, 0))!), index: daysAgo)
    }

    /// Saved with today's app: everything is there, from the start.
    static let events = [
        SpoolEvent(uncounted("Cable rail", daysAgo: 0, 28).job, withdrawn: 28), note(.used, 58, daysAgo: 1), SpoolEvent(longUncounted[1].job, withdrawn: 14), note(.saved, 960, daysAgo: 2),
    ]
    static let longEvents = [
        SpoolEvent(uncounted("Cable rail", daysAgo: 0, 28).job, withdrawn: 28), note(.used, 58, daysAgo: 1), SpoolEvent(longUncounted[1].job, withdrawn: 14), SpoolEvent(longUncounted[2].job, withdrawn: 46),
        note(.weight, 1006, daysAgo: 3), SpoolEvent(longUncounted[3].job, withdrawn: nil), SpoolEvent(longUncounted[4].job, withdrawn: 18), SpoolEvent(longUncounted[5].job, withdrawn: 0),
    ]
    /// The longest name, with the longest result and weight.
    static let wideEvents = [SpoolEvent(longEstimate.job, withdrawn: 1146), SpoolEvent(longEstimateBefore.job, withdrawn: 146)]
    static func detailed(_ spool: FilamentSpool) -> FilamentSpool { spool.saved(SpoolNote(.saved, 960, date: at(15, 0))) }

    static let manyUncounted = (0..<128).map { uncounted("Vase", daysAgo: $0, 96.875) }

    /// "Door hook" and "Cable clips" do not have theirs: they show the ring.
    @MainActor static func uncountedImage(_ job: JobRecord) -> FileImage? {
        let piece = switch job.name {
        case "Screw box": Pieces.box
        case "Twisted vase": Pieces.vase
        case "Cable rail": Pieces.rail
        case longName: Pieces.stand
        default: nil as FileImage?
        }
        return piece?.painted("2B6FE0")
    }

    /// The summary, with fixed dates: twelve prints in December, ten in January, none in February.
    static let february = Calendar.current.date(from: DateComponents(year: 2027, month: 2, day: 10))!

    private static func month(_ year: Int, _ month: Int, minutes: Int, _ list: [(JobRecord.Result, Int, Double?, Double?)]) -> [JobRecord] {
        list.enumerated().map { i, job in
            let start = Calendar.current.date(from: DateComponents(year: year, month: month, day: i + 2, hour: 14))!
            return JobRecord(name: "Vase", start: start, end: start.addingTimeInterval(Double(minutes) * 60), result: job.0, materials: [black], percent: job.1, grams: job.2, cost: job.3)
        }
    }

    static let months = month(2026, 12, minutes: 80, [(.failed, 50, 48, 0.48), (.cancelled, 10, 50, 0.1), (.cancelled, 10, 50, 0.1)] + Array(repeating: (.finished, 100, 40, 0.8), count: 6)
        + Array(repeating: (.finished, 100, nil, nil), count: 3)) + month(2027, 1, minutes: 86, [(.failed, 50, 52, 0.52)] + Array(repeating: (.finished, 100, 40, 0.8), count: 9))
    /// Weights, but no price typed.
    static let unpriced = month(2027, 2, minutes: 95, Array(repeating: (.finished, 100, 40, nil), count: 3))
    /// Everything that can be missing at once.
    static let gaps = month(2027, 2, minutes: 95, [(.cancelled, 40, 60, 0.48), (.cancelled, 10, 50, nil), (.unknown, 60, 30, nil), (.failed, 20, nil, nil), (.finished, 100, 40, nil), (.finished, 100, 120, 2.99)])

    /// Only the first two have their image: the others show the ring.
    @MainActor static func image(_ job: JobRecord) -> FileImage? {
        let piece = job.id == jobs[0].id ? Pieces.vase : job.id == jobs[1].id ? Pieces.stand : nil
        return PieceColor(job).flatMap { piece?.painted($0) } ?? piece
    }

    // MARK: Other machines

    @MainActor static let enclosed = with(printing) {
        $0.machine = .p1s
        $0.printerName = "P1S"
        $0.preview = nil
        $0.report.chamber = Temperature(current: 41, target: nil)
        $0.report.amsUnits = manyUnits
        $0.report.source = .ams(unit: 1, slot: 2)
        $0.report.filament = Filament(material: "ASA", colorHex: "2E8B57", source: .ams(unit: 1, slot: 2))
    }

    @MainActor static func plugged(_ machine: Machine, _ name: String, _ units: [AMSUnit]) -> PanelState {
        with(heating) {
            ($0.machine, $0.printerName, $0.report.amsUnits, $0.camera, $0.light) = (machine, name, units, .ready, PrinterLight(isOn: false))
            if machine.hasTwoNozzles { $0.report.nozzles = [NozzleFeed(side: .left, source: nil, spool: Spool(), temperature: Temperature(current: 28, target: 0)), NozzleFeed(side: .right, source: nil, spool: Spool(), temperature: $0.report.nozzle)] }
        }
    }

    /// The AMS 3H of an H3C: five places in front, four behind, one of them empty.
    static let rack = AMSUnit(id: 32, kind: .rack3H, slots: ["F2F2F0", "1F8A4C", "2B62C9", "E2572B", "E0A13A", nil, "2B2B2B", "8E3A86", "C7C7C7"].enumerated().map { place, color in
        color.map { slot(place, "PLA", $0, active: false) } ?? AMSSlot(id: place, isEmpty: true)
    })

    static let manyUnits = [
        AMSUnit(id: 0, kind: .ams, slots: lite(active: nil).slots),
        AMSUnit(id: 1, kind: .ams, slots: [slot(0, "PLA-CF", "3A3A3C", active: false, remaining: 100), slot(1, "PETG", "F2C94C", active: false, remaining: 64),
                                           slot(2, "ASA", "2E8B57", active: true, remaining: 35), slot(3, "PA6-GF", "B0B0B0", active: false)]),
        AMSUnit(id: 128, kind: .ht, slots: [slot(0, "TPU", "C0392B", active: false)]),
    ]

    @MainActor static let twoNozzles = with(enclosed) {
        ($0.machine, $0.printerName) = (.h2d, "H2D")
        let tip = NozzleTip(diameter: 0.4, material: .hardened)
        $0.report.nozzles = [NozzleFeed(side: .left, source: .external, spool: Spool(material: "PVA", colorHex: "F5F0DC"), temperature: Temperature(current: 170, target: 170), tip: tip),
                             NozzleFeed(side: .right, source: .ams(unit: 1, slot: 2), spool: Spool(material: "ASA", colorHex: "2E8B57"), temperature: $0.report.nozzle, tip: tip, isWorking: true)]
        $0.report.externalSpools = [ExternalSpool(side: .right, spool: Spool(material: "TPU", colorHex: "8A8D96"), isInUse: false),
                                    ExternalSpool(side: .left, spool: Spool(material: "PVA", colorHex: "F5F0DC"), isInUse: false)]
    }

    /// Two nozzles, two external spools, no AMS.
    @MainActor static let twoExternals = with(twoNozzles) {
        $0.report.amsUnits = []
        $0.report.source = .external
        $0.report.filament = Filament(material: "TPU", colorHex: "C0392B", isTransparent: false, source: .external)
        ($0.report.nozzles[1].source, $0.report.nozzles[1].spool) = (.external, Spool(material: "TPU", colorHex: "C0392B"))
        $0.report.externalSpools = [ExternalSpool(side: .right, spool: Spool(material: "TPU", colorHex: "C0392B"), isInUse: true),
                                    ExternalSpool(side: .left, spool: Spool(material: "PVA", colorHex: "F5F0DC"), isInUse: false)]
    }

    // MARK: Adding and settings

    /// Invented serial numbers and addresses.
    static let mini = PrinterDiscovery.Found(serial: "0300AA000000001", host: "192.168.0.2", name: nil, model: .detect(announced: "N1", serial: ""))
    static let many: [PrinterDiscovery.Found] = [
        mini, .init(serial: "0300AA000004821", host: "192.168.0.3", name: "Workshop", model: .detect(announced: "N1", serial: "")),
        .init(serial: "01P0AA000000002", host: "192.168.0.4", name: "Desk", model: .detect(announced: "C12", serial: "")),
    ]
    static let saved = mini.asSaved
    static let savedMany = many.map(\.asSaved)
}

extension PrinterReport {
    mutating func color(_ hex: String) {
        filament?.colorHex = hex
        amsUnits?[0].slots[0].spool.colorHex = hex
    }

    /// No AMS: only the spool holder.
    mutating func external(_ material: String, _ hex: String, isInUse: Bool) {
        source = .external
        filament = Filament(material: material, colorHex: hex, source: .external)
        amsUnits = []
        externalSpools = [ExternalSpool(spool: Spool(material: material, colorHex: hex), isInUse: isInUse)]
    }
}

extension FileImage {
    /// For the examples.
    func painted(_ hex: String) -> FileImage {
        PieceColor(JobRecord(name: nil, start: nil, end: nil, result: .finished, materials: [.init(name: "PLA", colorHex: hex)])).map(painted) ?? self
    }
}

/// Example parts, drawn in code on a transparent background like the images of real files. Never in the normal app.
@MainActor
enum Pieces {
    static let vase = render(color: "E8743B") { root, material in
        let g = Meshes.vase(progress: 1, height: 12, radius: 4.4)!
        g.materials = [material]
        root.addChildNode(SCNNode(geometry: g))
    }

    static let stand = render(color: "1C1C1C") { root, material in
        func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ p: SCNVector3, tilt: CGFloat = 0) {
            let node = SCNNode(geometry: SCNBox(width: w, height: h, length: l, chamferRadius: 0.1))
            node.geometry!.materials = [material]
            node.position = p
            node.eulerAngles.x = tilt
            root.addChildNode(node)
        }
        box(8, 0.8, 9, SCNVector3(0, 0.4, 0))
        box(8, 10, 0.8, SCNVector3(0, 5, -2.6), tilt: -0.3)
        box(8, 1.8, 0.8, SCNVector3(0, 1.2, 4.1))
    }

    static let box = render(color: "1C1C1C") { root, material in
        func wall(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ p: SCNVector3) {
            let node = SCNNode(geometry: SCNBox(width: w, height: h, length: l, chamferRadius: 0.1))
            node.geometry!.materials = [material]
            node.position = p
            root.addChildNode(node)
        }
        wall(14, 0.5, 10, SCNVector3(0, 3, 0))
        for z in [-4.8, 4.8] { wall(14, 4, 0.5, SCNVector3(0, 5, z)) }
        for x in [-6.8, 0, 6.8] { wall(0.5, 4, 10, SCNVector3(x, 5, 0)) }
    }

    static let rail = render(color: "1C1C1C") { root, material in
        func side(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ p: SCNVector3) {
            let node = SCNNode(geometry: SCNBox(width: w, height: h, length: l, chamferRadius: 0.05))
            node.geometry!.materials = [material]
            node.position = p
            root.addChildNode(node)
        }
        side(1.8, 0.3, 21, SCNVector3(0, 4, 0))
        for x in [-0.8, 0.8] { side(0.25, 1.5, 21, SCNVector3(x, 4.7, 0)) }
    }

    /// Fine details: two sizes of raised text and ribs of one millimetre, to see whether they can still be read once the part is repainted.
    static let badge = render(color: "E8743B") { root, material in
        func add(_ g: SCNGeometry, _ p: SCNVector3, flat: Bool = false) {
            g.materials = [material]
            let node = SCNNode(geometry: g)
            node.position = p
            if flat { node.eulerAngles.x = -.pi / 2 }
            root.addChildNode(node)
        }
        func text(_ string: String, size: CGFloat, x: CGFloat, z: CGFloat) {
            let g = SCNText(string: string, extrusionDepth: 0.35)
            g.font = NSFont.systemFont(ofSize: size, weight: .bold)
            g.flatness = 0.05
            add(g, SCNVector3(x, 4.3, z), flat: true)
        }
        add(SCNBox(width: 17, height: 0.6, length: 11, chamferRadius: 0.15), SCNVector3(0, 4, 0))
        text("Spool", size: 4, x: -7.6, z: 0.6)
        text("workshop 2026", size: 1.7, x: -7.4, z: 2.6)
        for i in 0..<14 { add(SCNBox(width: 0.25, height: 0.5, length: 1.6, chamferRadius: 0), SCNVector3(-7.2 + CGFloat(i) * 1.1, 4.5, 4)) }
    }

    /// An image without transparency, as some other programs write them.
    static let opaque: FileImage? = {
        guard let context = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: 0.2, green: 0.35, blue: 0.5, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        context.setFillColor(CGColor(red: 0.95, green: 0.8, blue: 0.3, alpha: 1)); context.fillEllipse(in: CGRect(x: 60, y: 60, width: 136, height: 136))
        return context.makeImage().flatMap(FileImage.init)
    }()

    private static func render(color: String, _ build: (SCNNode, SCNMaterial) -> Void) -> FileImage? {
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = Materials.studio
        scene.lightingEnvironment.intensity = 0.7
        build(scene.rootNode, Materials.plastic(NSColor(filamentHex: color)!, roughness: 0.5))
        let light = SCNNode()
        light.light = SCNLight()
        light.light!.type = .directional
        light.light!.intensity = 900
        light.position = SCNVector3(-20, 40, 30)
        light.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(light)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera!.usesOrthographicProjection = true
        camera.camera!.orthographicScale = 10
        camera.position = SCNVector3(22, 26, 40)
        camera.look(at: SCNVector3(0, 5, 0))
        scene.rootNode.addChildNode(camera)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice())
        renderer.scene = scene
        renderer.pointOfView = camera
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: 512, height: 512), antialiasingMode: .multisampling4X)
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap(FileImage.init)
    }
}

/// The image of a camera, drawn in code and at the size of the one of the A1 mini: a bed, a part, a toolhead, a blurred background.
/// For captures and trials only. Never a real image.
@MainActor
enum FakeCamera {
    static let empty = live(nil)
    static let stand = live { box in
        box(66, 4, 70, SCNVector3(0, 2, 0), 0)
        box(66, 78, 5, SCNVector3(0, 38, -18), -0.3)
        box(66, 14, 6, SCNVector3(0, 8, 32), 0)
    }
    static let box = live { box in
        box(96, 3, 70, SCNVector3(0, 1.5, 0), 0)
        for z in [-33.5, 33.5] { box(96, 24, 3, SCNVector3(0, 12, z), 0) }
        for x in [-46.5, 0, 46.5] { box(3, 24, 70, SCNVector3(x, 12, 0), 0) }
    }

    private typealias Box = (CGFloat, CGFloat, CGFloat, SCNVector3, CGFloat) -> Void

    private static func live(_ piece: ((Box) -> Void)?) -> CameraFeed.State {
        picture(piece).map { .live(CameraImage($0)) } ?? .silent
    }

    private static func picture(_ piece: ((Box) -> Void)?) -> CGImage? {
        let size = CGSize(width: 1680, height: 1080), scene = SCNScene(), root = scene.rootNode
        scene.background.contents = wall(size)
        scene.lightingEnvironment.contents = Materials.studio
        scene.lightingEnvironment.intensity = 0.5
        func add(_ geometry: SCNGeometry, _ color: UInt32, _ place: SCNVector3, tilt: CGFloat = 0) {
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = NSColor(Color(hex: color))
            material.roughness.contents = 0.75
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = place
            node.eulerAngles.x = tilt
            root.addChildNode(node)
        }
        func block(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ color: UInt32, _ place: SCNVector3) {
            add(SCNBox(width: w, height: h, length: l, chamferRadius: 1.5), color, place)
        }
        block(188, 6, 188, 0x808184, SCNVector3(0, -3, 0))
        block(26, 330, 36, 0x9C9B98, SCNVector3(118, 120, -70))
        block(300, 16, 14, 0xAAA9A6, SCNVector3(-20, 128, -62))
        block(38, 56, 34, 0xCFCECB, SCNVector3(-6, 132, -40))
        block(24, 12, 22, 0x3E3E40, SCNVector3(-6, 98, -40))
        add(SCNCone(topRadius: 7, bottomRadius: 1.4, height: 9), 0xC9A25C, SCNVector3(-6, 88, -40))
        piece? { w, h, l, place, tilt in add(SCNBox(width: w, height: h, length: l, chamferRadius: 1), 0x1A1A1A, place, tilt: tilt) }

        let lamp = SCNNode()
        lamp.light = SCNLight()
        lamp.light!.type = .directional
        lamp.light!.intensity = 700
        lamp.light!.castsShadow = true
        lamp.light!.shadowRadius = 14
        lamp.light!.shadowSampleCount = 24
        lamp.light!.shadowColor = NSColor.black.withAlphaComponent(0.55)
        lamp.light!.orthographicScale = 260
        lamp.position = SCNVector3(-120, 260, 90)
        lamp.look(at: SCNVector3Zero)
        root.addChildNode(lamp)
        let eye = SCNNode()
        eye.camera = SCNCamera()
        eye.camera!.fieldOfView = 34
        eye.camera!.zFar = 2000
        eye.camera!.vignettingIntensity = 0.7
        eye.camera!.vignettingPower = 0.8
        eye.position = SCNVector3(-190, 250, 330)
        eye.look(at: SCNVector3(4, 34, 0))
        root.addChildNode(eye)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice())
        renderer.scene = scene
        renderer.pointOfView = eye
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X).cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    /// The background, blurred: three flat shapes on a gradient.
    private static func wall(_ size: CGSize) -> CGImage? {
        let view = ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0x5A5C60), Color(hex: 0x232427)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(Color(hex: 0x8D9095)).opacity(0.5).frame(width: 380, height: 420).offset(x: 110, y: -30).blur(radius: 40)
            Rectangle().fill(Color(hex: 0x1C1D20)).opacity(0.8).frame(width: 320, height: 460).offset(x: 1230, y: 90).blur(radius: 40)
            Rectangle().fill(Color(hex: 0x2B2C2F)).frame(width: 1800, height: 560).offset(x: -60, y: 640).blur(radius: 40)
        }
        return ImageRenderer(content: view.frame(width: size.width, height: size.height).clipped()).cgImage
    }
}
