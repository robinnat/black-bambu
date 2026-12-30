import Foundation

/// A material and a colour.
public struct SpoolKind: Codable, Hashable, Sendable {
    public var material: String
    /// "RRGGBB".
    public var colorHex: String
    public var isTransparent: Bool

    public init(material: String, colorHex: String, isTransparent: Bool = false) {
        (self.material, self.colorHex, self.isTransparent) = (material, colorHex, isTransparent)
    }

    func isSameMaterial(as other: SpoolKind) -> Bool { material.caseInsensitiveCompare(other.material) == .orderedSame }
}

/// What the printer announces for the external spool. It does not see the spool: it repeats what is set on its screen.
public struct SpoolSignature: Codable, Hashable, Sendable {
    public var kind: SpoolKind
    /// Nil: not received.
    public var profile: String?

    public init(_ kind: SpoolKind, profile: String? = nil) { (self.kind, self.profile) = (kind, profile) }

    /// The only spool of the machine. Nil if there can be several (`PrinterReport.announced`), or if its material or colour is not received.
    public init?(_ report: PrinterReport) {
        guard !report.hasSeveralPlaces, report.externalSpools.count == 1 else { return nil }
        self.init(report.externalSpools[0].spool)
    }

    /// Nil if its material or its colour is not received.
    init?(_ spool: Spool) {
        guard let material = spool.material, let color = spool.colorHex else { return nil }
        self.init(SpoolKind(material: material, colorHex: color, isTransparent: spool.isTransparent), profile: spool.profile)
    }

    /// A profile that is not received, or not yet, does not make it another announcement.
    func matches(_ other: SpoolSignature) -> Bool { kind == other.kind && (profile == nil || other.profile == nil || profile == other.profile) }

    /// The same, with the profile if either has it.
    func completed(by other: SpoolSignature) -> SpoolSignature { SpoolSignature(kind, profile: profile ?? other.profile) }
}

/// A spool of the library. Nothing is guessed in it: the printer says the material and the colour, the person says the rest.
public struct FilamentSpool: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    /// "Christmas red". Optional.
    public internal(set) var name: String?
    /// What the printer announced the last time it was on it.
    var signature: SpoolSignature
    /// In grams. During a print, it is the weight from before: the withdrawal is made at the end.
    public internal(set) var remaining: Double
    /// Weight when new and price paid, for the cost. Optional.
    public internal(set) var full: Double?
    public internal(set) var price: Double?
    public internal(set) var lastUsed: Date?
    /// When the person changed the remaining weight: a weight written, or a use added. Nil: before this date was kept.
    public internal(set) var lastEntry: Date?
    /// Everything the person typed, in order. Nil: nothing since version 0.5.2.
    public internal(set) var notes: [SpoolNote]?

    public var kind: SpoolKind { signature.kind }
    /// The app shows "0 g". It no longer comes back by itself, and its weight is needed to put it back in place.
    public var isEmpty: Bool { Grams.remaining(remaining) == 0 }

    public init(kind: SpoolKind, name: String? = nil, remaining: Double, full: Double? = nil, price: Double? = nil, lastUsed: Date? = nil) {
        (signature, self.name, self.remaining, self.full, self.price, self.lastUsed) = (SpoolSignature(kind), name, remaining, full, price, lastUsed)
    }

    /// Nil without a weight.
    init?(_ entry: SpoolEntry, _ signature: SpoolSignature, now: Date) {
        guard let weight = entry.weight, let left = entry.left(of: weight) else { return nil }
        self.init(kind: signature.kind, name: entry.name, remaining: left, full: entry.full, price: entry.price)
        self.signature = signature
        note(entry, as: .saved, now: now)
    }

    /// An early version kept the announced material and colour, without the profile.
    private enum OldKeys: String, CodingKey { case kind }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        signature = try c.decodeIfPresent(SpoolSignature.self, forKey: .signature)
            ?? SpoolSignature(decoder.container(keyedBy: OldKeys.self).decode(SpoolKind.self, forKey: .kind))
        remaining = try c.decode(Double.self, forKey: .remaining)
        full = try c.decodeIfPresent(Double.self, forKey: .full)
        price = try c.decodeIfPresent(Double.self, forKey: .price)
        lastUsed = try c.decodeIfPresent(Date.self, forKey: .lastUsed)
        lastEntry = try c.decodeIfPresent(Date.self, forKey: .lastEntry)
        // An entry this version cannot read must not lose the weights.
        notes = (try? c.decodeIfPresent([SpoolNote].self, forKey: .notes)) ?? nil
    }

    /// The price of a gram, nil without a price or a starting weight.
    var gramPrice: Double? {
        guard let price, let full, full > 0 else { return nil }
        return price / full
    }
}

/// The share of a print made with one spool. Progress goes from 0 to 100.
public struct SpoolShare: Codable, Equatable, Sendable {
    /// Nil: the app does not know which one.
    public var spool: UUID?
    /// What the printer announced, with its profile. A spool changed or deleted later changes nothing here.
    var kind: SpoolKind
    var profile: String?
    /// It feeds the print from there on.
    var since: Int
    /// Its weight was typed at that moment: what was printed before is already counted in it.
    var countedSince: Int
    /// The printer said "out of filament" at that moment.
    var ranOutAt: Int?
    /// Grams printed with it, and grams withdrawn from its weight. Set at the end.
    public var grams: Double?
    public var withdrawn: Double?
    /// Its cost, frozen at the same time. Nil: without a price, or counted before the cost was kept by share.
    var cost: Double?
    /// True: its spool was deleted before the end. It must not be attached to another one.
    var isForgotten: Bool?
    /// The number of this filament in the file, when the app counts place by place. Its shares only speak of its own grams.
    /// Nil: the only spool of the machine, and the weight of the whole file.
    public internal(set) var filament: Int?
    /// The AMS saw its slot become empty at that moment.
    var leftAt: Int?
    /// Its slot became empty at that moment, then the app believed it was put back. If the person says no, another one took over since.
    var backAt: Int?

    var signature: SpoolSignature { SpoolSignature(kind, profile: profile) }

    /// A spool whose setting was changed on the printer on the way: a single share, under the last announcement.
    static func joined(_ shares: [SpoolShare]) -> [SpoolShare] {
        shares.reduce(into: []) { list, share in
            guard let last = list.last, last.spool != nil, last.spool == share.spool, last.ranOutAt == nil else { return list.append(share) }
            var one = share
            one.since = last.since
            if share.countedSince <= share.since { one.countedSince = last.countedSince }   // not weighed since
            list[list.count - 1] = one
        }
    }
}

/// A finished print, made with a spool the app did not know, and that this one may have printed.
public struct UncountedPrint: Equatable, Identifiable, Sendable {
    public let job: JobRecord
    /// What would be withdrawn.
    public let grams: Double
    /// Finished before the remaining weight was last typed: it may already be counted in it. Nil: the date of that entry is not known.
    public let isBeforeEntry: Bool?
    public var id: UUID { job.id }

    public init(job: JobRecord, grams: Double, isBeforeEntry: Bool?) { (self.job, self.grams, self.isBeforeEntry) = (job, grams, isBeforeEntry) }
}

/// The spool library and the withdrawal rules. A value: nothing here reads or writes a file.
public struct SpoolShelf: Codable, Equatable, Sendable {
    public internal(set) var spools: [FilamentSpool] = []
    /// By printer, for the external spool, and by slot for the others (`key`).
    var places: [String: Place] = [:]
    /// The last withdrawals, written together with the weights. This is what keeps one from being made twice, even if the app
    /// stops just before writing the history. Only the end of a print forgets old ones: everything attached in one go
    /// stays there until the history has it too.
    private var settled: [Settlement] = []

    /// The last stable announcement of a printer, and the spool that goes with it. As long as the announcement repeats, the spool stays.
    struct Place: Codable, Equatable, Sendable {
        var signature: SpoolSignature
        /// Nil: none known, or the person has not said which one yet.
        var spool: UUID?
        /// When the person chose it. Nil: recognized by the app.
        var chosenAt: Date?
        /// The announcement of this spool just before, if this choice changed it.
        var before: SpoolSignature?
        /// "Not now", or spool in place deleted: no more question, and no other one taken back in its place.
        var isLater = false
        /// The app took it back by itself, and the person has not seen it yet.
        var isBack = false
        /// The AMS saw the slot empty: the next spool is unknown, even with the same announcement. Absent from old files.
        var isVacant: Bool?
        /// The Filament page was seen with this place to link: the sign goes off, the action stays in the tile. Absent from old files.
        var isAskSeen: Bool?
    }

    private struct Settlement: Codable, Equatable, Sendable {
        var job: UUID
        var shares: [SpoolShare]
        var cost: Double?
    }

    public init() {}

    private enum CodingKeys: String, CodingKey { case spools, places, settled }
    /// An early version only kept the spool in place, by printer.
    private enum OldKeys: String, CodingKey { case chosen }

    static func isOld(_ data: Data) -> Bool {
        struct Old: Decodable { let chosen: [String: UUID] }
        return (try? JSONDecoder().decode(Old.self, from: data)) != nil
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let spools = try c.decode([FilamentSpool].self, forKey: .spools)
        self.spools = spools
        settled = try c.decode([Settlement].self, forKey: .settled)
        places = try c.decodeIfPresent([String: Place].self, forKey: .places)
            ?? decoder.container(keyedBy: OldKeys.self).decode([String: UUID].self, forKey: .chosen).compactMapValues { id in
                spools.first { $0.id == id }.map { Place(signature: SpoolSignature($0.kind), spool: id) }
            }
    }

    public enum InPlace: Equatable, Sendable {
        /// Nothing announced, or an announcement too fresh to ask a question.
        case unknown
        /// No kept spool has this announcement, or they are empty. `isLater`: the person does not want to answer now.
        case unsaved(isLater: Bool)
        case one(FilamentSpool)
        /// Several identical ones: the app does not choose for the person.
        case several
    }

    /// A new announcement must first be stable: see `SpoolStore.settleDelay`.
    func isNew(_ signature: SpoolSignature, printer: String) -> Bool { places[printer].map { $0.isVacant == true || !$0.signature.matches(signature) } ?? false }

    /// - Parameter signature: what the printer announces.
    public func inPlace(_ signature: SpoolSignature?, printer: String) -> InPlace {
        guard let signature, !isNew(signature, printer: printer) else { return .unknown }
        let place = places[printer]
        if let i = index(place) { return .one(spools[i]) }
        return place?.isLater == true ? .unsaved(isLater: true) : known(signature, printer)
    }

    private func known(_ signature: SpoolSignature, _ printer: String) -> InPlace {
        let all = free(signature, at: printer)
        return all.isEmpty ? .unsaved(isLater: false) : all.count == 1 ? .one(all[0]) : .several
    }

    func index(_ id: UUID?) -> Int? { spools.firstIndex { $0.id == id } }
    /// The spool in place, if it did not leave under another announcement, on another printer.
    func index(_ place: Place?) -> Int? {
        place.flatMap { place in index(place.spool).flatMap { spools[$0].signature.matches(place.signature) ? $0 : nil } }
    }

    /// The identical spools, the one in place first, then the most recent. An empty one is only there if it is in place.
    public func choices(_ signature: SpoolSignature?, printer: String) -> [FilamentSpool] {
        guard let signature else { return [] }
        let current = current(signature, printer)
        return library(signature, printer: printer).filter { $0.id == current || (!$0.isEmpty && $0.signature.matches(signature)) }
    }

    /// The others of the same material: the setting may have been changed on the printer.
    public func sameMaterial(_ signature: SpoolSignature?, printer: String) -> [FilamentSpool] {
        guard let signature else { return [] }
        let identical = Set(choices(signature, printer: printer).map(\.id))
        return library(signature, printer: printer).filter { !identical.contains($0.id) && $0.kind.isSameMaterial(as: signature.kind) }
    }

    /// All of them: the one in place first, then the most recent.
    public func library(_ signature: SpoolSignature?, printer: String) -> [FilamentSpool] {
        let current = current(signature, printer)
        func rank(_ i: Int) -> (Int, Date, Int) { (spools[i].id == current ? 1 : 0, spools[i].lastUsed ?? .distantPast, i) }
        return spools.indices.sorted { rank($0) > rank($1) }.map { spools[$0] }
    }

    /// The last stable announcement.
    func signature(printer: String) -> SpoolSignature? { places[printer]?.signature }

    /// The spool in place has just been taken back from the library: to say once.
    public func isBack(_ signature: SpoolSignature?, printer: String) -> Bool { current(signature, printer) != nil && places[printer]?.isBack == true }
    mutating func seen(printer: String) { places[printer]?.isBack = false }

    private func current(_ signature: SpoolSignature?, _ printer: String) -> UUID? {
        if case .one(let spool) = inPlace(signature, printer: printer) { spool.id } else { nil }
    }

    // MARK: What the person does

    /// A choice changed this quickly was a wrong click: nobody changes a spool in two minutes.
    static let secondThoughts: TimeInterval = 120

    /// This spool is on the printer: it takes its announcement. No effect if the announcement is too fresh, or of another material.
    /// - Parameter job: the running print. If the app had the wrong spool, the current share goes to this one.
    mutating func put(_ id: UUID, _ signature: SpoolSignature, printer: String, in job: inout JobRecord?, now: Date) {
        guard !isNew(signature, printer: printer), let i = index(id), spools[i].kind.isSameMaterial(as: signature.kind) else { return }
        let old = places[printer]
        guard old?.spool != id else { return }
        if let old, let k = index(old.spool) {
            let isSlip = old.chosenAt.map { now.timeIntervalSince($0) < Self.secondThoughts } ?? false
            if isSlip, let before = old.before { spools[k].signature = before }
            // Chosen during this print, some time ago: it is a real change, `follow` opens a new share.
            let isAssumed = job.map { job in old.chosenAt.map { $0 < job.start ?? job.firstSeen } ?? true } ?? false
            if isSlip || isAssumed { Self.replace(spools[k].id, by: id, in: &job) }
        }
        let new = signature.completed(by: old?.signature ?? signature), had = spools[i].signature
        spools[i].signature = had.matches(new) ? new.completed(by: had) : new
        places[printer] = Place(signature: spools[i].signature, spool: id, chosenAt: now, before: had.matches(new) ? nil : had)
        // It is no longer elsewhere.
        for (key, other) in places where key != printer && other.spool == id && Self.isExclusive(key, printer) { places[key] = Place(signature: other.signature) }
    }

    private static func replace(_ id: UUID, by other: UUID, in job: inout JobRecord?) {
        guard var shares = job?.shares, let last = shares.last, last.spool == id, last.ranOutAt == nil else { return }
        (shares[shares.count - 1].spool, shares[shares.count - 1].countedSince) = (other, last.since)
        job?.shares = shares
    }

    /// "Not now": no more question until the next announcement.
    mutating func later(_ signature: SpoolSignature, printer: String) {
        guard case .unsaved = inPlace(signature, printer: printer) else { return }
        places[printer] = Place(signature: signature.completed(by: places[printer]?.signature ?? signature), isLater: true)
    }

    /// - Returns: false if nothing changed: the added use is more than what is left now.
    mutating func edit(_ id: UUID, _ entry: SpoolEntry, now: Date) -> Bool {
        guard let i = index(id), let left = entry.left(of: spools[i].remaining) else { return false }
        (spools[i].name, spools[i].full, spools[i].price, spools[i].remaining) = (entry.name, entry.full, entry.price, left)
        spools[i].note(entry, as: .weight, now: now)
        return true
    }

    mutating func remove(_ id: UUID) {
        spools.removeAll { $0.id == id }
        places = places.mapValues { $0.spool == id ? Place(signature: $0.signature, isLater: true) : $0 }
    }

    /// The weight of this spool has just been typed: the share already printed is no longer to be withdrawn.
    static func weighed(_ id: UUID, in job: inout JobRecord) {
        guard job.isSettled != true else { return }
        let progress = job.progress
        job.changeShares { if $0.spool == id { $0.countedSince = max($0.countedSince, progress) } }
    }

    /// Deleted before the end: nothing left to withdraw. The share keeps its colour, and the weight typed for it is worth nothing for another.
    static func forgotten(_ id: UUID, in job: inout JobRecord) {
        guard job.isSettled != true else { return }
        job.changeShares { if $0.spool == id { ($0.spool, $0.countedSince, $0.isForgotten) = (nil, $0.since, true) } }
    }

    // MARK: What the printer says

    /// A stable announcement. The same as before changes nothing. Another one puts in place the only spool that has it, otherwise none.
    mutating func hear(_ signature: SpoolSignature, printer: String) {
        var place = places[printer].flatMap { $0.signature.matches(signature) ? $0 : nil } ?? Place(signature: signature)
        place.signature = place.signature.completed(by: signature)
        if index(place) == nil {
            (place.spool, place.chosenAt, place.before) = (nil, nil, nil)
            if !place.isLater, case .one(let spool) = known(place.signature, printer) { (place.spool, place.isBack) = (spool.id, true) }
        }
        if let i = index(place) {
            place.signature = place.signature.completed(by: spools[i].signature)
            if spools[i].signature != place.signature { spools[i].signature = place.signature }
        }
        if places[printer] != place { places[printer] = place }
    }

    // MARK: During the print

    /// Notes which spool feeds the running print, and since when.
    /// - Parameter signature: the announcement, once stable.
    mutating func follow(_ job: inout JobRecord, _ signature: SpoolSignature, isRunout: Bool, now: Date) {
        guard job.result == .running else { return }
        var shares = job.shares ?? []
        // At the very beginning, the progress is sometimes still the one of the previous print.
        for i in shares.indices { (shares[i].since, shares[i].countedSince) = (min(shares[i].since, job.progress), min(shares[i].countedSince, job.progress)) }
        hear(signature, printer: job.printer)
        // With the profile of the spool in place, if the printer has not said it yet.
        let place = places[job.printer], signature = place?.signature ?? signature, current = index(place).map { spools[$0].id }
        func share(since: Int, countedSince: Int) -> SpoolShare {
            SpoolShare(spool: current, kind: signature.kind, profile: signature.profile, since: since, countedSince: countedSince)
        }

        if let last = shares.last {
            if !last.signature.matches(signature) || (current != nil && last.spool != nil && last.spool != current) || (current != nil && last.spool == nil && last.ranOutAt != nil) {
                // Changed. If the printer ran out of filament, it is at that moment, even if the app is told later.
                let at = last.ranOutAt ?? job.progress
                if last.ranOutAt != nil, let i = index(last.spool) {
                    shares[shares.count - 1].withdrawn = (last.withdrawn ?? 0) + spools[i].remaining   // the rest leaves with it
                    spools[i].remaining = 0
                }
                if at <= last.since { shares.removeLast() }
                shares.append(share(since: shares.isEmpty ? 0 : at, countedSince: at))
                use(current, now)
            } else if last.spool == nil, let current {
                (shares[shares.count - 1].spool, shares[shares.count - 1].isForgotten) = (current, nil)   // recognized on the way: it was this one from the start
                use(current, now)
            }
        } else {
            shares = [share(since: 0, countedSince: 0)]
            use(current, now)
        }
        if let last = shares.last { shares[shares.count - 1].profile = signature.completed(by: last.signature).profile }
        // The moment it runs out, not the whole pause: afterwards, a new one may already be in place.
        if isRunout, job.isRunout != true { shares[shares.count - 1].ranOutAt = job.progress }
        if isRunout != (job.isRunout ?? false) { job.isRunout = isRunout }
        if shares != job.shares { job.shares = shares }
    }

    mutating func use(_ id: UUID?, _ now: Date) {
        if let i = index(id) { spools[i].lastUsed = now }
    }

    /// What the only spool of the machine lacks to finish, nil if there is enough or if the app cannot know. With several places: `uses`.
    public func missing(for job: JobRecord) -> Double? {
        guard job.result == .running, let weight = job.usage?.grams, let last = SpoolShare.joined(job.shares ?? []).last, let spool = spools.first(where: { $0.id == last.spool }) else { return nil }
        let missing = weight * Double(100 - max(last.since, last.countedSince)) / 100 + (max(last.since, last.countedSince) == 0 ? job.startupGrams : 0) - spool.remaining
        return missing > 0.001 ? missing : nil
    }

    // MARK: At the end

    /// Withdraws the printed filament and freezes the cost. No effect the second time.
    /// - Parameter kiloPrice: for what is printed with a spool without a price.
    mutating func settle(_ job: inout JobRecord, kiloPrice: Double?) {
        guard job.result != .running, job.isSettled != true, var shares = job.shares else { return }
        if let done = settled.first(where: { $0.job == job.id }) {
            (job.shares, job.cost, job.isSettled, job.parts) = (done.shares, done.cost, true, nil)
            return
        }
        guard job.result != .unknown else { return job.isSettled = true }
        // The weight can still arrive, if the file is being read.
        guard let weight = job.usage?.grams else { return }
        if let parts = job.parts, !parts.keys.allSatisfy({ $0 == JobRecord.alone }) {
            shares = split(parts, job, kiloPrice)
        } else if let feed = job.feed {
            shares = split(feed, job, kiloPrice)
        } else {
            shares = SpoolShare.joined(shares)
            count(&shares, weight, startup: job.startupGrams, job, kiloPrice)
        }
        let cost = shares.isEmpty ? kiloPrice.map { (weight * Double(job.progress) / 100 + job.startupGrams) * $0 / 1000 } : Self.total(shares, plus: rest(shares, job, kiloPrice))
        (job.shares, job.cost, job.isSettled, job.parts) = (shares, cost, true, nil)
        settled = settled.suffix(49) + [Settlement(job: job.id, shares: shares, cost: cost)]
    }

    /// What each share printed and cost, and what leaves its spool.
    /// - Parameters:
    ///   - weight: what they share, for a whole print.
    ///   - startup: the preparation, if this filament gives it.
    mutating func count(_ shares: inout [SpoolShare], _ weight: Double, startup: Double, _ job: JobRecord, _ kiloPrice: Double?) {
        for i in shares.indices {
            let end = i + 1 < shares.count ? shares[i + 1].since : job.progress
            // The preparation is done from the start, so with the first one. A spool weighed afterwards has already given it.
            func grams(from start: Int) -> Double { weight * Double(max(0, end - start)) / 100 + (i == 0 && start == 0 ? startup : 0) }
            shares[i].grams = grams(from: shares[i].since)
            shares[i].cost = price(of: shares[i], kiloPrice)
            if let k = index(shares[i].spool) { take(grams(from: max(shares[i].since, shares[i].countedSince)), from: k, for: &shares[i], job) }
        }
    }

    private mutating func take(_ grams: Double, from i: Int, for share: inout SpoolShare, _ job: JobRecord) {
        let taken = min(spools[i].remaining, grams)
        spools[i].remaining -= taken
        share.withdrawn = (share.withdrawn ?? 0) + taken
        spools[i].lastUsed = max(spools[i].lastUsed ?? .distantPast, job.end ?? job.lastSeen)
    }

    private func price(of share: SpoolShare, _ kiloPrice: Double?) -> Double? {
        guard let grams = share.grams, let gramPrice = index(share.spool).flatMap({ spools[$0].gramPrice }) ?? kiloPrice.map({ $0 / 1000 }) else { return nil }
        return grams * gramPrice
    }

    /// Nil if a price is missing.
    /// - Parameter rest: the cost of what no share tells.
    private static func total(_ shares: [SpoolShare], plus rest: Double? = 0) -> Double? {
        shares.reduce(rest) { sum, share in (share.grams ?? 0) > 0 ? sum.flatMap { sum in share.cost.map { sum + $0 } } : sum }
    }

    /// The cost of the filament whose place the app does not know. Zero when it counts the only spool of the machine: its shares say everything.
    private func rest(_ shares: [SpoolShare], _ job: JobRecord, _ kiloPrice: Double?) -> Double? {
        guard shares.contains(where: { $0.filament != nil }), let used = job.usedGrams else { return 0 }
        let grams = used - shares.reduce(0) { $0 + ($1.grams ?? 0) }
        // The file rounds each weight to the hundredth.
        return grams < 0.05 ? 0 : kiloPrice.map { grams * $0 / 1000 }
    }

    // MARK: Attaching a print that is already finished

    /// The shares this spool may have printed: without a spool, of a known weight, and under an announcement that is its own.
    private static func uncounted(_ job: JobRecord, _ signature: SpoolSignature) -> [Int] {
        guard job.result != .running, job.isSettled == true, let shares = job.shares else { return [] }
        return shares.indices.filter { shares[$0].spool == nil && shares[$0].isForgotten != true && (shares[$0].grams ?? 0) > 0 && signature.matches(shares[$0].signature) }
    }

    /// From the most recent to the oldest.
    func uncounted(_ id: UUID, in jobs: [JobRecord]) -> [UncountedPrint] {
        guard let i = index(id) else { return [] }
        return jobs.reversed().compactMap { job in
            let parts = Self.uncounted(job, spools[i].signature)
            return parts.isEmpty ? nil : UncountedPrint(job: job, grams: parts.reduce(0) { $0 + job.shares![$1].grams! }, isBeforeEntry: spools[i].lastEntry.map { job.day < $0 })
        }
    }

    /// This spool printed them: it pays for what it gave, as at the end of a print. No effect the second time.
    /// - Returns: false if nothing changed: there is not enough left.
    mutating func attach(_ id: UUID, to jobs: inout [JobRecord], kiloPrice: Double?) -> Bool {
        guard let i = index(id), let left = SpoolEntry.left(spools[i].remaining, minus: uncounted(id, in: jobs).reduce(0) { $0 + $1.grams }) else { return false }
        for k in jobs.indices { attach(i, to: &jobs[k], kiloPrice) }
        if left == 0 { spools[i].remaining = 0 }
        return true
    }

    private mutating func attach(_ i: Int, to job: inout JobRecord, _ kiloPrice: Double?) {
        let parts = Self.uncounted(job, spools[i].signature)
        guard !parts.isEmpty, var shares = job.shares else { return }
        // Frozen too. If a price was missing at the end, it is worked out again with today's.
        let isByFilament = shares.contains { $0.filament != nil }
        let rest = isByFilament ? job.cost.flatMap { cost in Self.total(shares).map { cost - $0 } } ?? rest(shares, job, kiloPrice) : 0
        for k in parts {
            shares[k].spool = spools[i].id
            take(shares[k].grams!, from: i, for: &shares[k], job)
        }
        // Another share keeps its cost. If it was not noted separately, as in early versions, it is worked out again at today's price.
        for k in shares.indices where parts.contains(k) || shares[k].cost == nil { shares[k].cost = price(of: shares[k], kiloPrice) }
        (job.shares, job.cost) = (shares, Self.total(shares, plus: rest))
        settled.removeAll { $0.job == job.id }
        settled.append(Settlement(job: job.id, shares: shares, cost: job.cost))
    }

    /// The app stopped between writing the weights and writing the history: the withdrawals noted with the weights are right. Nil: nothing to take back.
    func restored(_ job: JobRecord) -> JobRecord? {
        guard job.isSettled == true, let done = settled.first(where: { $0.job == job.id }), done.shares != job.shares else { return nil }
        var new = job
        (new.shares, new.cost) = (done.shares, done.cost)
        return new
    }
}

/// The rounding of what is only an estimate: to the nearest 10 g, to the gram under 10 g.
public enum Grams {
    public static func remaining(_ g: Double) -> Int { Int(g < 9.5 ? g.rounded() : (g / 10).rounded() * 10) }
    /// Upwards: better plan a little too much.
    public static func missing(_ g: Double) -> Int { Int(g <= 9 ? (g - 0.001).rounded(.up) : ((g - 0.001) / 10).rounded(.up) * 10) }
}

/// What is written on the page of a spool, read again before it is saved.
public struct SpoolEntry: Equatable, Sendable {
    public enum Problem: Error { case weight, full, price, noFull, fullTooSmall, used, usedTooMuch }

    /// Beyond this, the end is cut.
    public static let nameLimit = 40

    public let name: String?
    /// Remaining weight. Nil: left as it was, it keeps its decimals and does not count as a correction.
    public let weight: Double?
    public let full: Double?
    public let price: Double?
    /// Grams already printed without the app counting them, to withdraw from the weight. Nil: nothing to add.
    public let used: Double?

    /// - Parameters:
    ///   - untouched: the remaining weight of the spool, if nobody changed this field. Only this one can be 0.
    ///   - used: "28", or "28+20+10". Optional.
    public init(name: String = "", weight: String, untouched: Double?, full: String, price: String, used: String = "") throws(Problem) {
        func isEmpty(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.nameLimit)).trimmingCharacters(in: .whitespaces)
        self.name = name.isEmpty ? nil : name
        let typed = untouched == nil ? Amount.weight(weight) : nil
        guard let remaining = untouched?.rounded() ?? typed else { throw .weight }
        (self.weight, self.full, self.price) = (typed, Amount.weight(full), Amount.price(price))
        self.used = Amount.sum(used).flatMap { $0 > 0 ? $0 : nil }
        if Amount.sum(used) == nil, !isEmpty(used) { throw .used }
        if left(of: untouched ?? remaining) == nil { throw .usedTooMuch }
        if self.full == nil, !isEmpty(full) { throw .full }
        if self.price == nil, !isEmpty(price) { throw .price }
        if self.price != nil, self.full == nil { throw .noFull }
        if let full = self.full, full < remaining { throw .fullTooSmall }
    }

    /// What is left once the use is withdrawn. Nil: it is more than that.
    /// - Parameter current: the weight of the spool, if it was not typed again.
    func left(of current: Double) -> Double? {
        guard let used else { return weight ?? current }
        return Self.left(weight ?? current, minus: used)
    }

    /// The weight minus some grams. Zero: all gone. Nil: there is not enough.
    public static func left(_ weight: Double, minus used: Double) -> Double? {
        // The pages show the weight to the gram: everything they show can be withdrawn.
        guard used < max(weight, weight.rounded()) + 0.001 else { return nil }
        let left = max(0, weight - used)
        return Grams.remaining(left) == 0 ? 0 : left
    }
}

/// A number typed by hand: "640", "24,99", "1 000". Nil if it is not a number.
public enum Amount {
    public static func parse(_ text: String) -> Double? {
        var t = text.narrowed.filter { !$0.isWhitespace }
        // A dot or a comma before three digits separates the thousands: nobody weighs to the milligram.
        if t.wholeMatch(of: #/[0-9]{1,3}([.,][0-9]{3})+/#) != nil { t.removeAll { $0 == "." || $0 == "," } }
        guard t.wholeMatch(of: #/[0-9]{1,6}([.,][0-9]{1,2})?/#) != nil else { return nil }
        return Double(t.replacing(",", with: "."))
    }

    /// "28" or "28+20+10". A "+" at the end waits for the rest: "28+" is worth 28. Nil if one of the numbers is missing or unreadable.
    public static func sum(_ text: String) -> Double? {
        var total = 0.0, text = text.narrowed.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.last == "+" { text.removeLast() }
        for part in text.split(separator: "+", omittingEmptySubsequences: false) {
            let part = part.trimmingCharacters(in: .whitespaces)
            // "28 20" is a forgotten "+", not 2820. A space only separates thousands.
            guard !part.contains(where: \.isWhitespace) || part.wholeMatch(of: #/[0-9]{1,3}(\s[0-9]{3})+([.,][0-9]{1,2})?/#) != nil, let grams = parse(part) else { return nil }
            total += grams
        }
        return total <= 20_000 ? total : nil
    }

    /// A weight of filament, in grams.
    public static func weight(_ text: String) -> Double? { parse(text).flatMap { $0 > 0 && $0 <= 20_000 ? $0 : nil } }
    /// A price, in the currency of the Mac. Six digits: a spool costs about 25,000 won.
    public static func price(_ text: String) -> Double? { parse(text) }
}
