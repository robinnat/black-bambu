import BambuLAN
import BlackBambuCore
import Foundation
import Observation
import os

@MainActor
@Observable
final class AppModel {
    /// The secondary pages, on top of each other. None: the main page.
    enum Page: Hashable {
        case filament, history, summary, settings, add
        /// The licence, in the app sold on the website only.
        case license
        /// "My spools", and the question when the app does not know which one is in place, or got it wrong.
        /// Everywhere here, `at` says which AMS slot or which spool holder we speak of. Nil: the machine has only one spool.
        case spools, spoolQuestion(SpoolQuestion, at: SpoolPlace? = nil)
        /// The spool linked to a place.
        case place(SpoolPlace)
        /// What happened to a spool: its prints and what the person wrote.
        case spoolHistory(UUID)
        /// A spool to save (nil) or to correct, and an empty one put back in place: it needs its weight.
        case spool(UUID?, at: SpoolPlace? = nil), emptySpool(UUID, at: SpoolPlace? = nil)
        /// The finished prints this spool may have made, to withdraw afterwards.
        case uncounted(UUID)
        /// A saved printer, by its serial number.
        case printer(String)
        /// Address and serial number, for a new printer (nil) or a saved one.
        case address(String?)
        case code(String)
    }

    private(set) var pages: [Page] = []
    /// A secondary page keeps the height of the page it comes from.
    private var keptHeight: CGFloat?
    /// The printer chosen on the Add page, not saved yet.
    var draft: SavedPrinter?
    /// A new serial number typed for a saved printer: it needs its code before it replaces the old one.
    private(set) var replacing: String?
    var isPanelOpen = false {
        didSet {
            if isPanelOpen {
                noteFailureSeen()
            } else {
                camera.stop()
                link?.settleLight()   // what the light did not do must not be read at the next opening
            }
            offerCamera()
            updateDiscovery()
        }
    }
    private(set) var printers: [SavedPrinter] = []
    private(set) var selectedID: String?
    private(set) var link: PrinterLink?
    let discovery = PrinterDiscovery()
    let camera = CameraFeed()
    let notifier: Notifier
    /// The prints seen by the app, kept on this Mac.
    let history: JobHistory
    /// The file image of each of them.
    let images: PlateImages
    /// The spools typed by the person, and the count of what is left on them.
    let spools: SpoolStore
    @ObservationIgnored private var decoded: [UUID: (color: PieceColor?, image: FileImage)] = [:]

    /// The page of a finished print, and the timer that replaces it with the home screen.
    private var ended = EndedPage()
    /// What a place announced when its question opened.
    private var askedKind: (place: SpoolPlace, kind: SpoolKind)?
    @ObservationIgnored private var spoolTimer: Task<Void, Never>?
    @ObservationIgnored private var homeTimer: (date: Date, task: Task<Void, Never>)?

    /// Nil: this version does not know about updates, and the app does not mention them.
    var updates: Updates?

    /// Nil: this version asks for no licence key. To set before the first connection.
    var licensing: Licensing? { didSet { licensing?.onChange = { [weak self] in self?.licenseChanged() } } }
    /// The app sold on the website, without its licence: it talks to no printer, sends no alert and only shows the key screen.
    var isLocked: Bool { licensing.map { $0.state != .active } ?? false }
    /// The key screen, or what it says just after the activation.
    var showsLicense: Bool { isLocked || licensing?.isWelcoming == true }

    /// Example data, in DEBUG only.
    var demo: PanelState?

    /// Which page, which progress: never a name, an address or a serial number.
    @ObservationIgnored private let log = Logger(subsystem: AppIdentity.identifier, category: "panel")
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let folder: URL?
    private var settings: SavedSettings { SavedSettings(defaults) }

    /// Inside the sandbox of this identifier.
    nonisolated static let supportFolder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        .appendingPathComponent(SavedNames.folder, isDirectory: true)

    init(defaults: UserDefaults = .standard, folder: URL? = AppModel.supportFolder, alerts: any AlertOutlet = NotificationCenterOutlet(),
         fetch: @escaping PlateImages.Fetch = { try await $0.plate($1) }) {
        (self.defaults, self.folder) = (defaults, folder)
        notifier = Notifier(defaults: defaults, outlet: alerts)
        history = JobHistory(directory: folder)
        images = PlateImages(directory: folder, history: history, fetch: fetch)
        spools = SpoolStore(directory: folder, history: history)
        spools.kiloPrice = settings.kiloPrice
        printers = settings.printers
        selectedID = settings.selected ?? printers.first?.id
        discovery.onFound = { [weak self] in self?.heard($0) }
    }

    var selected: SavedPrinter? { printers.first { $0.id == selectedID } }

    var panelState: PanelState {
        if let demo { return demo }
        guard !isLocked, let printer = selected else { return .empty }
        let report = link?.report ?? PrinterReport()
        let current = history.current(serial: printer.serial, report: report), last = pastJobs.first
        let isWorking = report.phase.isWorking, places = spools.places(serial: printer.serial, report: report)
        var state = PanelState(
            printerName: printer.name, machine: printer.model.machine,
            status: link?.status ?? .accessDenied, report: report,
            estimatedEnd: link?.estimatedEnd(), finishedAt: link?.finishedAt, duration: link?.jobDuration,
            preview: current.flatMap(image), plateName: current?.plateName, lastJob: last, lastImage: last.flatMap(image),
            isOver: ended.isOver, camera: camera.state, light: link?.light,
            jobGrams: isWorking ? current?.plannedGrams : nil,
            missingGrams: isWorking && places.isEmpty ? spools.missing(serial: printer.serial) : nil,
            places: places, asksForALink: spools.asksForALink(serial: printer.serial, report: report),
            isFileMissing: isWorking && current?.isFileMissing == true, isPreparationMissing: printer.model.isPreparationMissing
        )
        // Nil almost always: the only spool of the machine.
        let place = state.bigPlace
        (state.spool, state.isSpoolBack) = (spools.inPlace(serial: printer.serial, report: report, at: place), spools.isBack(serial: printer.serial, report: report, at: place))
        state.identicalSpools = spools.choices(serial: printer.serial, report: report, at: place).count
        state.hasSameMaterial = !spools.sameMaterial(serial: printer.serial, report: report, at: place).isEmpty
        return state
    }

    /// The file image of a print, in the printed colour. Nil if the app could not read it. The original stays as it is on the disk.
    func image(_ job: JobRecord) -> FileImage? {
        let color = PieceColor(job)
        if let known = decoded[job.id], known.color == color { return known.image }
        guard let file = images.data(for: job.id).flatMap(FileImage.init(png:)) else { return nil }
        let image = color.map(file.painted) ?? file
        if decoded.count > 60 { decoded = [:] }
        decoded[job.id] = (color, image)
        return image
    }

    /// The past prints of the printer on screen.
    var pastJobs: [JobRecord] { selected.map { history.past(serial: $0.serial) } ?? [] }

    var panelHeight: CGFloat { keptHeight ?? (showsLicense ? Theme.homeHeight : panelState.height) }

    // MARK: Pages

    func open(_ page: Page) {
        guard !isLocked else { return }
        noteSpoolSeen()
        if pages.isEmpty { keptHeight = panelState.height }
        if let place = page.askedPlace, !pages.contains(where: { $0.askedPlace == place }) { askedKind = spools.announced(serial: selectedID ?? "", at: place).map { (place, $0) } }
        if page == .add { draft = nil }
        pages.append(page)
        if camera.isRunning { camera.stop() }   // the video is no longer on screen
        updateDiscovery()
    }

    func back() {
        noteSpoolSeen()
        guard let page = pages.popLast() else { return }
        if page == .add { draft = nil }
        if case .code = page, replacing != nil { (replacing, draft) = (nil, nil) }
        dropOldSpoolPages()
        if pages.isEmpty {
            keptHeight = nil
            noteFailureSeen()
        }
        updateDiscovery()
    }

    func backToMain() {
        noteSpoolSeen()
        pages = []
        keptHeight = nil
        draft = nil
        replacing = nil
        updateDiscovery()
    }

    /// When the panel closes. What is being typed waits: one often has to go and read the code on the printer.
    func panelClosed() {
        noteFailureSeen()   // arrived while the panel was open
        isPanelOpen = false
        licensing?.welcomed()
        defer { refreshEndedPage() }
        switch pages.last {
        case .address, .code, .spool, .emptySpool, .uncounted: break   // or weigh the spool
        case .add where draft != nil: break
        default: backToMain()
        }
    }

    func printer(_ serial: String) -> SavedPrinter? { printers.first { $0.serial == serial } }

    // MARK: Spools

    /// For a spool without a price, from the next end of a print. Nil: nothing typed.
    var kiloPrice: Double? {
        get { spools.kiloPrice }
        set {
            spools.kiloPrice = newValue
            settings.kiloPrice = newValue
        }
    }

    /// In the order of the "My spools" page.
    var spoolLibrary: [FilamentSpool] { selected.map { spools.library(serial: $0.serial, report: link?.report ?? PrinterReport()) } ?? [] }
    /// The material and the colour the printer announces. An AMS slot can become empty while its spool is being weighed: the page keeps what it said.
    func announcedSpool(at place: SpoolPlace? = nil) -> SpoolKind? {
        selected.flatMap { spools.announced(serial: $0.serial, at: place) } ?? (askedKind?.place == place ? askedKind?.kind : nil)
    }

    /// True if the spool of this page is really there, and if its announcement no longer moves.
    func canSave(at place: SpoolPlace?) -> Bool {
        guard let place else { return panelState.spool != .unknown }
        return panelState.state(of: place).map { $0.link != .unknown } ?? false
    }

    /// The possible answers to a question: the identical spools, without the one in place, and the others of the same material.
    func answers(to question: SpoolQuestion, at place: SpoolPlace? = nil) -> (identical: [FilamentSpool], sameMaterial: [FilamentSpool]) {
        guard let printer = selected, let report = link?.report else { return ([], []) }
        let current = (place.map { panelState.state(of: $0)?.link } ?? panelState.spool)?.spool?.id
        return (question == .oneOfMine ? [] : spools.choices(serial: printer.serial, report: report, at: place).filter { $0.id != current },
                question == .identical ? [] : spools.sameMaterial(serial: printer.serial, report: report, at: place))
    }

    /// "slot 1": this spool is already linked to another place of the printer.
    func elsewhere(_ spool: FilamentSpool, than place: SpoolPlace?) -> String? {
        guard let place, let printer = selected, let other = spools.place(of: spool.id, serial: printer.serial), other != place else { return nil }
        return panelState.plainName(of: other)
    }

    func onFilament(_ action: FilamentScreen.Action) {
        // Without an AMS, a machine with tool holders shows the spool of one of its places in large.
        let place = panelState.bigPlace
        switch action {
        case .save: open(.spool(nil, at: place))
        case .later: changeSpool { spools.later(serial: $0, report: $1, at: place) }
        case .ask(let question): ask(question, at: place)
        case .edit(let id): open(.spool(id))
        case .library: open(.spools)
        case .place(let place): openPlace(place)
        }
    }

    func ask(_ question: SpoolQuestion, at place: SpoolPlace?) {
        let answers = answers(to: question, at: place)
        // Nothing else to offer: it can only be a new one.
        open(answers.identical.isEmpty && answers.sameMaterial.isEmpty ? .spool(nil, at: place) : .spoolQuestion(question, at: place))
    }

    /// A click on a tile, or on a place of "My spools": its page, or the question.
    func openPlace(_ place: PlaceState) {
        switch place.link {
        case .one: open(.place(place.place))
        case .several: ask(.identical, at: place.place)
        case .unsaved: ask(.notThisOne, at: place.place)
        case .unknown: break
        }
    }

    /// - Parameter id: nil for a new spool.
    func saveSpool(_ id: UUID?, _ entry: SpoolEntry, at place: SpoolPlace? = nil) {
        var isSaved = true
        changeSpool { serial, report in
            isSaved = if let id { spools.edit(id, entry, serial: serial, report: report) } else { spools.add(entry, serial: serial, report: report, at: place) != nil }
        }
        if isSaved { closeSpool() }
    }

    /// An empty spool waits for its weight: as long as it is not saved, nothing changes.
    func pickSpool(_ spool: FilamentSpool, at place: SpoolPlace? = nil) {
        guard !spool.isEmpty else { return open(.emptySpool(spool.id, at: place)) }
        changeSpool { spools.choose(spool.id, serial: $0, report: $1, at: place) }
        closeSpool()
    }

    func refillSpool(_ id: UUID, _ entry: SpoolEntry, at place: SpoolPlace? = nil) {
        changeSpool { spools.choose(id, entry, serial: $0, report: $1, at: place) }
        closeSpool()
    }

    /// One of its prints comes from a printer whose weights leave out the preparation.
    func isPreparationMissing(_ spool: FilamentSpool) -> Bool {
        let printers = printers.filter(\.model.isPreparationMissing)
        return spools.events(spool.id).contains { event in
            guard case .print(let job, _) = event.what else { return false }
            return job.isPreparationMissing || printers.contains { job.isFrom(serial: $0.serial) }
        }
    }

    /// What a spool can still pay for. Empty, it has nothing left to give.
    func uncounted(_ spool: FilamentSpool) -> [UncountedPrint] { spool.isEmpty ? [] : spools.uncounted(spool.id) }

    /// This spool made these prints. Back to the page we come from, which shows its new weight.
    func attachPrints(_ jobs: Set<UUID>, to id: UUID) {
        var isSaved = false
        changeSpool { _, _ in isSaved = spools.attach(jobs, to: id) }
        if isSaved, pages.last == .uncounted(id) { back() }
    }

    func removeSpool(_ id: UUID) {
        changeSpool { _, _ in spools.remove(id) }
        closeSpool()
        if pages.last == .spoolHistory(id) { back() }   // it has nothing left to show
    }

    private func changeSpool(_ body: (String, PrinterReport) -> Void) {
        guard let printer = selected, let report = link?.report else { return }
        body(printer.serial, report)
        // The person reads the new count on the Filament page: no alert on top of it.
        _ = spools.takeShortage(serial: printer.serial, isKnown: true)
        if spools.missing(serial: printer.serial) == nil { notifier.filamentIsEnough() }
    }

    /// Back to the page the person came from: Filament, or the history of this spool.
    private func closeSpool() {
        while let page = pages.last {
            switch page {
            case .spool, .emptySpool, .spoolQuestion: back()
            default: return
            }
        }
    }

    /// The filament changed: what spoke of the old one no longer makes sense.
    /// - Parameter isChange: the only spool of the machine has just changed.
    private func dropOldSpoolPages(isChange: Bool = false) {
        guard demo == nil, let printer = selected else { return }
        let first = pages.firstIndex { page in
            guard page.isSpoolQuestion else { return false }
            guard let place = page.askedPlace else { return isChange }
            // Emptied, it can come back: the spool may be on a scale.
            return spools.announced(serial: printer.serial, at: place).map { $0 != askedKind?.kind } ?? false
        }
        if let first { pages.removeSubrange(first...) }
        while let page = pages.last, isOver(page) { pages.removeLast() }
        if !pages.contains(where: { $0.askedPlace != nil }) { askedKind = nil }
    }

    /// A page that has nothing left to show: its spool is no longer linked, or there is none left in this place. What is being typed, however, waits.
    private func isOver(_ page: Page) -> Bool {
        switch page {
        case .place(let place): panelState.state(of: place)?.link.spool == nil
        case .spoolQuestion(_, let place?): panelState.state(of: place) == nil
        default: false
        }
    }

    /// What the page we leave has shown: "Taken back from your library", and the places to link.
    private func noteSpoolSeen() {
        guard demo == nil, let printer = selected else { return }
        switch pages.last {
        case .filament:
            spools.backSeen(serial: printer.serial, at: panelState.bigPlace)
            if let report = link?.report { spools.linksSeen(serial: printer.serial, report: report) }
        case .place(let place): spools.backSeen(serial: printer.serial, at: place)
        default: break
        }
    }

    /// With each report, and once more when a new announcement had the time to settle: at rest, the printer is silent.
    private func countFilament(_ serial: String, _ report: PrinterReport) {
        dropOldSpoolPages(isChange: spools.update(serial: serial, report: report))
        let state = panelState
        if let missing = state.shortage, spools.takeShortage(serial: serial) != nil {
            notifier.filamentMissing(missing, place: state.shortPlace.map { state.longName(of: $0.place) }, jobName: report.jobName)
        }
        spoolTimer?.cancel()
        spoolTimer = spools.settlesAt(serial: serial).map { date in
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow) + 0.5))
                guard !Task.isCancelled, let self, selected?.serial == serial, let report = link?.report else { return }
                countFilament(serial, report)
            }
        }
    }

    // MARK: End of a print

    /// With each report, when the panel closes, just before it opens, and when the delay is over.
    /// - Parameter wasPrint: what the main page showed just before, if the state has just changed.
    func refreshEndedPage(wasPrint: Bool? = nil) {
        guard demo == nil else { return }
        let date = link?.homeAt, now = Date()
        var page = ended
        page.update(homeAt: date, isOnScreen: isPanelOpen && (wasPrint ?? panelState.isPrint), now: now)
        if page != ended {
            ended = page
            log.notice("print finished: \(page.isOver ? "home" : "Print page", privacy: .public)")
        }
        guard homeTimer?.date != date else { return }
        homeTimer?.task.cancel()
        homeTimer = nil
        guard let date, date > now else { return }
        homeTimer = (date, Task { [weak self] in
            try? await Task.sleep(for: .seconds(date.timeIntervalSince(now) + 0.5))
            if !Task.isCancelled { self?.refreshEndedPage() }
        })
    }

    /// A failure is seen when its page is really on screen, not hidden by another one.
    private func noteFailureSeen() {
        guard demo == nil, isPanelOpen, pages.isEmpty, panelState.isPrint else { return }
        link?.failureSeen()
        refreshEndedPage()
    }

    // MARK: Connection

    /// Activated, withdrawn, or read at last in a keychain that was locked.
    private func licenseChanged() {
        log.notice("license: \(self.isLocked ? "none" : "active", privacy: .public)")
        backToMain()
        connect()
    }

    func connect() {
        link?.stop()
        link = nil
        camera.offer(nil)
        defer { refreshEndedPage(wasPrint: false) }
        if demo == nil { notifier.follow(isLocked ? nil : selected?.serial) }
        guard demo == nil, !isLocked, let printer = selected, let code = AccessCodeStore.read(serial: printer.serial) else { return updateDiscovery() }
        // The time of the last request is kept: at least 5 minutes between two, even after a restart.
        let link = PrinterLink(host: printer.host, serial: printer.serial, accessCode: code, model: printer.model, pins: settings.pins,
                               defaults: defaults, cacheDirectory: folder)
        link.onChange = { [weak self] old, new in
            guard let self else { return }
            notifier.phaseChanged(from: old, to: new)
            notifier.pauseChanged(from: old, to: new, isLive: self.link?.isFollowing ?? false)
            history.update(serial: printer.serial, report: new, observedEnd: self.link?.finishedAt)
            images.update(serial: printer.serial, report: new, files: self.link?.files)
            countFilament(printer.serial, new)
            if old.phase.isWorking, !new.phase.isWorking { notifier.filamentIsEnough() }
            if new.phase.isWorking, (old.phase.isWorking, old.percent == nil) != (true, new.percent == nil) {
                log.notice("job running, progress: \(new.percent.map(String.init) ?? "-", privacy: .public)")
            }
            // To check the thresholds on a real print: a colour that changes while it prints would show here.
            for (name, was, now) in [("nozzle", old.nozzle, new.nozzle), ("bed", old.bed, new.bed)] where was.trend != now.trend {
                log.notice("\(name, privacy: .public): \(now.trend.rawValue, privacy: .public) at \(Texts.temperature(now).current, privacy: .public) \(Texts.temperature(now).rest, privacy: .public)")
            }
            var before = panelState
            before.report = old
            refreshEndedPage(wasPrint: before.isPrint)
        }
        link.onStatus = { [weak self] _ in
            self?.offerCamera()
            self?.updateDiscovery()
            self?.refreshEndedPage()
        }
        self.link = link
        link.start()
    }

    /// The only command the app sends, and only here, on a click.
    func switchLight() { link?.switchLight() }

    func shutdown() {
        camera.stop()
        link?.stop()
    }

    /// When the panel opens, and when the connection comes back or is lost. Panel closed, nothing is asked from the camera.
    private func offerCamera() {
        guard demo == nil, selected?.model.hasJPEGCamera == true, let found = link?.camera else { return camera.offer(nil) }
        if isPanelOpen { camera.offer(found) }
    }

    /// We listen to the announcements on the Add screen, and as long as the chosen printer does not answer:
    /// that is how it is found again when it is switched on or changes address.
    private func updateDiscovery() {
        var needed = false
        if isPanelOpen, pages.last == .add { needed = true }
        if let status = link?.status, status == .unreachable || status == .silent { needed = true }
        if needed, demo == nil, !isLocked { discovery.start() } else { discovery.stop() }
    }

    private func heard(_ found: PrinterDiscovery.Found) {
        guard let i = printers.firstIndex(where: { $0.serial == found.serial }) else { return }
        var p = printers[i]
        p.model = found.model
        if p.serial == selectedID, let link, link.status != .online {
            link.printerAnnounced(at: found.host)
            p.host = link.host
        }
        if p != printers[i] { printers[i] = p; save() }
    }

    // MARK: Printers

    /// Saves the printer, puts the code in the keychain and connects.
    func add(_ printer: SavedPrinter, accessCode: String) throws {
        try AccessCodeStore.save(accessCode, serial: printer.serial)
        if let old = replacing, old != printer.serial, let old = self.printer(old) { remove(old, reconnect: false) }
        if let i = printers.firstIndex(where: { $0.serial == printer.serial }) { printers[i] = printer } else { printers.append(printer) }
        selectedID = printer.serial
        save()
        backToMain()
        connect()
        notifier.askPermissionIfNeeded()
    }

    /// A printer chosen or typed on the Add pages.
    func choose(_ printer: SavedPrinter) {
        draft = printer
        if case .address = pages.last { back() }
    }

    /// Corrects a saved printer. The code is stored by serial number: it is only asked again if the serial number changes.
    func update(_ serial: String, with new: SavedPrinter) {
        guard new.serial == serial else {
            draft = new
            replacing = serial
            return open(.code(new.serial))
        }
        guard let i = printers.firstIndex(where: { $0.serial == serial }) else { return }
        printers[i] = new
        save()
        if serial == selectedID {
            backToMain()
            connect()
        } else {
            back()
        }
    }

    func select(_ printer: SavedPrinter) {
        guard printer.id != selectedID else { return }
        selectedID = printer.id
        save()
        connect()
    }

    /// The printer whose code the Code page asks for: saved, or just typed.
    func printerForCode(_ serial: String) -> SavedPrinter? { draft?.serial == serial ? draft : printer(serial) }

    /// The printer has just refused the code kept in the keychain.
    func isCodeRefused(_ serial: String) -> Bool { serial == selectedID && link?.status == .accessDenied }

    func remove(_ printer: SavedPrinter, reconnect: Bool = true) {
        if printer.id == selectedID { link?.stop(); link = nil }
        // On screen or not, nothing is left of it: no code, no last state, no certificate.
        PrinterLink.forget(serial: printer.serial, pins: settings.pins, cacheDirectory: folder)
        AccessCodeStore.delete(serial: printer.serial)
        printers.removeAll { $0.id == printer.id }
        if selectedID == printer.id { selectedID = printers.first?.id }
        save()
        if reconnect, link == nil { connect() }
    }

    private func save() { settings.save(printers, selected: selectedID) }
}

extension AppModel.Page {
    /// A page that asks which spool is there, or its weight.
    var isSpoolQuestion: Bool {
        switch self {
        case .spool(nil, _), .emptySpool, .spoolQuestion: true
        default: false
        }
    }

    /// The place it speaks of.
    var askedPlace: SpoolPlace? {
        switch self {
        case .spool(nil, let place), .emptySpool(_, let place), .spoolQuestion(_, let place): place
        default: nil
        }
    }
}

extension SpoolShelf.InPlace {
    var spool: FilamentSpool? { if case .one(let spool) = self { spool } else { nil } }
}
