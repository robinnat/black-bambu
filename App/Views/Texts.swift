import BlackBambuCore
import SwiftUI

/// The sentences of the app. French is the source language, the others are in Localizable.xcstrings.
enum Texts {
    /// The one the app is shown in: "fr", "en", "pt-BR".
    static var language: String { Bundle.main.preferredLocalizations.first ?? "en" }

    // MARK: Joining

    /// "PLA, about 850 g". The comma is not the same everywhere: it is in the translation. What is nil is left out, with nothing in its place.
    static func list(_ parts: String?...) -> String { list(parts) }
    static func list(_ parts: [String?]) -> String {
        let parts = parts.compactMap { $0 }
        return parts.dropFirst().reduce(parts.first ?? "") { String(localized: "\($0), \($1)") }
    }

    // MARK: Print

    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    static func percent(_ value: Int) -> String { String(localized: "\(value) %") }

    static func remaining(_ report: PrinterReport) -> String? {
        switch Estimate.remaining(report) {
        case .none: return nil
        case .lessThanAMinute: return String(localized: "moins d'une minute")
        case .duration(let hours, let minutes): return duration(minutes: hours * 60 + minutes)
        }
    }

    /// The duration of one or several prints. Never "0 min": they did take place.
    static func duration(_ seconds: TimeInterval) -> String { duration(minutes: max(1, Int((seconds / 60).rounded()))) }

    static func duration(minutes total: Int) -> String {
        let hours = total / 60, minutes = total % 60
        if hours == 0 { return String(localized: "\(minutes) min") }
        return String(localized: "\(hours) h \(minutes, specifier: "%02lld")")   // "2 h 05"; without the zero where it is not said
    }

    /// "120 / 286", or "120" if the printer does not give the total.
    static func layer(_ report: PrinterReport) -> String {
        guard let layer = report.layer else { return "-" }
        return report.totalLayers.map { "\(layer) / \($0)" } ?? String(layer)
    }

    /// "219" and "/ 220 °C", or "28" and "°C" when nothing is heating.
    static func temperature(_ t: Temperature) -> (current: String, rest: String) {
        guard let current = t.current else { return ("-", "") }
        let target = t.target.flatMap { $0 > 0 ? "/ \(Int($0.rounded())) °C" : nil }
        return (String(Int(current.rounded())), target ?? "°C")
    }

    /// For VoiceOver: "148 / 220 °C, heating". The colour must not be the only one to say it.
    static func spoken(_ t: Temperature) -> String {
        let (current, rest) = temperature(t)
        let value = rest.isEmpty ? current : "\(current) \(rest)"
        switch t.trend {
        case .heating: return list(value, String(localized: "chauffe"))
        case .cooling: return list(value, String(localized: "refroidit"))
        case .stable: return value
        }
    }

    /// "Tool 2", in place of "Nozzle": the number stands out.
    @MainActor static func tool(_ number: Int) -> AttributedString { highlighted("\(number)", in: String(localized: "Outil \("\(number)")"), .tile) }

    /// "Tool holder 2".
    static func toolHolder(_ number: Int) -> String { String(localized: "Porte-outil \("\(number)")") }

    static func nozzle(_ side: NozzleSide) -> String { side == .left ? String(localized: "Buse gauche") : String(localized: "Buse droite") }

    /// For VoiceOver: "Left nozzle, working, 220 / 220 °C".
    static func nozzle(_ side: NozzleSide, _ t: Temperature, isWorking: Bool = false) -> String {
        list(nozzle(side), isWorking ? String(localized: "travaille") : nil, spoken(t))
    }

    /// In a sentence: "left nozzle", "both nozzles". Nil: the printer does not say.
    static func nozzles(_ sides: Set<NozzleSide>) -> String? {
        switch (sides.contains(.left), sides.contains(.right)) {
        case (true, true): String(localized: "les deux buses")
        case (true, false): String(localized: "buse gauche")
        case (false, true): String(localized: "buse droite")
        case (false, false): nil
        }
    }

    /// "0.4 mm", with the comma or the point of the Mac.
    static func millimeters(_ value: Double) -> String { String(localized: "\(value.formatted(.number.precision(.fractionLength(0...2)))) mm") }

    static func nozzleMaterial(_ material: NozzleTip.Material) -> String {
        switch material {
        case .stainless: String(localized: "Inox")
        case .hardened: String(localized: "Acier trempé")
        case .tungsten: String(localized: "Carbure de tungstène")
        }
    }

    // MARK: Air of an AMS

    /// "38%", or "Medium, 3 out of 5" for an AMS that only gives a level: 5 is the driest.
    @MainActor static func humidity(_ humidity: Humidity) -> AttributedString {
        if let percent = humidity.percent { return highlighted(Self.percent(percent), in: Self.percent(percent)) }
        guard let level = humidity.level else { return "-" }
        let word = switch level {
        case 5: String(localized: "Très sec")
        case 4: String(localized: "Sec")
        case 3: String(localized: "Moyen")
        case 2: String(localized: "Humide")
        default: String(localized: "Très humide")
        }
        return highlighted(word, in: list(word, String(localized: "\(level) sur 5")))
    }

    /// "Drying, 5 h 10 left".
    @MainActor static func drying(_ drying: Drying) -> AttributedString {
        switch drying.step {
        case .drying:
            guard let minutes = drying.remaining else { return AttributedString(String(localized: "Séchage")) }
            return highlighted(duration(minutes: minutes), in: String(localized: "Séchage, reste \(duration(minutes: minutes))"), .small)
        case .ending: return AttributedString(String(localized: "Fin du séchage"))
        case .failed: return AttributedString(String(localized: "Erreur de séchage"))
        }
    }

    /// In a VoiceOver sentence.
    @MainActor static func spoken(_ drying: Drying) -> String {
        guard drying.step == .drying, let minutes = drying.remaining else { return String(Self.drying(drying).characters) }
        return String(localized: "séchage, reste \(duration(minutes: minutes))")
    }

    /// "5:10": in a tile, "5 h 10" does not fit next to the icon.
    static func clock(minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }

    /// The value stands out, the rest of the sentence keeps its colour.
    @MainActor private static func highlighted(_ value: String, in text: String, _ style: TextStyle = .smallRegular) -> AttributedString {
        var all = AttributedString(text)
        if let range = all.range(of: value) { (all[range].foregroundColor, all[range].font) = (Theme.text, style.font) }
        return all
    }

    static func speed(_ s: SpeedLevel?) -> String {
        switch s {
        case .silent: return String(localized: "Silencieux")
        case .standard: return String(localized: "Standard")
        case .sport: return String(localized: "Sport")
        case .ludicrous: return String(localized: "Ludicrous")
        case nil: return "-"
        }
    }

    static func preparation(_ step: PreparationStep) -> String {
        switch step {
        case .downloading(let percent): return String(localized: "Fichier reçu à \(percent) %")
        case .homing: return String(localized: "Prise d'origine")
        case .levelling: return String(localized: "Mise à niveau du plateau")
        case .heatingBed: return String(localized: "Chauffe du plateau")
        case .settingBedTemperature: return String(localized: "Température du plateau")
        case .heatingNozzle: return String(localized: "Chauffe de la buse")
        case .heatingChamber: return String(localized: "Chauffe du caisson")
        case .waitingForChamber: return String(localized: "Température du caisson")
        case .heatingFirstLayer: return String(localized: "Mise à température")
        case .cooling: return String(localized: "Refroidissement")
        case .vibration: return String(localized: "Test des vibrations")
        case .extrusionCalibration: return String(localized: "Réglage de l'extrusion")
        case .motorNoise: return String(localized: "Réglage des moteurs")
        case .nozzleOffset: return String(localized: "Décalage des buses")
        case .calibrationLines: return String(localized: "Lignes de réglage")
        case .scanningBed: return String(localized: "Analyse du plateau")
        case .checkingPlate: return String(localized: "Contrôle du plateau")
        case .cleaningNozzle: return String(localized: "Nettoyage de la buse")
        case .changingFilament: return String(localized: "Changement de filament")
        case .unloadingFilament: return String(localized: "Retrait du filament")
        case .loadingFilament: return String(localized: "Chargement du filament")
        case .preExtrusion: return String(localized: "Pré-extrusion")
        case .preparingAMS: return String(localized: "Préparation de l'AMS")
        }
    }

    static func incident(_ i: Incident) -> String {
        switch i {
        case .user: return String(localized: "Faite à la main")
        case .filamentRunout: return String(localized: "Plus de filament")
        case .filamentStuck: return String(localized: "Filament coincé")
        case .frontCover: return String(localized: "Capot de la tête tombé")
        case .nozzleTemperature: return String(localized: "Température de la buse")
        case .bedTemperature: return String(localized: "Température du plateau")
        case .chamberTemperature: return String(localized: "Température du caisson")
        case .skippedStep: return String(localized: "Moteur décalé")
        case .amsLost: return String(localized: "AMS déconnecté")
        case .fan: return String(localized: "Ventilateur trop lent")
        case .pauseInFile: return String(localized: "Prévue dans le fichier")
        case .nozzleWrapped: return String(localized: "Filament autour de la buse")
        case .cutter: return String(localized: "Coupe-filament bloqué")
        case .firstLayer: return String(localized: "Défaut de première couche")
        case .nozzleClogged: return String(localized: "Buse bouchée")
        case .spaghetti: return String(localized: "Impression ratée détectée")
        case .purgePile: return String(localized: "Trop de déchets de purge")
        case .plateMisplaced: return String(localized: "Plaque mal placée")
        case .homing: return String(localized: "Prise d'origine ratée")
        case .file: return String(localized: "Fichier illisible")
        case .powerLoss: return String(localized: "Coupure de courant")
        case .code(let code): return String(localized: "Code \(code)")
        }
    }

    // MARK: Filament

    /// "640 g", without a break between the number and the unit.
    static func grams(_ value: Int) -> String { "\(value)\u{00A0}g" }
    static func grams(_ value: Double) -> String { grams(Int(value.rounded())) }

    /// The currency of the Mac.
    static var currencySymbol: String { Locale.current.currencySymbol ?? "€" }
    /// A rough price for a one-kilo spool, in the currency of the Mac. Empty for the other currencies: no example rather than a wrong one.
    static var priceExample: String {
        switch Locale.current.currency?.identifier ?? "EUR" {
        case "EUR", "USD", "GBP", "CHF", "CAD", "AUD": "20"
        case "BRL", "CNY": "100"
        case "JPY": "3000"
        case "KRW": "20000"
        default: ""
        }
    }

    /// A number to put back in its field: "640", "24.99".
    static func field(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)) } ?? ""
    }

    /// True if the currency is written before the number: "$20".
    static var isCurrencyFirst: Bool { money(1).first?.isNumber == false }

    // MARK: Spools

    /// "PLA noir", "black PLA": inside a sentence.
    static func plainName(_ kind: SpoolKind) -> String {
        color(kind.colorHex, isTransparent: kind.isTransparent).map { colored(kind.material, $0.lowercased()) } ?? kind.material
    }

    /// "PLA noir", "Black PLA": alone, or at the start of a line.
    static func name(_ kind: SpoolKind) -> String { capitalized(plainName(kind)) }
    static func title(_ spool: FilamentSpool) -> String { spool.name ?? name(spool.kind) }

    /// "PLA, about 850 g". The material is only there if the name does not say it.
    static func left(_ spool: FilamentSpool) -> String { list(spool.name == nil ? nil : spool.kind.material, weight(spool)) }
    /// "about 640 g".
    static func weight(_ spool: FilamentSpool) -> String {
        spool.isEmpty ? String(localized: "vide") : String(localized: "environ \(grams(Grams.remaining(spool.remaining)))")
    }

    static func lastUse(_ spool: FilamentSpool, now: Date = Date()) -> String {
        guard let date = spool.lastUsed else { return String(localized: "jamais utilisée") }
        if Calendar.current.isDate(date, inSameDayAs: now) { return String(localized: "utilisée aujourd'hui") }
        return isYesterday(date, now) ? String(localized: "utilisée hier") : String(localized: "utilisée le \(shortDate(date, now))")
    }

    /// "Christmas red, red PLA, about 850 grams".
    static func spoken(_ spool: FilamentSpool) -> String {
        let weight = spool.isEmpty ? String(localized: "vide") : String(localized: "environ \(spokenGrams(Double(Grams.remaining(spool.remaining))))")
        return list(spool.name, spool.name == nil ? name(spool.kind) : plainName(spool.kind), weight)
    }

    /// "660 grams will be left", for VoiceOver.
    static func spoken(_ rest: SpoolRest) -> String {
        switch rest {
        case .left(let g): String(localized: "Il restera \(spokenGrams(g))")
        case .empty: String(localized: "Elle sera vide")
        case .tooMuch(let g): String(localized: "\(spokenGrams(g)) au plus")
        }
    }

    // MARK: Prints not counted

    /// "3 prints not counted".
    static func uncounted(_ count: Int) -> String { String(localized: "\(count) impressions non comptées") }

    /// "Yesterday, failed", "Dec 21, before your last entry, failed".
    static func detail(_ print: UncountedPrint) -> String {
        list(day(print.job.day), print.isBeforeEntry == true ? beforeEntry : nil, failure(print.job.result))
    }

    /// The same one, when it does not fit on one line: "Dec 21, 2025, failed", then "before your last entry".
    static func details(_ print: UncountedPrint) -> [String] {
        [list(day(print.job.day), failure(print.job.result))] + (print.isBeforeEntry == true ? [beforeEntry] : [])
    }

    /// "Screw box, today, 28 grams", then "before your last entry".
    static func spoken(_ print: UncountedPrint) -> String {
        let weight = spokenGrams(print.grams)
        return list(print.job.name, day(print.job.day), failure(print.job.result), print.job.isEstimate ? String(localized: "environ \(weight)") : weight,
                    print.isBeforeEntry == true ? beforeEntry : nil)
    }

    private static var beforeEntry: String { String(localized: "avant ta dernière saisie") }

    // MARK: History of a spool

    static func title(_ event: SpoolEvent) -> String {
        switch event.what {
        case .print(let job, _): job.name ?? "-"
        case .note(let note):
            switch note.kind {
            case .saved: String(localized: "Bobine enregistrée")
            case .weight: String(localized: "Poids corrigé")
            case .used: String(localized: "Ajouté à la main")
            }
        }
    }

    /// "Yesterday", "Dec 21, failed".
    static func detail(_ event: SpoolEvent) -> String {
        guard case .print(let job, _) = event.what else { return day(event.date) }
        return list(day(event.date), failure(job.result))
    }

    /// "-29 g" for what was withdrawn, "700 g" for a weight typed. "-": the app does not know how much.
    static func grams(_ event: SpoolEvent) -> String {
        switch event.what {
        case .print(_, let grams): grams.map(withdrawn) ?? "-"
        case .note(let note): note.kind == .used ? withdrawn(note.grams) : grams(note.grams)
        }
    }

    private static func withdrawn(_ value: Double) -> String { (value.rounded() == 0 ? "" : "-") + grams(value) }

    /// "Screw box, yesterday, 29 grams less".
    static func spoken(_ event: SpoolEvent) -> String {
        let weight: String? = switch event.what {
        case .print(_, let grams): grams.map { String(localized: "\(spokenGrams($0)) en moins") }
        case .note(let note): note.kind == .used ? String(localized: "\(spokenGrams(note.grams)) en moins") : spokenGrams(note.grams)
        }
        return list(title(event), detail(event), weight)
    }

    // MARK: Past prints

    static func result(_ r: JobRecord.Result) -> String {
        switch r {
        case .running: return String(localized: "Impression en cours")
        case .finished: return String(localized: "Terminée")
        case .failed: return String(localized: "Échouée")
        case .cancelled: return String(localized: "Annulée")
        case .unknown: return String(localized: "Fin inconnue")
        }
    }

    /// Inside a sentence, only if it did not reach the end: "Yesterday, failed". Separate, rather than `result` in lower case: in German, a noun keeps its capital.
    static func failure(_ r: JobRecord.Result) -> String? {
        switch r {
        case .running, .finished: nil
        case .failed: String(localized: "échouée")
        case .cancelled: String(localized: "annulée")
        case .unknown: String(localized: "fin inconnue")
        }
    }

    /// "Finished at 16:09" the same day, "Finished yesterday", "Finished on Dec 23". Without an end time, the result alone.
    static func lastResult(_ job: JobRecord, now: Date = Date()) -> String {
        let result = result(job.result)
        guard let end = job.end else { return result }
        let calendar = Calendar.current
        if calendar.isDate(end, inSameDayAs: now) { return String(localized: "\(result) à \(time(end))") }
        if isYesterday(end, now) { return String(localized: "\(result) hier") }
        return String(localized: "\(result) le \(shortDate(end, now))")
    }

    /// "Today", "Yesterday", "Dec 23", "Dec 23, 2025" if the year is different.
    static func day(_ date: Date, now: Date = Date()) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) { return String(localized: "Aujourd'hui") }
        return isYesterday(date, now) ? String(localized: "Hier") : shortDate(date, now)
    }

    /// "December 25, 14:05 to 16:09".
    static func span(_ job: JobRecord) -> String {
        let day = job.day.formatted(.dateTime.day().month(.wide))
        return String(localized: "\(day), \(job.start.map(time) ?? "-") à \(job.end.map(time) ?? "-")")
    }

    /// "PLA, 46 g", "PLA, about 14 g" if the print stopped before the end. What is not known stays "-".
    static func filament(_ job: JobRecord) -> String {
        var names: [String] = []
        for m in job.filaments where !names.contains(m.name) { names.append(m.name) }
        let name = names.isEmpty ? "-" : names.joined(separator: " + ")
        guard let used = job.usedGrams else {
            if job.isFileMissing == true { return names.isEmpty ? String(localized: "Fichier introuvable") : list(name, String(localized: "fichier introuvable")) }
            return names.isEmpty ? "-" : list(name, "-")
        }
        return list(name, job.isEstimate ? String(localized: "environ \(grams(used))") : grams(used))
    }

    /// What VoiceOver says in place of the dots: "Black PLA, 46 grams", "PLA, orange and white, about 38 grams".
    static func spokenFilament(_ job: JobRecord) -> String {
        var names: [String] = [], colors: [String] = []
        for m in job.filaments {
            if !names.contains(m.name) { names.append(m.name) }
            if let color = color(m.colorHex, isTransparent: m.isTransparent == true)?.lowercased(), !colors.contains(color) { colors.append(color) }
        }
        var parts = [names.isEmpty ? "-" : names.formatted(.list(type: .and))]
        if names.count == 1, colors.count == 1 { parts = [colored(names[0], colors[0])] } else if !colors.isEmpty { parts.append(colors.formatted(.list(type: .and))) }
        if let used = job.usedGrams { parts.append(job.isEstimate ? String(localized: "environ \(spokenGrams(used))") : spokenGrams(used)) } else if job.isFileMissing == true { parts.append(String(localized: "fichier introuvable")) }
        return capitalized(list(parts))
    }

    // MARK: Colours

    /// "Dark blue". Nil if the printer does not give the colour.
    static func color(_ hex: String?, isTransparent: Bool = false) -> String? {
        if isTransparent { return String(localized: "Transparent") }
        return hex.flatMap(NamedColor.init(closestTo:)).map(color)
    }

    static func color(_ color: NamedColor) -> String {
        switch color {
        case .white: String(localized: "Blanc")
        case .lightGray: String(localized: "Gris clair")
        case .gray: String(localized: "Gris")
        case .black: String(localized: "Noir")
        case .beige: String(localized: "Beige")
        case .brown: String(localized: "Marron")
        case .yellow: String(localized: "Jaune")
        case .gold: String(localized: "Or")
        case .orange: String(localized: "Orange")
        case .red: String(localized: "Rouge")
        case .pink: String(localized: "Rose")
        case .purple: String(localized: "Violet")
        case .darkBlue: String(localized: "Bleu foncé")
        case .blue: String(localized: "Bleu")
        case .lightBlue: String(localized: "Bleu clair")
        case .turquoise: String(localized: "Turquoise")
        case .green: String(localized: "Vert")
        case .darkGreen: String(localized: "Vert foncé")
        }
    }

    /// "PLA noir", "black PLA": the word order changes with the language.
    static func colored(_ material: String, _ color: String) -> String { String(localized: "\(material) \(color)") }

    /// "46 grams": VoiceOver reads "g" badly.
    static func spokenGrams(_ value: Double) -> String {
        Measurement(value: value.rounded(), unit: UnitMass.grams).formatted(.measurement(width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // MARK: Money

    /// "€0.92", in the currency of the Mac.
    static func money(_ value: Double) -> String { value.formatted(.currency(code: Locale.current.currency?.identifier ?? "EUR")) }

    // MARK: Summary

    /// "January 2027".
    static func month(_ date: Date) -> String {
        capitalized(date.formatted(.dateTime.month(.wide).year()))
    }

    static func nothing(in month: Date) -> String {
        let name = month.formatted(.dateTime.month(.wide))
        return String(localized: "Aucune impression en \(name)")
    }

    static func prints(_ count: Int) -> String {
        switch count {
        case 0: String(localized: "Aucune impression")
        case 1: String(localized: "1 impression")
        default: String(localized: "\(count) impressions")
        }
    }

    /// "9 out of 10".
    static func successes(_ s: MonthSummary) -> String { s.judged == 0 ? "-" : String(localized: "\(s.finished) sur \(s.judged)") }

    /// "2 cancelled and 1 unknown end, not counted". Nil if everything is counted.
    static func notJudged(_ s: MonthSummary) -> String? {
        let cancelled = s.cancelled == 1 ? String(localized: "1 annulée") : String(localized: "\(s.cancelled) annulées")
        let unknown = s.unknown == 1 ? String(localized: "1 fin inconnue") : String(localized: "\(s.unknown) fins inconnues")
        if s.cancelled > 0, s.unknown > 0 { return String(localized: "\(cancelled) et \(unknown), pas comptées") }
        let count = s.cancelled + s.unknown, kind = s.cancelled > 0 ? cancelled : unknown
        return count == 0 ? nil : count == 1 ? String(localized: "\(kind), pas comptée") : String(localized: "\(kind), pas comptées")
    }

    /// What the filament and the cost of the month leave out.
    static func notes(_ s: MonthSummary, isPreparationMissing: Bool) -> [String] {
        var notes: [String] = []
        if s.withoutWeight > 0 {
            notes.append(s.withoutWeight == 1 ? String(localized: "1 impression sans poids, pas comptée ici.") : String(localized: "\(s.withoutWeight) impressions sans poids, pas comptées ici."))
        }
        if s.withoutPrice > 0 {
            notes.append(
                s.cost == nil ? String(localized: "Un prix saisi dans ta bobine ou dans les Réglages comptera pour tes prochaines impressions.")
                    : s.withoutPrice == 1 ? String(localized: "1 impression sans prix, pas comptée dans le coût.")
                    : String(localized: "\(s.withoutPrice) impressions sans prix, pas comptées dans le coût."))
        }
        return notes + [isPreparationMissing ? String(localized: "Sans la préparation ni l'électricité.") : String(localized: "Filament seulement, sans l'électricité.")]
    }

    private static func isYesterday(_ date: Date, _ now: Date) -> Bool {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: -1, to: now).map { calendar.isDate(date, inSameDayAs: $0) } ?? false
    }

    private static func shortDate(_ date: Date, _ now: Date) -> String {
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return date.formatted(Calendar.current.isDate(date, equalTo: now, toGranularity: .year) ? format : format.year())
    }

    // MARK: Banners

    private static var resume: String { String(localized: "Reprends sur l'imprimante quand tu veux.") }
    private static var onScreen: String { String(localized: "La cause s'affiche sur l'écran de l'imprimante.") }

    static func pause(_ incident: Incident?) -> PanelState.Banner {
        let paused = String(localized: "En pause")
        switch incident {
        case nil: return .init(icon: .alert, title: paused, text: resume)
        case .user: return .init(icon: .alert, title: paused, text: String(localized: "Faite à la main.") + "\n" + resume)
        case .pauseInFile: return .init(icon: .alert, title: paused, text: String(localized: "Prévue dans le fichier.") + "\n" + resume)
        case .code(let code): return .init(icon: .alert, title: paused, text: String(localized: "Code \(code)") + "\n" + onScreen)
        case .filamentRunout:
            return .init(icon: .emptySpool, title: self.incident(.filamentRunout), text: String(localized: "Mets une nouvelle bobine,\npuis reprends sur l'imprimante."))
        case .some(let known): return .init(icon: .alert, title: self.incident(known), text: advice(known) ?? onScreen)
        }
    }

    static func failure(_ incident: Incident?) -> PanelState.Banner {
        let text: String = switch incident {
        case nil: onScreen
        case .code(let code): String(localized: "Code \(code)") + "\n" + onScreen
        case .some(let known): String(localized: "\(self.incident(known)).") + "\n" + (advice(known, afterFailure: true) ?? String(localized: "Le détail est sur l'écran de l'imprimante."))
        }
        return .init(icon: .alert, isFailure: true, title: String(localized: "Impression échouée"), text: text)
    }

    /// What to do, when the app knows it. After a failure, there is nothing left to resume.
    private static func advice(_ i: Incident, afterFailure: Bool = false) -> String? {
        switch i {
        case .filamentStuck: return String(localized: "Regarde si la bobine tourne librement.")
        case .file: return String(localized: "Renvoie le fichier à l'imprimante.")
        case _ where afterFailure: return nil
        case .frontCover: return String(localized: "Remets le capot,\npuis reprends sur l'imprimante.")
        case .purgePile: return String(localized: "Vide les déchets,\npuis reprends sur l'imprimante.")
        case .plateMisplaced: return String(localized: "Replace la plaque,\npuis reprends sur l'imprimante.")
        case .powerLoss: return String(localized: "Tu peux reprendre si la pièce tient encore.")
        default: return nil
        }
    }
}
