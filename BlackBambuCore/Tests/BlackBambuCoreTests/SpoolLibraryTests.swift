import XCTest
@testable import BlackBambuCore

/// The spool library: what the printer announces, and the spool it points to.
@MainActor
final class SpoolLibraryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let serial = Fixtures.serial
    private let black = SpoolKind(material: "PLA", colorHex: "000000"), white = SpoolKind(material: "PLA", colorHex: "FFFFFF")
    private let red = SpoolKind(material: "PLA", colorHex: "C8102E"), petg = SpoolKind(material: "PETG", colorHex: "000000")
    private var directory: URL!
    private var history: JobHistory!
    private var store: SpoolStore!
    private var last = PrinterReport()
    private var clock: TimeInterval = 0

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
        (clock, last) = (0, PrinterReport())
        restart()
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func restart() {
        history = JobHistory(directory: directory)
        store = SpoolStore(directory: directory, history: history)
    }

    private var now: Date { t0 + clock }

    /// A report, so many seconds after the previous one.
    private func say(_ kind: SpoolKind?, _ profile: String? = "GFL99", _ phase: PrintPhase = .idle, _ percent: Int = 0, key: String = "Vase", after seconds: TimeInterval = 2) {
        clock += seconds
        var r = PrinterReport()
        (r.phase, r.jobKey, r.jobName, r.percent, r.remainingMinutes) = (phase, key, key, percent, 60)
        r.amsUnits = []
        let spool = Spool(material: kind?.material, colorHex: kind?.colorHex, profile: kind == nil ? nil : profile)
        r.externalSpools = [ExternalSpool(spool: spool, isInUse: true)]
        r.source = .external
        r.filament = kind.map { Filament(material: $0.material, colorHex: $0.colorHex, source: .external) }
        last = r
        history.update(serial: serial, report: r, observedEnd: phase.isWorking ? nil : now, now: now)
        store.update(serial: serial, report: r, now: now)
    }

    /// An announcement that lasts.
    private func announce(_ kind: SpoolKind?, _ profile: String? = "GFL99", _ phase: PrintPhase = .idle, _ percent: Int = 0, key: String = "Vase") {
        say(kind, profile, phase, percent, key: key, after: 200)
        say(kind, profile, phase, percent, key: key, after: 20)
    }

    /// Saves the spool in place, as the printer announces it.
    private func add(_ grams: Double = 1000, name: String = "", price: Double? = nil) -> UUID {
        store.add(entry(grams, name: name, price: price), serial: serial, report: last, now: now)!
    }
    private func entry(_ grams: Double?, name: String = "", price: Double? = nil) -> SpoolEntry {
        try! SpoolEntry(name: name, weight: Self.text(grams), untouched: grams == nil ? 1000 : nil, full: price == nil ? "" : "1000", price: Self.text(price))
    }

    private func choose(_ id: UUID, weight: Double? = nil) { store.choose(id, weight.map { entry($0) }, serial: serial, report: last, now: now) }
    private func later() { store.later(serial: serial, report: last, now: now) }
    private static func text(_ value: Double?) -> String { value.map { String(Int($0)) } ?? "" }
    private func weigh(_ grams: Double) { history.edit(job.id) { $0.usage = PlateUsage(grams: grams, filaments: []) } }
    private func spool(_ id: UUID) -> FilamentSpool? { store.shelf.spools.first { $0.id == id } }
    private var job: JobRecord { history.records.last! }
    private var inPlace: SpoolShelf.InPlace { store.inPlace(serial: serial, report: last) }
    private var current: UUID? { if case .one(let spool) = inPlace { spool.id } else { nil } }
    private var choices: [UUID] { store.choices(serial: serial, report: last).map(\.id) }
    private var sameMaterial: [UUID] { store.sameMaterial(serial: serial, report: last).map(\.id) }
    private func remaining(_ ids: UUID...) -> [Double?] { ids.map { spool($0)?.remaining } }
    private func colors(_ job: JobRecord) -> [String?] { job.filaments.map(\.colorHex) }

    // MARK: Recognising

    func testBlackRedBlack() {
        announce(black)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        let noire = add()
        announce(red)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        let rouge = add()
        XCTAssertEqual([noire, rouge].map { spool($0)?.kind }, [black, red], "the colour comes from the printer")
        for _ in 0..<2 {
            announce(black)
            XCTAssertEqual(current, noire)
            announce(red)
            XCTAssertEqual(current, rouge)
            restart()
        }
    }

    /// "Taken back from your library": said once, and only if the app chose by itself.
    func testBackFromTheLibrary() {
        func isBack() -> Bool { store.isBack(serial: serial, report: last) }
        announce(black)
        let noire = add()
        announce(red)
        XCTAssertFalse(isBack())
        _ = add()
        XCTAssertFalse(isBack(), "the person has just saved it")
        announce(black)
        XCTAssertTrue(isBack())
        restart()
        announce(black)
        XCTAssertTrue(isBack(), "not seen yet")
        say(petg)
        XCTAssertFalse(isBack())
        say(black)
        store.backSeen(serial: serial)
        restart()
        announce(black)
        XCTAssertFalse(isBack())
        announce(red)
        XCTAssertTrue(isBack(), "a new change")
        announce(black)
        let other = add()
        choose(noire)
        XCTAssertFalse(isBack(), "the person has just chosen it")
        choose(other)
        XCTAssertFalse(isBack())
    }

    /// "Not this one?": a second identical spool is saved, and that one is in place.
    func testTwoIdenticalSpools() {
        announce(black)
        let one = add(), two = add()
        XCTAssertEqual(current, two)
        XCTAssertEqual(choices, [two, one])
        choose(one)
        for _ in 0..<3 { announce(black); restart(); XCTAssertEqual(current, one) }
        announce(white)
        XCTAssertEqual(choices, [])
        announce(black)
        XCTAssertEqual(inPlace, .several, "two identical spools are chosen by hand")
        later()
        XCTAssertEqual(inPlace, .several, "\"Not now\" is not an answer to this question")
        choose(two)
        announce(black)
        XCTAssertEqual(current, two)
    }

    /// The announcement repeats, disappears for a while, the app and the printer restart: the spool stays.
    func testTheSameAnnouncementChangesNothing() {
        announce(black)
        let one = add()
        _ = add()
        choose(one)
        announce(nil)
        XCTAssertEqual(inPlace, .unknown)
        announce(black)
        restart()
        announce(black)
        XCTAssertEqual(current, one)
    }

    func testProfile() {
        announce(black, nil)
        let one = add()
        // The profile arrives later: it is the same announcement.
        say(black, "GFA00")
        XCTAssertEqual(current, one)
        XCTAssertEqual(spool(one)?.signature, SpoolSignature(black, profile: "GFA00"))
        // Another profile: another filament.
        announce(black, "GFL99")
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        let two = add()
        announce(black, "GFA00")
        XCTAssertEqual(current, one)
        announce(black, "GFL99")
        XCTAssertEqual(current, two)
        announce(black, nil)
        XCTAssertEqual(current, two, "a profile that disappears changes nothing")
    }

    /// The printer restarts and says the profile late: if it is not the one of the spool taken back, it is another filament.
    func testLateProfileOfAnotherFilament() {
        announce(black, "GFA00")
        let one = add()
        announce(white)
        announce(black, nil, .printing, 10)
        XCTAssertEqual(current, one)
        weigh(100)
        announce(black, "GFL99", .printing, 20)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(one), [980])
    }

    /// A close colour offers nothing.
    func testNoChoiceOnMereLikeness() {
        announce(SpoolKind(material: "PLA", colorHex: "8E0B20"))
        let dark = add()
        announce(SpoolKind(material: "PETG", colorHex: "C8102E"))
        _ = add()
        announce(red)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        XCTAssertEqual(choices, [])
        XCTAssertEqual(sameMaterial, [dark])
    }

    func testNotNow() {
        announce(black)
        later()
        XCTAssertEqual(inPlace, .unsaved(isLater: true))
        announce(nil)
        restart()
        announce(black)
        XCTAssertEqual(inPlace, .unsaved(isLater: true), "the answer holds, even when the app restarts")
        // The print is noted with its colour, without a withdrawal.
        say(black, "GFL99", .printing, 10)
        weigh(100)
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(colors(job), ["000000"])
        XCTAssertNil(job.shares?.first?.withdrawn)
        announce(white)
        XCTAssertEqual(inPlace, .unsaved(isLater: false), "another filament asks the question again")
        announce(black)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        later()
        let noire = add()
        XCTAssertEqual(current, noire, "saving stays possible")
    }

    /// Nothing is saved without an announced filament, nor on an announcement that still moves.
    func testNothingIsAddedOffThePrinter() {
        announce(nil)
        XCTAssertNil(store.add(entry(1000), serial: serial, report: last, now: now))
        announce(black)
        let noire = add()
        say(petg)
        XCTAssertNil(store.add(entry(1000), serial: serial, report: last, now: now))
        choose(noire)
        later()
        XCTAssertEqual(store.shelf.spools.map(\.id), [noire])
        say(black)
        XCTAssertEqual(current, noire)
    }

    // MARK: "It is one of my spools"

    /// A single announcement per spool, the last one. The prints already made keep their colour.
    func testOneOfMySpools() {
        announce(petg)
        let other = add()
        announce(red)
        let id = add(price: 20)
        say(red, "GFL99", .printing, 1, key: "Before")
        weigh(100)
        say(red, "GFL99", .finished, 100, key: "Before")
        let before = job
        announce(black)
        XCTAssertEqual(sameMaterial, [id])
        choose(other)
        XCTAssertEqual(inPlace, .unsaved(isLater: false), "another material: never")
        choose(id)
        XCTAssertEqual(current, id)
        XCTAssertEqual(spool(id)?.kind, black)
        XCTAssertEqual(sameMaterial, [])
        say(black, "GFL99", .printing, 1, key: "After")
        weigh(100)
        say(black, "GFL99", .finished, 100, key: "After")
        restart()
        XCTAssertEqual(history.records.map(colors), [["C8102E"], ["000000"]])
        XCTAssertEqual(history.records.first, before)
        XCTAssertEqual(remaining(id), [800])
        // The next real red one is not taken for it.
        announce(red)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        announce(black)
        XCTAssertEqual(current, id)
    }

    /// Wrong row: the first one gets its colour and its count back.
    func testWrongLine() {
        announce(red)
        let rouge = add()
        announce(white)
        let blanche = add()
        announce(black, "GFL99", .printing, 10)
        weigh(100)
        XCTAssertEqual(sameMaterial, [blanche, rouge])
        choose(rouge)
        XCTAssertEqual(sameMaterial, [blanche], "\"Not this one?\" still shows the others")
        clock += 30
        choose(blanche)
        XCTAssertEqual(job.shares?.map(\.spool), [blanche])
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(rouge, blanche), [1000, 900])
        XCTAssertEqual([rouge, blanche].map { spool($0)?.kind }, [red, black])
        announce(red)
        XCTAssertEqual(current, rouge)
    }

    /// The same, when the clicked spool had started the print: it keeps what it printed.
    func testWrongLineAfterAChange() {
        announce(white)
        let blanche = add()
        announce(red)
        let rouge = add()
        say(red, "GFL99", .printing, 1)
        weigh(100)
        announce(black, "GFL99", .paused(.user), 40)
        choose(rouge)
        clock += 30
        choose(blanche)
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(rouge, blanche), [960, 940])
        XCTAssertEqual(colors(job), ["C8102E", "000000"])
    }

    // MARK: Empty spools

    func testAnEmptySpoolNeverComesBackAlone() {
        announce(black)
        let old = add(50)
        say(black, "GFL99", .printing, 1)
        weigh(100)
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(old), [0])
        XCTAssertEqual(current, old, "it stays in place as long as nothing changes")
        announce(white)
        announce(black, "GFL99", .printing, 5, key: "Other")
        weigh(100)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
        XCTAssertEqual(choices, [])
        XCTAssertEqual(sameMaterial, [old])
        choose(old)
        XCTAssertEqual(inPlace, .unsaved(isLater: false), "its weight is needed first")
        XCTAssertNil(store.takeShortage(serial: serial))
        say(black, "GFL99", .printing, 40, key: "Other")
        choose(old, weight: 500)
        XCTAssertEqual(current, old)
        say(black, "GFL99", .finished, 100, key: "Other")
        XCTAssertEqual(remaining(old), [440], "what is printed before the weighing is already counted")
    }

    // MARK: Announcements that move

    /// Material changed before the colour: nothing blinks and nothing is counted.
    func testHalfwayAnnouncement() {
        announce(black)
        let noire = add()
        say(black, "GFL99", .printing, 10)
        weigh(100)
        say(black, "GFL99", .paused(.user), 40)
        let shares = job.shares
        say(petg, "GFG99", .paused(.user), 40)
        XCTAssertEqual(inPlace, .unknown)
        XCTAssertEqual(store.settlesAt(serial: serial), now + SpoolStore.settleDelay)
        say(SpoolKind(material: "PETG", colorHex: "C8102E"), "GFG99", .paused(.user), 40, after: 10)
        XCTAssertEqual(inPlace, .unknown)
        XCTAssertEqual(job.shares, shares)
        say(SpoolKind(material: "PETG", colorHex: "C8102E"), "GFG99", .paused(.user), 40, after: 10)
        XCTAssertEqual(inPlace, .unknown)
        // Back to the starting point: as if nothing had happened.
        say(black, "GFL99", .paused(.user), 40)
        XCTAssertNil(store.settlesAt(serial: serial))
        XCTAssertEqual(current, noire)
        XCTAssertEqual(store.shelf.spools.count, 1)
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(job.shares?.count, 1)
        XCTAssertEqual(spool(noire)?.remaining, 900)
    }

    /// Even when too slow, the middle step leaves no share: the printer is paused.
    func testSlowHalfwayAnnouncement() {
        announce(black)
        let noire = add()
        say(black, "GFL99", .printing, 10)
        weigh(100)
        announce(petg, "GFG99", .paused(.user), 40)
        announce(red, "GFL99", .paused(.user), 40)
        let rouge = add()
        say(red, "GFL99", .printing, 70)
        say(red, "GFL99", .finished, 100)
        XCTAssertEqual(job.shares?.map(\.spool), [noire, rouge])
        XCTAssertEqual(spool(noire)?.remaining, 960)
        XCTAssertEqual(spool(rouge)?.remaining, 940)
    }

    // MARK: Counting

    /// "Not this one?": the app had guessed the wrong one, from the start of the print.
    func testNotThisOne() {
        announce(black)
        let old = add(price: 20)
        say(black, "GFL99", .printing, 1)
        weigh(100)
        say(black, "GFL99", .printing, 40, after: 3000)
        let new = add(800, price: 30)
        XCTAssertEqual(job.shares?.map(\.spool), [new])
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(old, new), [1000, 740], "the weight typed at 40% already takes the start into account")
        XCTAssertEqual(job.cost ?? 0, 3, accuracy: 0.0001)
        // The next time, without typing anything: everything is its own.
        say(black, "GFL99", .printing, 1, key: "Other")
        weigh(100)
        say(black, "GFL99", .printing, 40, key: "Other", after: 3000)
        choose(old)
        say(black, "GFL99", .finished, 100, key: "Other")
        XCTAssertEqual(remaining(old, new), [900, 740])
    }

    /// Chosen during this print: changing it right away is a click on the wrong row, well after it is another spool taking over.
    func testChangedAgainWhilePrinting() {
        announce(black)
        let one = add(), two = add()
        announce(white)
        announce(black, "GFL99", .printing, 1)
        weigh(100)
        choose(one)
        clock += 100
        choose(two)
        clock += 100
        choose(one)
        XCTAssertEqual(job.shares?.map(\.spool), [one])
        say(black, "GFL99", .printing, 40, after: 130)
        choose(two)
        XCTAssertEqual(job.shares?.map(\.spool), [one, two])
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(one, two), [960, 940])
    }

    func testUnansweredQuestionTakesNothing() {
        announce(black)
        let noire = add()
        say(black, "GFL99", .printing, 1)
        weigh(100)
        announce(red, "GFL99", .paused(.user), 40)
        say(red, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(noire), [960])
        XCTAssertEqual(job.shares?.map(\.spool), [noire, nil])
        XCTAssertEqual(colors(job), ["000000", "C8102E"])
        XCTAssertNil(job.cost)
    }

    func testAnswerDuringThePrint() {
        announce(red)
        let one = add()
        _ = add()
        announce(black)
        let noire = add()
        say(black, "GFL99", .printing, 1)
        weigh(100)
        announce(red, "GFL99", .paused(.user), 40)
        XCTAssertEqual(inPlace, .several)
        say(red, "GFL99", .printing, 80)
        choose(one)
        say(red, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(noire, one), [960, 940], "it was this one since the change")
    }

    /// The same change, but where only the profile changes: the old spool does not pay for the rest.
    func testOnlyTheProfileChanges() {
        announce(black, "GFA00")
        let noire = add()
        say(black, "GFA00", .printing, 1)
        weigh(100)
        announce(black, "GFL99", .paused(.user), 40)
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(spool(noire)?.remaining, 960)
    }

    /// The person sets the screen of the printer afterwards: it is still the same spool, so a single share.
    func testSameSpoolUnderTwoAnnouncements() {
        announce(black)
        let id = add()
        say(black, "GFL99", .printing, 1)
        weigh(100)
        announce(red, "GFL99", .printing, 40)
        choose(id)
        XCTAssertEqual(colors(job), ["C8102E"])
        XCTAssertNil(store.missing(serial: serial))
        say(red, "GFL99", .finished, 100)
        XCTAssertEqual(job.shares?.count, 1)
        XCTAssertEqual(remaining(id), [900])
        XCTAssertFalse(job.isEstimate)
    }

    /// Weighed before or after the change of setting: the start is only withdrawn once.
    func testWeighedUnderTwoAnnouncements() {
        for (key, percent) in [("Before", 20), ("After", 60)] {
            announce(black)
            let id = add()
            say(black, "GFL99", .printing, 1, key: key)
            weigh(100)
            func edit() { store.edit(id, entry(500), serial: serial, report: last, now: now) }
            say(black, "GFL99", .printing, 20, key: key)
            if percent == 20 { edit() }
            announce(red, "GFL99", .printing, 40, key: key)
            choose(id)
            say(red, "GFL99", .printing, 60, key: key)
            if percent == 60 { edit() }
            say(red, "GFL99", .finished, 100, key: key)
            XCTAssertEqual(remaining(id), [500 - Double(100 - percent)])
        }
    }

    // MARK: Correcting, deleting

    /// Correcting a spool touches neither its colour nor what is already printed.
    func testEdit() throws {
        announce(black)
        let id = add(price: 20)
        say(black, "GFL99", .printing, 1)
        weigh(100)
        say(black, "GFL99", .finished, 100)
        let before = history.records
        store.edit(id, try SpoolEntry(name: " The black one ", weight: "", untouched: 900, full: "1000", price: "30"), serial: serial, report: last, now: now)
        restart()
        XCTAssertEqual(history.records, before)
        XCTAssertEqual(spool(id)?.name, "The black one")
        XCTAssertEqual(spool(id)?.price, 30)
        XCTAssertEqual(spool(id)?.kind, black)
        XCTAssertEqual(remaining(id), [900])
        XCTAssertEqual(current, id)
    }

    /// Deleting the spool in place means "Not now", and another identical one does not pay for what is already printed.
    func testDeletedWhilePrinting() {
        announce(black)
        let one = add(), two = add()
        say(black, "GFL99", .printing, 50)
        weigh(100)
        store.remove(two)
        for _ in 0..<2 {
            say(black, "GFL99", .printing, 60)
            XCTAssertEqual(inPlace, .unsaved(isLater: true))
            XCTAssertEqual(choices, [one], "it can be chosen by hand")
            restart()
        }
        say(black, "GFL99", .finished, 100)
        XCTAssertEqual(remaining(one), [1000])
        XCTAssertEqual(colors(job), ["000000"], "the colour stays")
        announce(white)
        announce(black)
        XCTAssertEqual(current, one)
        store.remove(one)
        XCTAssertEqual(inPlace, .unsaved(isLater: true))
        announce(white)
        announce(black)
        XCTAssertEqual(inPlace, .unsaved(isLater: false))
    }

    func testLibraryOrder() {
        announce(red)
        let rouge = add()
        announce(white)
        let blanche = add()
        announce(black)
        let noire = add()
        XCTAssertEqual(store.library(serial: serial, report: last).map(\.id), [noire, blanche, rouge])
        announce(red, "GFL99", .printing, 10)
        announce(petg)
        XCTAssertEqual(store.library(serial: serial, report: last).map(\.id), [rouge, noire, blanche], "the last used first")
        announce(white)
        XCTAssertEqual(store.library(serial: serial, report: last).map(\.id), [blanche, rouge, noire])
    }

    // MARK: The old file

    /// A file written by version 2.1: one chosen spool, another identical one, nothing to type again.
    func testOldFile() throws {
        let printer = fingerprint(serial), one = UUID(), two = UUID(), jobID = UUID()
        let kind = #"{"material":"PLA","colorHex":"000000","isTransparent":false}"#
        let old = #"""
        {"spools":[{"id":"\#(one)","kind":\#(kind),"remaining":640.5,"full":1000,"price":24.99,"lastUsed":788000000,"isFinished":false},
                   {"id":"\#(two)","kind":\#(kind),"remaining":1000,"isFinished":false}],
         "chosen":{"\#(printer)":"\#(one)"},
         "settled":[{"job":"\#(jobID)","shares":[{"spool":"\#(one)","kind":\#(kind),"since":0,"countedSince":0,"grams":10,"withdrawn":10}],"cost":0.25}]}
        """#
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(old.utf8).write(to: directory.appendingPathComponent("bobines.json"))
        restart()
        XCTAssertEqual(store.shelf.spools.map(\.remaining), [640.5, 1000])
        XCTAssertEqual(store.shelf.spools[0].price, 24.99)
        XCTAssertEqual(store.shelf.spools.map(\.signature), [SpoolSignature(black), SpoolSignature(black)])
        // The profile is received for the first time: no question.
        say(black, "GFA00")
        XCTAssertEqual(current, one)
        XCTAssertFalse(store.isBack(serial: serial, report: last))
        restart()
        say(black, "GFA00")
        XCTAssertEqual(current, one)
        XCTAssertEqual(store.shelf.spools.map(\.remaining), [640.5, 1000])
        XCTAssertEqual(spool(one)?.signature, SpoolSignature(black, profile: "GFA00"))
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("bobines.avant-2.2.json")), Data(old.utf8), "the old file is kept next to the new one")
    }

    /// 2.2 was opened once without writing anything, then 2.1 went on: the copy is not the one of the first day.
    func testCopyFollowsTheOldFile() throws {
        let copy = directory.appendingPathComponent("bobines.avant-2.2.json"), file = directory.appendingPathComponent("bobines.json")
        func old(_ grams: Int) -> Data { Data(#"{"spools":[{"id":"\#(id)","kind":{"material":"PLA","colorHex":"000000","isTransparent":false},"remaining":\#(grams),"isFinished":false}],"chosen":{},"settled":[]}"#.utf8) }
        let id = UUID()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for grams in [700, 640] {
            try old(grams).write(to: file)
            restart()
            XCTAssertEqual(store.shelf.spools.map(\.remaining), [Double(grams)])
            XCTAssertEqual(try Data(contentsOf: copy), old(grams))
        }
        // Written by 2.2: the copy no longer moves.
        say(black, "GFA00")
        XCTAssertNotEqual(try Data(contentsOf: file), old(640))
        restart()
        XCTAssertEqual(try Data(contentsOf: copy), old(640))
    }
}
