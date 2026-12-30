import XCTest
@testable import BlackBambuCore

/// The history of a spool: what each print withdrew from it, and what the person wrote.
@MainActor
final class SpoolHistoryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = Fixtures.serial
    private let black = SpoolKind(material: "PLA", colorHex: "000000"), white = SpoolKind(material: "PLA", colorHex: "FFFFFF")
    private var directory: URL!
    private var history: JobHistory!
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0
    private var now: Date { t0 + clock }
    private var file: URL { directory.appendingPathComponent("bobines.json") }
    private var copy: URL { directory.appendingPathComponent("bobines.avant-0.5.2.json") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
        clock = 0
        restart()
        send(.idle, 0, black)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func restart() {
        history = JobHistory(directory: directory)
        store = SpoolStore(directory: directory, history: history)
    }

    private func send(_ phase: PrintPhase, _ percent: Int, key: String? = nil, _ kind: SpoolKind) {
        clock += 200
        var r = PrinterReport()
        (r.phase, r.jobKey, r.jobName, r.percent, r.remainingMinutes, r.amsUnits) = (phase, key, key, percent, 60, [])
        r.externalSpools = [ExternalSpool(spool: Spool(material: kind.material, colorHex: kind.colorHex, profile: "GFL99"), isInUse: true)]
        last = r
        history.update(serial: serial, report: r, observedEnd: phase.isWorking ? nil : now, now: now)
        store.update(serial: serial, report: r, now: now)
        store.update(serial: serial, report: r, now: now + 20)
    }
    private func start(_ key: String, _ grams: Double?, _ kind: SpoolKind? = nil) {
        send(.printing, 0, key: key, kind ?? black)
        if let grams { history.edit(history.records.last!.id) { $0.usage = PlateUsage(grams: grams, filaments: []) } }
    }
    private func run(_ key: String, _ grams: Double?, _ kind: SpoolKind? = nil, end: PrintPhase = .finished, percent: Int = 100) {
        start(key, grams, kind)
        send(.printing, percent, key: key, kind ?? black)
        send(end, percent, key: key, kind ?? black)
    }
    @discardableResult private func add(_ weight: String, used: String = "") -> UUID {
        clock += 10
        return store.add(try! SpoolEntry(weight: weight, untouched: nil, full: "1000", price: "20", used: used), serial: serial, report: last, now: now)!
    }
    private func edit(_ id: UUID, _ weight: String? = nil, name: String = "", price: String = "20", used: String = "") {
        clock += 10
        let entry = try! SpoolEntry(name: name, weight: weight ?? "", untouched: weight == nil ? remaining(id) : nil, full: "1000", price: price, used: used)
        XCTAssertTrue(store.edit(id, entry, serial: serial, report: last, now: now))
    }
    private func remaining(_ id: UUID) -> Double { store.shelf.spools.first { $0.id == id }?.remaining ?? -1 }
    /// "One -28", "weight 700", "added -58", "saved 1000", from top to bottom.
    private func lines(_ id: UUID) -> [String] {
        func text(_ grams: Double) -> String { String(format: "%g", grams) }
        return store.events(id).map { event in
            switch event.what {
            case .print(let job, let grams): "\(job.name ?? "-") \(grams.map { "-" + text($0) } ?? "?")"
            case .note(let note):
                switch note.kind {
                case .saved: "saved \(text(note.grams))"
                case .weight: "weight \(text(note.grams))"
                case .used: "added -\(text(note.grams))"
                }
            }
        }
    }

    func testPrintsAndEntriesTogether() {
        let id = add("1000")
        run("One", 28)
        edit(id, used: "28+20+10")
        run("Two", 40, end: .failed(nil), percent: 50)
        edit(id, "700")
        run("Three", 10)
        XCTAssertEqual(lines(id), ["Three -10", "weight 700", "Two -20", "added -58", "One -28", "saved 1000"])
        let dates = store.events(id).map(\.date)
        XCTAssertEqual(dates, dates.sorted(by: >))
        XCTAssertEqual(Set(store.events(id).map(\.id)).count, 6)
        XCTAssertEqual(remaining(id), 690)
        XCTAssertEqual(store.shelf.spools[0].hasOlderEntries, false)
        let before = lines(id)
        restart()
        XCTAssertEqual(lines(id), before, "read back from the disk")
    }

    /// The weight first, then what is withdrawn from it: the used filament is therefore above.
    func testTwoEntriesAtOnce() {
        let id = add("1000", used: "340")
        XCTAssertEqual(lines(id), ["added -340", "saved 1000"])
        edit(id, "500", used: "30")
        XCTAssertEqual(lines(id).prefix(2), ["added -30", "weight 500"])
        XCTAssertEqual(remaining(id), 470)
    }

    func testNameAndPriceAreNotEntries() {
        let id = add("1000"), before = lines(id)
        edit(id, name: "Black")
        edit(id, name: "Black", price: "25")
        XCTAssertEqual(lines(id), before)
        XCTAssertEqual(store.shelf.spools[0].name, "Black")
    }

    func testOnePrintWithTwoSpools() {
        let first = add("1000")
        send(.idle, 0, white)
        send(.idle, 0, white)
        let second = add("500")
        send(.idle, 0, black)
        start("Two colours", 100)
        send(.printing, 60, key: "Two colours", black)
        send(.printing, 60, key: "Two colours", white)
        XCTAssertEqual(lines(first), ["saved 1000"], "not before the end")
        send(.finished, 100, key: "Two colours", white)
        XCTAssertEqual(lines(first), ["Two colours -60", "saved 1000"])
        XCTAssertEqual(lines(second), ["Two colours -40", "saved 500"])
    }

    /// It takes its place at the date of the print, not at the one of the click.
    func testAttachedLater() {
        run("One", 28)
        run("Two", 20)
        let id = add("1000")
        run("Three", 10)
        XCTAssertEqual(lines(id), ["Three -10", "saved 1000"])
        store.attach([history.records[0].id], to: id)
        XCTAssertEqual(lines(id), ["Three -10", "saved 1000", "One -28"])
        XCTAssertEqual(remaining(id), 962)
    }

    func testOnlyWhatWasWithdrawn() {
        let id = add("1000")
        // Weighed in the middle: the first half is already in the weight typed.
        start("Weighed", 100)
        send(.printing, 50, key: "Weighed", black)
        edit(id, "900")
        send(.finished, 100, key: "Weighed", black)
        XCTAssertEqual(lines(id), ["Weighed -50", "weight 900", "saved 1000"])
        // The weight of the file could not be read.
        run("No weight", nil)
        XCTAssertEqual(lines(id).first, "No weight ?")
        // That was all that was left.
        edit(id, "30")
        run("Too much", 80)
        XCTAssertEqual(lines(id).first, "Too much -30")
        XCTAssertEqual(remaining(id), 0)
    }

    /// Emptied on the way: what was left on it is withdrawn, and the line says so.
    func testRunsOutDuringAPrint() {
        let id = add("50")
        start("Long", 200)
        send(.printing, 40, key: "Long", black)
        send(.paused(.filamentRunout), 40, key: "Long", black)
        send(.printing, 40, key: "Long", white)
        send(.finished, 100, key: "Long", white)
        XCTAssertEqual(remaining(id), 0)
        XCTAssertEqual(lines(id), ["Long -50", "saved 50"])
        // Noted by an earlier version, which wrote zero.
        history.edit(history.records.last!.id) { $0.shares![0].withdrawn = 0 }
        XCTAssertEqual(lines(id).first, "Long ?")
    }

    /// An earlier file: nothing is invented, the prints are already there, and a copy is kept as long as no entry is noted.
    func testOldFile() throws {
        let id = add("1000")
        run("One", 28)
        var text = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        text["spools"] = (text["spools"] as! [[String: Any]]).map { $0.filter { $0.key != "notes" } }
        let old = try JSONSerialization.data(withJSONObject: text)
        try old.write(to: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        restart()
        XCTAssertEqual(try Data(contentsOf: copy), old)
        XCTAssertEqual(lines(id), ["One -28"])
        XCTAssertEqual(store.shelf.spools[0].hasOlderEntries, true)
        XCTAssertNotNil(store.shelf.spools[0].lastEntry)
        edit(id, used: "12")
        XCTAssertEqual(lines(id), ["added -12", "One -28"])
        restart()
        XCTAssertEqual(try Data(contentsOf: copy), old, "it no longer follows")
        XCTAssertEqual(lines(id), ["added -12", "One -28"])
        XCTAssertEqual(store.shelf.spools[0].hasOlderEntries, true, "the first entry is still missing")
        XCTAssertEqual(remaining(id), 960)
    }

    /// An entry from a future version: the list empties, never the weights.
    func testUnreadableEntriesKeepTheSpool() throws {
        let id = add("1000")
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains(#""saved""#))
        try text.replacingOccurrences(of: #""saved""#, with: #""other""#).write(to: file, atomically: true, encoding: .utf8)
        restart()
        XCTAssertEqual(remaining(id), 1000)
        XCTAssertEqual(lines(id), [])
    }

    func testRemovedSpool() {
        let id = add("1000")
        run("One", 28)
        store.remove(id)
        XCTAssertEqual(lines(id), [])
        XCTAssertEqual(history.records.count, 1, "the print stays in the history")
        let other = add("500")
        XCTAssertEqual(lines(other), ["saved 500"], "what it printed does not go to another")
    }

    /// The oldest prints leave the history. The weight does not move, and the entries stay.
    func testFullHistory() {
        let id = add("1000")
        run("First", 28)
        let filler = (0..<JobHistory.limit - 1).map { i in
            var job = JobRecord(name: "Other \(i)", start: now + Double(i), end: now + Double(i) + 0.5, result: .finished, materials: [], grams: 1)
            job.printer = "other"
            return job
        }
        let all = try! JSONEncoder().encode(history.records + filler)
        try! all.write(to: directory.appendingPathComponent("historique.json"))
        clock += 2000
        restart()
        XCTAssertEqual(history.records.count, JobHistory.limit)
        XCTAssertEqual(lines(id), ["First -28", "saved 1000"])
        run("Last", 10)
        XCTAssertEqual(history.records.count, JobHistory.limit)
        XCTAssertEqual(lines(id), ["Last -10", "saved 1000"])
        XCTAssertEqual(remaining(id), 962)
    }
}
