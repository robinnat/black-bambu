import Security
import XCTest
@testable import BlackBambuCore

/// An update of the app must find everything it wrote before. The folder `Saved-1.0.1` was written by the code of version 1.0.1, with invented
/// prints, spools and printers, and every field that version can write. Never change these files: a test that fails here means lost data.
@MainActor
final class SavedDataTests: XCTestCase {
    private let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Saved-1.0.1")
    private let suite = "black-bambu-saved-\(UUID().uuidString)"
    private let a1mini = "0300AA000000000", p1s = "01P00A000000001"
    private let saved = Date(timeIntervalSince1970: 1_790_000_000)
    private var directory: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("black-bambu-test-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: source, to: directory)
        defaults = UserDefaults(suiteName: suite)
        let settings = try PropertyListSerialization.propertyList(from: Data(contentsOf: source.appendingPathComponent("settings.plist")), format: nil)
        defaults.setPersistentDomain(try XCTUnwrap(settings as? [String: Any]), forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func json(_ data: Data) throws -> NSObject { try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSObject) }
    private func original(_ name: String) throws -> NSObject { try json(Data(contentsOf: source.appendingPathComponent(name))) }

    func testSettings() throws {
        let settings = SavedSettings(defaults)
        XCTAssertEqual(settings.printers, [
            SavedPrinter(serial: a1mini, host: "192.168.0.2", name: "Workshop", model: PrinterModel(name: "A1 mini", family: .a1mini)),
            SavedPrinter(serial: p1s, host: "192.168.0.3", name: "P1S", model: PrinterModel(name: "P1S", family: .enclosed)),
        ])
        XCTAssertEqual(settings.selected, p1s)
        XCTAssertEqual(settings.kiloPrice, 18.5)
        XCTAssertEqual(settings.pins.pin(for: a1mini), String(repeating: "0a", count: 32), "the person would have to accept the certificate again")
        XCTAssertEqual(defaults.object(forKey: SavedNames.notifications) as? Bool, false)
        XCTAssertEqual(PushAllGate(serial: a1mini, defaults: defaults).lastSent, saved)

        // Written again: the same keys, the same content.
        let before = try XCTUnwrap(defaults.persistentDomain(forName: suite)), printers = try json(XCTUnwrap(defaults.data(forKey: "imprimantes")))
        settings.save(settings.printers, selected: settings.selected)
        settings.kiloPrice = settings.kiloPrice
        let after = try XCTUnwrap(defaults.persistentDomain(forName: suite))
        XCTAssertEqual(Set(after.keys), Set(before.keys))
        XCTAssertEqual(try json(XCTUnwrap(defaults.data(forKey: "imprimantes"))), printers)
    }

    func testHistoryAndSpools() throws {
        let history = JobHistory(directory: directory), store = SpoolStore(directory: directory, history: history)
        XCTAssertEqual(history.records.map(\.name), ["Frame", "Vase", "Lamp"])
        XCTAssertEqual(history.records.map(\.result), [.finished, .failed, .running])
        XCTAssertEqual(history.past(serial: a1mini).map(\.name), ["Vase", "Frame"])
        XCTAssertEqual(history.records[0].plannedGrams, 47)
        XCTAssertEqual(history.records[2].mapping, [SpoolPlace(unit: 0, slot: 2), nil])

        let spools = store.shelf.spools
        XCTAssertEqual(spools.map(\.name), ["Christmas red", nil])
        XCTAssertEqual(spools.map(\.remaining), [459.25, 712.5])
        XCTAssertEqual(spools.map(\.full), [1000, 750])
        XCTAssertEqual(spools.map(\.price), [20, 24.9])
        XCTAssertEqual(spools[0].notes?.map(\.kind), [.saved, .weight, .used])
        XCTAssertEqual(store.events(spools[0].id).count, 5, "two prints and three entries")
        XCTAssertEqual(store.place(of: spools[1].id, serial: p1s), SpoolPlace(unit: 0, slot: 2))

        // Nothing is put aside, copied or rewritten when it is opened.
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: directory.path)), Set(try FileManager.default.contentsOfDirectory(atPath: source.path)))
        // Every field is read, and written again under the same name with the same value.
        XCTAssertEqual(try json(JSONEncoder().encode(history.records)), try original("historique.json"))
        XCTAssertEqual(try json(JSONEncoder().encode(store.shelf)), try original("bobines.json"))
    }

    func testImages() {
        let history = JobHistory(directory: directory), images = PlateImages(directory: directory, history: history)
        XCTAssertNotNil(images.data(for: history.records[0].id))
        XCTAssertNil(images.data(for: history.records[1].id))
    }

    func testLastState() throws {
        let state = try XCTUnwrap(ReportCache(serial: p1s, directory: directory).load(now: saved + 60))
        XCTAssertEqual(state.report.jobName, "Lamp")
        XCTAssertEqual(state.observedEnd, saved)
        XCTAssertEqual(state.model?.name, "P1S")
        XCTAssertEqual(try json(JSONEncoder().encode(state)), try original("etat-d3c84ae726b953e4.json"))
    }

    /// Nothing is written in the keychain: only what the app would ask it.
    func testAccessCode() {
        let query = AccessCodeStore.query(a1mini)
        XCTAssertEqual(Set(query.keys), [kSecClass, kSecAttrService, kSecAttrAccount], "no access group, and nothing else that would miss the entry")
        XCTAssertEqual(query[kSecClass] as! CFString, kSecClassGenericPassword)
        XCTAssertEqual(query[kSecAttrAccount] as? String, a1mini)
        XCTAssertEqual(query[kSecAttrService] as? String, AppIdentity.identifier + ".code-acces")
    }

    /// The same for the licence, which came with version 1.0.1. Losing it would ask for the key again.
    func testLicence() throws {
        let query = KeychainLicenseStore.entry.query
        XCTAssertEqual(Set(query.keys), [kSecClass, kSecAttrService, kSecAttrAccount])
        XCTAssertEqual([query[kSecAttrService] as? String, query[kSecAttrAccount] as? String], [AppIdentity.identifier + ".licence", "licence"])
        XCTAssertEqual(try json(JSONEncoder().encode(StoredLicense(key: "K", license: "L"))), ["cle": "K", "licence": "L"] as NSDictionary)
    }

    /// The names of the files, folders, settings and alerts, written here a second time on purpose.
    func testFrozenNames() {
        XCTAssertEqual([SavedNames.folder, SavedNames.history, SavedNames.spools, SavedNames.images, SavedNames.lock], ["Bobine", "historique.json", "bobines.json", "images", "ouverte.verrou"])
        XCTAssertEqual([SavedNames.unreadable, SavedNames.beforeTheCount, SavedNames.beforePlaces, SavedNames.beforeNotes], ["illisible.json", "avant-2.1.json", "avant-2.2.json", "avant-0.5.2.json"])
        XCTAssertEqual([SavedNames.printers, SavedNames.selected, SavedNames.kiloPrice, SavedNames.certificates, SavedNames.notifications], ["imprimantes", "choisie", "prixAuKilo", "certificats", "notifications"])
        XCTAssertEqual([SavedNames.pauseAlert, SavedNames.shortageAlert, SavedNames.accessCode], ["pause", "manque", ".code-acces"])
        XCTAssertEqual([SavedNames.license, SavedNames.licenseAccount], [".licence", "licence"])
        XCTAssertEqual([SavedNames.state(p1s), SavedNames.lastRequest(a1mini)], ["etat-d3c84ae726b953e4.json", "pushall.2d26c911f09dc430"])
    }

    /// The words written in the files for each case.
    func testFrozenCases() {
        XCTAssertEqual([JobRecord.Result.running, .finished, .failed, .cancelled, .unknown].map(\.rawValue), ["running", "finished", "failed", "cancelled", "unknown"])
        XCTAssertEqual([SpoolNote.Kind.saved, .weight, .used].map(\.rawValue), ["saved", "weight", "used"])
        XCTAssertEqual([PlateStartup.Written.all, .part, .nothing].map(\.rawValue), ["all", "part", "nothing"])
        XCTAssertEqual(PrinterFamily.allCases.map(\.rawValue), ["a1mini", "a1", "enclosed", "open", "other"])
        XCTAssertEqual([HeatTrend.stable, .heating, .cooling].map(\.rawValue), ["stable", "heating", "cooling"])
    }
}
