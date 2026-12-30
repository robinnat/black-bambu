import XCTest
@testable import BlackBambuCore

/// The filament count: spool in place, withdrawal at the end, fixed cost.
@MainActor
final class SpoolTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = Fixtures.serial
    private let black = SpoolKind(material: "PLA", colorHex: "000000"), white = SpoolKind(material: "PLA", colorHex: "FFFFFF")
    private var directory: URL!
    private var history: JobHistory!
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
        restart()
        clock = 0
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func restart(kiloPrice: Double? = nil) {
        history = JobHistory(directory: directory)
        store = SpoolStore(directory: directory, history: history)
        store.kiloPrice = kiloPrice
    }

    private func report(_ phase: PrintPhase, _ percent: Int?, key: String? = "Vase", kind: SpoolKind?) -> PrinterReport {
        var r = PrinterReport()
        (r.phase, r.jobKey, r.jobName, r.percent, r.remainingMinutes) = (phase, key, key, percent, 60)
        r.amsUnits = []
        r.externalSpools = [ExternalSpool(spool: Spool(material: kind?.material, colorHex: kind?.colorHex), isInUse: true)]
        return r
    }

    private func send(_ phase: PrintPhase, _ percent: Int? = nil, key: String? = "Vase", kind: SpoolKind?, after seconds: TimeInterval = 20) {
        clock += seconds
        last = report(phase, percent ?? last.percent, key: key, kind: kind)
        let end = phase.isWorking ? nil : t0 + clock
        history.update(serial: serial, report: last, observedEnd: end, now: t0 + clock)
        store.update(serial: serial, report: last, now: t0 + clock)
    }

    /// The weight read in the file, as `PlateImages` stores it.
    private func weigh(_ grams: Double) { history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: grams, filaments: []) } }
    /// Saves the spool in place, as the printer announces it.
    private func add(_ remaining: Double, full: Double? = nil, price: Double? = nil, elsewhere: Bool = false) -> UUID {
        store.add(entry(remaining, full: full, price: price), serial: elsewhere ? "0300BB000000000" : serial, report: last, now: t0 + clock)!
    }
    private func entry(_ remaining: Double, full: Double? = nil, price: Double? = nil) -> SpoolEntry {
        func text(_ value: Double?) -> String { value.map { String(Int($0)) } ?? "" }
        return try! SpoolEntry(weight: text(remaining), untouched: nil, full: text(full), price: text(price))
    }
    private func edit(_ id: UUID, weight: String? = nil, full: String = "", price: String = "") throws {
        let spool = try XCTUnwrap(store.shelf.spools.first { $0.id == id })
        let entry = try SpoolEntry(weight: weight ?? "", untouched: weight == nil ? spool.remaining : nil, full: full, price: price)
        store.edit(id, entry, serial: serial, report: last, now: t0 + clock)
    }
    private func remaining(_ id: UUID) -> Double { store.shelf.spools.first { $0.id == id }?.remaining ?? -1 }
    private func close(_ a: Double?, _ b: Double, line: UInt = #line) { XCTAssertEqual(a ?? -999, b, accuracy: 0.0001, line: line) }
    private var job: JobRecord { history.records.last! }

    // MARK: Withdrawal

    func testFinishedTakesTheWholeWeightOnce() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.preparing(nil), 0, kind: black)
        weigh(46)
        send(.printing, 50, kind: black)
        XCTAssertEqual(remaining(id), 640, "nothing is withdrawn before the end")
        send(.finished, 100, kind: black)
        close(remaining(id), 594)
        close(job.cost, 0.92)
        close(job.usedGrams, 46)
        XCTAssertFalse(job.isEstimate)
        XCTAssertEqual(job.shares?.map(\.spool), [id])
        close(job.shares?.first?.withdrawn, 46)
        // The same state arrives again, before and after a restart.
        for _ in 0..<3 { send(.finished, 100, kind: black) }
        restart()
        for _ in 0..<3 { send(.finished, 100, kind: black) }
        close(remaining(id), 594)
        // And a new print counts again.
        send(.printing, 1, kind: black)
        weigh(10)
        send(.finished, 100, kind: black)
        close(remaining(id), 584)
    }

    /// The app stops between writing the weights and writing the history: the print still seems to be running.
    func testStoppedBetweenTheTwoFiles() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.printing, 10, kind: black)
        weigh(46)
        send(.printing, 99, kind: black)
        let before = try Data(contentsOf: directory.appendingPathComponent("historique.json"))
        send(.finished, 100, kind: black)
        close(remaining(id), 594)
        try before.write(to: directory.appendingPathComponent("historique.json"))
        restart()
        XCTAssertEqual(job.result, .running)
        send(.finished, 100, kind: black)
        close(remaining(id), 594)
        close(job.cost, 0.92)
        close(job.shares?.first?.withdrawn, 46)
        // The other way round: the end is noted, but nothing was withdrawn.
        send(.printing, 1, key: "Other", kind: black)
        weigh(10)
        history.update(serial: serial, report: report(.finished, 100, key: "Other", kind: black), observedEnd: t0 + clock, now: t0 + clock)
        restart()
        close(remaining(id), 594)
        send(.finished, 100, key: "Other", kind: black)
        close(remaining(id), 584)
    }

    func testFailedAtThirtyPercent() {
        for phase in [PrintPhase.failed(nil), .cancelled] {
            last = report(.idle, 0, key: nil, kind: black)
            let id = add(640, full: 1000, price: 20)
            send(.printing, 0, key: "Vase \(phase)", kind: black)
            weigh(50)
            send(.printing, 30, key: "Vase \(phase)", kind: black)
            send(phase, 30, key: "Vase \(phase)", kind: black)
            close(remaining(id), 625)
            close(job.usedGrams, 15)
            close(job.cost, 0.30)
            XCTAssertTrue(job.isEstimate)
        }
    }

    /// The failure arrives while the app is closed: the printer says how far it went.
    func testFailedWhileAway() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640)
        send(.printing, 10, kind: black)
        weigh(100)
        restart()
        send(.failed(nil), 60, kind: black, after: 3000)
        close(remaining(id), 580)
    }

    func testUnknownEndTakesNothing() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.printing, 50, kind: black)
        weigh(46)
        send(.idle, nil, key: nil, kind: black)
        XCTAssertEqual(job.result, .unknown)
        XCTAssertEqual(remaining(id), 640)
        XCTAssertNil(job.cost)
        XCTAssertNil(job.usedGrams)
    }

    func testNeverBelowZero() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(20, full: 1000, price: 20)
        send(.printing, 1, kind: black)
        weigh(46)
        send(.finished, 100, kind: black)
        XCTAssertEqual(remaining(id), 0)
        close(job.shares?.first?.withdrawn, 20)
        close(job.cost, 0.92)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .one(store.shelf.spools[0]))
    }

    /// The weight of the file arrives right after the end, or never.
    func testLateOrMissingWeight() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.printing, 50, kind: black)
        send(.finished, 100, kind: black)
        XCTAssertEqual(remaining(id), 640)
        XCTAssertNil(job.cost)
        XCTAssertNil(job.usedGrams)
        weigh(46)
        send(.finished, 100, kind: black)
        close(remaining(id), 594)
        // The weight corrected after the end already takes this print into account.
        send(.printing, 1, key: "Other", kind: black)
        send(.finished, 100, key: "Other", kind: black)
        try edit(id, weight: "500", full: "1000", price: "20")
        weigh(46)
        send(.finished, 100, key: "Other", kind: black)
        XCTAssertEqual(remaining(id), 500)
        close(job.cost, 0.92)
    }

    // MARK: Changes during a print

    func testWeightCorrectedWhilePrinting() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.printing, 0, kind: black)
        weigh(100)
        send(.printing, 40, kind: black)
        try edit(id, weight: "300", full: "1000", price: "20")
        restart()
        send(.printing, 80, kind: black)
        send(.finished, 100, kind: black)
        close(remaining(id), 240)      // 60% after the entry
        close(job.usedGrams, 100)
        close(job.cost, 2)             // the cost, however, counts the whole print
        XCTAssertFalse(job.isEstimate)
    }

    /// Changing only the price does not touch the count.
    func testPriceChangedWhilePrinting() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640)
        send(.printing, 40, kind: black)
        weigh(100)
        try edit(id, full: "1000", price: "40")
        send(.finished, 100, kind: black)
        close(remaining(id), 540)
        close(job.cost, 4)
    }

    func testFirstSpoolTypedWhilePrinting() {
        send(.printing, 0, kind: black)
        weigh(100)
        send(.printing, 25, kind: black)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .unsaved(isLater: false))
        let id = add(800, full: 1000, price: 20)
        send(.finished, 100, kind: black)
        close(remaining(id), 725)
        close(job.cost, 2)
        XCTAssertFalse(job.isEstimate)
    }

    /// At the very start, the progress may be the one of the previous print.
    func testTypedOverLeftoverProgress() {
        send(.printing, 100, kind: black, after: 1)
        weigh(100)
        let id = add(800)
        send(.printing, 2, kind: black, after: 10)
        send(.finished, 100, kind: black)
        close(remaining(id), 702)
    }

    func testSpoolChangedAfterRunout() {
        last = report(.idle, 0, key: nil, kind: black)
        let old = add(60, full: 1000, price: 20)
        send(.printing, 0, kind: black)
        weigh(100)
        send(.paused(.filamentRunout), 55, kind: black)
        send(.paused(.filamentRunout), 55, kind: black)
        let new = add(1000, full: 1000, price: 20)
        XCTAssertEqual(remaining(old), 0, "the printer said so")
        send(.paused(.filamentRunout), 55, kind: black)   // the pause still lasts: it is not the new one that empties
        send(.printing, 70, kind: black)
        send(.finished, 100, kind: black)
        XCTAssertEqual(remaining(old), 0)
        close(remaining(new), 955)
        close(job.cost, 2)
        // The empty one is no longer offered by itself, but stays in the list.
        XCTAssertEqual(store.choices(serial: serial, report: last).map(\.id), [new])
        XCTAssertEqual(store.sameMaterial(serial: serial, report: last).map(\.id), [old])
    }

    /// The app is told about the change well after: it dates from the moment the printer ran out of filament.
    func testChangeToldLater() {
        last = report(.idle, 0, key: nil, kind: black)
        let spare = add(1000), old = add(60)
        send(.printing, 0, kind: black)
        weigh(100)
        send(.paused(.filamentRunout), 50, kind: black)
        send(.printing, 52, kind: black)
        send(.printing, 80, kind: black)
        store.choose(spare, serial: serial, report: last, now: t0 + clock)
        send(.finished, 100, kind: black)
        XCTAssertEqual(remaining(old), 0)
        close(remaining(spare), 950)
    }

    /// False alarm or the same spool put back: nothing goes to zero if the person did not change the spool.
    func testRunoutWithoutChange() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640)
        send(.printing, 0, kind: black)
        weigh(100)
        send(.paused(.filamentRunout), 50, kind: black)
        send(.printing, 51, kind: black)
        send(.finished, 100, kind: black)
        close(remaining(id), 540)
    }

    /// A spool that was never typed empties, the next one is typed: the first share stays without a price.
    func testUnknownSpoolThenKnown() {
        for kiloPrice in [nil, 25.0] {
            store.kiloPrice = kiloPrice
            let key = "Vase \(kiloPrice ?? 0)", kind = SpoolKind(material: "PLA", colorHex: kiloPrice == nil ? "111111" : "222222")
            send(.printing, 0, key: key, kind: kind)
            weigh(100)
            send(.paused(.filamentRunout), 40, key: key, kind: kind)
            let id = add(1000, full: 1000, price: 20)
            send(.finished, 100, key: key, kind: kind)
            close(remaining(id), 940)
            if kiloPrice == nil { XCTAssertNil(job.cost) } else { close(job.cost, 40 * 0.025 + 60 * 0.02) }
        }
    }

    /// The printer announces another colour on the way.
    func testAnotherFilamentWhilePrinting() {
        last = report(.idle, 0, key: nil, kind: black)
        let b = add(500, full: 1000, price: 20)
        for _ in 0..<2 { send(.idle, 0, key: nil, kind: white) }
        let w = add(500, full: 1000, price: 10)
        for _ in 0..<2 { send(.idle, 0, key: nil, kind: black) }
        send(.printing, 0, kind: black)
        weigh(100)
        send(.printing, 50, kind: black)
        send(.printing, 50, kind: nil)   // a report without a material changes nothing
        send(.printing, 50, kind: white)
        send(.printing, 50, kind: white)
        send(.finished, 100, kind: white)
        close(remaining(b), 450)
        close(remaining(w), 450)
        close(job.cost, 1.5)
    }

    func testDeletedWhilePrinting() {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(500, full: 1000, price: 20)
        send(.printing, 50, kind: black)
        weigh(100)
        store.remove(id)
        send(.finished, 100, kind: black)
        XCTAssertNil(job.cost)
        XCTAssertTrue(store.shelf.spools.isEmpty)
        XCTAssertNil(job.shares?.first?.withdrawn)
    }

    // MARK: Which spool

    func testSpoolInPlace() {
        XCTAssertEqual(store.inPlace(serial: serial, report: report(.idle, 0, kind: nil)), .unknown)
        last = report(.idle, 0, kind: black)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .unsaved(isLater: false))
        // Added on another printer: the first one is recognised by itself, then the app no longer knows.
        let first = add(100, elsewhere: true)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .one(store.shelf.spools[0]))
        _ = add(200, elsewhere: true)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .several)
        store.choose(first, serial: serial, report: last, now: t0 + clock)
        restart()
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .one(store.shelf.spools[0]))
        // A print in black keeps the choice; another filament makes it forgotten.
        send(.printing, 10, kind: black)
        send(.finished, 100, kind: black)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .one(store.shelf.spools[0]))
        send(.printing, 10, key: "White", kind: white)
        send(.finished, 100, key: "White", kind: white)
        send(.idle, 0, key: nil, kind: black)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .unknown, "a brand new announcement asks no question")
        send(.idle, 0, key: nil, kind: black)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .several)
        // With an AMS, the app does not count.
        var ams = report(.idle, 0, kind: black)
        ams.amsUnits = [AMSUnit(id: 0, kind: .lite, slots: [])]
        XCTAssertEqual(store.inPlace(serial: serial, report: ams), .unknown)
    }

    /// A spool added elsewhere during the print does not create doubt.
    func testChoiceHoldsWhilePrinting() {
        last = report(.idle, 0, key: nil, kind: black)
        _ = add(500, elsewhere: true)
        send(.printing, 10, kind: black)
        weigh(100)
        _ = add(900, elsewhere: true)
        send(.finished, 100, kind: black)
        XCTAssertEqual(store.shelf.spools.map(\.remaining), [400, 900])
    }

    // MARK: Enough or not

    func testShortage() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(120)
        send(.printing, 4, kind: black)
        XCTAssertNil(store.takeShortage(serial: serial), "weight of the file unknown")
        weigh(160)
        close(store.missing(serial: serial), 40)
        close(store.takeShortage(serial: serial), 40)
        XCTAssertNil(store.takeShortage(serial: serial), "only once")
        restart()
        close(store.missing(serial: serial), 40)
        XCTAssertNil(store.takeShortage(serial: serial), "even after a restart")
        // Corrected halfway: only the rest counts.
        send(.printing, 50, kind: black)
        try edit(id, weight: "100")
        XCTAssertNil(store.missing(serial: serial))
        try edit(id, weight: "70")
        close(store.missing(serial: serial), 10)
        send(.finished, 100, kind: black)
        XCTAssertNil(store.missing(serial: serial))
        XCTAssertEqual(remaining(id), 0)
    }

    func testShortageJustRead() {
        send(.printing, 4, kind: black)
        weigh(160)
        _ = add(20)
        XCTAssertNil(store.takeShortage(serial: serial, isKnown: true))
        XCTAssertNotNil(store.missing(serial: serial))
        XCTAssertNil(store.takeShortage(serial: serial))
    }

    func testRounding() {
        XCTAssertEqual([0, 0.4, 7.4, 9.4, 9.6, 14, 15, 637, 1000].map(Grams.remaining), [0, 0, 7, 9, 10, 10, 20, 640, 1000])
        XCTAssertEqual([0.2, 3.1, 9, 9.2, 31, 40, 40.2, 40.0000001].map(Grams.missing), [1, 4, 9, 10, 40, 40, 50, 40])
    }

    func testTypedNumbers() {
        XCTAssertEqual(["640", " 640 ", "1 000", "1\u{202F}000", "1.000", "1,000", "24,99", "24.9", "0,5"].map(Amount.parse), [640, 640, 1000, 1000, 1000, 1000, 24.99, 24.9, 0.5])
        for bad in ["", "abc", "-5", "12g", "1,2,3", "1..2", "12.", ",5", "9999999", "1e3", "٣"] { XCTAssertNil(Amount.parse(bad), bad) }
        XCTAssertNil(Amount.weight("0"))
        XCTAssertNil(Amount.weight("20001"))
        XCTAssertEqual(Amount.price("0"), 0)
    }

    // MARK: Cost

    /// An empty spool: one must be able to write its price without touching the weight.
    func testPriceOfAnEmptySpool() throws {
        let entry = try SpoolEntry(weight: "0", untouched: 0, full: "1000", price: "24,99")
        XCTAssertNil(entry.weight)
        XCTAssertEqual([entry.full, entry.price], [1000, 24.99])
        send(.printing, 1, kind: black)
        let id = add(20)
        weigh(46)
        send(.finished, 100, kind: black)
        store.edit(id, entry, serial: serial, report: last)
        let saved = store.shelf.spools.first { $0.id == id }
        XCTAssertEqual([saved?.remaining, saved?.full, saved?.price], [0, 1000, 24.99])
    }

    func testSpoolPageIsCheckedBeforeSaving() throws {
        func problem(_ weight: String, untouched: Double? = nil, full: String = "", price: String = "") -> SpoolEntry.Problem? {
            do { _ = try SpoolEntry(weight: weight, untouched: untouched, full: full, price: price); return nil } catch { return error }
        }
        // A 0 typed by hand is still refused: a new spool is not empty.
        XCTAssertEqual(problem("0"), .weight)
        XCTAssertEqual(problem(""), .weight)
        XCTAssertEqual(problem("640", full: "mille"), .full)
        XCTAssertEqual(problem("640", full: "1000", price: "vingt"), .price)
        XCTAssertEqual(problem("640", price: "20"), .noFull)
        XCTAssertEqual(problem("640", full: "500"), .fullTooSmall)
        XCTAssertEqual(problem("640", untouched: 640.3, full: "500"), .fullTooSmall)
        XCTAssertNil(problem("640", untouched: 640.3, full: "640"))
        XCTAssertNil(problem("0", untouched: 0))
        XCTAssertEqual(try SpoolEntry(weight: "640,5", untouched: nil, full: "", price: "").weight, 640.5)
    }

    func testNameIsTrimmedAndLimited() throws {
        func name(_ text: String) throws -> String? { try SpoolEntry(name: text, weight: "1000", untouched: nil, full: "", price: "").name }
        XCTAssertEqual(try name("  Christmas red \n"), "Christmas red")
        XCTAssertNil(try name("   "))
        let exact = String(repeating: "é", count: 40)
        XCTAssertEqual(try name(exact), exact)
        XCTAssertEqual(try name(exact + "e"), exact)
    }

    func testCostIsFrozen() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        send(.printing, 1, kind: black)
        weigh(100)
        send(.finished, 100, kind: black)
        try edit(id, full: "1000", price: "90")
        store.kiloPrice = 70
        restart(kiloPrice: 80)
        send(.finished, 100, kind: black)
        store.remove(id)
        close(job.cost, 2)
    }

    func testKiloPrice() {
        // Spool without a price, unknown spool, then filament of an AMS: the price per kilo is used, if it was typed.
        for kiloPrice in [nil, 25.0] {
            store.kiloPrice = kiloPrice
            func check(_ line: UInt = #line) { if kiloPrice == nil { XCTAssertNil(job.cost, line: line) } else { close(job.cost, 2.5, line: line) } }
            for _ in 0..<2 { send(.idle, 0, key: nil, kind: black) }
            store.shelf.spools.forEach { store.remove($0.id) }
            _ = add(640)
            send(.printing, 1, key: "A\(kiloPrice ?? 0)", kind: black)
            weigh(100)
            send(.finished, 100, key: "A\(kiloPrice ?? 0)", kind: black)
            check()
            send(.printing, 1, key: "B\(kiloPrice ?? 0)", kind: white)
            weigh(100)
            send(.finished, 100, key: "B\(kiloPrice ?? 0)", kind: white)
            check()
            send(.printing, 1, key: "C\(kiloPrice ?? 0)", kind: nil)
            weigh(100)
            send(.finished, 100, key: "C\(kiloPrice ?? 0)", kind: nil)
            XCTAssertEqual(job.shares, [])
            check()
        }
    }

    // MARK: Old files

    /// A history from before version 2.1: read back without loss, kept next to the new one, and never counted afterwards.
    func testOldHistory() throws {
        let old = Data(#"""
        [{"id":"6B7E4C1A-0000-4000-8000-000000000001","printer":"a1b2","name":"Frame","start":788000000,"end":788003600,"result":"finished",
          "materials":[{"name":"PLA","colorHex":"000000"}],"plateName":"Frame","key":"77","firstSeen":788000000,"lastSeen":788003590,"lastPercent":99,
          "lastRemaining":0,"wasPaused":false,"imageTries":1,"imageTriedAt":788000005},
         {"id":"6B7E4C1A-0000-4000-8000-000000000002","printer":"\#(fingerprint(serial))","result":"finished","materials":[],"firstSeen":788000000,"lastSeen":788003590,
          "lastPercent":99,"wasPaused":false,"usage":{"grams":24.82,"filaments":[{"id":1,"type":"PLA","colorHex":"FFFFFF","grams":24.82}]}}]
        """#.utf8)
        let file = directory.appendingPathComponent("historique.json"), copy = directory.appendingPathComponent("historique.avant-2.1.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try old.write(to: file)
        restart(kiloPrice: 20)
        XCTAssertEqual(history.records.count, 2)
        XCTAssertEqual(try Data(contentsOf: copy), old)
        let first = history.records[0]
        XCTAssertEqual([first.name, first.plateName], ["Frame", "Frame"])
        XCTAssertEqual(first.duration, 3600)
        XCTAssertEqual(first.materials, [.init(name: "PLA", colorHex: "000000")])
        XCTAssertNil(first.usedGrams)
        close(history.records[1].usedGrams, 24.82)
        send(.printing, 1, kind: black)
        weigh(10)
        send(.finished, 100, kind: black)
        XCTAssertNil(history.records[1].cost, "the past is not worked out again")
        close(history.records[2].cost, 0.2)
        // The copy no longer moves, and nothing is lost when reading again.
        let all = history.records
        restart()
        XCTAssertEqual(history.records, all)
        XCTAssertEqual(try Data(contentsOf: copy), old)
        XCTAssertEqual(history.records[0], first)
    }

    /// An A1 mini without an AMS: its files are written as before 0.8.0. Replacing the app during a print, one way or the other, therefore changes nothing.
    func testOneSpoolWritesNothingNew() throws {
        last = report(.idle, 0, key: nil, kind: black)
        let id = add(640, full: 1000, price: 20)
        func read(_ name: String) throws -> Any { try JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent(name))) }
        func check() throws {
            let record = try XCTUnwrap((read("historique.json") as? [[String: Any]])?.last)
            XCTAssertEqual(Set(record.keys).intersection(["feed", "parts", "places", "isLinkAsked", "isMappingWrong", "isFileMissing"]), [])
            let places = try XCTUnwrap((read("bobines.json") as? [String: Any])?["places"] as? [String: [String: Any]])
            XCTAssertEqual(Array(places.keys), [fingerprint(serial)])
            XCTAssertEqual(places.values.first?["spool"] as? String, id.uuidString)
            XCTAssertNil(places.values.first?["isAskSeen"])
        }
        for percent in [1, 50, 60] {
            if percent == 60 { restart() }
            send(.printing, percent, kind: black)
            (last.layer, last.feeding) = (percent, .external)   // like a real one: it says the layer, and where the filament comes from
            history.update(serial: serial, report: last, observedEnd: nil, now: t0 + clock)
            store.update(serial: serial, report: last, now: t0 + clock)
            if percent == 1 { weigh(46) }
            try check()
        }
        send(.finished, 100, kind: black)
        try check()
        close(remaining(id), 594)
        restart()
        send(.finished, 100, kind: black)
        close(remaining(id), 594)
        XCTAssertEqual(history.records.count, 1)
    }

    /// A copy made during a print does not know its end: it follows the history as long as that one is in the old format.
    func testCopyFollowsAnOldHistory() throws {
        func record(_ i: Int, _ result: String) -> String {
            #"{"id":"6B7E4C1A-0000-4000-8000-00000000000\#(i)","printer":"a1b2","result":"\#(result)","materials":[],"firstSeen":788000000,"lastSeen":788003590,"lastPercent":99,"wasPaused":false}"#
        }
        let file = directory.appendingPathComponent("historique.json"), copy = directory.appendingPathComponent("historique.avant-2.1.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func open(_ text: String) throws -> Data {
            try Data(text.utf8).write(to: file)
            restart()
            return Data(text.utf8)
        }
        _ = try open("[\(record(1, "finished")),\(record(2, "running"))]")
        let ended = try open("[\(record(1, "finished")),\(record(2, "finished"))]")
        XCTAssertEqual(try Data(contentsOf: copy), ended)
        _ = try open("[\(record(1, "finished"))]")
        XCTAssertEqual(try Data(contentsOf: copy), ended, "a shorter history does not replace it")
    }

    func testNoCopyOfANewHistory() {
        send(.printing, 1, kind: black)
        restart()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("historique.avant-2.1.json").path))
    }

    func testUnreadableSpoolsAreKept() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appendingPathComponent("bobines.json"))
        restart()
        XCTAssertTrue(store.shelf.spools.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("bobines.illisible.json").path))
    }
}
