import XCTest
@testable import BlackBambuCore

/// Linking to a spool the finished prints the app saw without knowing with which one.
@MainActor
final class UncountedPrintTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = Fixtures.serial
    private let black = SpoolKind(material: "PLA", colorHex: "000000"), white = SpoolKind(material: "PLA", colorHex: "FFFFFF")
    private var directory: URL!
    private var history: JobHistory!
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0
    private var now: Date { t0 + clock }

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

    private func send(_ phase: PrintPhase, _ percent: Int, key: String? = nil, _ kind: SpoolKind, profile: String? = "GFL99") {
        clock += 200
        var r = PrinterReport()
        (r.phase, r.jobKey, r.jobName, r.percent, r.remainingMinutes, r.amsUnits) = (phase, key, key, percent, 60, [])
        r.externalSpools = [ExternalSpool(spool: Spool(material: kind.material, colorHex: kind.colorHex, profile: profile), isInUse: true)]
        last = r
        history.update(serial: serial, report: r, observedEnd: phase.isWorking ? nil : now, now: now)
        store.update(serial: serial, report: r, now: now)
        store.update(serial: serial, report: r, now: now + 20)
    }
    /// A whole print. Without a weight if `grams` is nil.
    private func run(_ key: String, _ grams: Double?, _ kind: SpoolKind? = nil, profile: String? = "GFL99", end: PrintPhase = .finished, percent: Int = 100) {
        send(.printing, 0, key: key, kind ?? black, profile: profile)
        if let grams { history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: grams, filaments: []) } }
        send(.printing, percent, key: key, kind ?? black, profile: profile)
        send(end, percent, key: key, kind ?? black, profile: profile)
    }
    private func add(_ weight: String, price: String = "20") -> UUID {
        store.add(try! SpoolEntry(weight: weight, untouched: nil, full: "1000", price: price), serial: serial, report: last, now: now)!
    }
    private func names(_ id: UUID) -> [String?] { store.uncounted(id).map(\.job.name) }
    private func all(_ id: UUID) -> Set<UUID> { Set(store.uncounted(id).map(\.id)) }
    private func job(_ name: String) -> JobRecord { history.records.last { $0.name == name }! }
    private func remaining(_ id: UUID) -> Double { store.shelf.spools.first { $0.id == id }?.remaining ?? -1 }
    private func close(_ a: Double?, _ b: Double, line: UInt = #line) { XCTAssertEqual(a ?? -999, b, accuracy: 0.0001, line: line) }

    func testAttachedOnce() {
        run("One", 28)
        run("Two", 20)
        run("Three", 10)
        let id = add("1000")
        XCTAssertEqual(names(id), ["Three", "Two", "One"])
        XCTAssertEqual(store.uncounted(id).map(\.grams), [10, 20, 28])
        XCTAssertEqual(MonthSummary(history.records, month: now).withoutPrice, 3)
        let some: Set = [job("One").id, job("Three").id]
        for _ in 0..<2 { store.attach(some, to: id) }
        close(remaining(id), 962)
        XCTAssertEqual(names(id), ["Two"])
        close(job("One").cost, 0.56)
        XCTAssertNil(job("Two").cost)
        XCTAssertEqual(job("One").shares?.map(\.spool), [id])
        close(job("One").shares?.first?.withdrawn, 28)
        let month = MonthSummary(history.records, month: now)
        XCTAssertEqual(month.withoutPrice, 1)
        close(month.cost, 0.76)
        close(month.grams, 58)
        restart()
        store.attach(some, to: id)
        send(.idle, 0, black)
        close(remaining(id), 962)
        XCTAssertEqual(names(id), ["Two"])
        // Linked to one, it is no longer offered to another.
        let other = add("500")
        XCTAssertEqual(names(other), ["Two"])
        store.attach(some, to: other)
        close(remaining(other), 500)
    }

    /// The app stops between writing the weights and writing the history, with more prints than the register usually keeps.
    func testStoppedBetweenTheTwoFiles() throws {
        for i in 0..<70 { run("N\(i)", 2) }
        let id = add("1000"), file = directory.appendingPathComponent("historique.json"), before = try Data(contentsOf: file)
        XCTAssertEqual(all(id).count, 70)
        let jobs = all(id)
        store.attach(jobs, to: id)
        close(remaining(id), 860)
        try before.write(to: file)
        restart()
        XCTAssertEqual(names(id), [], "taken from the register")
        store.attach(jobs, to: id)
        close(remaining(id), 860)
        close(job("N0").cost, 0.04)
        // The register gets short again at the next end, and the history has everything.
        run("Next", 10)
        restart()
        close(remaining(id), 850)
        XCTAssertEqual(names(id), [])
        XCTAssertEqual(history.records.count { $0.shares?.first?.spool == id }, 71)
        // The other way round: the weights were not written, so nothing is withdrawn nor linked.
        run("White", 30, white)
        let whiteSpool = add("300"), spools = directory.appendingPathComponent("bobines.json"), old = try Data(contentsOf: spools)
        store.attach(all(whiteSpool), to: whiteSpool)
        close(remaining(whiteSpool), 270)
        try old.write(to: spools)
        restart()
        close(remaining(whiteSpool), 300)
        XCTAssertEqual(names(whiteSpool), ["White"])
        store.attach(all(whiteSpool), to: whiteSpool)
        close(remaining(whiteSpool), 270)
    }

    func testOnlyWhatItCanHavePrinted() {
        run("Black", 10)
        run("PETG", 10, SpoolKind(material: "PETG", colorHex: "000000"))
        run("Other profile", 10, profile: "GFL05")
        run("White", 10, white)
        run("Unknown profile", 10, profile: nil)
        run("No weight", nil)
        run("Cancelled", 50, end: .cancelled, percent: 30)
        send(.printing, 0, key: "Unknown end", black)
        history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: 10, filaments: []) }
        send(.idle, 0, black)
        send(.printing, 5, key: "Running", black)
        history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: 10, filaments: []) }
        let id = add("1000")
        XCTAssertEqual(names(id), ["Cancelled", "Unknown profile", "Black"])
        close(store.uncounted(id).first?.grams, 15)
        store.attach(Set(history.records.map(\.id)), to: id)
        close(remaining(id), 1000 - 15 - 10 - 10)
        close(job("Cancelled").cost, 0.3)
        XCTAssertNil(job("White").shares?.first?.spool)
        // The current one goes its way: 5% printed before the weighing.
        send(.finished, 100, key: "Running", black)
        close(remaining(id), 965 - 9.5)
        XCTAssertEqual(names(id), [])
    }

    /// A deleted spool, before or after the end: what it printed does not belong to another.
    func testNeverADeletedOne() {
        send(.idle, 0, black)
        let first = add("1000")
        run("After", 10)
        store.remove(first)
        send(.idle, 0, white)
        send(.idle, 0, black)
        let second = add("1000")
        send(.printing, 50, key: "Before", black)
        history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: 10, filaments: []) }
        store.remove(second)
        restart()
        send(.finished, 100, key: "Before", black)
        XCTAssertNil(job("Before").shares?.first?.spool)
        let id = add("1000")
        XCTAssertEqual(names(id), [])
        // Deleted during the print, but replaced before the end: the new one takes it, as before.
        send(.printing, 10, key: "Replaced", black)
        history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: 10, filaments: []) }
        store.remove(id)
        _ = add("500")
        send(.finished, 100, key: "Replaced", black)
        XCTAssertNil(job("Replaced").shares?.first?.isForgotten)
        XCTAssertNotNil(job("Replaced").shares?.first?.spool)
    }

    /// More than what is left: nothing is saved. Everything that is left: the spool is empty.
    func testMoreThanWhatIsLeft() {
        run("One", 60)
        run("Two", 60)
        let id = add("100")
        let files = ["bobines.json", "historique.json"].map { try? Data(contentsOf: directory.appendingPathComponent($0)) }
        XCTAssertFalse(store.attach(all(id), to: id))
        close(remaining(id), 100)
        XCTAssertEqual(names(id), ["Two", "One"])
        XCTAssertNil(job("One").cost)
        XCTAssertEqual(["bobines.json", "historique.json"].map { try? Data(contentsOf: directory.appendingPathComponent($0)) }, files)
        XCTAssertTrue(store.attach([job("One").id], to: id))
        close(remaining(id), 40)
        // The page shows 40 g for 39.6: 40 g leave, and nothing is left.
        run("Three", 0.4)
        run("Four", 40)
        close(remaining(id), 0)
        let other = add("39.6")
        store.attach([job("Two").id], to: other)
        close(remaining(other), 39.6)
        run("Five", 40, white)
        let last = add("39.6")
        XCTAssertTrue(store.attach(all(last), to: last))
        XCTAssertEqual(remaining(last), 0)
        close(job("Five").cost, 0.8)   // the cost counts what was printed
    }

    /// Grams added by hand, then the same prints ticked: the app must be able to say so. Linking or printing is not an entry.
    func testBeforeTheLastEntry() throws {
        func before(_ id: UUID) -> [Bool?] { store.uncounted(id).map(\.isBeforeEntry) }
        func entry(_ weight: Double?, name: String = "", used: String = "") -> SpoolEntry {
            try! SpoolEntry(name: name, weight: weight.map { "\($0)" } ?? "", untouched: weight == nil ? 1000 : nil, full: "1000", price: "20", used: used)
        }
        run("One", 28)
        clock += 100
        let id = add("1000")
        XCTAssertEqual(before(id), [true])
        let created = store.shelf.spools[0].lastEntry
        XCTAssertEqual(created, now)
        store.remove(id)
        run("Two", 20)
        clock += 100
        let second = add("1000")
        run("Three", 10, white)
        run("Four", 10)
        XCTAssertEqual(names(second), ["Two", "One"])
        store.edit(second, entry(nil, name: "Black"), serial: serial, report: last, now: now)
        store.attach([job("One").id], to: second)
        XCTAssertNotEqual(store.shelf.spools[0].lastEntry, now, "neither the name, nor a print, nor a link")
        for used in [true, false] {
            clock += 1000
            store.edit(second, used ? entry(nil, used: "20") : entry(900), serial: serial, report: last, now: now)
            XCTAssertEqual(store.shelf.spools[0].lastEntry, now)
        }
        // Saved before 2.3: the date is not known.
        let file = directory.appendingPathComponent("bobines.json")
        var text = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        text["spools"] = (text["spools"] as! [[String: Any]]).map { $0.filter { $0.key != "lastEntry" } }
        try JSONSerialization.data(withJSONObject: text).write(to: file)
        restart()
        XCTAssertEqual(before(second), [nil])
    }

    /// Two spools for one print: the other share keeps the cost of the day it ended.
    func testTheOtherPartKeepsItsCost() throws {
        for isOld in [false, true] {
            send(.idle, 0, white)
            let first = add("1000", price: "40"), name = "Two colours \(isOld)"
            send(.printing, 0, key: name, white)
            history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: 100, filaments: []) }
            send(.printing, 60, key: name, white)
            send(.printing, 60, key: name, black)
            send(.finished, 100, key: name, black)
            XCTAssertNil(job(name).cost, "40 g of a spool without a known price")
            if isOld { history.edit(job(name).id) { for i in $0.shares!.indices { $0.shares![i].cost = nil } } }   // counted by 2.2
            store.edit(first, try SpoolEntry(weight: "940", untouched: 940, full: "1000", price: "10"), serial: serial, report: last, now: now)
            let id = add("500")
            store.attach(all(id), to: id)
            close(remaining(id), 460)
            close(job(name).cost, 40 * 0.02 + 60 * (isOld ? 0.01 : 0.04))
            XCTAssertEqual(job(name).shares?.map(\.spool), [first, id])
            for spool in store.shelf.spools { store.remove(spool.id) }
        }
    }

    /// Without a price, it takes the price per kilo, as at the end of a print.
    func testKiloPrice() throws {
        restart(kiloPrice: 30)
        run("One", 100)
        close(job("One").cost, 3)
        let priced = add("1000")
        store.attach(all(priced), to: priced)
        close(job("One").cost, 2)
        run("Two", 100, white)
        let free = try XCTUnwrap(store.add(SpoolEntry(weight: "1000", untouched: nil, full: "", price: ""), serial: serial, report: last, now: now))
        store.attach(all(free), to: free)
        close(job("Two").cost, 3)
    }
}
