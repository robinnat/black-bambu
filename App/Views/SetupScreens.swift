import BlackBambuCore
import ServiceManagement
import SwiftUI

extension PrinterDiscovery.Found {
    var asSaved: SavedPrinter {
        SavedPrinter(serial: serial, host: host, name: name ?? model.name ?? String(localized: "Imprimante"), model: model)
    }
}

// MARK: Adding a printer

struct AddPrinterScreen: View {
    let found: [PrinterDiscovery.Found]
    /// Serial numbers already added.
    var known: Set<String> = []
    var failed = false
    var exampleCode = ""
    /// The checked one: found on the network, or typed by hand.
    let chosen: SavedPrinter?
    let height: CGFloat
    var onPick: (SavedPrinter) -> Void = { _ in }
    var onAddress: () -> Void = {}
    var onConnect: (SavedPrinter, String) throws -> Void = { _, _ in }
    var onBack: () -> Void = {}
    @State private var isSlow = false

    private var printers: [SavedPrinter] {
        let list = found.map(\.asSaved)
        guard let chosen, !list.contains(where: { $0.serial == chosen.serial }) else { return list }
        return [chosen] + list
    }

    /// Help, only when the search finds nothing.
    private var hint: String? {
        guard printers.isEmpty else { return nil }
        if failed { return String(localized: "Une autre app, comme Bambu Studio, écoute peut-être déjà. Ferme-la ou saisis l'adresse à la main.") }
        return isSlow ? String(localized: "Allume l'imprimante et vérifie qu'elle est sur le même Wi-Fi. Si macOS le demande, autorise l'accès au réseau local.") : nil
    }

    var body: some View {
        let printers = printers
        // The code card always keeps its place: two rows on the home screen, three on the large panel, then the list scrolls.
        let rows = min(max(1, printers.count), height > 500 ? 3 : 2)
        let list = CGFloat(rows) * 56 - 8, first = 97 + list + (hint == nil ? 0 : 60)
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Ajouter une imprimante"), back: onBack)
            VStack(alignment: .leading, spacing: 8) {
                Text("Sur ton réseau").style(.body).foregroundStyle(Theme.secondary).padding(.leading, 4).padding(.bottom, 0.5)
                if printers.isEmpty {
                    searching
                } else {
                    ScrollView { VStack(spacing: 8) { ForEach(printers) { row($0, among: printers) } } }
                        .scrollIndicators(.never)
                        .scrollDisabled(printers.count <= rows)
                        .frame(height: list)
                }
                if let hint {
                    Text(hint).style(.detail).foregroundStyle(Theme.detail).lineLimit(3).padding(.leading, 4)
                        .frame(height: 52, alignment: .topLeading)
                }
                Button(action: onAddress) {
                    HStack {
                        Text("Saisir son adresse").style(.body)
                        Spacer()
                        IconView(icon: .right, size: 13).foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 40)
                    .overlay { RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuietButtonStyle())
            }
            .padding(.top, 11)
            .padding(.horizontal, 12)
            .frame(width: Theme.cardWidth, height: first, alignment: .top)
            .card()
            .placed(y: Theme.contentTop)

            CodeCard(isReady: chosen != nil, example: exampleCode) { if let chosen { try onConnect(chosen, $0) } }
                .id(chosen?.serial)
                .placed(y: Theme.contentTop + first + 8, width: Theme.cardWidth, height: height - Theme.contentTop - first - 22)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .task {
            try? await Task.sleep(for: .seconds(8))
            isSlow = !Task.isCancelled
        }
    }

    private var searching: some View {
        HStack(spacing: 10) {
            if failed { IconView(icon: .wifiOff, size: 20) } else { SyncIcon(size: 20) }
            Text(failed ? "Recherche impossible" : "Recherche en cours...").style(.body)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background { RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous).fill(Theme.raised) }
        .accessibilityElement(children: .combine)
    }

    private func row(_ p: SavedPrinter, among all: [SavedPrinter]) -> some View {
        let isChosen = p.serial == chosen?.serial
        let title = p.model.name ?? p.name
        // Two identical models: the end of the serial number tells them apart.
        let isTwin = all.contains { $0.serial != p.serial && ($0.model.name ?? $0.name) == title }
        let details = [p.name == title ? nil : p.name, isTwin ? "...\(p.serial.suffix(4))" : nil, known.contains(p.serial) ? String(localized: "Déjà ajoutée") : nil]
        let shape = RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous)
        return Button { onPick(p) } label: {
            HStack(spacing: 10) {
                IconView(icon: .printer, size: 22)
                Text(title).style(.value).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                Text(Texts.list(details)).style(.body).foregroundStyle(Theme.secondary).lineLimit(1)
                if isChosen { IconView(icon: .ok, size: 16).foregroundStyle(Theme.green) }
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background { shape.fill(Theme.raised) }
            .overlay { if isChosen { shape.strokeBorder(Theme.green, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// The access code: the same card when adding and to change it later. It fills the given height.
struct CodeCard: View {
    /// False as long as no printer is chosen.
    var isReady = true
    var wasRefused = false
    /// For captures: a field already filled.
    var example = ""
    /// Stores the code and connects. Throws an error if the keychain refuses.
    let onConnect: (String) throws -> Void
    @State private var code = ""
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        let refused = wasRefused && code.isEmpty ? String(localized: "Code refusé. Vérifie-le sur l'écran de l'imprimante.") : nil
        let warning = problem ?? refused
        VStack(alignment: .leading, spacing: 0) {
            Text("Code d'accès").style(.value).foregroundStyle(isReady ? Theme.text : Theme.disabled)
            SecureField("", text: $code, prompt: isReady ? Text("Code à 8 caractères").foregroundStyle(Theme.disabled) : nil)
                .modifier(FieldStyle(isFocused: isFocused || !example.isEmpty, isWrong: warning != nil))
                .focused($isFocused)
                .accessibilityLabel(Text("Code d'accès"))
                .padding(.top, 10)
            VStack(alignment: .leading, spacing: 0) {
                if let warning {
                    Text(warning).foregroundStyle(Theme.red)
                } else {
                    Text("Il s'affiche sur l'écran de l'imprimante,\ndans les réglages réseau.")
                }
                Text("Il reste dans le trousseau de ce Mac.").padding(.top, 8)
            }
            .style(.detail)
            .foregroundStyle(isReady ? Theme.detail : Theme.disabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            Spacer(minLength: 0)
            Button("Connecter", action: connect).buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 14)
        .padding(.top, 13)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
        .disabled(!isReady)
        .onAppear {
            code = example
            isFocused = isReady && example.isEmpty
        }
        .onChange(of: code) { problem = nil }
    }

    private func connect() {
        guard let valid = ManualEntry.accessCode(code) else { return problem = String(localized: "Ce code n'est pas complet.") }
        do {
            try onConnect(valid)
            code = ""
        } catch {
            problem = String(localized: "Le trousseau a refusé d'enregistrer le code. Réessaie.")
        }
    }
}

/// A field: grey outline, lighter when typing, red when the entry is refused.
struct FieldStyle: ViewModifier {
    var height: CGFloat = 40
    var inset: CGFloat = 12
    var isFocused = false
    var isWrong = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous)
        content
            .textFieldStyle(.plain)
            .style(.value)
            .tint(Theme.green)
            .padding(.horizontal, inset)
            .frame(height: height)
            .background { shape.fill(Theme.background) }
            .overlay {
                shape.strokeBorder(isWrong ? Theme.red : !isEnabled ? Theme.line : Color(hex: isFocused ? 0x8A8A8A : 0x5C5C5C), lineWidth: 1)
            }
    }
}

/// Changing the code of a saved printer.
struct CodeScreen: View {
    let printer: SavedPrinter
    var wasRefused = false
    let height: CGFloat
    var onConnect: (String) throws -> Void = { _ in }
    var onBack: () -> Void = {}

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Code d'accès"), trailing: printer.name, back: onBack)
            CodeCard(wasRefused: wasRefused, onConnect: onConnect)
                .placed(y: Theme.contentTop, width: Theme.cardWidth, height: 275)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }
}

/// The address and the serial number, typed by hand.
struct AddressScreen: View {
    let editing: SavedPrinter?
    let height: CGFloat
    var onDone: (SavedPrinter) -> Void = { _ in }
    var onBack: () -> Void = {}
    @State private var host = ""
    @State private var serial = ""
    @State private var problem: Problem?
    @FocusState private var focus: Problem?

    /// The field to correct.
    private enum Problem { case host, serial }

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: editing == nil ? String(localized: "Saisir son adresse") : String(localized: "Modifier son adresse"), trailing: editing?.name, back: onBack)
            VStack(alignment: .leading, spacing: 0) {
                Text("Adresse IP").style(.value)
                TextField("", text: $host, prompt: Text(verbatim: "192.168.1.40").foregroundStyle(Theme.disabled))
                    .modifier(FieldStyle(isFocused: focus == .host, isWrong: problem == .host))
                    .focused($focus, equals: .host)
                    .accessibilityLabel(Text("Adresse IP"))
                    .padding(.top, 10)
                Text("Numéro de série").style(.value).padding(.top, 14)
                TextField("", text: $serial, prompt: Text("15 lettres et chiffres").foregroundStyle(Theme.disabled))
                    .modifier(FieldStyle(isFocused: focus == .serial, isWrong: problem == .serial))
                    .focused($focus, equals: .serial)
                    .accessibilityLabel(Text("Numéro de série"))
                    .padding(.top, 10)
                help
                    .style(.detail)
                    .foregroundStyle(problem == nil ? Theme.detail : Theme.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 9)
                Spacer(minLength: 0)
                Button(editing == nil ? "Continuer" : "Enregistrer", action: done).buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(14)
            .frame(width: Theme.cardWidth, height: 334, alignment: .topLeading)
            .card()
            .placed(y: Theme.contentTop)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onAppear {
            host = editing?.host ?? ""
            serial = editing?.serial ?? ""
            focus = .host
        }
        .onChange(of: host) { problem = nil }
        .onChange(of: serial) { problem = nil }
    }

    private var help: Text {
        switch problem {
        case nil: Text("Sur l'écran de l'imprimante, l'adresse est souvent près du code d'accès, la série dans les informations de l'appareil.")
        case .host: Text("Cette adresse n'est pas une adresse de ton réseau local.")
        case .serial: Text("Ce numéro de série n'est pas complet.")
        }
    }

    private func done() {
        guard let host = ManualEntry.host(host) else { return problem = .host }
        guard let serial = ManualEntry.serial(serial) else { return problem = .serial }
        // Same serial number: it is the same machine, its model is already known.
        let model = editing?.serial == serial ? editing!.model : PrinterModel.detect(announced: nil, serial: serial)
        onDone(SavedPrinter(serial: serial, host: host, name: editing?.name ?? model.name ?? String(localized: "Imprimante"), model: model))
    }
}

// MARK: Settings

struct SettingsScreen: View {
    let printers: [SavedPrinter]
    let selectedID: String?
    /// The one of the printer on screen.
    let status: LinkStatus
    let height: CGFloat
    @Binding var notifications: Bool
    /// Nil: nothing typed.
    @Binding var kiloPrice: Double?
    var updates: Updates?
    var onUpdates: () -> Void = {}
    /// True in the app sold on the website only.
    var hasLicense = false
    var onLicense: () -> Void = {}
    /// For captures: the end of the page, as after scrolling.
    var startsAtEnd = false
    var onPrinter: (SavedPrinter) -> Void = { _ in }
    var onAdd: () -> Void = {}
    var onBack: () -> Void = {}
    @State private var opensAtLogin = false
    @State private var price = ""
    @State private var isPriceWrong = false
    @FocusState private var isPriceFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Réglages"), back: onBack)
            VStack(spacing: 0) {
                ScrollView { VStack(alignment: .leading, spacing: 0) {
                    group(printers.count > 1 ? String(localized: "Imprimantes") : String(localized: "Imprimante")) {
                        ForEach(printers) { p in
                            row(p)
                            Divider().zIndex(1)
                        }
                        Button(action: onAdd) { Line(title: String(localized: "Ajouter une imprimante")) }.buttonStyle(LineButtonStyle())
                    }
                    .padding(.bottom, 16)
                    group("Black Bambu") {
                        toggle("Ouvrir au démarrage du Mac", isOn: Binding(get: { opensAtLogin }, set: setLogin))
                        Divider()
                        toggle("Me prévenir : pause, fin ou échec", isOn: $notifications)
                        if let updates {
                            Divider()
                            toggle("Chercher une mise à jour chaque jour", isOn: Bindable(updates).isAutomatic)
                            // Its window may have stayed behind the others: this row brings it back to the front.
                            if let found = updates.found {
                                Divider()
                                Button(action: onUpdates) { Line(title: String(localized: "Nouvelle version"), detail: found) }.buttonStyle(LineButtonStyle())
                            }
                        }
                    }
                    .padding(.bottom, 16)
                    group(String(localized: "Filament")) { kiloPriceRow }
                    Text("Utilisé pour une bobine sans prix.").style(.smallRegular).foregroundStyle(Theme.secondary).padding(.leading, 14).padding(.top, 8)
                    if hasLicense {
                        group(String(localized: "Licence")) {
                            Button(action: onLicense) { Line(title: String(localized: "Active sur ce Mac")) }.buttonStyle(LineButtonStyle())
                        }
                        .padding(.top, 16)
                    }
                } }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(startsAtEnd ? .bottom : nil)
                // The last 4 points fade out: no tops of letters cut right above the notice.
                .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 4) } }
                // With several printers, the page scrolls and stops above the notice, which takes one line or two.
                Text("App indépendante, ni faite ni approuvée par Bambu Lab")
                    .style(.smallRegular)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: Theme.cardWidth - 28)
                    .padding(.vertical, 8)
                Button { savePrice(); NSApp.terminate(nil) } label: {
                    Line(title: String(localized: "Quitter Black Bambu"), detail: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, hasChevron: false)
                }
                .buttonStyle(LineButtonStyle())
                .card()
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            }
            .placed(y: 48, width: Theme.cardWidth, height: height - 62)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onAppear {
            opensAtLogin = SMAppService.mainApp.status == .enabled
            price = Texts.field(kiloPrice)
        }
        .onDisappear(perform: savePrice)
    }

    /// Saved with Enter, or when leaving the field or the page. Unreadable: the old price stays.
    private var kiloPriceRow: some View {
        HStack(spacing: 8) {
            Text("Prix au kilo").style(.body).accessibilityHidden(true)
            Spacer(minLength: 0)
            TextField("", text: $price)
                .padding(Texts.isCurrencyFirst ? .leading : .trailing, 9 + 9 * CGFloat(Texts.currencySymbol.count))
                .modifier(FieldStyle(height: 30, isFocused: isPriceFocused, isWrong: isPriceWrong))
                .overlay(alignment: Texts.isCurrencyFirst ? .leading : .trailing) {
                    Text(Texts.currencySymbol).style(.body).foregroundStyle(Theme.secondary).padding(.horizontal, 10).allowsHitTesting(false).accessibilityHidden(true)
                }
                .frame(width: 104)
                .focused($isPriceFocused)
                .accessibilityLabel(Text("Prix au kilo"))
                .onSubmit(savePrice)
                .onChange(of: isPriceFocused) { if !isPriceFocused { savePrice() } }
                .onChange(of: price) { isPriceWrong = false }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
    }

    private func savePrice() {
        guard price != Texts.field(kiloPrice) else { return }
        let new = Amount.price(price)
        guard new != nil || price.allSatisfy(\.isWhitespace) else { return isPriceWrong = true }
        kiloPrice = new
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7.5) {
            Text(title).style(.body).foregroundStyle(Theme.secondary).padding(.leading, 14).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }.card().clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        }
    }

    private func row(_ p: SavedPrinter) -> some View {
        Button { onPrinter(p) } label: {
            Line(title: p.name, detail: p.id == selectedID ? statusText : nil) { IconView(icon: .printer, size: 20).padding(.trailing, 2) }
        }
        .buttonStyle(LineButtonStyle())
    }

    private var statusText: String {
        switch status {
        case .online: String(localized: "Connectée")
        case .syncing: String(localized: "Synchronisation...")
        case .accessDenied: String(localized: "Code refusé")
        default: String(localized: "Injoignable")
        }
    }

    private func toggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Text(title).style(.body).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
            .toggleStyle(SwitchStyle())
            .padding(.horizontal, 14)
            .frame(height: 44)
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        opensAtLogin = SMAppService.mainApp.status == .enabled   // what macOS really accepted
    }
}

/// A saved printer: show it, correct its code or address, delete it.
struct PrinterScreen: View {
    let printer: SavedPrinter
    let isShown: Bool
    let isOnly: Bool
    var isConfirming = false
    var onShow: () -> Void = {}
    var onCode: () -> Void = {}
    var onAddress: () -> Void = {}
    var onRemove: () -> Void = {}
    var onBack: () -> Void = {}
    @State private var confirms = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: printer.name, back: onBack)
            VStack(spacing: 16) {
                VStack(spacing: 0) {
                    if !isOnly {
                        Button(action: onShow) {
                            HStack(spacing: 0) {
                                Line(title: String(localized: "Afficher dans Black Bambu"), hasChevron: false)
                                if isShown { IconView(icon: .ok, size: 16).foregroundStyle(Theme.green) }
                            }
                        }
                        .buttonStyle(LineButtonStyle())
                        .accessibilityAddTraits(isShown ? .isSelected : [])
                        Divider()
                    }
                    Button(action: onCode) { Line(title: String(localized: "Changer le code d'accès")) }.buttonStyle(LineButtonStyle())
                    Divider()
                    Button(action: onAddress) { Line(title: String(localized: "Modifier son adresse")) }.buttonStyle(LineButtonStyle())
                }
                .card()
                Group {
                    if confirms || isConfirming {
                        RemovalChoice(onCancel: { confirms = false }, onRemove: onRemove)
                    } else {
                        Button { confirms = true } label: { Line(title: String(localized: "Supprimer de Black Bambu"), color: Theme.red, hasChevron: false) }
                            .buttonStyle(LineButtonStyle())
                    }
                }
                .card()
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .placed(y: Theme.contentTop, width: Theme.cardWidth)
        }
        .frame(width: Theme.width, alignment: .topLeading)
    }
}
