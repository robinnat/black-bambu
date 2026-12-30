import Foundation

/// The count place by place: an AMS, two nozzles or tool holders. With a single external spool, nothing here is used.
///
/// The chain: filament n of the file, `mapping[n - 1]`, a place, the spool linked to that place. If a link is missing, nothing is withdrawn.
/// Without `mapping`, only one other chain is certain: a file with a single filament, and a single place that fed the nozzle from start to end.
struct FeedWatch: Codable, Equatable, Sendable {
    /// The number of the place seen first.
    var place: Int?
    /// True: another place was used afterwards.
    var hasMoved = false
    /// True: the app saw the first layer, or what comes before it. Earlier, another place may have been used.
    var hasSeenStart = false

    var only: SpoolPlace? { hasMoved || !hasSeenStart ? nil : place.map { SpoolPlace(unit: $0 >> 8, slot: $0 & 0xFF) } }

    mutating func note(_ report: PrinterReport) {
        if let layer = report.layer, layer <= 1 { hasSeenStart = true }
        // Before the first layer, it is still the spool of the previous print. Nothing loaded says nothing: an A1 puts its filament away at the end.
        guard report.phase == .printing, (report.layer ?? 0) > 0, let feeding = report.feeding?.number else { return }
        if place == nil { place = feeding } else if place != feeding { hasMoved = true }
    }
}

extension JobRecord {
    /// In `parts`, the only filament of a file without `mapping`. The real numbers start at 1.
    static let alone = 0
}

extension SpoolShelf {
    /// The key of a place in `places`. The spool holder of a machine with one nozzle keeps the one from before: it is the same, with or without an AMS.
    static func key(_ place: SpoolPlace, _ printer: String) -> String { place == .external ? printer : "\(printer)#\(place.number)" }
    private static func isSlot(_ key: String) -> Bool { key.contains("#") }

    /// A spool is never in two places. Between two printers without an AMS, the app never said anything about it: that does not change.
    static func isExclusive(_ a: String, _ b: String) -> Bool { isSlot(a) || isSlot(b) }

    /// The spools that can be in this place: same announcement, not empty, and not in another place.
    func free(_ signature: SpoolSignature, at key: String) -> [FilamentSpool] {
        spools.filter { spool in
            !spool.isEmpty && spool.signature.matches(signature)
                && !places.contains { $0 != key && $1.spool == spool.id && Self.isExclusive($0, key) && index($1) != nil }
        }
    }

    func inPlace(_ announced: Announcement, at place: SpoolPlace, printer: String) -> InPlace {
        let key = Self.key(place, printer)
        guard case .spool(let signature) = announced, !isNew(signature, printer: key) else { return .unknown }
        if let i = index(places[key]) { return .one(spools[i]) }
        if places[key]?.isLater == true { return .unsaved(isLater: true) }
        // Only one possible, but for two places: the person has to say which.
        return free(signature, at: key).isEmpty ? .unsaved(isLater: false) : .several
    }

    /// "Not now", for this place.
    mutating func later(_ signature: SpoolSignature, at place: SpoolPlace, printer: String) {
        let key = Self.key(place, printer)
        guard !isNew(signature, printer: key), index(places[key]) == nil else { return }
        places[key] = Place(signature: signature.completed(by: places[key]?.signature ?? signature), isLater: true)
    }

    func place(of id: UUID, printer: String) -> SpoolPlace? {
        guard let key = places.first(where: { ($0.key == printer || $0.key.hasPrefix(printer + "#")) && $0.value.spool == id && index($0.value) != nil })?.key else { return nil }
        return key == printer ? .external : Int(key.dropFirst(printer.count + 1)).flatMap(SpoolPlace.init(number:))
    }

    // MARK: Asking

    /// The app knows what is in this place, but not which of your spools.
    func isUnlinked(_ said: Announcement, at place: SpoolPlace, printer: String) -> Bool {
        switch inPlace(said, at: place, printer: printer) {
        case .unsaved(isLater: false), .several: true
        default: false
        }
    }

    mutating func asked(_ place: SpoolPlace, isSeen: Bool, printer: String) {
        let key = Self.key(place, printer), new: Bool? = isSeen ? true : nil
        if places[key] != nil, places[key]!.isAskSeen != new { places[key]!.isAskSeen = new }
    }

    /// At the start of a print, only once: the places it uses are asked again, even if the page was already seen.
    mutating func askAgain(_ job: inout JobRecord) {
        guard job.isLinkAsked != true, job.result == .running else { return }
        let used = job.mapping?.compactMap { $0 } ?? [job.feed?.only].compactMap { $0 }
        guard !used.isEmpty else { return }
        for place in used { asked(place, isSeen: false, printer: job.printer) }
        job.isLinkAsked = true
    }

    // MARK: What the printer says

    /// A place whose spool changes, or that becomes empty, is unlinked. A free place receives by itself the only possible spool.
    mutating func hear(_ announced: [SpoolPlace: Announcement], printer: String) {
        for (place, said) in announced {
            let key = Self.key(place, printer), old = places[key]
            switch said {
            case .silent, .changing: break
            case .empty: if let old, old.isVacant != true { places[key] = Place(signature: old.signature, isVacant: true) }
            case .spool(let signature):
                var new = old.flatMap { $0.isVacant != true && $0.signature.matches(signature) ? $0 : nil } ?? Place(signature: signature)
                new.signature = new.signature.completed(by: signature)
                // Deleted, or put under another announcement.
                if index(new) == nil { (new.spool, new.chosenAt, new.before) = (nil, nil, nil) }
                if new != old { places[key] = new }
            }
        }
        // A spool that would go to two places is put in neither, even if one of the two announcements is still too fresh.
        let open = announced.filter { place, said in
            if case .changing = said { true } else { said.signature != nil && index(places[Self.key(place, printer)]) == nil }
        }
        for (place, said) in open.sorted(by: { $0.key.number < $1.key.number }) {
            let key = Self.key(place, printer)
            guard case .spool(let signature) = said, places[key]?.isLater == false, open.values.count(where: { $0.signature!.matches(signature) }) == 1 else { continue }
            let free = free(signature, at: key)
            if free.count == 1 { (places[key]!.spool, places[key]!.isBack) = (free[0].id, true) }
        }
        for key in announced.keys.map({ Self.key($0, printer) }) {
            guard let i = index(places[key]) else { continue }
            let signature = places[key]!.signature.completed(by: spools[i].signature)
            if places[key]!.signature != signature { places[key]!.signature = signature }
            if spools[i].signature != signature { spools[i].signature = signature }
        }
    }

    /// A linked spool holder, then left aside: its link falls when its setting changes. The app puts nothing there by itself.
    mutating func hearIdle(_ report: PrinterReport, printer: String) {
        for place in report.externalSpools.map(\.place) where report.announced[place] == nil {
            let key = Self.key(place, printer)
            if let old = places[key], case .spool(let signature) = report.announcement(at: place), !old.signature.matches(signature) { places[key] = nil }
        }
    }

    // MARK: During the print

    /// Notes which spool gives each filament of the file, and since when. To call after `hear`.
    mutating func follow(_ job: inout JobRecord, _ report: PrinterReport, _ announced: [SpoolPlace: Announcement], now: Date) {
        guard job.result == .running else { return }
        guard let mapping = report.mapping else { return followAlone(&job, report, announced, now: now) }
        // The list arrives, even late: it says everything.
        var parts = job.parts ?? [:]
        (parts[JobRecord.alone], job.feed) = (nil, nil)
        if job.mapping != mapping { job.places = mapping.map { $0?.number } }
        let ranOut = report.phase == .paused(.filamentRunout) ? Self.ranOut(report, mapping, announced) : nil
        for (i, place) in mapping.enumerated() {
            guard let place, let said = announced[place] else { continue }
            var list = parts[i + 1] ?? []
            follow(&list, said, Self.key(place, job.printer), at: job.progress, isRunout: place == ranOut, now)
            if !list.isEmpty { parts[i + 1] = list }
        }
        if parts != job.parts ?? [:] { job.parts = parts }
        // The nozzle pulls from a place the list does not know, and none of its own became empty: this list is not the one of this print.
        if report.phase == .printing, (report.layer ?? 0) > 0, let feeding = report.feeding, !mapping.contains(feeding),
           !parts.values.contains(where: { $0.last?.leftAt != nil || $0.last?.ranOutAt != nil }), job.isMappingWrong != true { job.isMappingWrong = true }
    }

    /// Without the list. Running out of filament does not empty the spool right away here: if another place takes over, nothing must have been withdrawn.
    private mutating func followAlone(_ job: inout JobRecord, _ report: PrinterReport, _ announced: [SpoolPlace: Announcement], now: Date) {
        // Already seen for this print: at the end, the printer erases it.
        guard job.places == nil else { return }
        var feed = job.feed ?? FeedWatch()
        feed.note(report)
        if feed != job.feed { job.feed = feed }
        guard !feed.hasMoved, let number = feed.place, let place = SpoolPlace(number: number), let said = announced[place] else { return }
        var list = job.parts?[JobRecord.alone] ?? []
        let before = list
        follow(&list, said, Self.key(place, job.printer), at: job.progress, isRunout: false, now)
        if list != before { job.parts = [JobRecord.alone: list] }
    }

    /// The place that ran out of filament: the one that feeds the nozzle, otherwise the only one the AMS sees empty.
    private static func ranOut(_ report: PrinterReport, _ mapping: [SpoolPlace?], _ announced: [SpoolPlace: Announcement]) -> SpoolPlace? {
        if let feeding = report.feeding, mapping.contains(feeding) { return feeding }
        let empty = Set(mapping.compactMap { $0 }).filter { announced[$0] == .empty }
        return empty.count == 1 ? empty.first : nil
    }

    private mutating func follow(_ parts: inout [SpoolShare], _ said: Announcement, _ key: String, at progress: Int, isRunout: Bool, _ now: Date) {
        // At the very beginning, the progress is sometimes still the one of the previous print.
        for i in parts.indices { 
            (parts[i].since, parts[i].countedSince) = (min(parts[i].since, progress), min(parts[i].countedSince, progress))
            (parts[i].leftAt, parts[i].backAt) = (parts[i].leftAt.map { min($0, progress) }, parts[i].backAt.map { min($0, progress) })
        }
        if isRunout, let last = parts.last, last.ranOutAt == nil {
            parts[parts.count - 1].ranOutAt = last.leftAt ?? progress
            if let i = index(last.spool) {
                parts[parts.count - 1].withdrawn = (last.withdrawn ?? 0) + spools[i].remaining   // the rest leaves with it
                spools[i].remaining = 0
            }
        }
        switch said {
        case .silent, .changing: return
        case .empty:
            if let last = parts.last, last.leftAt == nil { parts[parts.count - 1].leftAt = last.ranOutAt ?? progress }
            return
        case .spool: break
        }
        guard let place = places[key] else { return }
        let signature = place.signature, current = index(place).map { spools[$0].id }
        func open(at progress: Int) {
            parts.append(SpoolShare(spool: current, kind: signature.kind, profile: signature.profile, since: parts.isEmpty ? 0 : progress, countedSince: parts.isEmpty ? 0 : progress))
        }
        guard let last = parts.last else {
            open(at: 0)
            return use(current, now)
        }
        let isSame = last.signature.matches(signature)
        if last.leftAt != nil, isSame, current != nil, current == last.spool, last.ranOutAt == nil {
            (parts[parts.count - 1].leftAt, parts[parts.count - 1].backAt) = (nil, last.leftAt)   // the same one, put back in its place
        } else if last.leftAt != nil || !isSame {
            let at = last.leftAt ?? last.ranOutAt ?? progress
            if at <= last.since { parts.removeLast() }
            open(at: at)
            use(current, now)
        } else if let at = last.backAt, current != nil, last.spool != current {
            // It was not the same one, and the person has just said which.
            if at <= last.since { parts.removeLast() } else { (parts[parts.count - 1].leftAt, parts[parts.count - 1].backAt) = (at, nil) }
            open(at: at)
            use(current, now)
        } else if last.spool != current {
            // The person has just said which one, or that this one is elsewhere: it was true since the start of this share.
            (parts[parts.count - 1].spool, parts[parts.count - 1].countedSince) = (current, last.since)
            if current != nil { parts[parts.count - 1].isForgotten = nil }
            use(current, now)
        }
        parts[parts.count - 1].profile = signature.completed(by: parts[parts.count - 1].signature).profile
    }

    // MARK: What a place gives to the running print

    /// What the running print asks from a place.
    public struct Use: Equatable, Sendable {
        public var place: SpoolPlace
        /// Nil: the file does not say.
        public var grams: Double?
        /// What its spool lacks to finish. Nil: there is enough, or the app cannot know.
        public var missing: Double?

        public init(place: SpoolPlace, grams: Double? = nil, missing: Double? = nil) { (self.place, self.grams, self.missing) = (place, grams, missing) }
    }

    /// The places the running print uses, in the order of the filaments of the file.
    /// - Parameter mapping: the last list received. Without it, the only certain place.
    func uses(_ job: JobRecord, _ mapping: [SpoolPlace?]?) -> [Use] {
        guard job.result == .running, job.isMappingWrong != true else { return [] }
        // Without the list: a single filament, a single place, and the app has seen it from the start.
        let filaments: [(number: Int, place: SpoolPlace)]
        if let mapping {
            filaments = mapping.enumerated().compactMap { i, place in place.map { (i + 1, $0) } }
        } else if let place = job.feed?.only, job.usage?.filaments.count == 1 {
            filaments = [(JobRecord.alone, place)]
        } else {
            filaments = []
        }
        var order: [SpoolPlace] = [], grams: [SpoolPlace: Double] = [:], needs: [SpoolPlace: Double] = [:]
        for (number, place) in filaments {
            if !order.contains(place) { order.append(place) }
            guard let filament = Self.filament(number, of: job.usage), let weight = Self.weight(filament, of: job.usage) else { continue }
            let startup = Self.gives(filament, job) ? job.startupGrams : 0
            grams[place, default: 0] += weight + startup
            // What it still has to give. Emptied, or of another material than the one of the file: the app does not know.
            guard let last = SpoolShare.joined(job.parts?[number] ?? []).last, last.leftAt == nil, last.ranOutAt == nil, last.isSameMaterial(as: filament),
                  last.spool != nil, last.spool == index(places[Self.key(place, job.printer)]).map({ spools[$0].id }) else { continue }
            let start = max(last.since, last.countedSince)
            needs[place, default: 0] += weight * Double(100 - start) / 100 + (start == 0 ? startup : 0)
        }
        return order.map { place in
            let missing = needs[place].flatMap { need in index(places[Self.key(place, job.printer)]).map { need - spools[$0].remaining } } ?? 0
            return Use(place: place, grams: grams[place], missing: missing > 0.001 ? missing : nil)
        }
    }

    /// A filament of the file, by its number.
    private static func filament(_ number: Int, of usage: PlateUsage?) -> PlateUsage.Filament? {
        number == JobRecord.alone ? usage?.filaments.first : usage?.filaments.first { $0.id == number }
    }
    private static func weight(_ filament: PlateUsage.Filament, of usage: PlateUsage?) -> Double? {
        filament.grams ?? (usage?.filaments.count == 1 ? usage?.grams : nil)
    }
    /// The preparation is made with this filament.
    private static func gives(_ filament: PlateUsage.Filament, _ job: JobRecord) -> Bool {
        (job.usage?.filaments.count { $0.grams != nil } ?? 0) <= 1 || (job.startup?.filament != nil && job.startup?.filament == filament.id)
    }

    // MARK: At the end

    /// The shares of every filament, each with its grams and what leaves its spool.
    mutating func split(_ parts: [Int: [SpoolShare]], _ job: JobRecord, _ kiloPrice: Double?) -> [SpoolShare] {
        guard job.isMappingWrong != true else { return [] }
        return parts.sorted { $0.key < $1.key }.flatMap { number, list in
            Self.filament(number, of: job.usage).map { split(list, of: $0, job, kiloPrice) } ?? []
        }
    }

    /// Without the list. A single filament from a single place: as with it. Otherwise nothing is withdrawn, and the print waits among those not counted.
    mutating func split(_ feed: FeedWatch, _ job: JobRecord, _ kiloPrice: Double?) -> [SpoolShare] {
        guard let filaments = job.usage?.filaments else { return [] }
        let list = job.parts?[JobRecord.alone] ?? []
        if feed.only != nil, filaments.count == 1, case let shares = split(list, of: filaments[0], job, kiloPrice), !shares.isEmpty { return shares }
        return filaments.flatMap { filament -> [SpoolShare] in
            guard let grams = Self.weight(filament, of: job.usage), let number = filament.id ?? (filaments.count == 1 ? 1 : nil) else { return [] }
            // What the printer announced, if it can only be this filament. Otherwise what the file says.
            let seen = filaments.count == 1 ? list.last.flatMap { $0.isSameMaterial(as: filament) ? $0.signature : nil } : nil
            guard let signature = seen ?? filament.signature else { return [] }
            var shares = [SpoolShare(spool: nil, kind: signature.kind, profile: signature.profile, since: 0, countedSince: 0)]
            if list.contains(where: { $0.isForgotten == true }) { shares[0].isForgotten = true }
            count(&shares, grams, startup: Self.gives(filament, job) ? job.startupGrams : 0, job, kiloPrice)
            shares[0].filament = number
            return shares
        }
    }

    private mutating func split(_ list: [SpoolShare], of filament: PlateUsage.Filament, _ job: JobRecord, _ kiloPrice: Double?) -> [SpoolShare] {
        // Another material than the one of the file: the list of places is not the right one.
        guard let grams = Self.weight(filament, of: job.usage), list.allSatisfy({ $0.isSameMaterial(as: filament) }) else { return [] }
        var shares = SpoolShare.joined(list)
        // Its place stayed empty: the rest came from elsewhere, and the printer does not say from where.
        if let last = shares.last, let at = last.leftAt, at < job.progress {
            if at <= last.since { shares.removeLast() }
            shares.append(SpoolShare(spool: nil, kind: last.kind, profile: last.profile, since: at <= last.since ? last.since : at, countedSince: at <= last.since ? last.since : at))
        }
        count(&shares, grams, startup: Self.gives(filament, job) ? job.startupGrams : 0, job, kiloPrice)
        for i in shares.indices { shares[i].filament = filament.id ?? 1 }
        return shares
    }
}

private extension SpoolShare {
    /// A file that does not say the material contradicts nothing.
    func isSameMaterial(as filament: PlateUsage.Filament) -> Bool { filament.type.map { $0.caseInsensitiveCompare(kind.material) == .orderedSame } ?? true }
}

private extension PlateUsage.Filament {
    var signature: SpoolSignature? {
        guard let type, let colorHex else { return nil }
        return SpoolSignature(SpoolKind(material: type, colorHex: colorHex.uppercased()))
    }
}
