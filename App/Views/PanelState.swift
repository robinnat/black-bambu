import BlackBambuCore
import Foundation

/// Everything the main page shows, in one value: the same view serves the app, the previews and the captures.
struct PanelState: Equatable {
    /// nil: no printer added.
    var printerName: String?
    /// The one that is drawn. Nil: it is not a 3D printer.
    var machine: Machine? = .a1mini
    var status: LinkStatus = .stopped
    var report = PrinterReport()
    var estimatedEnd: Date?
    /// Real end, only if the app saw it.
    var finishedAt: Date?
    /// Start and end seen, otherwise nil.
    var duration: TimeInterval?
    /// The image of the current file. Nil: the preview shows the drawing of the printer.
    var preview: FileImage?
    /// The name of the plate, only if the file gives one.
    var plateName: String?
    /// The last finished print seen by the app, and its image if it has it.
    var lastJob: JobRecord?
    var lastImage: FileImage?
    /// The print has been finished for a while: the home screen took the place of its page (`EndedPage`).
    var isOver = false
    /// The camera button, and the video when the person asked for it.
    var camera = CameraFeed.State.hidden
    /// The light of the printer. Nil: no button.
    var light: PrinterLight?
    /// The external spool, as the person typed it.
    var spool = SpoolShelf.InPlace.unknown
    /// The app has just taken it back from the library, and the person has not seen it yet.
    var isSpoolBack = false
    /// How many identical spools, and whether there are others of the same material.
    var identicalSpools = 0
    var hasSameMaterial = false
    /// During a print: the weight written in the file, and what the only spool lacks to finish it. In grams.
    var jobGrams: Double?
    var missingGrams: Double?
    /// With an AMS or several spool holders: what the app knows about each occupied place. Empty: the machine has only one spool.
    var places: [PlaceState] = []
    /// A place to link, that the Filament page has not shown yet.
    var asksForALink = false
    /// The printer answered twice that the file is not there.
    var isFileMissing = false
    /// On this model, the weight of a print leaves out the preparation.
    var isPreparationMissing = false

    static let empty = PanelState()

    var hasLiveData: Bool { status == .online || (status == .syncing && report.phase != .unknown) }
    /// The light is off.
    var dimmed: Bool { printerName != nil && !hasLiveData }
    var isMoving: Bool { status == .online && report.phase == .printing }

    /// The video, in place of the file or the drawing.
    var video: CameraImage? {
        if case .live(let image) = camera { return image }
        return nil
    }

    /// How many round buttons are laid at the top right of the preview.
    var buttons: Int { (camera == .hidden ? 0 : 1) + (light == nil ? 0 : 1) }

    /// The last click on the light changed nothing. Stays until the next click or until the panel closes.
    var lightNote: String? {
        switch light?.step {
        case .refused: String(localized: "L'imprimante a refusé la commande.")
        case .silent: String(localized: "La lumière ne répond pas.")
        case .idle, .waiting, nil: nil
        }
    }

    /// A spool to save or to point out. A discreet sign, never an alert.
    var spoolSign: String? {
        guard hasLiveData else { return nil }
        if asksForALink { return String(localized: "bobine non enregistrée") }
        return switch spool {
        case .unsaved(isLater: false): String(localized: "bobine non enregistrée")
        case .several: String(localized: "laquelle est en place ?")
        case .unsaved, .one, .unknown: nil
        }
    }

    // MARK: Which page, which height

    /// The Print page. Otherwise it is the home screen.
    var isPrint: Bool {
        guard printerName != nil, hasLiveData else { return false }
        switch report.phase {
        case .preparing, .printing, .paused: return true
        case .finished, .failed, .cancelled: return !isOver
        case .idle, .unknown: return false
        }
    }

    var height: CGFloat { isPrint ? Theme.printHeight : Theme.homeHeight }

    // MARK: Header

    /// The name of the printer, on both pages. The one of the part is laid on the preview (`PieceName`).
    var title: String { printerName ?? "Black Bambu" }

    /// The grey gradient at the top: on the home screen, as long as the light is on.
    var hasGlow: Bool { !isPrint && !dimmed }
    /// The grid of the home screen: only behind the drawing of the printer, not around the video.
    var hasGrid: Bool { printerName != nil && machine != nil && video == nil }
    var glowFloor: CGFloat { message.button == nil ? 262 : 312 }

    enum Signal { case off, syncing, bars(WiFiLevel) }

    var signal: Signal? {
        guard printerName != nil else { return nil }
        switch status {
        case .syncing: return .syncing
        case .online: return .bars(report.wifiLevel ?? .strong)
        default: return .off
        }
    }

    // MARK: Print

    struct Banner: Equatable {
        var icon: Icon
        var isFailure = false
        var title: String
        /// Two lines at most.
        var text: String
    }

    var banner: Banner? {
        guard isPrint else { return nil }
        switch report.phase {
        case .paused(let incident): return Texts.pause(incident)
        case .failed(let incident): return Texts.failure(incident)
        default: return nil
        }
    }

    enum Tone { case plain, good, waiting, bad, off }

    struct Step: Equatable {
        var text: String
        var tone: Tone = .plain
        /// The current preparation stage, when the printer gives it.
        var detail: String?
    }

    var step: Step {
        switch report.phase {
        case .preparing(let step): return Step(text: String(localized: "Préparation"), detail: step.map(Texts.preparation))
        case .paused: return Step(text: String(localized: "En pause"), tone: .waiting)
        case .finished: return Step(text: String(localized: "Terminée"), tone: .good)
        case .failed: return Step(text: String(localized: "Échec"), tone: .bad)
        case .cancelled: return Step(text: String(localized: "Annulée"), tone: .off)
        default: return Step(text: String(localized: "Impression en cours"))
        }
    }

    var percentText: String { report.percent.map(String.init) ?? "-" }
    var progress: Double { Double(report.percent ?? 0) / 100 }
    var startText: String { report.jobStart.map(Texts.time) ?? "-" }

    /// The three lines under the progress bar.
    var rows: [(label: String, value: String)] {
        let layer = (String(localized: "Couche"), Texts.layer(report))
        if report.phase == .finished {
            return [(String(localized: "Terminée à"), finishedAt.map(Texts.time) ?? "-"),
                    (String(localized: "Durée"), duration.map { Texts.duration(minutes: Int(($0 / 60).rounded())) } ?? "-"), layer]
        }
        return [(String(localized: "Reste"), Texts.remaining(report) ?? "-"),
                (String(localized: "Fin à"), estimatedEnd.map(Texts.time) ?? "-"), layer]
    }

    // MARK: Home

    enum Repair { case add, changeCode, editAddress, trustCertificate }

    struct Message: Equatable {
        var title: String
        var text: String
        var status: String?
        /// When there is something to do, a green button replaces the two bottom cards.
        var button: String?
        var repair: Repair?
    }

    var message: Message {
        guard printerName != nil else {
            // Non-breaking hyphen in the French text: "connecte-la" is not cut.
            return Message(title: String(localized: "Aucune imprimante"), text: String(localized: "Allume-la et connecte\u{2011}la au même réseau que ce Mac."),
                           button: String(localized: "Ajouter une imprimante"), repair: .add)
        }
        let link = switch camera {
        case .connecting: String(localized: "Connexion à la caméra...")
        case .silent: String(localized: "La caméra ne répond pas.")
        default: status == .syncing ? String(localized: "Synchronisation...") : String(localized: "Connectée")
        }
        let connected = lightNote ?? link
        switch status {
        case .stopped, .unreachable:
            return Message(title: String(localized: "Injoignable"), text: String(localized: "Vérifie qu'elle est allumée et sur le réseau de ce Mac."),
                           status: String(localized: "Nouvel essai automatique"))
        case .silent:
            return Message(title: String(localized: "Sans réponse"), text: String(localized: "Connectée, mais elle n'envoie rien. Vérifie son numéro de série."),
                           button: String(localized: "Modifier son adresse"), repair: .editAddress)
        case .accessDenied:
            return Message(title: String(localized: "Code d'accès refusé"), text: String(localized: "Relis-le sur l'écran de l'imprimante."),
                           button: String(localized: "Saisir le nouveau code"), repair: .changeCode)
        case .serialMismatch:
            return Message(title: String(localized: "Autre imprimante"), text: String(localized: "À cette adresse, le numéro de série est différent."),
                           button: String(localized: "Modifier son adresse"), repair: .editAddress)
        case .certificateChanged:
            return Message(title: String(localized: "Certificat changé"), text: String(localized: "Normal si tu viens de la réinitialiser. Sinon, ne continue pas."),
                           button: String(localized: "Faire confiance"), repair: .trustCertificate)
        case .syncing where !hasLiveData:
            return Message(title: String(localized: "Connexion"), text: String(localized: "Black Bambu demande son état à l'imprimante."), status: connected)
        case .syncing, .online:
            if report.phase == .unknown {
                return Message(title: String(localized: "En attente"), text: String(localized: "L'imprimante n'a pas encore donné son état."), status: connected)
            }
            return Message(title: String(localized: "Prête"), text: String(localized: "Rien en cours."), status: connected)
        }
    }

    // MARK: Filament

    var units: [AMSUnit] { hasLiveData ? report.amsUnits ?? [] : [] }
    /// Those of a machine with tool holders are not drawn one by one: without an AMS, the working one is shown alone.
    var externalSpools: [ExternalSpool] {
        guard hasLiveData else { return [] }
        return report.externalSpools.filter { !$0.isOnToolHolder || (units.isEmpty && $0.isInUse == true) }
    }

    /// The AMS the home screen sums up: the one in use, otherwise the first.
    var shownUnit: AMSUnit? { hasLiveData ? lastShownUnit : nil }

    private var lastShownUnit: AMSUnit? {
        let units = (report.amsUnits ?? []).filter { !$0.slots.isEmpty }
        return units.first { $0.slots.contains { $0.isInUse == true } } ?? units.first
    }

    /// The AMS units drawn with the machine. Out of reach, they stay, switched off like it. During a print, only the one that takes part in it.
    var drawnModules: DrawnModules {
        guard let machine else { return DrawnModules() }
        var drawn = DrawnModules(units: report.amsUnits ?? [], shown: lastShownUnit, on: machine, in: .shared)
        if isPrint { drawn.modules = [] }
        return drawn
    }

    /// Nil: the machine alone, from its usual angle.
    var drawnView: MachineView? { machine.flatMap { drawnModules.view(of: $0, in: .shared) } }

    /// The A1 mini leaves room at the top right, except when an AMS stands next to it.
    var isDrawnSmall: Bool { machine == .a1mini && drawnView == nil }

    /// What feeds the nozzle, only if it is certain: said by the printer, or the only possible spool during a job.
    var activeSource: Filament.Source? {
        for unit in units { for slot in unit.slots where slot.isInUse == true { return .ams(unit: unit.id, slot: slot.id) } }
        if hasLiveData, report.externalSpools.contains(where: { $0.isInUse == true }) { return .external }
        return hasLiveData && report.phase.isWorking ? report.source : nil
    }

    /// Drawn or not.
    var activeExternalSpool: ExternalSpool? { hasLiveData ? report.externalSpools.first { $0.isInUse == true } : nil }

    /// The side of the active external spool, on a machine that has two.
    var activeExternalSide: ExternalSpool.Side? {
        guard activeSource == .external else { return nil }
        return activeExternalSpool?.side ?? .right
    }

    // MARK: Rack and tool holders

    /// The six toolheads of an H2C. Empty if its rack is not described.
    var rack: [RackPlace] { hasLiveData && machine == .h2c ? report.rack : [] }

    /// The tool holders of an H3C or a P3C. Empty as long as the printer has not described them.
    var tools: [ToolHolder] { hasLiveData ? report.toolHolders : [] }
    /// The one the machine has taken. Nil: none, or we do not know which.
    var takenTool: ToolHolder? { tools.first { $0.isTaken == true } }
    /// The working spool is the external one of a tool holder: it is in no module.
    var isToolSpoolActive: Bool { activeSource == .external && activeExternalSpool?.isOnToolHolder == true }

    /// The short name of what feeds a toolhead: "1", "B2", "Ext L". The external spool of a tool holder has its own, "2-Ext".
    func shortName(of source: Filament.Source, _ side: NozzleSide? = nil) -> String {
        if source == .external, let spool = activeExternalSpool, spool.isOnToolHolder { return shortName(of: spool.place) }
        return SlotName.short(source, of: side, in: units)
    }

    // MARK: Two nozzles

    var hasTwoNozzles: Bool { machine?.hasTwoNozzles == true || report.nozzles.count == 2 }

    /// Left then right. Empty on a machine with one nozzle; without a value as long as the printer has said nothing.
    var nozzles: [NozzleFeed] {
        guard hasTwoNozzles else { return [] }
        return hasLiveData && report.nozzles.count == 2 ? report.nozzles : [NozzleSide.left, .right].map { NozzleFeed(side: $0, source: nil, spool: Spool()) }
    }

    enum NozzleRole { case plain, working, resting }

    /// During a print, the working one stands out and the other fades. At rest, or if the printer does not say which: alike.
    func role(_ nozzle: NozzleFeed) -> NozzleRole {
        guard report.phase.isWorking, nozzles.contains(where: \.isWorking) else { return .plain }
        return nozzle.isWorking ? .working : .resting
    }

    /// A spool whose filament is in the toolhead.
    struct Loaded: Equatable {
        /// Nil: the machine has only one nozzle.
        var side: NozzleSide?
        var source: Filament.Source
        var spool: Spool
        /// The working one, or the one of the last nozzle used.
        var isActive: Bool
    }

    var loaded: [Loaded] {
        guard !hasTwoNozzles else {
            return nozzles.compactMap { nozzle in nozzle.source.map { Loaded(side: nozzle.side, source: $0, spool: nozzle.spool, isActive: nozzle.isWorking) } }
        }
        return activeSource.map { [Loaded(source: $0, spool: spool(at: $0), isActive: true)] } ?? []
    }

    /// What a slot holds, or the active spool holder.
    func spool(at source: Filament.Source) -> Spool {
        switch source {
        case .external: (activeExternalSpool ?? externalSpools.first { $0.side == activeExternalSide })?.spool ?? Spool()
        case .ams(let unit, let slot): units.first { $0.id == unit }?.slots.first { $0.id == slot }?.spool ?? Spool()
        }
    }

    /// The spools of the Filament page, four at most at a time. On a machine with one nozzle, the external spool has its own place.
    var spoolGroups: [SpoolGroup] { SpoolGroup.all(units, hasExternal: hasTwoNozzles && !externalSpools.isEmpty) }

    /// A nozzle of the Filament column: where its filament comes from, and which one.
    struct Feed: Equatable {
        var label: String?
        var spool: Spool
        var isEmpty = false
        /// On a machine with two nozzles, the working one.
        var isOutlined = false
    }

    var feeds: [Feed] {
        let runout = report.phase == .paused(.filamentRunout)
        guard !hasTwoNozzles else {
            return nozzles.map { nozzle in
                Feed(label: nozzle.source.map { SlotName.short($0, in: units) }, spool: nozzle.spool, isEmpty: runout && nozzle.isWorking, isOutlined: nozzle.isWorking)
            }
        }
        guard hasLiveData else { return [Feed(label: nil, spool: Spool())] }
        let filament = report.filament
        return [Feed(label: report.source.map { shortName(of: $0) },
                     spool: Spool(material: filament?.material, colorHex: filament?.colorHex, isTransparent: filament?.isTransparent ?? false),
                     isEmpty: runout || isSourceEmpty)]
    }

    /// What is missing, rounded. An empty spool replaces it: there is nothing left to foresee.
    var shortage: Int? {
        guard hasLiveData, report.phase.isWorking, report.phase != .paused(.filamentRunout) else { return nil }
        return (missingGrams ?? shortPlace?.use?.missing).map(Grams.missing)
    }

    /// With several places, the one that will not be enough: the working one, otherwise the one that lacks the most.
    var shortPlace: PlaceState? {
        let short = places.filter { $0.use?.missing != nil }
        return short.first { $0.place == report.feeding } ?? short.max { $0.use!.missing! < $1.use!.missing! }
    }

    /// Its label, to put before "missing". Nil: the machine has only one spool.
    var shortTag: PlaceTag? { shortPlace.map { PlaceTag($0, in: self) } }
    /// The same on the Print page. Nil too if it is the spool the column already shows.
    var otherShortTag: PlaceTag? { shortPlace?.place == report.feeding && !hasTwoNozzles ? nil : shortTag }

    /// What the spool of a place lacks, rounded, as long as it can still be foreseen.
    func shortage(at place: PlaceState) -> Int? { shortage == nil ? nil : place.use?.missing.map(Grams.missing) }

    /// Without an AMS, a machine with tool holders that does not describe them shows in large the spool of the working one: that is the place the Filament page speaks of.
    var bigPlace: SpoolPlace? { report.hasSeveralPlaces && spoolGroups.isEmpty && tools.isEmpty ? externalSpools.first?.place : nil }

    // MARK: A place

    func state(of place: SpoolPlace) -> PlaceState? { places.first { $0.place == place } }

    private func side(of place: SpoolPlace) -> ExternalSpool.Side? { report.externalSpools.first { $0.place == place }?.side }

    /// "1", "B2", "HT-A", "Ext", "Ext L". A tool holder has the name the printer gives it, "2-Ext".
    func shortName(of place: SpoolPlace) -> String {
        switch side(of: place) {
        case nil: SlotName.short(.ams(unit: place.unit, slot: place.slot), in: report.amsUnits ?? [])
        case .tool(let number): "\(number)-Ext"
        case .left: SlotName.external(.left)
        case .right: SlotName.external(hasTwoNozzles ? .right : nil)
        }
    }

    /// "Slot A3", "AMS HT-A", "External spool", "Ext L".
    func longName(of place: SpoolPlace) -> String {
        let name = shortName(of: place)
        guard side(of: place) == nil else { return isOnlyExternal(place) ? String(localized: "Bobine externe") : name }
        return SlotNames.isHT(place.unit) ? "AMS " + name : String(localized: "Emplacement \(name)")
    }

    /// The same thing after a comma: "slot A3", "external spool".
    func plainName(of place: SpoolPlace) -> String {
        if isOnlyExternal(place) { return String(localized: "bobine externe") }
        return side(of: place) == nil && !SlotNames.isHT(place.unit) ? String(localized: "emplacement \(shortName(of: place))") : longName(of: place)
    }

    /// The module it is in, "AMS 2 Pro". A spool holder does not see its spool: its setting comes from the screen.
    func moduleName(of place: SpoolPlace) -> String {
        side(of: place) == nil ? SlotName.kind(report.amsUnits?.first { $0.id == place.unit }?.kind) : String(localized: "Réglé sur l'écran de l'imprimante")
    }

    private func isOnlyExternal(_ place: SpoolPlace) -> Bool { side(of: place) == .right && !hasTwoNozzles }

    private var isSourceEmpty: Bool {
        guard case .ams(let unit, let slot) = report.source else { return false }
        return units.first { $0.id == unit }?.slots.first { $0.id == slot }?.isEmpty == true
    }

    // MARK: Menu bar

    var menuBarLeaf: MenuBarLeaf { MenuBarLeaf(phase: report.phase, percent: report.percent, isPrint: isPrint) }

    /// "42%" during a job, nothing at rest.
    var menuBarText: String? {
        guard hasLiveData, report.phase.isWorking, let percent = report.percent else { return nil }
        return Texts.percent(percent)
    }

    /// What VoiceOver reads on the menu bar icon.
    var spokenStatus: String { isPrint ? Texts.list(step.text, menuBarText) : message.title }
}

/// The name of a slot, the one the printer writes. With a single AMS, its number is enough; with several, its letter comes first.
enum SlotName {
    /// For the label: "1", "B2", "HT-A", "Ext".
    /// - Parameter side: to say which of the two external spools, "Ext L".
    static func short(_ source: Filament.Source, of side: NozzleSide? = nil, in units: [AMSUnit]) -> String {
        switch source {
        case .external: external(side)
        case .ams(let id, let slot): SlotNames.slot(slot, of: id, in: units)
        }
    }

    static func external(_ side: NozzleSide?) -> String {
        switch side {
        case .left: String(localized: "Ext G")
        case .right: String(localized: "Ext D")
        case nil: String(localized: "Ext")
        }
    }

    static func kind(_ kind: AMSUnit.Kind?) -> String {
        switch kind {
        case .lite: return "AMS lite"
        case .pro2: return "AMS 2 Pro"
        case .ht: return "AMS HT"
        case .rack3H: return "AMS 3H"
        case .rack3P: return "AMS 3P"
        case .ams, nil: return "AMS"
        }
    }
}
