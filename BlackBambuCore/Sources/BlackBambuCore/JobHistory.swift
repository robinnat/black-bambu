import Foundation
import Observation

/// A print seen by the app. A field the app could not know stays nil, it is never deduced.
public struct JobRecord: Codable, Equatable, Identifiable, Sendable {
    public enum Result: String, Codable, Sendable {
        case running, finished, failed, cancelled
        /// The app did not see the end and the printer no longer mentions this job.
        case unknown
    }

    public struct Material: Codable, Equatable, Sendable {
        public var name: String
        public var colorHex: String?
        /// True, or absent: no, or noted by an early version.
        public var isTransparent: Bool?

        public init(name: String, colorHex: String?, isTransparent: Bool = false) {
            (self.name, self.colorHex, self.isTransparent) = (name, colorHex, isTransparent ? true : nil)
        }
    }

    public var id: UUID
    /// The printer, as a fingerprint: the serial number is not written in the file.
    public var printer: String
    public var name: String?
    public var start: Date?
    public var end: Date?
    public var result: Result
    /// The filaments announced by the printer during the print, in order.
    public var materials: [Material]

    /// What the part is printed with, in order: what the printer announced for each spool.
    public var filaments: [Material] {
        // Filament by filament, an unknown slot has no share: what the app saw going through says more.
        guard let shares, !isByFilament else { return materials }
        return SpoolShare.joined(shares).reduce(into: []) { list, share in
            let material = Material(name: share.kind.material, colorHex: share.kind.colorHex, isTransparent: share.kind.isTransparent)
            if !list.contains(material) { list.append(material) }
        }
    }

    /// The name of the plate, if it is written in the file.
    public var plateName: String?
    /// The filament planned by the file. Read with the image, never afterwards. A stopped print used less.
    public var usage: PlateUsage?

    /// True: the printer answered twice that this file is not where the app can read it. No image, no weight, and the app does not know why.
    public var isFileMissing: Bool?

    /// What the machine pushes on top, before the first layer and after the last. Nil: not read, or noted by an early version.
    public var startup: PlateStartup?
    /// True: an AMS fed it.
    var usesAMS: Bool?

    public enum Preparation: Equatable, Sendable {
        case counted
        /// Only a small part is written in the file.
        case partly
        /// Written nowhere: the machine loads and purges by itself. Its grams are not zero, they are unknown.
        case unmeasurable
    }

    /// What the weight knows about the preparation. Nil: program not read, unknown model, or print noted before version 0.8.0.
    public var preparation: Preparation? {
        switch startup?.written {
        case .all: .counted
        case .part: .partly
        case .nothing: .unmeasurable
        case nil: nil
        }
    }

    /// True: the weight leaves out the preparation, in whole or in part, and that must be said.
    public var isPreparationMissing: Bool { preparation == .partly || preparation == .unmeasurable }

    public func isFrom(serial: String) -> Bool { printer == fingerprint(serial) }

    /// The preparation, in grams.
    var startupGrams: Double { startup.map { usesAMS == true ? $0.gramsWithAMS : $0.grams } ?? 0 }

    /// Everything the print needs, preparation included. Nil without the weight of the file.
    public var plannedGrams: Double? { usage?.grams.map { $0 + startupGrams } }

    /// Which spool printed what. Nil: noted by an early version, nothing was counted. Empty: filament of an AMS without `mapping`, or unknown.
    public var shares: [SpoolShare]?
    /// With an AMS or several spool holders, during the print: the shares of each filament of the file, by its number. At the end they
    /// go into `shares`. Kept apart, so that a version before 0.8.0 does not take them for spools that follow each other.
    var parts: [Int: [SpoolShare]]?
    /// What the app saw of the slot that feeds the nozzle, on a machine with several slots that does not give `mapping`: A1 and P1 with an AMS.
    /// Nil: the list is given, or there is only one spool.
    var feed: FeedWatch?
    /// The last list received during the print: the slot of each filament of the file, nil for one that is not used.
    var places: [Int?]?
    var mapping: [SpoolPlace?]? { places?.map { $0.flatMap(SpoolPlace.init(number:)) } }
    /// True: at the start of this print, the app already asked again which spool is in a slot it uses.
    var isLinkAsked: Bool?
    /// True: the printer pulled a filament from a slot that `mapping` does not give. It speaks of something else, nothing is counted.
    var isMappingWrong: Bool?

    /// True: nothing, or shares that each speak of only one filament of the file.
    var isByFilament: Bool { (shares ?? []).allSatisfy { $0.filament != nil } }
    /// The cost of the filament, frozen at the end: a price changed later does not rewrite the past. Nil: unknown.
    public var cost: Double?

    /// Printed grams: the weight written in the file, or its share if the print stopped before. The preparation, however, is already done.
    public var usedGrams: Double? {
        guard result != .running, result != .unknown, let grams = usage?.grams else { return nil }
        return grams * Double(progress) / 100 + startupGrams
    }

    /// The weight or the cost are worked out from the progress, not just read.
    public var isEstimate: Bool {
        // Two filaments each have their weight in the file. Two spools for one filament share it according to the progress.
        result != .finished || Dictionary(grouping: (shares ?? []).filter { ($0.grams ?? 0) > 0 }, by: \.filament).contains { $1.count > 1 }
    }

    /// Where the print is, or how far it went.
    var progress: Int { result == .finished ? 100 : min(100, max(0, lastPercent)) }

    /// Pauses included. Nil if the app did not see the start or the end.
    public var duration: TimeInterval? {
        guard let start, let end, end > start else { return nil }
        return end.timeIntervalSince(start)
    }

    /// The day to show: the end, otherwise the start, otherwise the day the app saw it.
    public var day: Date { end ?? start ?? firstSeen }

    /// An example, for previews, captures and tests.
    /// - Parameters:
    ///   - percent: how far it went, if it stopped before the end.
    ///   - grams: the weight written in the file.
    public init(name: String?, start: Date?, end: Date?, result: Result, materials: [Material], percent: Int = 0, grams: Double? = nil, cost: Double? = nil) {
        (id, printer, key) = (UUID(), "", nil)
        (self.name, self.start, self.end, self.result, self.materials, self.cost) = (name, start, end, result, materials, cost)
        usage = grams.map { PlateUsage(grams: $0, filaments: []) }
        firstSeen = start ?? end ?? Date()
        (lastSeen, lastPercent) = (firstSeen, percent)
    }

    init(printer: String, firstSeen: Date) {
        (id, result, materials) = (UUID(), .running, [])
        (self.printer, self.firstSeen, lastSeen, lastPercent) = (printer, firstSeen, firstSeen, 0)
    }

    mutating func changeShares(_ change: (inout SpoolShare) -> Void) {
        for i in (shares ?? []).indices { change(&shares![i]) }
        for (filament, list) in parts ?? [:] { for i in list.indices { change(&parts![filament]![i]) } }
    }

    /// Everything except what moves with each report.
    var essential: JobRecord {
        var r = self
        (r.lastSeen, r.lastPercent, r.lastRemaining) = (firstSeen, 0, nil)
        return r
    }

    // What it takes to recognize the same job after a restart of the app.
    var key: String?
    var firstSeen: Date
    var lastSeen: Date
    var lastPercent: Int
    var lastRemaining: Int?
    var wasPaused = false
    // The tries to read the image of the file. Absent from older histories.
    var imageTries: Int?
    var imageTriedAt: Date?
    // The filament count (`SpoolShelf`). Absent from older histories too.
    var isSettled: Bool?
    var isRunout: Bool?
    var isShortageTold: Bool?
}

/// The history, in a file on this Mac. Nothing is sent.
@MainActor
@Observable
public final class JobHistory {
    /// From the oldest to the most recent.
    public private(set) var records: [JobRecord] = []
    static let limit = 1000

    @ObservationIgnored private let url: URL?
    @ObservationIgnored private var savedAt = Date.distantPast

    public init(directory: URL?) {
        url = directory?.appendingPathComponent(SavedNames.history)
        guard let url, let data = try? Data(contentsOf: url) else { return }
        if let saved = try? JSONDecoder().decode([JobRecord].self, from: data) {
            records = Self.withoutDoubles(saved)
            keepCopy(of: saved, data)
        } else {
            // An unreadable file is put aside, not overwritten.
            try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension(SavedNames.unreadable))
        }
    }

    /// Before the first write with the filament count: the history from before stays next to it, untouched.
    private func keepCopy(of saved: [JobRecord], _ data: Data) {
        guard let url, !saved.isEmpty, !saved.contains(where: { $0.shares != nil }) else { return }
        let copy = url.deletingPathExtension().appendingPathExtension(SavedNames.beforeTheCount)
        // As long as nothing is written in the new format, the copy follows the history. It never loses a print.
        if let old = try? Data(contentsOf: copy), let kept = try? JSONDecoder().decode([JobRecord].self, from: old), kept.count > saved.count { return }
        try? data.write(to: copy, options: .atomic)
    }

    /// The past prints of this printer, the most recent on top. The running one is not there.
    public func past(serial: String) -> [JobRecord] {
        let printer = fingerprint(serial)
        return records.reversed().filter { $0.printer == printer && $0.result != .running }
    }

    /// The job the printer shows right now, running or just finished. Nil if the app did not follow it.
    public func current(serial: String, report: PrinterReport) -> JobRecord? {
        guard report.phase != .idle, report.phase != .unknown, let last = records.last(where: { $0.printer == fingerprint(serial) }) else { return nil }
        return last.result == .running || (last.key != nil && last.key == report.jobKey) ? last : nil
    }

    /// Changes a print already noted, and writes it at once.
    func edit(_ id: UUID, _ change: (inout JobRecord) -> Void) {
        guard let i = records.lastIndex(where: { $0.id == id }) else { return }
        change(&records[i])
        save(Date())
    }

    /// Several at a time, written in one go: all of them, or none if the app stops.
    func replace(_ jobs: [JobRecord]) {
        guard !jobs.isEmpty else { return }
        let new = Dictionary(jobs.map { ($0.id, $0) }) { $1 }
        for i in records.indices { if let job = new[records[i].id] { records[i] = job } }
        save(Date())
    }

    /// - Parameter observedEnd: the end time, only if the app saw it.
    public func update(serial: String, report: PrinterReport, observedEnd: Date?, now: Date = Date()) {
        let printer = fingerprint(serial)
        let open = records.lastIndex { $0.printer == printer && $0.result == .running }
        let before = records

        if report.phase.isWorking {
            if let open, isSame(records[open], report, now) {
                note(report, in: open, now)
            } else {
                if let open { records[open].result = .unknown }
                var job = JobRecord(printer: printer, firstSeen: now)
                job.shares = []
                records.append(job)
                note(report, in: records.count - 1, now)
                if records.count > Self.limit { records.removeFirst(records.count - Self.limit) }
            }
        } else if let open, report.phase != .unknown {
            // The printer still says how THIS job ended, or else we do not know.
            let result: JobRecord.Result = switch report.phase {
            case .finished: .finished
            case .failed: .failed
            case .cancelled: .cancelled
            default: .unknown
            }
            let sameJob = records[open].key == report.jobKey
            // The app was away: the printer knows better how far this job went.
            if sameJob, now.timeIntervalSince(records[open].lastSeen) > ReportState.observationGap, let percent = report.percent {
                records[open].lastPercent = max(records[open].lastPercent, percent)
            }
            records[open].result = sameJob ? result : .unknown
            records[open].end = sameJob ? observedEnd : nil
        }
        // The progress changes all the time: it waits, the rest is written at once.
        if records.map(\.essential) != before.map(\.essential) || (records != before && now.timeIntervalSince(savedAt) > 60) { save(now) }
    }

    /// An early version sometimes noted the same print twice: a line without an end, then the real one. Same job and same
    /// start time: it is the same.
    static func withoutDoubles(_ records: [JobRecord]) -> [JobRecord] {
        records.enumerated().filter { i, record in
            guard record.result == .unknown, let key = record.key, let start = record.start else { return true }
            let next = records[(i + 1)...].first { $0.printer == record.printer }
            return next?.key != key || next?.start != start
        }.map(\.element)
    }

    private func note(_ report: PrinterReport, in i: Int, _ now: Date) {
        records[i].key = report.jobKey ?? records[i].key
        records[i].name = report.jobName ?? records[i].name
        records[i].start = report.jobStart ?? records[i].start
        records[i].lastSeen = now
        records[i].lastPercent = report.percent ?? records[i].lastPercent
        records[i].lastRemaining = report.remainingMinutes
        if case .paused = report.phase { records[i].wasPaused = true } else { records[i].wasPaused = false }
        if report.phase == .printing, case .ams = report.source { records[i].usesAMS = true }
        if report.phase == .printing, let filament = report.filament {
            let material = JobRecord.Material(name: filament.material, colorHex: filament.colorHex, isTransparent: filament.isTransparent)
            if let known = records[i].materials.firstIndex(where: { $0.name == material.name && $0.colorHex == material.colorHex }) {
                records[i].materials[known] = material
            } else if records[i].materials.count < 16 {
                records[i].materials.append(material)
            }
        }
    }

    private func isSame(_ record: JobRecord, _ report: PrinterReport, _ now: Date) -> Bool {
        if let key = report.jobKey, let known = record.key, key != known {
            // The name sometimes comes just after the state.
            return now.timeIntervalSince(record.firstSeen) <= ReportState.observationGap
        }
        // At the very beginning, the progress can still be the one of the previous print: it is allowed to drop.
        if record.key != nil, record.key == report.jobKey, now.timeIntervalSince(record.firstSeen) <= ReportState.observationGap { return true }
        // The same file can be started again under the same name: the progress then goes back...
        if let percent = report.percent, percent < record.lastPercent { return false }
        // ... or the app was away longer than what was left to print. A pause, however, can last.
        if case .paused = report.phase { return true }
        if record.wasPaused { return true }
        let gap = now.timeIntervalSince(record.lastSeen)
        guard gap > ReportState.observationGap, let left = record.lastRemaining else { return true }
        return gap < Double(left) * 60 + 600
    }

    private func save(_ now: Date) {
        savedAt = now
        guard let url, let data = try? JSONEncoder().encode(records) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
