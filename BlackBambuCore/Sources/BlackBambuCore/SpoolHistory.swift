import Foundation

/// What the person wrote for a spool. Kept since version 0.5.2, never made up for before.
public struct SpoolNote: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// The saved spool, with its weight.
        case saved
        /// A remaining weight written in place of the old one.
        case weight
        /// A use the app had not seen.
        case used
    }

    public var date: Date
    public var kind: Kind
    /// The written weight, or what was used.
    public var grams: Double

    public init(_ kind: Kind, _ grams: Double, date: Date) { (self.kind, self.grams, self.date) = (kind, grams, date) }
}

/// A line in the history of a spool. It tells a story, it does not count: the remaining weight is the only truth.
public struct SpoolEvent: Equatable, Identifiable, Sendable {
    public enum What: Equatable, Sendable {
        /// What this print took from this spool, and from it alone. Nil: the app does not know.
        case print(JobRecord, withdrawn: Double?)
        case note(SpoolNote)
    }

    public let id: String
    public let what: What

    public var date: Date {
        switch what {
        case .print(let job, _): job.day
        case .note(let note): note.date
        }
    }

    public init(_ job: JobRecord, withdrawn: Double?) { (id, what) = (job.id.uuidString, .print(job, withdrawn: withdrawn)) }
    /// - Parameter index: its place in the entries of the spool.
    public init(_ note: SpoolNote, index: Int) { (id, what) = ("entry \(index)", .note(note)) }
}

extension FilamentSpool {
    /// Saved before version 0.5.2: its first entries were not kept.
    public var hasOlderEntries: Bool { notes?.first?.kind != .saved }

    /// An example, for captures: the same one, saved with this entry.
    public func saved(_ note: SpoolNote) -> FilamentSpool {
        var spool = self
        spool.notes = [note]
        return spool
    }

    /// An entry from the page of a spool. A weight and a use written together make two lines, in this order.
    mutating func note(_ entry: SpoolEntry, as kind: SpoolNote.Kind, now: Date) {
        let new = [entry.weight.map { SpoolNote(kind, $0, date: now) }, entry.used.map { SpoolNote(.used, $0, date: now) }].compactMap { $0 }
        guard !new.isEmpty else { return }   // only the name or the price
        (notes, lastEntry) = ((notes ?? []) + new, now)
    }
}

extension SpoolShelf {
    /// A file from before version 0.5.2, or without any entry since.
    var hasNoNotes: Bool { !spools.isEmpty && spools.allSatisfy { $0.notes == nil } }

    /// What happened to this spool, the most recent on top: the finished prints, at their own date even if they were attached afterwards, and the entries.
    func events(_ id: UUID, in jobs: [JobRecord]) -> [SpoolEvent] {
        guard let spool = spools.first(where: { $0.id == id }) else { return [] }
        let prints = jobs.compactMap { job in Self.withdrawal(of: id, job).map { SpoolEvent(job, withdrawn: $0) } }
        let notes = (spool.notes ?? []).enumerated().map { SpoolEvent($1, index: $0) }
        // At the same date, the order in which it happened.
        return (prints + notes).enumerated().sorted { ($0.element.date, $0.offset) > ($1.element.date, $1.offset) }.map(\.element)
    }

    /// Nil: this spool printed nothing of this job, or it is not finished.
    private static func withdrawal(of id: UUID, _ job: JobRecord) -> Double?? {
        let shares = (job.shares ?? []).filter { $0.spool == id && $0.grams != 0 }
        guard job.result != .running, !shares.isEmpty else { return nil }
        // Emptied on the way before version 0.5.2: what was left on it was not noted, and zero would be wrong.
        let known = shares.compactMap { $0.ranOutAt != nil && $0.withdrawn == 0 ? nil : $0.withdrawn }
        return .some(known.count == shares.count ? known.reduce(0, +) : nil)
    }
}
