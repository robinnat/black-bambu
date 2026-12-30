import BambuLAN
import XCTest
@testable import BlackBambuCore

/// The preparation: what the machine pushes with the toolhead still, and that the weight of the file does not count.
final class StartupTests: XCTestCase {
    /// An invented program: no machine runs it. Only the words the app looks for are real, the quantities, the stages and the conditions are ours.
    static let program = """
    ; filament_density: 1.30,1.21
    ; filament_diameter: 1.75,1.75
    ; machine_end_gcode = G92 E0\\n{if trial}G1 E11{endif}\\n{if other}\\nG1 E12\\n{endif}\\nG1 E-0.6\\nM620 S255\\nG1 E7\\nM621 S255\\nG1 E{unknown}\\nG1 E2.6
    ; machine_start_gcode = G1 E900
    G90 ; also counts the filament from zero
    M83 ; so this one comes after
    G1 E-2 ; pulled back first
    M1002 judge_flag trial_flow
    M622 J1 ; only if the flow is measured
        M1002 gcode_claim_action : 33
        G0 X40 E9 ; on the way
        G1 E12 ; on the spot
        M1002 judge_trial_result
        M622 J0 ; a second try, that nothing announces
            G1 E6
        M623
    M623
    M1002 judge_flag trial_level
    M622 J1 ; either this one
        M1002 gcode_claim_action : 31
        G1 E3
    M623
    M1002 judge_flag trial_level
    M622 J0 ; or that one
        M1002 gcode_claim_action : 32
        G1 E5
    M623
    G1 E1.5
    M620 M ; no loading here
    M620 S0A ; loading, with an AMS only
        M1002 gcode_claim_action : 34
        G1 E45
        G1 E-0.7
    M621 S0A
    G1 E0.9
    ; FLUSH_START
    G1 E25
    ; FLUSH_END
    G0 X52 E.2468
    G1 X52 E0.8 ; the toolhead is already there
    M1002 gcode_claim_action : 0

    """
    private static let layers = "; CHANGE_LAYER\nG1 X10 Y10 E100\nG1 E50\n"
    private static let gram = Double.pi * 1.75 * 1.75 / 4 * 1.30 / 1000

    private func mm(_ stages: [Int], _ text: String = StartupTests.program + StartupTests.layers, ams: Bool = false, all: Bool = false) -> Double? {
        StartupProgram(Data(text.utf8), stages: stages)?.pushed(usesAMS: ams, isAll: all)
    }

    func testCountsOnlyWhatIsKnown() throws {
        // On the spot at the end of the start: 0.8. End program: 2.6, minus the 0.6 pulled back.
        let always = 0.8 + 2.0
        // The 2 mm pulled back first are given back by the next pushes: 1.5 gets nothing out, and 0.9 only 0.4.
        XCTAssertEqual(mm([])!, always + 0.4, accuracy: 1e-9)
        // The toolhead on the way to the measure of the flow gives them back: everything after it counts.
        XCTAssertEqual(mm([31, 7, 33, 34])!, always + 12 + 3 + 1.5 + 0.9, accuracy: 1e-9)
        XCTAssertEqual(mm([32, 33])!, always + 12 + 5 + 1.5 + 0.9, accuracy: 1e-9)
        XCTAssertEqual(mm([31])!, always + 1 + 1.5 + 0.9, accuracy: 1e-9)
        // With an AMS: 45 to load, 0.7 pulled back, and 7 in the end program, which gives the 0.6 back.
        XCTAssertEqual(mm([33], ams: true)!, 12 + 1.5 + 45 + (0.9 - 0.7) + 0.8 + (7 - 0.6) + 2.6, accuracy: 1e-9)
        XCTAssertEqual(mm([], ams: true)!, (45 - 0.5) + (0.9 - 0.7) + 0.8 + (7 - 0.6) + 2.6, accuracy: 1e-9)
        XCTAssertEqual(mm([], all: true)!, always + (12 + 6) + (3 + 5) + 1.5 + 0.9, accuracy: 1e-9)
        let startup = try XCTUnwrap(PlateStartup(Data((Self.program + Self.layers).utf8), stages: [31, 33]))
        XCTAssertEqual(startup.grams, 20.2 * Self.gram, accuracy: 1e-9)
        XCTAssertEqual(Self.gram, 0.003127, accuracy: 1e-6)
    }

    /// A step announced in two places says nothing about the condition.
    func testAStageSaidTwiceProvesNothing() {
        let text = Self.program.replacingOccurrences(of: "after\n", with: "after\nM1002 gcode_claim_action : 33\n") + Self.layers
        XCTAssertEqual(mm([33], text)!, 3.2, accuracy: 1e-9)
    }

    func testAnUnknownProgramSaysNothing() {
        XCTAssertNil(mm([33], Self.program), "the first layer has not been read yet")
        XCTAssertNil(PlateStartup(Data("G28 ; plate 1".utf8), stages: []))
        XCTAssertNil(PlateStartup(Data(), stages: []))
        XCTAssertNil(PlateStartup(Data((Self.program.replacingOccurrences(of: "; filament_density", with: "; other") + Self.layers).utf8), stages: []))
        XCTAssertNil(PlateStartup(Data((Self.program + "G1 E99999\n" + Self.layers).utf8), stages: []), "absurd")
        // Two different filaments: the one the program loads.
        let second = Self.program.replacingOccurrences(of: "S0A", with: "S1A") + Self.layers
        XCTAssertEqual(PlateStartup(Data(second.utf8), stages: [])!.grams, 3.2 * Self.gram / 1.30 * 1.21, accuracy: 1e-9)
        XCTAssertNil(PlateStartup(Data((Self.program.replacingOccurrences(of: "S0A", with: "S9A") + Self.layers).utf8), stages: []))
    }

    // MARK: What is written nowhere

    /// What each of the 16 models writes in its start program, and what it does by itself.
    func testWhatEachMachineWrites() throws {
        func written(_ code: String) -> PlateStartup.Written? { PrinterModel.detect(announced: code, serial: "").startup }
        for code in ["N1", "N2S", "C11", "C12", "BL-P001", "BL-P002", "C13", "O1S", "O1D", "O1E", "O1C", "O1C2", "Bambu Lab A1 mini"] { XCTAssertEqual(written(code), .all, code) }
        for code in ["N10", "N11"] { XCTAssertEqual(written(code), .part, code) }
        for code in ["N7", "N6", "N6-V2", "N9"] { XCTAssertEqual(written(code), .nothing, code) }
        for code in ["N8", "Z9"] { XCTAssertNil(written(code), code) }
        XCTAssertNil(PrinterModel.detect(announced: nil, serial: "").startup)
        XCTAssertEqual(Set(PrinterModel.codes.values).filter { PrinterModel(name: $0, family: .enclosed).startup == nil }, [], "a known model always has its answer")
    }

    func testTheJobSaysIt() throws {
        func read(_ code: String, _ gcode: Data) throws -> (job: JobRecord, served: Int) {
            var state = ReportState(model: .detect(announced: code, serial: ""))
            XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"subtask_name\":\"Vase\",\"gcode_state\":\"RUNNING\",\"stg\":[31,33]}}")))
            let printer = FakeFiles(["/cache/Vase.3mf": file(gcode, after: 400_000)])
            printer.refusesPassages = true
            let plate = try PrinterFiles.plate(XCTUnwrap(PlateRequest(state.report)), in: printer.session())
            var job = JobRecord(name: "Vase", start: nil, end: nil, result: .finished, materials: [])
            (job.usage, job.startup) = (plate.usage, plate.startup)
            // Kept in the history.
            return (try JSONDecoder().decode(JobRecord.self, from: JSONEncoder().encode(job)), printer.served)
        }
        let whole = try read("N1", long), part = try read("N10", long), nothing = try read("N7", long), unknown = try read("Z9", long)
        XCTAssertEqual([whole, part, nothing, unknown].map(\.job.preparation), [.counted, .partly, .unmeasurable, nil])
        XCTAssertEqual([whole, part, nothing, unknown].map(\.job.isPreparationMissing), [false, true, true, false])
        XCTAssertEqual(whole.job.startupGrams, 20.2 * Self.gram, accuracy: 1e-9)
        XCTAssertEqual(part.job.startupGrams, 20.2 * Self.gram, accuracy: 1e-9, "what is written stays counted")
        XCTAssertEqual(nothing.job.usedGrams, 12.34, "no invented weight")
        // Nothing to read there: these machines say it even when the program cannot be read.
        XCTAssertEqual(try read("N7", Data("G28".utf8)).job.preparation, .unmeasurable)
        XCTAssertNil(try read("N1", Data("G28".utf8)).job.preparation)
        XCTAssertLessThanOrEqual(nothing.served, whole.served)
        // Noted before this version: the grams are there, the rest is not guessed.
        let old = try JSONDecoder().decode(PlateStartup.self, from: Data(#"{"grams":1,"gramsWithAMS":2}"#.utf8))
        XCTAssertEqual(old, PlateStartup(grams: 1, gramsWithAMS: 2))
        XCTAssertNil(old.written)
    }

    // MARK: Reading

    private func file(_ gcode: Data, before: Int = 0, after: Int = 0) -> Data {
        var zip = ZipBuilder()
        zip.add("Metadata/slice_info.config", Samples.sliced([1]))
        zip.add("Metadata/plate_1.png", Samples.png, deflate: false)
        if before > 0 { zip.add("Metadata/other.bin", Samples.noise(before, seed: 5), deflate: false) }
        zip.add("Metadata/plate_1.gcode", gcode)
        if after > 0 { zip.add("3D/object.model", Samples.noise(after, seed: 6), deflate: false) }
        return zip.finish()
    }
    /// A real program is much longer than its start.
    private var long: Data {
        Data((Self.program + Self.layers).utf8) + Data((0..<60_000).map { "G1 X\($0 % 180) Y\(($0 * 7) % 180) E.0\($0 % 97)" }.joined(separator: "\n").utf8)
    }

    func testReadWithTheImage() throws {
        let request = try XCTUnwrap(PlateRequest(PrinterReport(print: .object(["subtask_name": .string("Vase"), "stg": .array([.number(31), .number(33)])]))))
        for refuses in [true, false] {
            func read(_ data: Data) throws -> (PlateFile, Int) {
                let printer = FakeFiles(["/cache/Vase.3mf": data])
                printer.refusesPassages = refuses
                return (try PrinterFiles.plate(request, in: printer.session()), printer.served)
            }
            let (whole, served) = try read(file(long, after: 400_000))
            XCTAssertEqual(whole.startup?.grams ?? 0, 20.2 * Self.gram, accuracy: 1e-9)
            XCTAssertEqual(whole.usage?.grams, 12.34)
            XCTAssertLessThan(served, 300_000)
            // Unreadable, unknown or too far: the image and the weight of the file are enough.
            for data in [file(Data("G28".utf8), after: 400_000), file(Samples.noise(900_000, seed: 9), after: 10)] {
                let (plain, _) = try read(data)
                XCTAssertNil(plain.startup)
                XCTAssertEqual(plain.usage?.grams, 12.34)
                XCTAssertFalse(plain.image.isEmpty)
            }
        }
        let far = FakeFiles(["/cache/Vase.3mf": file(long, before: 900_000)])
        far.refusesPassages = true
        XCTAssertNil(try PrinterFiles.plate(request, in: far.session()).startup)
        XCTAssertLessThan(far.served, 30_000 + PrinterFiles.maxExtra + 40_000)
    }
}

/// The preparation in the accounts: a single total everywhere, and two numbers kept.
@MainActor
final class StartupAccountTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let black = SpoolKind(material: "PLA", colorHex: "000000"), white = SpoolKind(material: "PLA", colorHex: "FFFFFF")
    private var history = JobHistory(directory: nil)
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0
    private var job: JobRecord { history.records.last! }

    override func setUp() async throws { store = SpoolStore(directory: nil, history: history) }

    private func send(_ phase: PrintPhase, _ percent: Int, _ kind: SpoolKind, key: String? = "Vase", source: Filament.Source? = nil) {
        clock += 200
        var r = PrinterReport()
        (r.phase, r.jobKey, r.percent, r.remainingMinutes, r.amsUnits, r.source) = (phase, key, percent, 60, [], source)
        if source == nil { r.externalSpools = [ExternalSpool(spool: Spool(material: kind.material, colorHex: kind.colorHex), isInUse: true)] }
        last = r
        history.update(serial: Fixtures.serial, report: r, observedEnd: phase.isWorking ? nil : t0 + clock, now: t0 + clock)
        store.update(serial: Fixtures.serial, report: r, now: t0 + clock)
        store.update(serial: Fixtures.serial, report: r, now: t0 + clock + 20)
    }
    private func weigh() {
        history.edit(job.id) { ($0.usage, $0.startup) = (PlateUsage(grams: 100, filaments: []), PlateStartup(grams: 2, gramsWithAMS: 5)) }
    }
    private func add(_ weight: String) -> UUID {
        store.add(try! SpoolEntry(weight: weight, untouched: nil, full: "1000", price: "10"), serial: Fixtures.serial, report: last, now: t0 + clock)!
    }
    private func remaining(_ id: UUID) -> Double { store.shelf.spools.first { $0.id == id }!.remaining }
    private func close(_ a: Double?, _ b: Double, line: UInt = #line) { XCTAssertEqual(a ?? -999, b, accuracy: 0.0001, line: line) }

    func testOneTotalEverywhere() {
        send(.idle, 0, black, key: nil)
        let id = add("101")
        send(.printing, 10, black)
        weigh()
        close(job.plannedGrams, 102)
        close(store.missing(serial: Fixtures.serial), 1)
        send(.finished, 100, black)
        close(job.usedGrams, 102)
        close(job.usage?.grams, 100)
        close(job.shares?.first?.grams, 102)
        close(job.shares?.first?.withdrawn, 101)
        close(job.cost, 1.02)
        close(MonthSummary(history.records, month: t0).grams, 102)
        XCTAssertEqual(remaining(id), 0)
    }

    /// Stopped at 30%: the preparation is already fully gone.
    func testStoppedHalfway() {
        send(.idle, 0, black, key: nil)
        let id = add("1000")
        send(.printing, 0, black)
        weigh()
        send(.printing, 30, black)
        send(.cancelled, 30, black)
        close(job.usedGrams, 32)
        close(remaining(id), 968)
        // Weighed on the way: the preparation is already in the weight typed.
        send(.printing, 0, black, key: "Other")
        weigh()
        send(.printing, 40, black, key: "Other")
        store.edit(id, try! SpoolEntry(weight: "500", untouched: nil, full: "1000", price: "10"), serial: Fixtures.serial, report: last, now: t0 + clock)
        XCTAssertNil(store.missing(serial: Fixtures.serial))
        send(.finished, 100, black, key: "Other")
        close(remaining(id), 440)
        close(job.cost, 1.02)
    }

    func testTheFirstSpoolGivesIt() {
        send(.idle, 0, white, key: nil)
        let second = add("1000")
        send(.idle, 0, black, key: nil)
        let first = add("1000")
        send(.printing, 0, black)
        weigh()
        send(.printing, 60, black)
        send(.printing, 60, white)
        send(.finished, 100, white)
        close(remaining(first), 1000 - 62)
        close(remaining(second), 1000 - 40)
        close(job.usedGrams, 102)
    }

    /// With an AMS, the loading counts too. Nothing is withdrawn, but the summary sees it.
    func testAMS() {
        store.kiloPrice = 10
        send(.printing, 5, black, source: .ams(unit: 0, slot: 1))
        weigh()
        send(.finished, 100, black, source: .ams(unit: 0, slot: 1))
        close(job.usedGrams, 105)
        close(job.cost, 1.05)
    }
}
