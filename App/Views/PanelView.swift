import BlackBambuCore
import SwiftUI

/// The content of the panel, linked to the app.
struct PanelView: View {
    @Bindable var model: AppModel
    let placement: PanelPlacement
    var onClose: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let depth = model.pages.count
        let state = model.panelState, license = model.showsLicense ? model.licensing : nil
        PanelFrame(height: model.panelHeight, arrowX: placement.arrowX, hasGlow: state.hasGlow && depth == 0 && license == nil,
                   glowFloor: state.glowFloor, glowFadeOut: depth > 0 ? 0.18 : state.dimmed ? 0.6 : 0.25, hasGrid: state.hasGrid && license == nil) {
            layer(0, of: depth) {
                if let license {
                    keyScreen(license)
                } else {
                    // The end time moves on even without a new report.
                    TimelineView(.periodic(from: .now, by: 20)) { _ in
                        MainScreen(state: model.panelState, onRepair: repair, onSettings: { model.open(.settings) }, onFilament: { model.open(.filament) }, onHistory: { model.open(.history) },
                                   onSpools: { model.open(.spools) }, onCamera: model.camera.toggle, onLight: model.switchLight)
                    }
                }
            }
            // All the open pages stay in place: the code already typed survives a detour by the address.
            ForEach(Array(model.pages.enumerated()), id: \.element) { i, page in
                layer(i + 1, of: depth) { content(page) }
                    .transition(reduceMotion ? .identity : .offset(x: 24).combined(with: .opacity))
            }
        }
        .animation(reduceMotion || !model.isPanelOpen ? nil : .easeOut(duration: 0.18), value: model.pages)
        .animation(reduceMotion || !model.isPanelOpen ? nil : .easeInOut(duration: 0.25), value: model.panelHeight)
        .frame(maxHeight: .infinity, alignment: .top)
        .environment(\.isPanelVisible, model.isPanelOpen)
    }

    private func keyScreen(_ license: Licensing) -> some View {
        LicenseScreen(stage: license.isWelcoming ? .welcome(license.places) : license.state == .unreadable ? .unreadable : .key,
                      problem: license.problem, isAsking: license.isAsking, height: model.panelHeight, website: license.website,
                      onActivate: { key in Task { await license.activate(key) } }, onEdit: license.forgetProblem,
                      onBuy: { onClose(); NSWorkspace.shared.open(license.shop(language: Texts.language)) }, onRetry: license.readAgain, onContinue: license.welcomed)
    }

    private func layer<Content: View>(_ index: Int, of top: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(width: Theme.width, height: model.panelHeight, alignment: .topLeading)
            .environment(\.isCovered, index < top)
            .opacity(index < top ? 0 : 1)
            .offset(x: index < top && !reduceMotion ? -24 : 0)
            .disabled(index < top)
            .accessibilityHidden(index < top)
    }

    @ViewBuilder private func content(_ page: AppModel.Page) -> some View {
        switch page {
        case .filament:
            FilamentScreen(state: model.panelState, height: model.panelHeight, onAction: model.onFilament, onBack: model.back)
        case .spools:
            let state = model.panelState, only = state.places.count == 1 ? state.places.first : nil
            SpoolListScreen(kind: only?.kind ?? model.announcedSpool(), inPlace: only?.link ?? state.spool, places: state.places.map { (state.shortName(of: $0.place), $0) },
                            spools: model.spoolLibrary, height: model.panelHeight,
                            onSpool: { id in model.open(id.map { .spoolHistory($0) } ?? .spool(nil)) }, onPlace: model.openPlace, onBack: model.back)
        case .place(let place):
            let state = model.panelState
            if let known = state.state(of: place), case .one(let spool) = known.link {
                PlaceScreen(panel: state, place: known, spool: spool, height: model.panelHeight,
                            onSpool: { model.open(.spoolHistory(spool.id)) }, onNotThisOne: { model.ask(.notThisOne, at: place) }, onBack: model.back)
            }
        case .spoolHistory(let id):
            if let spool = model.spools.shelf.spools.first(where: { $0.id == id }) {
                SpoolHistoryScreen(spool: spool, events: model.spools.events(id), uncounted: model.uncounted(spool),
                                   isPreparationMissing: model.isPreparationMissing(spool), height: model.panelHeight, image: model.image,
                                   onEdit: { model.open(.spool(id)) }, onUncounted: { model.open(.uncounted(id)) }, onBack: model.back)
            }
        case .spoolQuestion(let question, let place):
            if let kind = model.announcedSpool(at: place) {
                let answers = model.answers(to: question, at: place), state = model.panelState
                SpoolQuestionScreen(question: question, kind: kind, identical: answers.identical, sameMaterial: answers.sameMaterial,
                                    place: place.map(state.longName), module: place.map(state.moduleName), elsewhere: { model.elsewhere($0, than: place) }, height: model.panelHeight,
                                    onPick: { model.pickSpool($0, at: place) }, onNew: { model.open(.spool(nil, at: place)) }, onBack: model.back)
            }
        case .spool(nil, let place):
            if let kind = model.announcedSpool(at: place) {
                SpoolScreen(kind: kind, purpose: .new, module: place.map(model.panelState.moduleName), canSave: model.canSave(at: place), height: model.panelHeight,
                            onSave: { model.saveSpool(nil, $0, at: place) }, onBack: model.back)
            }
        case .spool(let id?, _):
            if let spool = model.spools.shelf.spools.first(where: { $0.id == id }) {
                let state = model.panelState, place = state.places.first { $0.link.spool?.id == id }?.place
                SpoolScreen(kind: spool.kind, purpose: .edit(spool, isInPlace: place != nil || state.spool.spool?.id == id), module: place.map(state.moduleName), height: model.panelHeight, uncounted: model.uncounted(spool),
                            onSave: { model.saveSpool(id, $0) }, onRemove: model.removeSpool, onUncounted: { model.open(.uncounted(id)) }, onBack: model.back)
            }
        case .uncounted(let id):
            if let spool = model.spools.shelf.spools.first(where: { $0.id == id }) {
                UncountedScreen(spool: spool, prints: model.uncounted(spool), height: model.panelHeight, image: model.image,
                                onSubtract: { model.attachPrints($0, to: id) }, onBack: model.back)
            }
        case .emptySpool(let id, let place):
            if let kind = model.announcedSpool(at: place), let spool = model.spools.shelf.spools.first(where: { $0.id == id }) {
                SpoolScreen(kind: kind, purpose: .refill(spool), module: place.map(model.panelState.moduleName), canSave: model.canSave(at: place), height: model.panelHeight,
                            onSave: { model.refillSpool(id, $0, at: place) }, onBack: model.back)
            }
        case .history:
            HistoryScreen(jobs: model.pastJobs, printerName: model.selected?.name, height: model.panelHeight, image: model.image,
                          onSummary: { model.open(.summary) }, onBack: model.back)
        case .summary:
            SummaryScreen(jobs: model.pastJobs, printerName: model.selected?.name, height: model.panelHeight, isPreparationMissing: model.panelState.isPreparationMissing, onBack: model.back)
        case .settings:
            SettingsScreen(
                printers: model.printers, selectedID: model.selectedID, status: model.link?.status ?? .accessDenied,
                height: model.panelHeight, notifications: Bindable(model.notifier).enabled, kiloPrice: $model.kiloPrice,
                updates: model.updates, onUpdates: { onClose(); model.updates?.check() },
                hasLicense: model.licensing != nil, onLicense: { model.licensing?.forgetProblem(); model.open(.license) },
                onPrinter: { model.open(.printer($0.serial)) }, onAdd: { model.open(.add) }, onBack: model.back)
        case .license:
            if let license = model.licensing {
                LicensePage(problem: license.problem, isAsking: license.isAsking, height: model.panelHeight,
                            onWithdraw: { Task { await license.withdraw() } }, onBack: model.back)
            }
        case .printer(let serial):
            if let printer = model.printer(serial) {
                PrinterScreen(
                    printer: printer, isShown: serial == model.selectedID, isOnly: model.printers.count < 2,
                    onShow: { model.select(printer) }, onCode: { model.open(.code(serial)) }, onAddress: { model.open(.address(serial)) },
                    onRemove: { model.back(); model.remove(printer) }, onBack: model.back)
            }
        case .add:
            AddPrinterScreen(
                found: model.discovery.printers, known: Set(model.printers.map(\.serial)), failed: model.discovery.failed,
                chosen: model.draft, height: model.panelHeight,
                onPick: model.choose, onAddress: { model.open(.address(nil)) },
                onConnect: { try model.add($0, accessCode: $1) }, onBack: model.back)
        case .address(let serial):
            let editing = serial.flatMap(model.printer)
            AddressScreen(
                editing: editing, height: model.panelHeight,
                onDone: { new in if let serial { model.update(serial, with: new) } else { model.choose(new) } }, onBack: model.back)
        case .code(let serial):
            if let printer = model.printerForCode(serial) {
                CodeScreen(
                    printer: printer, wasRefused: model.isCodeRefused(serial), height: model.panelHeight,
                    onConnect: { try model.add(printer, accessCode: $0) }, onBack: model.back)
            }
        }
    }

    private func repair(_ action: PanelState.Repair) {
        switch action {
        case .add: model.open(.add)
        case .changeCode: if let p = model.selected { model.open(.code(p.serial)) }
        case .editAddress: if let p = model.selected { model.open(.address(p.serial)) }
        case .trustCertificate: model.link?.trustNewCertificate()
        }
    }
}
