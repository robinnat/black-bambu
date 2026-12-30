import AppKit
import BlackBambuCore
import SwiftUI

// Development tool: exports the screens as PNG at 2x, without capturing the screen of the Mac.
// Usage: BlackBambuCaptures <folder> [name]

/// A window that is never shown, but drawn as if it had the keyboard: the switches keep their colour.
final class CaptureWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

@MainActor
func export<V: View>(_ name: String, to folder: URL, height: CGFloat, hasGlow: Bool = false, floor: CGFloat = 262, hasGrid: Bool = false, @ViewBuilder _ view: () -> V) {
    let size = NSSize(width: Theme.width, height: height + Theme.arrowHeight)
    // cacheDisplay rather than ImageRenderer: the latter cannot draw text fields.
    let window = CaptureWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.appearance = NSAppearance(named: .darkAqua)
    let host = NSHostingView(rootView: PanelFrame(height: height, hasGlow: hasGlow, glowFloor: floor, hasGrid: hasGrid, content: view).environment(\.isLive, false).environment(\.controlActiveState, .key))
    host.frame = NSRect(origin: .zero, size: size)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
    print(name)
}

/// An engine that searches for nothing, to show the settings.
@MainActor
private final class ExampleUpdates: UpdateEngine {
    var isAutomatic: Bool? = true
    var onFound: ((String?) -> Void)?
    func check() {}

    static func make(found: String?) -> Updates? {
        let engine = ExampleUpdates()
        let updates = Updates(info: ["SUFeedURL": "https://example.com/versions.xml", "SUPublicEDKey": Data(count: 32).base64EncodedString()]) { engine }
        engine.onFound?(found)
        return updates
    }
}

/// The leaf of the menu bar in all its states, on a dark then a light background: at its size, then six times larger.
@MainActor
func exportLeaves(to folder: URL) {
    let leaves: [MenuBarLeaf] = [.rest] + [0, 1, 5, 10, 25, 42, 60, 80, 95, 99].map { .printing(percent: $0) } + [.done]
    let cell = 120, height = 160
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cell * leaves.count, pixelsHigh: height * 2, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.current = context
    for (row, colors) in [(NSColor.black, NSColor.white), (NSColor(white: 0.93, alpha: 1), NSColor.black)].enumerated() {
        let y = height * (1 - row)
        colors.0.setFill()
        NSRect(x: 0, y: y, width: cell * leaves.count, height: height).fill()
        for (i, leaf) in leaves.enumerated() {
            guard let image = MenuBarIcon.image(leaf) else { fatalError("leaf missing: \(leaf)") }
            for rect in [NSRect(x: i * cell + 42, y: y + 118, width: 36, height: 36), NSRect(x: i * cell + 6, y: y + 6, width: 108, height: 108)] {
                // The shade macOS would give to a "template" image.
                context.cgContext.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
                image.draw(in: rect)
                colors.1.setFill()
                rect.fill(using: .sourceAtop)
                context.cgContext.endTransparencyLayer()
            }
        }
    }
    context.flushGraphics()
    try! rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("menu-bar.png"))
    print("menu-bar")
}

@MainActor
func run() {
    let arguments = Array(CommandLine.arguments.dropFirst().prefix { !$0.hasPrefix("-") })   // the rest is used to choose the language
    guard let path = arguments.first else { return print("Usage: BlackBambuCaptures <folder> [name]") }
    let folder = URL(fileURLWithPath: path, isDirectory: true)
    let only = arguments.dropFirst().first
    func wanted(_ name: String) -> Bool { only == nil || only == name }

    if only == "machines" { exit(MachineCheck.run(to: folder) ? 0 : 1) }
    if only == "printers" { exit(MachineCheck.portraits(to: folder) ? 0 : 1) }
    if only == "transitions" { PassageCheck.run(to: folder) }
    if wanted("menu-bar") { exportLeaves(to: folder) }
    for (name, state) in DemoStates.all where wanted(name) {
        export(name, to: folder, height: state.height, hasGlow: state.hasGlow, floor: state.glowFloor, hasGrid: state.hasGrid) { MainScreen(state: state) }
    }

    // Our example parts, as drawn then in black, white, mid grey, orange and dark blue. The plate is darker behind the grey.
    if wanted("colors") {
        export("colors", to: folder, height: 214) {
            VStack(spacing: 8) {
                ForEach(Array([Pieces.vase, Pieces.stand, Pieces.box].compactMap { $0 }.enumerated()), id: \.offset) { _, piece in
                    HStack(spacing: 8) {
                        FilePlate(image: piece, size: 52)
                        ForEach(["000000", "FFFFFF", "8E9089", "F2722B", "1B2F7A"], id: \.self) { FilePlate(image: piece.painted($0), size: 52) }
                    }
                }
            }
            .frame(width: Theme.width, height: 214)
        }
    }

    // The fine details, at real size: the preview and the thumbnail. The image of the file first, then repainted in white and in black.
    if wanted("details") {
        export("details", to: folder, height: 460) {
            VStack(spacing: 8) {
                ForEach(Array([Pieces.badge, Pieces.badge?.painted("FFFFFF"), Pieces.badge?.painted("000000")].compactMap { $0 }.enumerated()), id: \.offset) { _, piece in
                    FilePreview(image: piece, pill: NamePill(name: "Key ring"), buttons: 1, height: 140).clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(alignment: .bottomLeading) { FilePlate(image: piece, size: 46).padding(8) }
                }
            }
            .padding(12)
        }
    }

    let print = Theme.printHeight, home = Theme.homeHeight
    let filament: [(String, PanelState, CGFloat)] = [
        ("filament-external", DemoStates.real, print), ("filament-external-idle", DemoStates.realIdle, home), ("filament-missing", DemoStates.short, print),
        ("filament-taken-back-missing", DemoStates.with(DemoStates.short) { $0.isSpoolBack = true }, print), ("filament-missing-488", DemoStates.short, home),
        ("filament-taken-back", DemoStates.loaded(DemoStates.blue, .one(DemoStates.blueSpool), isPrinting: true, isBack: true), print),
        ("filament-saved", DemoStates.loaded(DemoStates.blue, .one(DemoStates.blueSpool)), home),
        ("filament-long-name", DemoStates.loaded(DemoStates.orangeSpool.kind, .one(DemoStates.orangeSpool), isBack: true), home),
        ("filament-no-name", DemoStates.loaded(DemoStates.blackSpool, .one(DemoStates.usedBlack), isBack: true), home),
        ("filament-not-saved", DemoStates.loaded(DemoStates.blue, .unsaved(isLater: false), isPrinting: true), print),
        ("filament-not-saved-488", DemoStates.loaded(DemoStates.blue, .unsaved(isLater: false), hasSameMaterial: false), home),
        ("filament-later", DemoStates.loaded(DemoStates.blue, .unsaved(isLater: true)), home),
        ("filament-identical", DemoStates.loaded(DemoStates.blackSpool, .several, identical: 2), home),
        ("filament-unknown", DemoStates.with(DemoStates.realIdle) { $0.spool = .unknown; $0.report.externalSpools[0].spool = Spool() }, home),
        ("filament", DemoStates.printing, print), ("filament-idle", DemoStates.idle, home), ("filament-several-ams", DemoStates.enclosed, print),
        ("filament-two-nozzles", DemoStates.twoNozzles, print), ("filament-two-nozzles-idle", DemoStates.twoNozzles, home), ("filament-two-externals", DemoStates.twoExternals, print),
        ("filament-heating", DemoStates.preparing(nil), print), ("filament-page-black", DemoStates.named("filament-black")!, print),
        // One page per toolhead that the other states do not show.
        ("filament-head-p2s", DemoStates.named("print-p2s")!, print), ("filament-head-h2s", DemoStates.with(DemoStates.enclosed) { ($0.machine, $0.printerName) = (.h2s, "H2S") }, print),
        ("filament-head-x2d", DemoStates.with(DemoStates.twoNozzles) { ($0.machine, $0.printerName) = (.x2d, "X2D") }, print), ("filament-head-h2c", DemoStates.with(DemoStates.twoNozzles) { ($0.machine, $0.printerName) = (.h2c, "H2C") }, print),
        ("filament-head-h3c", DemoStates.named("print-ams-h3c")!, print), ("filament-head-unknown", DemoStates.named("print-no-drawing")!, print),
        ("filament-external-unknown", DemoStates.with(DemoStates.real) { ($0.machine, $0.printerName) = (nil, "N8") }, print), ("filament-two-nozzles-unknown", DemoStates.with(DemoStates.twoNozzles) { ($0.machine, $0.printerName) = (nil, "N8") }, print),
    ]
    for (name, state, height) in filament where wanted(name) {
        let state = DemoStates.linked(state)
        export(name, to: folder, height: height) { FilamentScreen(state: state, height: height) }
    }

    for (name, state, height, pick) in DemoStates.slots where wanted(name) {
        let state = DemoStates.linked(state)
        export(name, to: folder, height: height) { FilamentScreen(state: state, height: height, group: pick) }
    }

    // The spool of a place.
    func place(_ name: String, _ state: PanelState, _ index: Int, _ height: CGFloat = print) {
        guard wanted(name), let spool = state.places[index].link.spool else { return }
        export(name, to: folder, height: height) { PlaceScreen(panel: state, place: state.places[index], spool: spool, height: height) }
    }
    place("slot-p2s", DemoStates.p2sLinked, 1)
    place("slot-p2s-488", DemoStates.p2sLinked, 0, home)
    place("slot-p2s-missing", DemoStates.p2sShort, 0)
    place("slot-missing", DemoStates.h2dShort, 0)
    place("slot-external", DemoStates.p2sLinked, 2, home)
    place("slot-h3c-external", DemoStates.h3cToolsShort, 2)

    // A spool, and its prints that were not counted.
    typealias Example = SpoolScreen.Example
    func spool(_ name: String, _ purpose: SpoolScreen.Purpose, _ kind: SpoolKind = DemoStates.blue, _ height: CGFloat = home, uncounted: [UncountedPrint] = [], isConfirming: Bool = false,
               example: Example? = nil) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { SpoolScreen(kind: kind, purpose: purpose, height: height, uncounted: uncounted, isConfirming: isConfirming, example: example) }
    }
    let blue = SpoolScreen.Purpose.edit(DemoStates.blueSpool, isInPlace: true), workshop = "Workshop blue", three = DemoStates.uncounted
    let filled = Example(weight: "1000", used: "340", name: workshop, price: "20", full: "1000", focus: .used)
    func mine(_ used: String = "", full: String = "1000", _ problem: SpoolEntry.Problem? = nil, focus: SpoolScreen.Field = .used) -> Example {
        Example(weight: "860", used: used, name: workshop, price: "20", full: full, problem: problem, focus: focus)
    }
    spool("new-empty", .new)
    spool("new-filled", .new, example: filled)
    spool("new-filled-544", .new, DemoStates.blue, print, example: filled)
    spool("new-error", .new, example: Example(weight: "1000", used: "1200", focus: .used))
    spool("new-error-cost", .new, example: Example(weight: "1000", price: "20", problem: .noFull, focus: .full))
    spool("your-spool", blue)
    spool("your-spool-filled", blue, example: mine("28+20+10"))
    spool("your-spool-cursor", blue, example: mine())
    spool("your-spool-end", blue, example: mine("860"))
    spool("your-spool-stored", .edit(DemoStates.redSpool, isInPlace: false), DemoStates.redSpool.kind, example: Example(weight: "850", used: "120", name: "Christmas red", price: "20", full: "1000", focus: .used))
    spool("your-spool-was-empty", .refill(DemoStates.emptyGreen))
    spool("your-spool-not-counted", blue, uncounted: three)
    spool("your-spool-not-counted-544", blue, DemoStates.blue, print, uncounted: three)
    spool("your-spool-one-not-counted", blue, uncounted: [three[0]])
    spool("your-spool-error", blue, uncounted: three, example: mine("900"))
    spool("your-spool-error-544", blue, DemoStates.blue, print, uncounted: three, example: mine("900"))
    spool("your-spool-error-unreadable", blue, uncounted: three, example: mine("28+x", .used))
    spool("your-spool-error-cost", blue, uncounted: three, example: mine("28", full: "640", .fullTooSmall, focus: .full))
    spool("your-spool-error-weight", blue, uncounted: three, example: Example(weight: "86x", used: "28", name: workshop, price: "20", full: "1000", problem: .weight))
    spool("your-spool-large", blue, uncounted: DemoStates.manyUncounted, example: Example(weight: "10000", used: "28+20+10+46+12+64", name: workshop, price: "1250", full: "10000", focus: .used))
    spool("your-spool-delete", blue, uncounted: three, isConfirming: true, example: mine("900"))

    func uncounted(_ name: String, _ prints: [UncountedPrint], _ checked: [Int] = [], spool: FilamentSpool = DemoStates.blueSpool, height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) {
            UncountedScreen(spool: spool, prints: prints, height: height, image: DemoStates.uncountedImage, checked: Set(checked.map { prints[$0].id }))
        }
    }
    let long = DemoStates.longUncounted
    uncounted("not-counted-nothing", three)
    uncounted("not-counted-two", three, [0, 1])
    uncounted("not-counted-two-544", three, [0, 1], height: print)
    uncounted("not-counted-long", long, [0, 2])
    uncounted("not-counted-long-544", long, [0, 2], height: print)
    uncounted("not-counted-before", three.map { UncountedPrint(job: $0.job, grams: $0.grams, isBeforeEntry: true) })
    uncounted("not-counted-unknown-date", three.map { UncountedPrint(job: $0.job, grams: $0.grams, isBeforeEntry: nil) })
    uncounted("not-counted-too-much", three, [0, 1], spool: DemoStates.spool(workshop, DemoStates.blue, 40))
    uncounted("not-counted-empty", three, [0, 1], spool: DemoStates.spool(workshop, DemoStates.blue, 49))
    uncounted("not-counted-end", Array(long.dropFirst(3)), [1])
    uncounted("not-counted-one", [three[0]])
    uncounted("not-counted-long-name", [three[0], DemoStates.longEstimate, DemoStates.longEstimateBefore], [0], spool: DemoStates.spool("Bright orange for workshop parts", DemoStates.blue, 860))

    // What happened to a spool. Saved with this version, then with an earlier one: the sentence at the bottom as well.
    func events(_ name: String, _ events: [SpoolEvent], spool: FilamentSpool = DemoStates.blueSpool, uncounted: [UncountedPrint] = [], isPreparationMissing: Bool = false, height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { SpoolHistoryScreen(spool: spool, events: events, uncounted: uncounted, isPreparationMissing: isPreparationMissing, height: height, image: DemoStates.uncountedImage) }
    }
    let detailed = DemoStates.detailed(DemoStates.blueSpool)
    events("spool-history", DemoStates.events, spool: detailed)
    events("spool-history-not-counted", DemoStates.events, spool: detailed, uncounted: three)
    events("spool-history-long", DemoStates.longEvents, uncounted: three)
    events("spool-history-long-544", DemoStates.longEvents, uncounted: three, height: print)
    events("spool-history-p2s", DemoStates.events, spool: detailed, isPreparationMissing: true)
    events("spool-history-p2s-long", DemoStates.longEvents, isPreparationMissing: true)
    events("spool-history-empty", [])
    events("spool-history-empty-544", [], height: print)
    events("spool-history-long-name", DemoStates.wideEvents, spool: DemoStates.orangeSpool)
    events("spool-history-no-name", [DemoStates.events[1]], spool: FilamentSpool(kind: DemoStates.blackSpool, remaining: 1000))

    func question(_ name: String, _ question: SpoolQuestion, _ kind: SpoolKind, _ identical: [FilamentSpool], _ sameMaterial: [FilamentSpool], _ height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { SpoolQuestionScreen(question: question, kind: kind, identical: identical, sameMaterial: sameMaterial, height: height) }
    }
    let pla = [DemoStates.redSpool, DemoStates.whiteSpool, DemoStates.emptyYellow], black = DemoStates.blackSpool
    question("which-identical", .identical, black, [DemoStates.usedBlack, DemoStates.oldBlack], [])
    question("which-not-this-one", .notThisOne, black, [DemoStates.oldBlack], pla)
    question("which-not-this-one-544", .notThisOne, black, [DemoStates.oldBlack], pla, print)
    question("which-mine", .oneOfMine, DemoStates.blue, [], [DemoStates.darkBlueSpool, DemoStates.emptyGreen])
    let many = (0..<6).map { DemoStates.spool(nil, black, 1000 - 150 * Double($0)) }
    if wanted("which-p2s") {
        let red = DemoStates.redSpool.kind, free = DemoStates.redSpool, other = DemoStates.spool(nil, red, 300)
        export("which-p2s", to: folder, height: print) {
            SpoolQuestionScreen(question: .identical, kind: red, identical: [free, other], sameMaterial: [], place: DemoStates.p2sLinked.longName(of: DemoStates.p2sLinked.places[1].place), module: "AMS 2 Pro",
                                elsewhere: { $0.id == other.id ? DemoStates.p2sLinked.plainName(of: DemoStates.p2sLinked.places[0].place) : nil }, height: print)
        }
        export("which-p2s-none", to: folder, height: home) {
            SpoolQuestionScreen(question: .notThisOne, kind: red, identical: [], sameMaterial: [DemoStates.usedBlack, other], place: DemoStates.p2sLinked.longName(of: DemoStates.p2sLinked.places[1].place), module: "AMS 2 Pro",
                                elsewhere: { $0.id == other.id ? DemoStates.p2sLinked.plainName(of: .external) : nil }, height: home)
        }
    }
    question("which-six-identical", .identical, black, many, [])
    question("which-not-this-one-many", .notThisOne, black, many, pla)

    func list(_ name: String, _ inPlace: SpoolShelf.InPlace, _ spools: [FilamentSpool], _ height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { SpoolListScreen(kind: DemoStates.blue, inPlace: inPlace, spools: spools, height: height) }
    }
    let mounted = SpoolShelf.InPlace.one(DemoStates.blueSpool)
    list("my-spools", mounted, DemoStates.library)
    list("my-spools-long", mounted, DemoStates.longLibrary)
    list("my-spools-long-544", mounted, DemoStates.longLibrary, print)
    list("my-spools-short", .unsaved(isLater: false), [DemoStates.redSpool])
    list("my-spools-empty", .unsaved(isLater: false), [])
    list("my-spools-identical", .several, DemoStates.library)
    list("my-spools-nothing", .unknown, [])

    func places(_ name: String, _ state: PanelState, _ spools: [FilamentSpool], _ height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { SpoolListScreen(kind: nil, inPlace: .unknown, places: state.places.map { (state.shortName(of: $0.place), $0) }, spools: spools, height: height) }
    }
    places("my-spools-p2s", DemoStates.p2s, [DemoStates.orangeSpool, DemoStates.whiteSpool])
    places("my-spools-h2d", DemoStates.h2dList, DemoStates.library)
    places("my-spools-h2d-544", DemoStates.h2dList, DemoStates.library, print)
    places("my-spools-h3c", DemoStates.h3cTools, [DemoStates.orangeSpool, DemoStates.whiteSpool])

    func history(_ name: String, _ jobs: [JobRecord], _ height: CGFloat, printer: String = "A1 mini") {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { HistoryScreen(jobs: jobs, printerName: printer, height: height, image: DemoStates.image) }
    }
    history("history", DemoStates.jobs, home)
    history("history-empty", [], home)
    history("history-print", DemoStates.jobs, print)
    history("history-h2d-not-found", DemoStates.jobsWithoutFile, home, printer: "H2D")
    history("history-colors", Array(DemoStates.jobs.suffix(4)), home)
    if only == "texts" { DemoStates.jobs.forEach { Swift.print(Texts.spokenFilament($0)) } }

    func summary(_ name: String, _ jobs: [JobRecord], back: Int = 0, printer: String = "A1 mini", isPreparationMissing: Bool = false) {
        guard wanted(name) else { return }
        export(name, to: folder, height: home) { SummaryScreen(jobs: jobs, printerName: printer, height: home, now: DemoStates.february, back: back, isPreparationMissing: isPreparationMissing) }
    }
    summary("summary", DemoStates.months, back: 1)
    summary("summary-p2s", DemoStates.months, back: 1, printer: "P2S", isPreparationMissing: true)
    summary("summary-no-weight", DemoStates.months, back: 2)
    summary("summary-empty", DemoStates.months)
    summary("summary-no-price", DemoStates.unpriced)
    summary("summary-incomplete", DemoStates.gaps)
    // The month of "history", with the same prints. To be made again at the end of a month, when they all belong to it.
    if wanted("summary-history") {
        export("summary-history", to: folder, height: home) { SummaryScreen(jobs: DemoStates.jobs, printerName: "A1 mini", height: home) }
    }

    let mini = DemoStates.saved
    func add(_ name: String, _ found: [PrinterDiscovery.Found], chosen: SavedPrinter? = nil, failed: Bool = false, code: String = "", height: CGFloat = home) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) { AddPrinterScreen(found: found, failed: failed, exampleCode: code, chosen: chosen, height: height) }
    }
    add("search", [])
    add("add", [DemoStates.mini], chosen: mini, code: "EXEMPLE1")
    add("add-several", DemoStates.many, chosen: DemoStates.savedMany[1], height: print)
    add("add-search-impossible", [], failed: true)
    if wanted("add-address") { export("add-address", to: folder, height: home) { AddressScreen(editing: nil, height: home) } }
    if wanted("printer-address") { export("printer-address", to: folder, height: home) { AddressScreen(editing: mini, height: home) } }
    if wanted("printer-code") { export("printer-code", to: folder, height: home) { CodeScreen(printer: mini, height: home) } }
    if wanted("code-refused-entry") { export("code-refused-entry", to: folder, height: home) { CodeScreen(printer: mini, wasRefused: true, height: home) } }

    func settings(_ name: String, _ printers: [SavedPrinter], _ height: CGFloat, kiloPrice: Double? = nil, updates: Updates? = nil, hasLicense: Bool = false, startsAtEnd: Bool = false) {
        guard wanted(name) else { return }
        export(name, to: folder, height: height) {
            SettingsScreen(printers: printers, selectedID: mini.id, status: .online, height: height, notifications: .constant(true), kiloPrice: .constant(kiloPrice), updates: updates, hasLicense: hasLicense, startsAtEnd: startsAtEnd)
        }
    }
    settings("settings", [mini], print)
    settings("settings-home", [mini], home, kiloPrice: 24.99)
    settings("settings-several", DemoStates.savedMany, home)
    // In the app given to other Macs.
    settings("settings-updates", [mini], home, updates: ExampleUpdates.make(found: nil))
    settings("settings-version-found", [mini], print, updates: ExampleUpdates.make(found: "1.0.2"))
    settings("settings-sold", [mini], home, updates: ExampleUpdates.make(found: nil), hasLicense: true)
    settings("settings-license", [mini], home, updates: ExampleUpdates.make(found: nil), hasLicense: true, startsAtEnd: true)

    // The licence, in the app sold on the website only. The key of the example is accepted by no app that is sold.
    // The name of the website is not in this repository: WEBSITE=<name> puts the real one on the captures.
    let website = ProcessInfo.processInfo.environment["WEBSITE"] ?? "example.com"
    func license(_ name: String, _ stage: LicenseScreen.Stage = .key, _ problem: LicenseProblem? = nil, key: String = "BB-0123-4567-89AB-CDEF-T65Q", isAsking: Bool = false, isHelpOpen: Bool = false) {
        guard wanted(name) else { return }
        export(name, to: folder, height: home) { LicenseScreen(stage: stage, problem: problem, isAsking: isAsking, height: home, website: website, example: key, isHelpOpen: isHelpOpen) }
    }
    license("license-empty", key: "")
    license("license-find", key: "", isHelpOpen: true)
    license("license-ready")
    license("license-activating", isAsking: true)
    license("license-typo", .key, .typo, key: "BB-0123-4567-89AB-CDEF-T65R")
    license("license-unknown", .key, .unknown)
    license("license-refunded", .key, .refunded)
    license("license-full", .key, .full, isHelpOpen: true)
    license("license-too-many-macs", .key, .tooManyMacs)
    license("license-too-many-tries", .key, .tooManyTries(minutes: 9))
    license("license-format", .key, .format)
    license("license-outage", .key, .outage)
    license("license-offline", .key, .offline)
    license("license-keychain", .key, .keychain)
    license("license-active", .welcome(LicensePlaces(taken: 1, total: 2)))
    license("license-unreadable", .unreadable)
    func page(_ name: String, _ problem: LicenseProblem? = nil, isAsking: Bool = false, isConfirming: Bool = false) {
        guard wanted(name) else { return }
        export(name, to: folder, height: home) { LicensePage(problem: problem, isAsking: isAsking, isConfirming: isConfirming, height: home) }
    }
    page("license-page")
    page("license-remove", isConfirming: true)
    page("license-removing", isAsking: true)
    page("license-remove-failed", .outage)
    if wanted("printer") { export("printer", to: folder, height: home) { PrinterScreen(printer: mini, isShown: true, isOnly: true) } }
    if wanted("printer-delete") {
        export("printer-delete", to: folder, height: home) { PrinterScreen(printer: mini, isShown: true, isOnly: false, isConfirming: true) }
    }
}

MainActor.assumeIsolated {
    Figtree.useTrueWeights()
    _ = NSApplication.shared.setActivationPolicy(.prohibited)
    run()
}
