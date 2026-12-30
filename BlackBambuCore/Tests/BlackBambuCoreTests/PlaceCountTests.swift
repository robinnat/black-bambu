import XCTest
@testable import BlackBambuCore

/// The count place by place: filament n of the file, `mapping[n - 1]`, a place, a spool. Written from the documentation, on invented reports.
@MainActor
final class PlaceCountTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = "09400A000000001"
    private var directory: URL!
    private var history: JobHistory!
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0

    /// H2D: filament 1 comes out of the AMS, filament 2 out of the AMS HT.
    private let petg = SpoolPlace(unit: 0, slot: 2), pla = SpoolPlace(unit: 128, slot: 0)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
        (clock, last) = (0, PrinterReport())
        restart()
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func restart(kiloPrice: Double? = nil) {
        history = JobHistory(directory: directory)
        store = SpoolStore(directory: directory, history: history)
        store.kiloPrice = kiloPrice
    }

    private var now: Date { t0 + clock }
    private var job: JobRecord { history.records.last! }

    /// A report of `reports.md`, at this point of the print, and what changes in it.
    private func send(_ phase: PrintPhase, _ percent: Int = 0, from name: String = "h2d", key: String? = "Vase", after seconds: TimeInterval = 20, _ change: (inout PrinterReport) -> Void = { _ in }) {
        clock += seconds
        let codes = ["h2d": "O1D", "h3c": "N10", "p3c-no-ams-composed": "N11", "x2d": "N6", "a1-ams-lite": "N2S"]
        last = try! InventedReports.state(codes[name]!, name).report
        (last.phase, last.percent, last.jobKey, last.jobName, last.remainingMinutes, last.layer) = (phase, percent, key, key, 60, percent)
        change(&last)
        count()
    }

    private func count() {
        history.update(serial: serial, report: last, observedEnd: last.phase.isWorking ? nil : now, now: now)
        store.update(serial: serial, report: last, now: now)
    }

    /// The weight of each filament, as `PlateImages` stores it. The materials are those of the places.
    private func weigh(_ grams: Double?..., types: [String?] = [], colors: [String?] = [], startup: PlateStartup? = nil) {
        let filaments = grams.enumerated().map { PlateUsage.Filament(id: $0 + 1, type: types.isEmpty ? nil : types[$0], colorHex: colors.isEmpty ? nil : colors[$0], grams: $1) }
        history.edit(job.id) { ($0.usage, $0.startup) = (PlateUsage(grams: grams.reduce(0) { $0 + ($1 ?? 0) }, filaments: filaments), startup) }
    }

    private func entry(_ grams: Double, price: Double? = nil) -> SpoolEntry {
        try! SpoolEntry(weight: String(Int(grams)), untouched: nil, full: price == nil ? "" : "1000", price: price.map { String(Int($0)) } ?? "")
    }
    /// Saves the spool of this place, as the printer announces it.
    private func add(_ grams: Double = 1000, at place: SpoolPlace, price: Double? = nil) -> UUID { store.add(entry(grams, price: price), serial: serial, report: last, at: place, now: now)! }
    private func choose(_ id: UUID, at place: SpoolPlace, weight: Double? = nil) { store.choose(id, weight.map { entry($0) }, serial: serial, report: last, at: place, now: now) }
    private func inPlace(_ place: SpoolPlace) -> SpoolShelf.InPlace { store.inPlace(serial: serial, report: last, at: place) }
    private func current(_ place: SpoolPlace) -> UUID? { if case .one(let spool) = inPlace(place) { spool.id } else { nil } }
    private func remaining(_ id: UUID) -> Double { store.shelf.spools.first { $0.id == id }?.remaining ?? -1 }
    private func close(_ a: Double?, _ b: Double, _ text: String = "", line: UInt = #line) { XCTAssertEqual(a ?? -999, b, accuracy: 0.0001, text, line: line) }
    private func kind(_ material: String, _ color: String) -> Spool { Spool(material: material, colorHex: color) }

    private static func slot(_ report: inout PrinterReport, _ place: SpoolPlace, _ spool: Spool?) {
        let i = report.amsUnits!.firstIndex { $0.id == place.unit }!, k = report.amsUnits![i].slots.firstIndex { $0.id == place.slot }!
        (report.amsUnits![i].slots[k].isEmpty, report.amsUnits![i].slots[k].spool) = (spool == nil, spool ?? Spool())
    }

    // MARK: Reading

    func testPlaceOfEachFilament() throws {
        func read(_ code: String, _ name: String, _ changes: [String: Any] = [:]) throws -> PrinterReport { try InventedReports.state(code, name, changes: changes).report }
        let h2d = try read("O1D", "h2d")
        XCTAssertEqual(h2d.mapping, [petg, pla])
        XCTAssertEqual(h2d.feeding, petg)
        XCTAssertEqual(try read("N6", "x2d").mapping, [SpoolPlace(unit: 0, slot: 1), .external])
        XCTAssertEqual(try read("O1C", "h2c").mapping, [SpoolPlace(unit: 0, slot: 0), SpoolPlace(unit: 0, slot: 1), SpoolPlace(unit: 254, slot: 0)])
        let h3c = try read("N10", "h3c")
        XCTAssertEqual(h3c.mapping, [SpoolPlace(unit: 32, slot: 0), SpoolPlace(unit: 254, slot: 0), SpoolPlace(unit: 32, slot: 2)])
        XCTAssertEqual(h3c.feeding, SpoolPlace(unit: 254, slot: 0))
        XCTAssertEqual(h3c.announcement(at: SpoolPlace(unit: 254, slot: 0)), .spool(SpoolSignature(SpoolKind(material: "PLA", colorHex: "E8743B"))), "tool holder 2, not the left one")
        XCTAssertEqual(try read("N9", "a2l").mapping, [SpoolPlace(unit: 16, slot: 2)])
        // A filament that is not used keeps its rank. At rest, everything is at 65535: nothing is said.
        XCTAssertEqual(try read("O1D", "h2d", ["mapping": [65535, 259, "32768"]]).mapping, [nil, SpoolPlace(unit: 1, slot: 3), pla])
        for nothing: Any in [[65535, 65535], [Int](), "2"] { XCTAssertNil(try read("O1D", "h2d", ["mapping": nothing]).mapping) }
        XCTAssertNil(try read("N2S", "a1-ams-lite").mapping, "the old machines do not give it")
    }

    /// A spool holder has no sensor: the TPU set one day on the H2D is not looked for as long as it is not used.
    func testExternalSpoolCountsOnlyWhenUsed() throws {
        let h2d = try InventedReports.state("O1D", "h2d").report
        XCTAssertTrue(h2d.hasSeveralPlaces)
        XCTAssertEqual(Set(h2d.announced.keys.filter { h2d.announced[$0]?.signature != nil }), [petg, pla])
        XCTAssertNil(h2d.announced[.external])
        XCTAssertEqual(h2d.announced[SpoolPlace(unit: 0, slot: 0)], .empty)
        let h3c = try InventedReports.state("N10", "h3c").report
        XCTAssertEqual(Set(h3c.announced.keys.filter { $0.unit > 246 }), [SpoolPlace(unit: 254, slot: 0), SpoolPlace(unit: 248, slot: 0)], "tool holder 2 is in use, and the toolhead of 8 has its filament")
        // An A1 mini without an AMS: a single spool, nothing goes through here.
        var a1mini = ReportState()
        XCTAssertTrue(a1mini.apply(Fixtures.a1miniPrinting))
        XCTAssertFalse(a1mini.report.hasSeveralPlaces)
        XCTAssertNotNil(SpoolSignature(a1mini.report))
    }

    // MARK: Withdrawing

    func testEachFilamentOnItsSpool() {
        send(.idle, key: nil)
        let black = add(800, at: petg, price: 30), white = add(500, at: pla, price: 20)
        send(.preparing(nil))
        weigh(40, 10, types: ["PETG", "PLA"])
        send(.printing, 50)
        XCTAssertEqual([remaining(black), remaining(white)], [800, 500], "nothing is withdrawn before the end")
        XCTAssertEqual(job.shares, [])
        for _ in 0..<3 { send(.finished, 100) }
        close(remaining(black), 760)
        close(remaining(white), 490)
        close(job.cost, 1.2 + 0.2)
        XCTAssertEqual(job.shares?.map(\.filament), [1, 2])
        XCTAssertEqual(job.shares?.map(\.spool), [black, white])
        XCTAssertEqual(job.shares?.map(\.withdrawn), [40, 10])
        XCTAssertFalse(job.isEstimate, "each weight is written in the file")
        XCTAssertNil(job.parts)
        // The restarted app still sees the same finished print.
        restart()
        for _ in 0..<3 { send(.finished, 100) }
        close(remaining(black), 760)
        close(remaining(white), 490)
        XCTAssertEqual(store.events(black).count, 2, "the saving and the print")
        // Another one counts again.
        send(.printing, 1, key: "Other")
        weigh(5, 5)
        send(.finished, 100, key: "Other")
        close(remaining(black), 755)
        close(remaining(white), 485)
    }

    /// Closed during the whole print, the app finds its places again at the end.
    func testClosedDuringThePrint() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.preparing(nil))
        weigh(40, 10)
        restart()
        send(.finished, 100, after: 3000)
        close(remaining(black), 760)
        close(remaining(white), 490)
    }

    /// Stopped between writing the weights and writing the history: the print still seems to be running.
    func testStoppedBetweenTheTwoFiles() throws {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(40, 10)
        send(.printing, 99)
        let file = directory.appendingPathComponent("historique.json"), before = try Data(contentsOf: file)
        send(.finished, 100)
        try before.write(to: file)
        restart()
        XCTAssertEqual(job.result, .running)
        XCTAssertNotNil(job.parts)
        send(.finished, 100)
        close(remaining(black), 760)
        close(remaining(white), 490)
        XCTAssertEqual(job.shares?.map(\.withdrawn), [40, 10])
        XCTAssertNil(job.parts)
    }

    /// Two spools in the module, one on tool holder 2. The one of tool holder 1 gave nothing.
    func testToolHolders() {
        let first = SpoolPlace(unit: 32, slot: 0), second = SpoolPlace(unit: 254, slot: 0), third = SpoolPlace(unit: 32, slot: 2)
        send(.printing, 1, from: "h3c")
        let ids = [add(300, at: first), add(200, at: second), add(100, at: third)], other = add(900, at: .external)
        // Typed at 1%: weighed at that moment, the first hundredth is already in it.
        weigh(20, 30, 40, types: ["PLA", "PLA", "PLA"])
        send(.finished, 100, from: "h3c")
        close(remaining(ids[0]), 300 - 19.8)
        close(remaining(ids[1]), 200 - 29.7)
        close(remaining(ids[2]), 100 - 39.6)
        XCTAssertEqual(remaining(other), 900)
        XCTAssertEqual(job.shares?.map(\.grams), [20, 30, 40])
    }

    func testP3CWithoutAMS() {
        let place = SpoolPlace(unit: 253, slot: 0)
        send(.printing, 0, from: "p3c-no-ams-composed")
        let abs = add(300, at: place)
        weigh(20)
        send(.finished, 100, from: "p3c-no-ams-composed")
        close(remaining(abs), 280)
    }

    /// Two filaments of the file on the same spool.
    func testTwoFilamentsFromOnePlace() {
        send(.idle, key: nil)
        let black = add(800, at: petg)
        send(.printing, 1) { $0.mapping = [self.petg, self.petg] }
        weigh(40, 10)
        send(.finished, 100) { $0.mapping = [self.petg, self.petg] }
        close(remaining(black), 750)
        XCTAssertFalse(job.isEstimate)
    }

    func testStoppedAtFortyPercent() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        var startup = PlateStartup(grams: 1, gramsWithAMS: 2)
        startup.filament = 2
        weigh(40, 10, startup: startup)
        send(.printing, 40)
        send(.cancelled, 40)
        close(remaining(black), 800 - 16)
        close(remaining(white), 500 - 4 - 2, "the preparation comes from the filament loaded first")
        close(job.usedGrams, 22)
        XCTAssertTrue(job.isEstimate)
    }

    /// The program does not say which filament it loads: the preparation is withdrawn from no spool, but it has a cost.
    func testUnknownFirstFilament() {
        restart(kiloPrice: 10)
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(40, 10, startup: PlateStartup(grams: 1, gramsWithAMS: 2))
        send(.finished, 100)
        close(remaining(black), 760)
        close(remaining(white), 490)
        close(job.cost, 0.52)
        // A single filament: it is that one, without hesitation.
        send(.printing, 1, key: "Other")
        weigh(40, nil, startup: PlateStartup(grams: 1, gramsWithAMS: 2))
        send(.finished, 100, key: "Other")
        close(remaining(black), 760 - 42)
    }

    // MARK: Withdrawing nothing

    /// Several filaments and no list: nothing leaves. The print waits among those that are not counted, from what the file says.
    func testNothingWithoutAMapping() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1) { $0.mapping = nil }
        weigh(40, 10, types: ["PETG", "PLA"], colors: ["000000", "FFFFFF"])
        send(.printing, 60) { $0.mapping = nil }
        XCTAssertEqual(store.uses(serial: serial), [])
        send(.finished, 100) { $0.mapping = nil }
        XCTAssertEqual([remaining(black), remaining(white)], [800, 500])
        XCTAssertNil(job.parts)
        XCTAssertEqual(job.shares?.map(\.spool), [nil, nil])
        XCTAssertEqual(store.uncounted(black).map(\.grams), [40])
        XCTAssertEqual(store.uncounted(white).map(\.grams), [10])
        XCTAssertEqual(job.filaments, job.materials)
        // The file does not say the colours: nothing is guessed.
        send(.printing, 1, key: "Other") { $0.mapping = nil }
        weigh(40, 10, types: ["PETG", "PLA"])
        send(.finished, 100, key: "Other") { $0.mapping = nil }
        XCTAssertEqual(job.shares, [])
    }

    // MARK: Without the list, a single filament

    private let tray = SpoolPlace(unit: 0, slot: 2), beside = SpoolPlace(unit: 0, slot: 0)
    private func a1(_ phase: PrintPhase, _ percent: Int = 0, key: String? = "A1", _ change: (inout PrinterReport) -> Void = { _ in }) { send(phase, percent, from: "a1-ams-lite", key: key, change) }

    /// A file with a single filament, a single place since the start, linked: its grams leave its spool, only once.
    func testAloneFromStartToEnd() {
        a1(.idle, key: nil)
        let red = add(800, at: tray, price: 20)
        // During the preparation, it is still the spool of the previous print.
        a1(.preparing(nil)) { $0.feeding = self.beside }
        a1(.printing, 1)
        weigh(40, types: ["PETG"], startup: PlateStartup(grams: 1, gramsWithAMS: 2))
        a1(.printing, 50)
        XCTAssertEqual(store.uses(serial: serial), [SpoolShelf.Use(place: tray, grams: 42)])
        restart()
        // At the end, the A1 puts its filament away: nothing is loaded any more.
        a1(.printing, 100) { $0.feeding = nil }
        XCTAssertEqual(remaining(red), 800)
        for _ in 0..<3 { a1(.finished, 100) { $0.feeding = nil } }
        close(remaining(red), 758)
        XCTAssertEqual(job.shares?.map(\.filament), [1])
        XCTAssertEqual(job.shares?.map(\.withdrawn), [42])
        close(job.cost, 0.84)
        XCTAssertFalse(job.isEstimate)
        XCTAssertNil(job.parts)
        XCTAssertEqual(store.uncounted(red), [])
        restart()
        a1(.finished, 100)
        close(remaining(red), 758)
    }

    /// The number of the filament in the file is not always 1.
    func testAloneWithAnotherNumber() {
        a1(.printing, 0)
        let red = add(800, at: tray)
        history.edit(job.id) { $0.usage = PlateUsage(grams: 40, filaments: [PlateUsage.Filament(id: 3, type: "PETG", grams: nil)]) }
        a1(.printing, 1)
        a1(.finished, 100)
        close(remaining(red), 760)
        XCTAssertEqual(job.shares?.map(\.filament), [3])
    }

    /// Each missing condition: nothing is withdrawn, no shortage is announced, and the print is offered once, in full.
    private func isLeftUncounted(_ name: String, grams: Double = 100, line: UInt = #line, _ print: () -> Void) {
        a1(.idle, key: nil)
        let red = store.shelf.spools.first?.id ?? add(60, at: tray)
        print()
        XCTAssertNil(store.missing(serial: serial), name, line: line)
        XCTAssertNil(store.takeShortage(serial: serial), name, line: line)
        a1(.finished, 100, key: name)
        XCTAssertEqual(remaining(red), 60, name, line: line)
        XCTAssertEqual(job.shares?.map(\.spool), [nil], name, line: line)
        XCTAssertEqual(store.uncounted(red).first?.job.name, name, line: line)
        close(store.uncounted(red).first?.grams, grams, name, line: line)
    }

    func testAloneButTwoFilamentsInTheFile() {
        a1(.idle, key: nil)
        let red = add(60, at: tray)
        a1(.printing, 1)
        weigh(100, 5, types: ["PETG", "PETG"], colors: ["C8102E", "FFFFFF"])
        a1(.printing, 50)
        XCTAssertNil(store.missing(serial: serial))
        a1(.finished, 100)
        XCTAssertEqual(remaining(red), 60)
        XCTAssertEqual(store.uncounted(red).map(\.grams), [100])
    }

    func testAloneButTheTrayMoved() {
        isLeftUncounted("Place changed") {
            a1(.printing, 1, key: "Place changed")
            weigh(100, types: ["PETG"])
            XCTAssertEqual(store.uses(serial: serial).map(\.missing), [40], "as long as it has not moved, the shortage is announced")
            a1(.printing, 60, key: "Place changed") { $0.feeding = self.beside }
            a1(.printing, 90, key: "Place changed")
        }
    }

    func testAloneButTheStartWasNotSeen() {
        isLeftUncounted("Seen on the way") {
            a1(.printing, 30, key: "Seen on the way")
            weigh(100, types: ["PETG"])
            a1(.printing, 60, key: "Seen on the way")
        }
    }

    func testAloneButNoTrayIsGiven() {
        isLeftUncounted("Without a place") {
            for percent in [1, 60] {
                a1(.printing, percent, key: "Without a place") { $0.feeding = nil }
                if percent == 1 { history.edit(job.id) { $0.usage = PlateUsage(grams: 100, filaments: [PlateUsage.Filament(id: 1, type: "PETG", colorHex: "C8102E", grams: 100)]) } }
            }
        }
    }

    func testAloneButNotLinked() {
        a1(.printing, 1)
        weigh(100, types: ["PETG"])
        a1(.printing, 50)
        XCTAssertNil(store.missing(serial: serial))
        a1(.finished, 100)
        let red = add(800, at: tray)
        XCTAssertEqual(remaining(red), 800)
        XCTAssertEqual(store.uncounted(red).map(\.grams), [100])
    }

    /// The file plans PLA, the place announces PETG.
    func testAloneButAnotherMaterial() {
        a1(.idle, key: nil)
        let red = add(60, at: tray)
        a1(.printing, 1)
        weigh(100, types: ["PLA"])
        XCTAssertNil(store.missing(serial: serial))
        a1(.finished, 100)
        XCTAssertEqual(remaining(red), 60)
        XCTAssertEqual(store.uncounted(red), [])
    }

    /// Empty on the way: if the printer goes on elsewhere, nothing was withdrawn. If the same place is filled again, each spool pays its share.
    func testAloneRunsOut() {
        a1(.idle, key: nil)
        let old = add(70, at: tray)
        a1(.printing, 1)
        weigh(100, types: ["PETG"])
        a1(.paused(.filamentRunout), 60) { Self.slot(&$0, self.tray, nil); $0.feeding = nil }
        XCTAssertEqual(remaining(old), 70)
        for _ in 0..<2 { a1(.paused(.filamentRunout), 60) }
        // The same announcement after an empty one: the old spool is the only possible one, it comes back. The person says no.
        let new = add(1000, at: tray)
        a1(.printing, 61)
        a1(.finished, 100)
        close(remaining(old), 10)
        close(remaining(new), 960)
        XCTAssertTrue(job.isEstimate)
    }

    /// The list arrives on the way: it alone counts.
    func testTheMappingWins() {
        a1(.idle, key: nil)
        let red = add(800, at: tray)
        a1(.printing, 1)
        weigh(40, types: ["PLA"])
        XCTAssertNotNil(job.feed)
        a1(.printing, 2) { ($0.mapping, $0.feeding) = ([self.beside], self.beside) }
        XCTAssertNil(job.feed)
        a1(.printing, 50)
        XCTAssertNil(job.feed, "erased by the printer, it stays true")
        a1(.finished, 100)
        XCTAssertEqual(remaining(red), 800)
        XCTAssertEqual(job.shares?.map(\.spool), [nil])
        XCTAssertEqual(job.shares?.first?.kind.colorHex, "FFFFFF")
    }

    // MARK: The shortage

    /// Place by place: what each spool still has to give, minus what is left on it.
    func testShortageByPlace() {
        send(.idle, key: nil)
        let black = add(30, at: petg), white = add(100, at: pla)
        send(.printing, 1)
        XCTAssertEqual(store.uses(serial: serial), [.init(place: petg), .init(place: pla)], "weight of the file unknown")
        var startup = PlateStartup(grams: 1, gramsWithAMS: 2)
        startup.filament = 1
        weigh(40, 120, types: ["PETG", "PLA"], startup: startup)
        XCTAssertEqual(store.uses(serial: serial), [.init(place: petg, grams: 42, missing: 12), .init(place: pla, grams: 120, missing: 20)])
        close(store.missing(serial: serial), 20)
        close(store.takeShortage(serial: serial), 20)
        XCTAssertNil(store.takeShortage(serial: serial), "only once per print")
        // Weighed at 50%: only what is left to print.
        send(.printing, 50)
        store.edit(white, entry(70), serial: serial, report: last, now: now)
        XCTAssertEqual(store.uses(serial: serial).map(\.missing), [12, nil])
        // Taken out of the AMS: the app no longer knows.
        send(.printing, 51) { Self.slot(&$0, self.petg, nil) }
        XCTAssertEqual(store.uses(serial: serial).map(\.missing), [nil, nil])
        XCTAssertEqual(remaining(black), 30)
        send(.finished, 100)
        XCTAssertEqual(store.uses(serial: serial), [])
    }

    func testShortageOfTwoFilamentsOnOneSpool() {
        send(.idle, key: nil)
        _ = add(45, at: petg)
        for percent in [1, 2] {
            send(.printing, percent) { $0.mapping = [self.petg, self.petg] }
            weigh(40, 10)
        }
        XCTAssertEqual(store.uses(serial: serial), [.init(place: petg, grams: 50, missing: 5)])
        // "No filament left", and the slot has not said it is empty yet: the banner says it, the shortage keeps quiet.
        send(.paused(.filamentRunout), 60) { $0.mapping = [self.petg, self.petg] }
        XCTAssertEqual(store.uses(serial: serial), [.init(place: petg, grams: 50)])
    }

    // MARK: Saying and asking

    /// Taken back by itself: said once, in its place.
    func testBackAtItsPlace() {
        send(.idle, key: nil)
        let black = add(800, at: petg)
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.idle, key: nil) }
        XCTAssertEqual(current(petg), black)
        XCTAssertTrue(store.isBack(serial: serial, report: last, at: petg))
        XCTAssertFalse(store.isBack(serial: serial, report: last, at: pla))
        store.backSeen(serial: serial, at: pla)
        XCTAssertTrue(store.isBack(serial: serial, report: last, at: petg))
        store.backSeen(serial: serial, at: petg)
        restart()
        XCTAssertFalse(store.isBack(serial: serial, report: last, at: petg))
        XCTAssertEqual(store.place(of: black, serial: serial), petg)
        XCTAssertNil(store.place(of: UUID(), serial: serial))
    }

    /// The sign goes away when the page has been seen. It comes back for another announcement, and once at the start of a print that uses a place to link.
    func testSign() {
        func asks() -> Bool { store.asksForALink(serial: serial, report: last) }
        send(.idle, key: nil)
        XCTAssertEqual(store.unlinked(serial: serial, report: last), [petg, pla])
        XCTAssertTrue(asks())
        store.linksSeen(serial: serial, report: last)
        XCTAssertFalse(asks())
        restart()
        send(.idle, key: nil)
        XCTAssertFalse(asks(), "kept from one launch to the next")
        XCTAssertEqual(store.unlinked(serial: serial, report: last), [petg, pla], "what the person did stays")
        for _ in 0..<2 { send(.idle, key: nil) { Self.slot(&$0, self.petg, self.kind("PETG", "C8102E")) } }
        XCTAssertTrue(asks())
        store.linksSeen(serial: serial, report: last)
        // The white PLA is linked: a print that only uses that one asks nothing.
        for _ in 0..<2 { send(.idle, key: nil) }
        store.linksSeen(serial: serial, report: last)
        _ = add(500, at: pla)
        send(.printing, 1, key: "One") { $0.mapping = [self.pla] }
        XCTAssertFalse(asks())
        send(.finished, 100, key: "One")
        send(.printing, 1, key: "Two")
        XCTAssertTrue(asks())
        store.linksSeen(serial: serial, report: last)
        send(.printing, 50, key: "Two")
        XCTAssertFalse(asks(), "once per print")
        // A single spool: nothing goes through here.
        var alone = PrinterReport()
        (alone.phase, alone.amsUnits, alone.externalSpools) = (.idle, [], [ExternalSpool(spool: kind("PETG", "000000"))])
        XCTAssertFalse(store.asksForALink(serial: serial, report: alone))
    }

    /// A place that is not linked: its grams wait, they do not go elsewhere. The print is offered the day its spool is saved.
    func testUnlinkedPlaceWaits() {
        restart(kiloPrice: 10)
        send(.idle, key: nil)
        let black = add(800, at: petg, price: 30)
        send(.printing, 1)
        weigh(40, 10)
        send(.finished, 100)
        close(remaining(black), 760)
        XCTAssertEqual(job.shares?.map(\.spool), [black, nil])
        close(job.cost, 1.2 + 0.1)
        let white = add(500, at: pla, price: 20)
        XCTAssertEqual(remaining(white), 500)
        XCTAssertEqual(store.uncounted(white).map(\.grams), [10])
        XCTAssertEqual(store.uncounted(black), [])
        XCTAssertTrue(store.attach([job.id], to: white))
        close(remaining(white), 490)
        close(remaining(black), 760)
        close(job.cost, 1.2 + 0.2)
        XCTAssertTrue(store.attach([job.id], to: white))
        close(remaining(white), 490, "only once")
    }

    /// The file plans another material than the one of the place, or does not weigh a filament.
    func testWrongMaterialOrNoWeight() {
        restart(kiloPrice: 10)
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(40, 10, types: ["PLA", "PLA"])
        send(.finished, 100)
        XCTAssertEqual(remaining(black), 800)
        close(remaining(white), 490)
        close(job.cost, 0.5, "the cost stays the one of all the filament")
        send(.printing, 1, key: "Other")
        weigh(nil, 10)
        send(.finished, 100, key: "Other")
        XCTAssertEqual(remaining(black), 800)
        close(remaining(white), 480)
    }

    /// The list of another print: the nozzle draws from a place that is not in it.
    func testMappingOfAnotherPrint() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        // At layer 0, it is still what was loaded before.
        send(.printing, 0) { $0.feeding = SpoolPlace(unit: 0, slot: 1) }
        weigh(40, 10)
        XCTAssertNil(job.isMappingWrong)
        XCTAssertEqual(store.uses(serial: serial).count, 2)
        send(.printing, 5) { $0.feeding = SpoolPlace(unit: 0, slot: 1) }
        XCTAssertEqual(store.uses(serial: serial), [])
        send(.printing, 50)
        send(.finished, 100)
        XCTAssertEqual([remaining(black), remaining(white)], [800, 500])
        XCTAssertEqual(job.shares, [])
    }

    /// At the start, the list is still the previous one. It changes before the first percent.
    func testMappingArrivesLate() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 0) { $0.mapping = [self.pla, self.petg] }
        weigh(40, 10)
        send(.printing, 0)
        send(.printing, 50)
        send(.finished, 100)
        close(remaining(black), 760)
        close(remaining(white), 490)
        XCTAssertEqual(job.shares?.count, 2)
    }

    // MARK: Linking

    /// A single possible spool: linked by itself. None, or several: the person has to say.
    func testLinks() {
        send(.idle, key: nil)
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: false))
        XCTAssertEqual(inPlace(SpoolPlace(unit: 0, slot: 0)), .unknown, "empty slot")
        let first = add(800, at: petg)
        XCTAssertEqual(current(petg), first)
        // Taken out, then put back: it may be another one, but only one is possible.
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil) }
        XCTAssertEqual(inPlace(petg), .unknown)
        XCTAssertNil(store.shelf.places.values.first { $0.spool == first })
        send(.idle, key: nil)
        XCTAssertEqual(inPlace(petg), .unknown, "too new")
        XCTAssertNotNil(store.settlesAt(serial: serial))
        send(.idle, key: nil)
        XCTAssertEqual(current(petg), first)
        XCTAssertNil(store.settlesAt(serial: serial))
        // A second identical one: after going through empty, the app no longer chooses.
        let second = add(700, at: petg)
        XCTAssertEqual(current(petg), second)
        send(.idle, key: nil)
        XCTAssertEqual(current(petg), second, "the same announcement changes nothing")
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.idle, key: nil) }
        XCTAssertEqual(inPlace(petg), .several)
        XCTAssertEqual(Set(store.choices(serial: serial, report: last, at: petg).map(\.id)), [first, second])
        choose(first, at: petg)
        XCTAssertEqual(current(petg), first)
        restart()
        send(.idle, key: nil)
        XCTAssertEqual(current(petg), first, "kept from one launch to the next")
    }

    func testAnotherMaterialOrColorUnlinks() {
        send(.idle, key: nil)
        let black = add(800, at: petg)
        let red = kind("PETG", "C8102E")
        for spool in [red, kind("PLA", "000000")] {
            for _ in 0..<2 { send(.idle, key: nil) { Self.slot(&$0, self.petg, spool) } }
            XCTAssertEqual(inPlace(petg), .unsaved(isLater: false))
            for _ in 0..<2 { send(.idle, key: nil) }
            XCTAssertEqual(current(petg), black)
        }
    }

    /// A spool is never in two places.
    func testNeverInTwoPlaces() {
        let other = SpoolPlace(unit: 0, slot: 0)
        func both(_ r: inout PrinterReport) { Self.slot(&r, other, kind("PETG", "000000")) }
        send(.idle, key: nil)
        let one = add(800, at: petg)
        for _ in 0..<2 { send(.idle, key: nil, both) }
        XCTAssertEqual(current(petg), one)
        XCTAssertEqual(inPlace(other), .unsaved(isLater: false), "it is already next door")
        // The person says it is the other slot.
        choose(one, at: other)
        XCTAssertEqual(current(other), one)
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: false))
        XCTAssertEqual(store.shelf.places.values.count { $0.spool == one }, 1)
        // Both slots emptied then filled: a single possible spool, but for two places.
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil); Self.slot(&$0, other, nil) }
        for _ in 0..<2 { send(.idle, key: nil, both) }
        XCTAssertEqual(inPlace(petg), .several)
        XCTAssertEqual(inPlace(other), .several)
        XCTAssertEqual(store.shelf.places.values.count { $0.spool == one }, 0)
    }

    /// The announcement next door has just changed, it is not certain yet: it may already be the same spool.
    func testTheOtherPlaceIsStillChanging() {
        let other = SpoolPlace(unit: 0, slot: 0), red = kind("PETG", "C8102E"), black = kind("PETG", "000000")
        send(.idle, key: nil) { Self.slot(&$0, other, red) }
        let one = add(800, at: petg), second = add(800, at: other)
        send(.idle, key: nil) { Self.slot(&$0, other, red); Self.slot(&$0, self.petg, nil) }
        send(.idle, key: nil) { Self.slot(&$0, other, red) }
        send(.idle, key: nil, after: 10) { Self.slot(&$0, other, black) }
        XCTAssertEqual(store.shelf.places.values.count { $0.spool == second }, 1, "too new to unlink it")
        send(.idle, key: nil, after: 10) { Self.slot(&$0, other, black) }
        XCTAssertEqual(inPlace(petg), .several)
        XCTAssertEqual(store.shelf.places.values.count { $0.spool == one }, 0)
    }

    /// Taken from the spool holder of an A1 mini, it goes into the AMS of another machine.
    func testFromAnExternalHolderToAnAMS() {
        let mini = "0300AA000000000"
        var alone = PrinterReport()
        (alone.phase, alone.amsUnits, alone.externalSpools) = (.idle, [], [ExternalSpool(spool: kind("PETG", "000000"))])
        let one = store.add(entry(800), serial: mini, report: alone, now: now)!
        send(.idle, key: nil)
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: false), "it is on the other machine")
        choose(one, at: petg)
        XCTAssertEqual(current(petg), one)
        store.update(serial: mini, report: alone, now: now)
        XCTAssertEqual(store.inPlace(serial: mini, report: alone), .unsaved(isLater: false))
    }

    func testNotNow() {
        send(.idle, key: nil)
        store.later(serial: serial, report: last, at: petg, now: now)
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: true))
        XCTAssertEqual(inPlace(pla), .unsaved(isLater: false))
        send(.idle, key: nil)
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: true))
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.idle, key: nil) }
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: false), "another spool, another question")
    }

    // MARK: During the print

    /// Linked or corrected on the way: it counts from the start. Weighed on the way: from the weighing.
    func testLinkedWhilePrinting() {
        send(.printing, 1)
        weigh(40, 10)
        send(.printing, 50)
        let wrong = add(900, at: petg), white = add(500, at: pla)
        send(.idle, key: "Nothing") { Self.slot(&$0, self.petg, self.kind("PETG", "C8102E")) }
        // Another print: the wrong spool first, the right one afterwards.
        for _ in 0..<2 { send(.idle, key: "Nothing") }
        send(.printing, 0, key: "Two")
        weigh(40, 10)
        let right = add(700, at: petg)
        choose(wrong, at: petg)
        XCTAssertEqual(job.parts?[1]?.map(\.spool), [wrong])
        send(.printing, 50, key: "Two")
        choose(right, at: petg)
        XCTAssertEqual(job.parts?[1]?.map(\.spool), [right])
        choose(white, at: pla, weight: 600)
        send(.finished, 100, key: "Two")
        close(remaining(right), 660)
        close(remaining(white), 595)
    }

    /// Changed at 30%: each pays its share. Once the slot is emptied, the app does not take the new one for the old one.
    func testChangedWhilePrinting() {
        send(.idle, key: nil)
        let old = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(100, 10)
        send(.printing, 30)
        send(.printing, 30) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.printing, 31) { Self.slot(&$0, self.petg, self.kind("PETG", "C8102E")) } }
        XCTAssertEqual(job.parts?[1]?.map(\.spool), [old, nil])
        let new = store.add(entry(1000), serial: serial, report: last, at: petg, now: now)!
        send(.finished, 100) { Self.slot(&$0, self.petg, self.kind("PETG", "C8102E")) }
        close(remaining(old), 770)
        close(remaining(new), 1000 - 69, "weighed at 31%")
        close(remaining(white), 490)
        XCTAssertEqual(job.shares?.map(\.filament), [1, 1, 2])
        XCTAssertTrue(job.isEstimate)
    }

    /// Taken out and put back during a pause: a single share.
    func testPutBack() {
        send(.idle, key: nil)
        let black = add(800, at: petg)
        send(.printing, 1)
        weigh(100, nil)
        send(.paused(nil), 30) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.paused(nil), 30) }
        send(.finished, 100)
        close(remaining(black), 700)
        XCTAssertEqual(job.shares?.count, 1)
    }

    /// Empty at 60%, the AMS goes on with another slot without saying so: the rest is withdrawn from no spool.
    func testAMSGoesOnWithAnotherSlot() {
        let backup = SpoolPlace(unit: 0, slot: 0)
        func after(_ r: inout PrinterReport) {
            Self.slot(&r, petg, nil)
            Self.slot(&r, backup, kind("PETG", "000000"))
            r.feeding = backup
        }
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(100, 10)
        send(.printing, 60, after)
        send(.printing, 70, after)
        XCTAssertNil(job.isMappingWrong)
        send(.finished, 100, after)
        close(remaining(black), 740)
        close(remaining(white), 490)
        XCTAssertEqual(job.shares?.map(\.spool), [black, nil, white])
        XCTAssertEqual(job.shares?.map(\.grams), [60, 40, 10])
    }

    /// "No filament left": the spool is finished, whatever its weight said. The same announcement does not bring it back.
    func testRunsOut() {
        send(.idle, key: nil)
        let old = add(80, at: petg)
        send(.printing, 1)
        weigh(100, nil)
        send(.paused(.filamentRunout), 60) { Self.slot(&$0, self.petg, nil) }
        XCTAssertEqual(remaining(old), 0)
        for _ in 0..<2 { send(.paused(.filamentRunout), 60) }
        XCTAssertEqual(inPlace(petg), .unsaved(isLater: false))
        let new = add(1000, at: petg)
        send(.finished, 100)
        close(remaining(new), 960)
        XCTAssertEqual(remaining(old), 0)
        XCTAssertEqual(job.shares?.map(\.grams), [60, 40])
        XCTAssertEqual(job.shares?.map(\.withdrawn), [80, 40])
    }

    /// The AMS no longer answers in the middle of a print: the spool holder, the only one announced, does not take over.
    func testAMSStopsAnswering() {
        func alone(_ r: inout PrinterReport) {
            (r.amsUnits, r.nozzles) = ([], [])
            r.externalSpools = [ExternalSpool(spool: kind("TPU", "9B9EA0"), isInUse: true)]
        }
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(40, 10)
        send(.printing, 50, alone)
        XCTAssertEqual(job.shares, [])
        send(.printing, 60)
        XCTAssertEqual([current(petg), current(pla)], [black, white])
        send(.finished, 100, alone)
        close(remaining(black), 760)
        close(remaining(white), 490)
    }

    func testRemovedWhilePrinting() {
        send(.idle, key: nil)
        let black = add(800, at: petg), white = add(500, at: pla)
        send(.printing, 1)
        weigh(40, 10)
        store.remove(black)
        send(.finished, 100)
        close(remaining(white), 490)
        XCTAssertEqual(job.shares?.map(\.isForgotten), [true, nil])
        let again = add(900, at: petg)
        XCTAssertEqual(store.uncounted(again), [], "the deleted spool is not to be linked")
    }

    // MARK: For the screens

    /// One line per occupied place: the modules, then the spool holders, the left one first. An empty one has none.
    func testStateOfEachPlace() {
        let left = SpoolPlace(unit: 254, slot: 0)
        send(.idle, key: nil)
        let known = store.places(serial: serial, report: last)
        XCTAssertEqual(known.prefix(2).map(\.place), [petg, pla])
        XCTAssertEqual(known.dropFirst(2).map(\.place.unit), known.dropFirst(2).map(\.place.unit).sorted())
        XCTAssertTrue(known.dropFirst(2).allSatisfy { $0.place.unit >= 254 && !$0.asks }, "a spool holder left aside asks nothing")
        XCTAssertEqual(known[0], PlaceState(place: petg, kind: SpoolKind(material: "PETG", colorHex: "000000"), link: .unsaved(isLater: false), asks: true))
        let black = add(30, at: petg)
        send(.printing, 1)
        weigh(40, 10, types: ["PETG", "PLA"])
        let state = store.places(serial: serial, report: last)[0]
        XCTAssertEqual(state.link, .one(store.shelf.spools.first { $0.id == black }!))
        XCTAssertEqual(state.use, .init(place: petg, grams: 40, missing: 10))
        XCTAssertFalse(state.asks)
        send(.finished, 100)
        XCTAssertNil(store.places(serial: serial, report: last)[0].use)
        // A single spool: today's screens.
        var alone = PrinterReport()
        (alone.phase, alone.amsUnits, alone.externalSpools) = (.idle, [], [ExternalSpool(spool: kind("PETG", "000000"))])
        XCTAssertEqual(store.places(serial: serial, report: alone), [])
        // Nine tool holders: the one in use, then the one whose toolhead has filament. Put away, it asks all the same: it is not an old setting.
        let h3c = try! InventedReports.state("N10", "h3c").report
        let holders = store.places(serial: serial, report: h3c).filter { $0.place.unit > 246 }
        XCTAssertEqual(holders.map(\.place), [left, SpoolPlace(unit: 248, slot: 0)])
        XCTAssertEqual(holders.map(\.kind.material), ["PLA", "TPU"])
        // Its toolhead empties: the setting stays, the spool is no longer there.
        var emptied = h3c
        emptied.toolHolders[7].hasFilament = false
        XCTAssertEqual(store.places(serial: serial, report: emptied).map(\.place).filter { $0.unit > 246 }, [left])
        emptied.toolHolders[7].hasFilament = nil
        XCTAssertEqual(store.places(serial: serial, report: emptied).map(\.place).filter { $0.unit > 246 }, [left], "it does not say: we do not guess")
    }

    /// Linked by hand on a spool holder that is not used: the link holds, and falls when the setting changes.
    func testIdleHolder() {
        func set(_ color: String) -> (inout PrinterReport) -> Void { { $0.externalSpools = [ExternalSpool(side: .right, spool: self.kind("TPU", color), isInUse: false)] } }
        send(.idle, key: nil, set("9EA2A5"))
        let gray = add(300, at: .external)
        for _ in 0..<2 { send(.idle, key: nil, set("9EA2A5")) }
        XCTAssertEqual(current(.external), gray)
        send(.idle, key: nil, set("C8102E"))
        XCTAssertEqual(inPlace(.external), .unsaved(isLater: false))
        XCTAssertNil(store.place(of: gray, serial: serial))
        // Back to the first setting, the app does not put it back by itself: nothing says it is there.
        for _ in 0..<2 { send(.idle, key: nil, set("9EA2A5")) }
        XCTAssertEqual(inPlace(.external), .several)
    }

    /// The question: those of another place come last.
    func testElsewhereComesLast() {
        let other = SpoolPlace(unit: 0, slot: 0)
        func both(_ r: inout PrinterReport) { Self.slot(&r, other, kind("PETG", "000000")) }
        send(.idle, key: nil)
        let free = add(800, at: petg)
        send(.idle, key: nil) { Self.slot(&$0, self.petg, nil) }
        for _ in 0..<2 { send(.idle, key: nil, both) }
        let first = add(700, at: other), second = add(600, at: petg)
        XCTAssertEqual(store.choices(serial: serial, report: last, at: petg).map(\.id), [second, free, first])
        XCTAssertEqual(store.place(of: first, serial: serial), other)
        XCTAssertEqual(store.announced(serial: serial, at: other), SpoolKind(material: "PETG", colorHex: "000000"))
        send(.idle, key: nil)
        XCTAssertNil(store.announced(serial: serial, at: other), "empty")
    }

    // MARK: What does not change

    /// The history shows the colours as before, and the external spool alone keeps its old path.
    func testNothingElseMoves() {
        send(.idle, key: nil)
        _ = add(800, at: petg)
        send(.printing, 1)
        weigh(40, 10)
        send(.finished, 100)
        XCTAssertEqual(job.filaments, job.materials)
        XCTAssertNil(store.missing(serial: serial))
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .unknown, "without a place, nothing: today's screens do not change")
    }
}
