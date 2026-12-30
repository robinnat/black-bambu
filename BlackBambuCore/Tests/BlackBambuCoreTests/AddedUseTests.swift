import XCTest
@testable import BlackBambuCore

/// Filament added by hand: what was printed without the app counting it.
@MainActor
final class AddedUseTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = Fixtures.serial
    private let black = SpoolKind(material: "PLA", colorHex: "000000")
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

    private func restart() {
        history = JobHistory(directory: directory)
        store = SpoolStore(directory: directory, history: history)
    }

    private func send(_ phase: PrintPhase, _ percent: Int, key: String? = "Vase", kind: SpoolKind? = nil) {
        clock += 200
        var r = PrinterReport()
        (r.phase, r.jobKey, r.jobName, r.percent, r.remainingMinutes, r.amsUnits) = (phase, key, key, percent, 60, [])
        let kind = kind ?? black
        r.externalSpools = [ExternalSpool(spool: Spool(material: kind.material, colorHex: kind.colorHex), isInUse: true)]
        last = r
        history.update(serial: serial, report: r, observedEnd: phase.isWorking ? nil : now, now: now)
        store.update(serial: serial, report: r, now: now)
        store.update(serial: serial, report: r, now: now + 20)
    }
    private var now: Date { t0 + clock }
    private func weigh(_ grams: Double) { history.edit(job.id) { $0.usage = PlateUsage(grams: grams, filaments: []) } }
    private var job: JobRecord { history.records.last! }
    private func spool(_ id: UUID) -> FilamentSpool { store.shelf.spools.first { $0.id == id }! }
    private func close(_ a: Double?, _ b: Double, line: UInt = #line) { XCTAssertEqual(a ?? -999, b, accuracy: 0.0001, line: line) }

    /// A new spool, with or without filament already used.
    private func add(_ weight: String, used: String = "") throws -> UUID {
        try XCTUnwrap(store.add(SpoolEntry(weight: weight, untouched: nil, full: "1000", price: "20", used: used), serial: serial, report: last, now: now))
    }
    /// Without `weight`, the weight is not typed again.
    @discardableResult
    private func edit(_ id: UUID, weight: String? = nil, used: String) throws -> Bool {
        let entry = try SpoolEntry(weight: weight ?? "", untouched: weight == nil ? spool(id).remaining : nil, full: "1000", price: "20", used: used)
        return store.edit(id, entry, serial: serial, report: last, now: now)
    }

    func testSums() {
        XCTAssertEqual(["28", "28+20+10", " 28 + 20,5 +10.25 ", "1 000+20", "0", "28+", "28 + "].map(Amount.sum), [28, 58, 58.75, 1020, 0, 28, 28])
        for bad in ["", " ", "+", "28++", "+28", "28+x", "-20", "28++10", "28 20 10", "28 20", "28-10", "28 g", "20000+1"] { XCTAssertNil(Amount.sum(bad), bad) }
    }

    func testCheckedBeforeSaving() throws {
        func entry(_ weight: String, untouched: Double? = nil, _ used: String) throws -> SpoolEntry {
            try SpoolEntry(weight: weight, untouched: untouched, full: "1000", price: "", used: used)
        }
        func problem(_ weight: String, untouched: Double? = nil, _ used: String) -> SpoolEntry.Problem? {
            do { _ = try entry(weight, untouched: untouched, used); return nil } catch { return error as? SpoolEntry.Problem }
        }
        XCTAssertEqual(problem("", "28"), .weight)
        XCTAssertEqual(problem("640", "vingt"), .used)
        XCTAssertEqual(problem("640", "640,01"), .usedTooMuch)
        XCTAssertEqual(problem("640", "600+41"), .usedTooMuch)
        XCTAssertNil(problem("640", "600+40"))
        XCTAssertNil(problem("0,3", "0,1+0,2"), "the roundings of the computer do not count")
        // The page shows 643: one can withdraw 643, not 644.
        for exact in [642.6, 643.4] {
            XCTAssertNil(problem("643", untouched: exact, "643"))
            XCTAssertEqual(problem("643", untouched: exact, "644"), .usedTooMuch)
        }
        XCTAssertEqual(problem("0", untouched: 0, "5"), .usedTooMuch)
        XCTAssertNil(problem("0", untouched: 0, ""))
        XCTAssertNil(try entry("640", "").used)
        XCTAssertNil(try entry("640", "0").used)
        XCTAssertEqual(try entry("640", "28+20+10").used, 58)
    }

    /// Neither the price, nor the starting weight, nor the cost of a past print moves.
    func testNewStoredAndInPlace() throws {
        send(.idle, 0, key: nil)
        let id = try add("1000", used: "28+20+10")
        close(spool(id).remaining, 942)
        send(.printing, 5)
        weigh(100)
        send(.finished, 100)
        close(spool(id).remaining, 842)
        let before = MonthSummary(history.records, month: now), cost = job.cost
        try edit(id, used: "42")
        close(spool(id).remaining, 800)
        XCTAssertEqual([spool(id).full, spool(id).price], [1000, 20])
        XCTAssertEqual(job.cost, cost)
        XCTAssertEqual(MonthSummary(history.records, month: now), before)
        // Stored: another one is in place.
        send(.idle, 0, key: nil, kind: SpoolKind(material: "PLA", colorHex: "FFFFFF"))
        try edit(id, used: "100,5")
        close(spool(id).remaining, 699.5)
        restart()
        close(spool(id).remaining, 699.5)
    }

    func testAllOfItIsAnEmptySpool() throws {
        send(.idle, 0, key: nil)
        let id = try add("640")
        try edit(id, used: "639,8")
        XCTAssertEqual(spool(id).remaining, 0)
        XCTAssertTrue(spool(id).isEmpty)
        // Empty, put back in place with a new weight and what is already gone from it.
        send(.idle, 0, key: nil, kind: SpoolKind(material: "PLA", colorHex: "FFFFFF"))
        send(.printing, 40)
        weigh(100)
        XCTAssertEqual(store.inPlace(serial: serial, report: last), .unsaved(isLater: false))
        XCTAssertTrue(store.choose(id, try SpoolEntry(weight: "1000", untouched: nil, full: "1000", price: "20", used: "50"), serial: serial, report: last, now: now))
        close(spool(id).remaining, 950)
        send(.finished, 100)
        close(spool(id).remaining, 890)   // weighed at 40%: 60 g were left to print
    }

    /// The trap: adding used filament is not weighing. What the current print has already taken is still to be withdrawn.
    func testWhilePrinting() throws {
        send(.idle, 0, key: nil)
        let id = try add("640")
        send(.printing, 0)
        weigh(100)
        send(.printing, 40)
        try edit(id, used: "28+20+10")
        close(spool(id).remaining, 582)
        restart()
        send(.finished, 100)
        close(spool(id).remaining, 482)
        // Weight typed again at the same time: it holds for now, then the used filament is withdrawn.
        send(.printing, 0, key: "Other")
        weigh(100)
        send(.printing, 40, key: "Other")
        try edit(id, weight: "500", used: "50")
        close(spool(id).remaining, 450)
        send(.finished, 100, key: "Other")
        close(spool(id).remaining, 390)
    }

    /// The page was open on 100 g, and the print took 60 meanwhile: 80 g no longer fit.
    func testAPrintEndsBeforeSaving() throws {
        send(.idle, 0, key: nil)
        let id = try add("100")
        send(.printing, 0)
        weigh(60)
        let entry = try SpoolEntry(name: "Black", weight: "100", untouched: 100, full: "1000", price: "30", used: "80")
        send(.finished, 100)
        XCTAssertFalse(store.edit(id, entry, serial: serial, report: last, now: now))
        close(spool(id).remaining, 40)
        XCTAssertNil(spool(id).name)
        XCTAssertEqual(spool(id).price, 20)
    }
}
