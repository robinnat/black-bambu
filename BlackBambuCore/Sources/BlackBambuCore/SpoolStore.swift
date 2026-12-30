import Foundation
import Observation

/// An occupied place, and what the app knows about its spool.
public struct PlaceState: Equatable, Identifiable, Sendable {
    public var place: SpoolPlace
    /// What the printer announces.
    public var kind: SpoolKind
    public var link: SpoolShelf.InPlace
    /// Taken back by itself, and the person has not seen it yet.
    public var isBack: Bool
    /// To link, and the app cares: not a spool holder left aside.
    public var asks: Bool
    /// What the running print asks from it. Nil: nothing.
    public var use: SpoolShelf.Use?
    public var id: SpoolPlace { place }

    public init(place: SpoolPlace, kind: SpoolKind, link: SpoolShelf.InPlace, isBack: Bool = false, asks: Bool = false, use: SpoolShelf.Use? = nil) {
        (self.place, self.kind, self.link, self.isBack, self.asks, self.use) = (place, kind, link, isBack, asks, use)
    }
}

/// The spool library, in a file on this Mac, and the count kept with each report. Nothing is sent.
@MainActor
@Observable
public final class SpoolStore {
    public private(set) var shelf = SpoolShelf()
    /// For a spool without a price. Counts from the next end of a print.
    @ObservationIgnored public var kiloPrice: Double?

    /// A new announcement waits until it is stable: on the screen of the printer, the material is set before the colour.
    public static let settleDelay: TimeInterval = 15
    @ObservationIgnored private var pending: [String: (signature: SpoolSignature, since: Date)] = [:]

    @ObservationIgnored private let url: URL?
    @ObservationIgnored private let history: JobHistory

    public init(directory: URL?, history: JobHistory) {
        self.history = history
        url = directory?.appendingPathComponent(SavedNames.spools)
        guard let url, let data = try? Data(contentsOf: url) else { return }
        if let saved = try? JSONDecoder().decode(SpoolShelf.self, from: data) {
            shelf = saved
            // Written by an early version: a copy, before this one writes it again in its own way. It follows the file as long as it is in the old format.
            if SpoolShelf.isOld(data) { try? data.write(to: url.deletingPathExtension().appendingPathExtension(SavedNames.beforePlaces), options: .atomic) }
            // Version 0.5.1 erases the detail of the entries when it writes this file again: a copy from before the first one, too.
            if shelf.hasNoNotes { try? data.write(to: url.deletingPathExtension().appendingPathExtension(SavedNames.beforeNotes), options: .atomic) }
            history.replace(history.records.compactMap(shelf.restored))
        } else {
            // An unreadable file is put aside, not overwritten.
            try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension(SavedNames.unreadable))
        }
    }

    // MARK: Reading

    /// - Parameter place: with an AMS or several spool holders, the place we speak of. Nil: the only spool of the machine. The same everywhere here.
    public func inPlace(serial: String, report: PrinterReport, at place: SpoolPlace? = nil) -> SpoolShelf.InPlace {
        guard let place else { return shelf.inPlace(SpoolSignature(report), printer: fingerprint(serial)) }
        return shelf.inPlace(report.announcement(at: place), at: place, printer: fingerprint(serial))
    }
    /// The spools identical to what the printer announces.
    public func choices(serial: String, report: PrinterReport, at place: SpoolPlace? = nil) -> [FilamentSpool] { elsewhereLast(shelf.choices(signature(report, place), printer: key(serial, place)), serial, place) }
    /// The others of the same material.
    public func sameMaterial(serial: String, report: PrinterReport, at place: SpoolPlace? = nil) -> [FilamentSpool] { elsewhereLast(shelf.sameMaterial(signature(report, place), printer: key(serial, place)), serial, place) }
    /// All of them, the one in place first.
    public func library(serial: String, report: PrinterReport, at place: SpoolPlace? = nil) -> [FilamentSpool] { shelf.library(signature(report, place), printer: key(serial, place)) }

    /// Those already in another place of this printer come at the end.
    private func elsewhereLast(_ spools: [FilamentSpool], _ serial: String, _ place: SpoolPlace?) -> [FilamentSpool] {
        guard let place else { return spools }
        let isElsewhere = { (spool: FilamentSpool) in self.place(of: spool.id, serial: serial).map { $0 != place } ?? false }
        return spools.filter { !isElsewhere($0) } + spools.filter(isElsewhere)
    }

    private func signature(_ report: PrinterReport, _ place: SpoolPlace?) -> SpoolSignature? { place.map { report.announcement(at: $0).signature } ?? SpoolSignature(report) }
    private func key(_ serial: String, _ place: SpoolPlace?) -> String { place.map { SpoolShelf.key($0, fingerprint(serial)) } ?? fingerprint(serial) }

    /// What the printer announces, once stable.
    /// - Parameter place: nil if it is empty. A spool holder that is not used is not in this case: the app does not listen to it.
    public func announced(serial: String, at place: SpoolPlace? = nil) -> SpoolKind? {
        let known = shelf.places[key(serial, place)]
        return known?.isVacant == true ? nil : known?.signature.kind
    }

    /// What the app knows about each occupied place: the units in their order, then the spool holders. Empty: the machine has only one spool.
    public func places(serial: String, report: PrinterReport) -> [PlaceState] {
        guard report.hasSeveralPlaces else { return [] }
        let announced = report.announced, uses = report.phase.isWorking ? uses(serial: serial) : []
        let slots = (report.amsUnits ?? []).flatMap { unit in unit.slots.map { SpoolPlace(unit: unit.id, slot: $0.id) } }
        // The spool of a tool holder is only there if it is used, or if the head has its filament: the machine has up to nine, with old settings.
        // The left before the right, and the tool holders in order: their place numbers go backwards.
        let external = report.externalSpools.filter { !$0.isOnToolHolder || announced[$0.place] != nil }
            .sorted { $0.isOnToolHolder ? $0.place.number > $1.place.number : $0.place.number < $1.place.number }.map(\.place)
        return (slots + external).compactMap { place in
            let said = report.announcement(at: place)
            guard case .spool(let signature) = said else { return nil }
            return PlaceState(place: place, kind: signature.kind, link: shelf.inPlace(said, at: place, printer: fingerprint(serial)),
                              isBack: isBack(serial: serial, report: report, at: place),
                              asks: announced[place] != nil && shelf.isUnlinked(said, at: place, printer: fingerprint(serial)), use: uses.first { $0.place == place })
        }
    }

    /// The spool in place has just been taken back from the library. True until `backSeen`, even after a restart of the app.
    public func isBack(serial: String, report: PrinterReport, at place: SpoolPlace? = nil) -> Bool { shelf.isBack(signature(report, place), printer: key(serial, place)) }

    /// Where this spool is on this printer, if the app counts place by place.
    public func place(of id: UUID, serial: String) -> SpoolPlace? { shelf.place(of: id, printer: fingerprint(serial)) }

    /// The places to link, in the order of the units. A spool holder that is not used repeats an old setting: it is not there.
    public func unlinked(serial: String, report: PrinterReport) -> [SpoolPlace] {
        guard report.hasSeveralPlaces else { return [] }
        return report.announced.keys.filter { shelf.isUnlinked(report.announcement(at: $0), at: $0, printer: fingerprint(serial)) }.sorted { $0.number < $1.number }
    }
    /// A place to link that the Filament page has not shown yet.
    public func asksForALink(serial: String, report: PrinterReport) -> Bool {
        unlinked(serial: serial, report: report).contains { shelf.places[SpoolShelf.key($0, fingerprint(serial))]?.isAskSeen != true }
    }
    /// The Filament page was seen.
    public func linksSeen(serial: String, report: PrinterReport) {
        var shelf = shelf
        for place in unlinked(serial: serial, report: report) { shelf.asked(place, isSeen: true, printer: fingerprint(serial)) }
        write(shelf, [])
    }

    /// When to call `update` again, even without a new report. Nil: nothing is waiting.
    public func settlesAt(serial: String) -> Date? { pending.filter { isKey($0.key, of: fingerprint(serial)) }.map { $1.since + Self.settleDelay }.min() }
    private func isKey(_ key: String, of printer: String) -> Bool { key == printer || key.hasPrefix(printer + "#") }

    /// What is missing to finish the running print: from the only spool, or from the one that lacks the most.
    public func missing(serial: String) -> Double? {
        guard let job = running(serial) else { return nil }
        return shelf.missing(for: job) ?? shelf.uses(job, job.mapping).compactMap(\.missing).max()
    }
    /// The places the running print uses, with their grams and what they lack.
    public func uses(serial: String) -> [SpoolShelf.Use] { running(serial).map { shelf.uses($0, $0.mapping) } ?? [] }

    /// The finished prints this spool may have made without the app knowing, the most recent on top.
    public func uncounted(_ id: UUID) -> [UncountedPrint] {
        shelf.uncounted(id, in: history.records)
    }

    /// The prints and the entries of this spool, the most recent on top.
    public func events(_ id: UUID) -> [SpoolEvent] { shelf.events(id, in: history.records) }

    // MARK: Counting

    /// To call with each report, after the history.
    /// - Returns: true if the filament changed.
    @discardableResult
    public func update(serial: String, report: PrinterReport, now: Date = Date()) -> Bool {
        var shelf = shelf, changed: [JobRecord] = [], isChange = false
        if report.hasSeveralPlaces {
            let announced = stable(report.announced, printer: fingerprint(serial), now)
            shelf.hear(announced, printer: fingerprint(serial))
            shelf.hearIdle(report, printer: fingerprint(serial))
            if var job = running(serial) {
                let before = job
                shelf.follow(&job, report, announced, now: now)
                shelf.askAgain(&job)
                if job != before { changed.append(job) }
            }
        } else if let signature = stable(SpoolSignature(report), printer: fingerprint(serial), now) {
            isChange = shelf.isNew(signature, printer: fingerprint(serial))
            shelf.hear(signature, printer: fingerprint(serial))
            // Already counted filament by filament: its AMS no longer answers, it is not the external spool that takes over.
            if var job = running(serial), job.parts == nil {
                let before = job
                shelf.follow(&job, signature, isRunout: report.phase == .paused(.filamentRunout), now: now)
                if job != before { changed.append(job) }
            }
        }
        for var job in unsettled where job.result != .running {
            let before = job
            shelf.settle(&job, kiloPrice: kiloPrice)
            if job != before { changed.append(job) }
        }
        write(shelf, changed)
        return isChange
    }

    /// The announcement, if it is the same as before or if it no longer moves.
    private func stable(_ signature: SpoolSignature?, printer: String, _ now: Date) -> SpoolSignature? {
        guard let signature, shelf.isNew(signature, printer: printer) else {
            pending[printer] = nil
            return signature
        }
        if pending[printer]?.signature != signature { pending[printer] = (signature, now) }
        guard let since = pending[printer]?.since, now.timeIntervalSince(since) >= Self.settleDelay else { return nil }
        pending[printer] = nil
        return signature
    }

    /// The same, place by place. An empty one, however, counts at once.
    private func stable(_ announced: [SpoolPlace: Announcement], printer: String, _ now: Date) -> [SpoolPlace: Announcement] {
        let keys = Set(announced.keys.map { SpoolShelf.key($0, printer) })
        pending = pending.filter { !isKey($0.key, of: printer) || keys.contains($0.key) }
        return Dictionary(uniqueKeysWithValues: announced.map { place, said in
            let signature = stable(said.signature, printer: SpoolShelf.key(place, printer), now)
            return (place, signature == nil ? said.signature.map { .changing($0) } ?? said : said)
        })
    }

    /// The shortage to announce, only once per print.
    /// - Parameter isKnown: the person is looking at the app and has just read it.
    public func takeShortage(serial: String, isKnown: Bool = false) -> Double? {
        guard let missing = missing(serial: serial), let job = running(serial), job.isShortageTold != true else { return nil }
        history.edit(job.id) { $0.isShortageTold = true }
        return isKnown ? nil : missing
    }

    // MARK: What the person does

    /// A new spool, which is on the printer: its material and its colour are those the printer announces.
    /// - Returns: nil if nothing is saved: no announcement, or it has just changed.
    @discardableResult
    public func add(_ entry: SpoolEntry, serial: String, report: PrinterReport, at place: SpoolPlace? = nil, now: Date = Date()) -> UUID? {
        var id: UUID?
        change(serial, report, now) { shelf, job in
            guard let signature = signature(report, place), !shelf.isNew(signature, printer: key(serial, place)), let spool = FilamentSpool(entry, signature, now: now) else { return }
            shelf.spools.append(spool)
            shelf.put(spool.id, signature, printer: key(serial, place), in: &job, now: now)
            id = spool.id
        }
        if let id { weighed(id) }
        return id
    }

    /// A use added without typing the weight again is not a weighing: what the running print already took is still to be withdrawn at the end.
    /// - Returns: false if nothing is saved: a print has just finished, and less is left than the added use.
    @discardableResult
    public func edit(_ id: UUID, _ entry: SpoolEntry, serial: String, report: PrinterReport, now: Date = Date()) -> Bool {
        var isSaved = false
        change(serial, report, now) { shelf, _ in isSaved = shelf.edit(id, entry, now: now) }
        if isSaved, entry.weight != nil { weighed(id) }
        return isSaved
    }

    /// This spool is on the printer. No effect if nothing is announced, or if the announcement has just changed.
    /// - Parameter entry: what has just been typed for it. An empty spool is not put in place without a weight: the app would say at once that some is missing.
    /// - Returns: false if the entry is not saved.
    @discardableResult
    public func choose(_ id: UUID, _ entry: SpoolEntry? = nil, serial: String, report: PrinterReport, at place: SpoolPlace? = nil, now: Date = Date()) -> Bool {
        var isSaved = true
        change(serial, report, now) { shelf, job in
            if let entry { isSaved = shelf.edit(id, entry, now: now) }
            guard isSaved, let signature = signature(report, place), shelf.spools.first(where: { $0.id == id })?.isEmpty == false else { return }
            shelf.put(id, signature, printer: key(serial, place), in: &job, now: now)
        }
        if isSaved, entry?.weight != nil { weighed(id) }
        return isSaved
    }

    /// These finished prints were made with this spool: their filament is withdrawn from it, and their cost worked out again at its price. Only once.
    /// - Parameter jobs: taken from `uncounted`. The others are left as they are.
    /// - Returns: false if nothing is saved: a print has just finished, and not enough is left.
    @discardableResult
    public func attach(_ jobs: Set<UUID>, to id: UUID) -> Bool {
        var shelf = shelf, chosen = history.records.filter { jobs.contains($0.id) }
        let before = chosen
        guard shelf.attach(id, to: &chosen, kiloPrice: kiloPrice) else { return false }
        write(shelf, zip(chosen, before).filter { $0 != $1 }.map(\.0))
        return true
    }

    /// The person saw that the spool in place was taken back.
    public func backSeen(serial: String, at place: SpoolPlace? = nil) {
        var shelf = shelf
        shelf.seen(printer: key(serial, place))
        write(shelf, [])
    }

    /// "Not now".
    public func later(serial: String, report: PrinterReport, at place: SpoolPlace? = nil, now: Date = Date()) {
        change(serial, report, now) { shelf, _ in
            guard let signature = signature(report, place) else { return }
            if let place { shelf.later(signature, at: place, printer: fingerprint(serial)) } else { shelf.later(signature, printer: fingerprint(serial)) }
        }
    }

    public func remove(_ id: UUID) {
        var shelf = shelf
        shelf.remove(id)
        write(shelf, unsettled.compactMap { job in
            var new = job
            SpoolShelf.forgotten(id, in: &new)
            return new == job ? nil : new
        })
    }

    /// - Parameter body: also receives the running print, if there is one.
    private func change(_ serial: String, _ report: PrinterReport, _ now: Date, _ body: (inout SpoolShelf, inout JobRecord?) -> Void) {
        // What is finished but not counted yet is counted with the weights from before.
        update(serial: serial, report: report, now: now)
        var shelf = shelf, job = running(serial)
        let before = job
        body(&shelf, &job)
        write(shelf, job == before ? [] : [job].compactMap { $0 })
        update(serial: serial, report: report, now: now)
    }

    private func weighed(_ id: UUID) {
        write(shelf, unsettled.compactMap { job in
            var new = job
            SpoolShelf.weighed(id, in: &new)
            return new == job ? nil : new
        })
    }

    // MARK: Parts

    private var unsettled: [JobRecord] { history.records.filter { $0.shares != nil && $0.isSettled != true } }

    private func running(_ serial: String) -> JobRecord? {
        history.records.last { $0.printer == fingerprint(serial) && $0.result == .running }
    }

    /// The weights first: they carry the list of the withdrawals already made.
    private func write(_ new: SpoolShelf, _ jobs: [JobRecord]) {
        if new != shelf {
            shelf = new
            if let url, let data = try? JSONEncoder().encode(new) {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: url, options: .atomic)
            }
        }
        history.replace(jobs)
    }
}
