import BlackBambuCore
import SwiftUI

// The spool library (docs/DESIGN.md): a spool, the list, and the question "Which one is in place?".
// The material and the colour always come from the printer: nothing here can change them.

// MARK: A spool

/// A weight to fill in, what was used without the app, then a name and a cost if wanted. The same page for a new spool,
/// one already saved, and an empty one put back in place.
struct SpoolScreen: View {
    enum Purpose: Equatable {
        case new
        case edit(FilamentSpool, isInPlace: Bool)
        /// Chosen by hand although it was empty: its weight is needed.
        case refill(FilamentSpool)
    }

    /// What the printer announces, or the colour of a stored spool.
    let kind: SpoolKind
    let purpose: Purpose
    /// The module it is in, "AMS 2 Pro". Nil: the only spool of the machine, or a stored spool.
    var module: String?
    /// False as long as the announcement of the printer still moves.
    var canSave = true
    let height: CGFloat
    /// The finished prints this spool may have made, and that no spool has paid for.
    var uncounted: [UncountedPrint] = []
    /// For captures: the question is already asked, or the page already filled in.
    var isConfirming = false
    var example: Example?
    var onSave: (SpoolEntry) -> Void = { _ in }
    var onRemove: (UUID) -> Void = { _ in }
    var onUncounted: () -> Void = {}
    var onBack: () -> Void = {}
    @State private var weight = ""
    /// The weight written by the app: when the page opens, or after a withdrawal.
    @State private var shownWeight: String?
    @State private var used = ""
    @State private var name = ""
    @State private var price = ""
    @State private var full = ""
    @State private var problem: SpoolEntry.Problem?
    @State private var confirms = false
    @FocusState private var focus: Field?

    enum Field { case weight, used, name, price, full }

    struct Example {
        var weight = "", used = "", name = "", price = "", full = ""
        var problem: SpoolEntry.Problem?
        var focus = Field.weight
    }

    private var spool: FilamentSpool? {
        switch purpose {
        case .new: nil
        case .edit(let spool, _), .refill(let spool): spool
        }
    }

    private var isStored: Bool { if case .edit(_, isInPlace: false) = purpose { true } else { false } }

    /// Nil: nothing to withdraw, or one of the two cannot be read.
    private var rest: SpoolRest? { Amount.weight(weight).flatMap { weight in Amount.sum(used).flatMap { SpoolRest(weight, minus: $0) } } }
    private var isTooMuch: Bool { if case .tooMuch = rest { true } else { false } }

    var body: some View {
        // The row of prints and the error push down what follows them.
        let row: CGFloat = uncounted.isEmpty ? 0 : 32, shift: CGFloat = problem == nil ? 0 : 12
        ZStack(alignment: .topLeading) {
            PageHeader(title: purpose == .new ? String(localized: "Nouvelle bobine") : String(localized: "Ta bobine"), back: onBack)
            SpoolKindCard(kind: kind, detail: isStored ? String(localized: "Dans ta bibliothèque") : module).placed(y: Theme.contentTop)
            Color.clear.frame(width: Theme.cardWidth, height: 260 + row + shift).card().placed(y: 116)
            fields(row)
            if let problem {
                Self.message(problem).style(.detail).foregroundStyle(Theme.red).lineLimit(1).minimumScaleFactor(0.85)
                    .placed(x: 28, y: 305 + row, width: 319, alignment: .leading)
            }
            Button("Enregistrer", action: save).buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
                .disabled(!canSave || weight.allSatisfy(\.isWhitespace) || isTooMuch)
                .placed(x: 28, y: 320 + row + shift, width: 319)
            if case .edit(let spool, _) = purpose {
                removal(spool.id).placed(y: height - 58, width: Theme.cardWidth)
            }
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onAppear(perform: fill)
        .onChange(of: [weight, used, price, full]) { if example == nil { problem = nil } }
        // A finished or linked print lowered it. A weight the person has just typed stays.
        .onChange(of: spool?.remaining) { if weight == shownWeight { showWeight() } }
        .onChange(of: name) { if name.count > SpoolEntry.nameLimit { name = String(name.prefix(SpoolEntry.nameLimit)) } }
    }

    @ViewBuilder private func fields(_ row: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Poids restant").style(.value)
            Text("sans la bobine vide").style(.smallRegular).foregroundStyle(Theme.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityHidden(true)
        .placed(x: 28, y: 128, width: 119)
        field($weight, .weight, label: "Poids restant, sans la bobine vide", example: "1000", unit: "g", height: 34).placed(x: 155, y: 129, width: 192)
        label("Déjà consommé", y: 170)
        help
        field($used, .used, label: "Déjà consommé, pas vu par l'app, en grammes, facultatif", example: focus == .used ? "28+20+10" : String(localized: "Facultatif"), unit: "g")
            .accessibilityHint(Text(verbatim: rest.map(Texts.spoken) ?? ""))
            .placed(x: 155, y: 173, width: 192)
        line(y: 213)
        if !uncounted.isEmpty {
            Button(action: onUncounted) { UncountedLine(prints: uncounted) }.buttonStyle(QuietButtonStyle()).placed(x: 28, y: 213)
            line(y: 245)
        }
        label("Nom", y: 228 + row)
        TextField("", text: $name, prompt: Text("Facultatif").foregroundStyle(Theme.disabled))
            .modifier(FieldStyle(height: 30, inset: 10, isFocused: focus == .name))
            .focused($focus, equals: .name)
            .accessibilityLabel(Text("Nom"))
            .placed(x: 155, y: 222 + row, width: 192)
        line(y: 260 + row)
        label("Coût", y: 275 + row)
        field($price, .price, label: "Prix payé", example: Texts.priceExample, unit: Texts.currencySymbol, isUnitFirst: Texts.isCurrencyFirst).placed(x: 155, y: 269 + row, width: 78)
        Text("pour").style(.body).foregroundStyle(Theme.secondary).accessibilityHidden(true).placed(x: 233, y: 275 + row, width: 36, alignment: .top)
        field($full, .full, label: "Poids de départ", example: "1000", unit: "g").placed(x: 269, y: 269 + row, width: 78)
    }

    /// A single line, which changes while typing: what it is about, then what will be left, or the limit.
    @ViewBuilder private var help: some View {
        Group {
            switch rest {
            case nil: Text("pas vu par l'app").style(.smallRegular).foregroundStyle(Theme.secondary).placed(x: 28, y: 189, width: 119)
            case .tooMuch(let weight): Text("\(Texts.grams(weight)) au plus").style(.detail).foregroundStyle(Theme.red).placed(x: 28, y: 188, width: 119)
            case let rest?: RestText(rest: rest).placed(x: 28, y: 187.5, width: 119)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityHidden(true)
        // Read out when typing stops, not at each digit.
        .task(id: rest) {
            guard let rest, focus == .used, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            AccessibilityNotification.Announcement(Texts.spoken(rest)).post()
        }
    }

    private func label(_ text: LocalizedStringKey, y: CGFloat) -> some View { Text(text).style(.body).accessibilityHidden(true).placed(x: 28, y: y) }
    private func line(y: CGFloat) -> some View { Rectangle().fill(Theme.line).placed(x: 28, y: y, width: 319, height: 1) }

    private func field(_ text: Binding<String>, _ name: Field, label: LocalizedStringKey, example: String, unit: String, isUnitFirst: Bool = false, height: CGFloat = 30) -> some View {
        TextField("", text: text, prompt: Text(verbatim: example).foregroundStyle(Theme.disabled))
            .padding(isUnitFirst ? .leading : .trailing, 5 + 9 * CGFloat(unit.count))
            .modifier(FieldStyle(height: height, inset: 10, isFocused: focus == name, isWrong: Self.field(of: problem) == name || name == .used && isTooMuch))
            .overlay(alignment: isUnitFirst ? .leading : .trailing) {
                Text(unit).style(.body).foregroundStyle(Theme.secondary).padding(.horizontal, 10).allowsHitTesting(false).accessibilityHidden(true)
            }
            .focused($focus, equals: name)
            .accessibilityLabel(Text(label))
    }

    private func removal(_ id: UUID) -> some View {
        Group {
            if confirms || isConfirming {
                RemovalChoice(onCancel: { confirms = false }, onRemove: { onRemove(id) })
            } else {
                Button { confirms = true } label: { Line(title: String(localized: "Supprimer cette bobine"), color: Theme.red, hasChevron: false) }
                    .buttonStyle(LineButtonStyle())
            }
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
    }

    // MARK: Filling in, saving

    private func fill() {
        if let example {
            (weight, used, name, price, full, problem) = (example.weight, example.used, example.name, example.price, example.full, example.problem)
        } else {
            showWeight()
            (name, price, full) = (spool?.name ?? "", Texts.field(spool?.price), Texts.field(spool?.full))
        }
        focus = example?.focus ?? .weight
    }

    private func showWeight() {
        guard case .edit(let spool, _) = purpose else { return }
        weight = Texts.field(spool.remaining.rounded())
        shownWeight = weight
    }

    /// The remaining weight of the spool, if nobody touched the field: it keeps its decimals, and it is not a correction.
    private var untouched: Double? {
        guard case .edit(let spool, _) = purpose, weight == shownWeight else { return nil }
        return spool.remaining
    }

    private func save() {
        do {
            onSave(try SpoolEntry(name: name, weight: weight, untouched: untouched, full: full, price: price, used: used))
        } catch {
            problem = error
            focus = Self.field(of: error)
        }
    }

    private static func field(of problem: SpoolEntry.Problem?) -> Field? {
        switch problem {
        case nil: nil
        case .weight: .weight
        case .used, .usedTooMuch: .used
        case .full, .noFull, .fullTooSmall: .full
        case .price: .price
        }
    }

    private static func message(_ problem: SpoolEntry.Problem) -> Text {
        switch problem {
        case .weight: Text("Écris un poids en grammes, par exemple 640.")
        case .noFull: Text("Ajoute le poids de départ pour calculer le coût.")
        case .fullTooSmall: Text("Poids de départ plus petit que le poids restant.")
        case .full: Text("Écris un poids en grammes, par exemple 1000.")
        case .price: Text("Écris un prix, par exemple 20.")
        case .used, .usedTooMuch: Text("Écris des grammes, par exemple 28+20+10.")   // too much: the button is already off, and the help line says so
        }
    }
}

/// Which spool we speak of. Read only: neither chevron nor outline.
struct SpoolKindCard: View {
    let kind: SpoolKind
    /// How the app knows it. Nil: a spool holder, which has no sensor.
    var detail: String?

    var body: some View {
        HStack(spacing: 11) {
            SpoolDot(kind: kind, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(Texts.name(kind)).style(.value)
                Text(detail ?? String(localized: "Réglé sur l'écran de l'imprimante")).style(.detail).foregroundStyle(Theme.detail)
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(width: Theme.cardWidth, height: 62, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// "Cancel" and "Delete", in place of the red button.
struct RemovalChoice: View {
    var title: LocalizedStringKey = "Supprimer"
    let onCancel: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onCancel) { Text("Annuler").style(.body).frame(maxWidth: .infinity) }
            Rectangle().fill(Theme.line).frame(width: 1, height: 24)
            Button(action: onRemove) { Text(title).style(.value).foregroundStyle(Theme.red).frame(maxWidth: .infinity) }
        }
        .buttonStyle(LineButtonStyle())
    }
}

// MARK: Rows of spools

/// A 52-point row: the colour, two texts, and a chevron if it opens a page.
struct SpoolRow: View {
    let kind: SpoolKind
    let title: String
    let detail: String
    /// The second line is something to do, not a weight.
    var isDetailAction = false
    /// Its place, in a pill.
    var place: String?
    /// Before the chevron.
    var action: String?
    var hasChevron = true

    var body: some View {
        HStack(spacing: 10) {
            SpoolDot(kind: kind, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).style(.value)
                Text(detail).style(isDetailAction ? .small : .smallRegular).foregroundStyle(isDetailAction ? Theme.text : Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let place {
                Text(verbatim: place).style(.number).fixedSize().padding(.horizontal, 5).frame(minWidth: 20, minHeight: 18, maxHeight: 18).background { Capsule().fill(Theme.pill) }
            }
            if let action { Text(action).style(.body).fixedSize() }
            if hasChevron { IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary) }
        }
        .padding(.horizontal, 12)
        .frame(width: 323, height: 52)
        .background { RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous).fill(Theme.raised) }
        .contentShape(Rectangle())
    }
}

/// Rows every 60. Too long, the list stops right under a name: one can see that it goes on.
struct Rows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let height: CGFloat
    /// The height of all the rows, when they are not all the same.
    var full: CGFloat?
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        ScrollView { LazyVStack(spacing: 8) { ForEach(items, content: row) } }
            .scrollIndicators(.never)
            .scrollDisabled((full ?? RowsHeight.full(items.count)) <= height)
            .frame(width: 323, height: height)
    }
}

enum RowsHeight {
    static func full(_ count: Int) -> CGFloat { max(0, CGFloat(count) * 60 - 8) }
    static func fitting(_ count: Int, in space: CGFloat) -> CGFloat { full(count) <= space ? full(count) : max(0, ((space - 30) / 60).rounded(.down)) * 60 + 30 }

    /// The same thing, with the height of each row.
    static func full(_ heights: [CGFloat]) -> CGFloat { max(0, heights.reduce(-8) { $0 + $1 + 8 }) }
    static func fitting(_ heights: [CGFloat], in space: CGFloat) -> CGFloat {
        guard full(heights) > space else { return full(heights) }
        var top: CGFloat = 0, shown: CGFloat = 30
        for height in heights where top + 30 <= space { (shown, top) = (top + 30, top + height + 8) }
        return shown
    }
}

extension View {
    /// The small grey sentence under a card.
    func pageNote(y: CGFloat) -> some View {
        style(.smallRegular).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.85).placed(y: y, width: Theme.cardWidth, alignment: .top)
    }
}

// MARK: My spools

/// The one on the printer, then the others. Nothing to tick: a spool comes back in place when the printer announces it.
struct SpoolListScreen: View {
    /// What the printer announces. Nil: nothing.
    let kind: SpoolKind?
    let inPlace: SpoolShelf.InPlace
    /// With an AMS or several spool holders, each occupied place and the name of its pill. Only one: the page is the one of a machine with a single spool.
    var places: [(name: String, state: PlaceState)] = []
    /// All of them, the most recently used first.
    let spools: [FilamentSpool]
    let height: CGFloat
    /// Nil: the one of the printer, to save.
    var onSpool: (UUID?) -> Void = { _ in }
    /// A place to link.
    var onPlace: (PlaceState) -> Void = { _ in }
    var onBack: () -> Void = {}

    private var mounted: FilamentSpool? { if case .one(let spool) = inPlace { spool } else { nil } }
    private var unsaved: SpoolKind? { if case .unsaved = inPlace { kind } else { nil } }

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Mes bobines"), back: onBack)
            if places.count > 1 { several } else { single }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    // MARK: Several places

    /// The two cards scroll together: both half full, one could not see which one goes on.
    @ViewBuilder private var several: some View {
        let mounted = places.compactMap { if case .one(let spool) = $0.state.link { spool.id } else { nil } }
        let others = spools.filter { !mounted.contains($0.id) }
        let first = RowsHeight.full(places.count) + 49.5, second = RowsHeight.full(others.count) + 49.5
        let full = first + (others.isEmpty ? 0 : 8 + second), space = height - 39 - Theme.contentTop
        // Too long, the page stops 30 under the top of a row: right under a name.
        let tops = places.indices.map { 37.5 + 60 * CGFloat($0) } + others.indices.map { first + 8 + 37.5 + 60 * CGFloat($0) }
        let shown = full <= space ? full : tops.map { $0 + 30 }.last { $0 <= space } ?? space
        ScrollView {
            VStack(spacing: 8) {
                card("Sur l'imprimante", height: first) { ForEach(places, id: \.state.id) { row($0.name, $0.state) } }
                if !others.isEmpty { card("Dans ta bibliothèque", height: second) { ForEach(others) { row($0) } } }
            }
        }
        .scrollIndicators(.never)
        .scrollDisabled(full <= space)
        .frame(width: Theme.cardWidth, height: shown)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        .placed(y: Theme.contentTop)
        note.pageNote(y: Theme.contentTop + shown + 9)
    }

    private func card<Rows: View>(_ title: LocalizedStringKey, height: CGFloat, @ViewBuilder rows: () -> Rows) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: Theme.cardWidth, height: height).card()
            Text(title).style(.body).foregroundStyle(Theme.secondary).padding(.leading, 16).padding(.top, 11)
            VStack(spacing: 8, content: rows).padding(.leading, 12).padding(.top, 37.5)
        }
    }

    @ViewBuilder private func row(_ name: String?, _ place: PlaceState) -> some View {
        switch place.link {
        case .one(let spool):
            Button { onSpool(spool.id) } label: { SpoolRow(kind: spool.kind, title: Texts.title(spool), detail: Texts.left(spool), place: name) }
                .accessibilityLabel(Text(verbatim: Texts.list(name, Texts.spoken(spool))))
        case .unsaved, .several:
            let isSeveral = place.link == .several
            Button { onPlace(place) } label: {
                SpoolRow(kind: place.kind, title: Texts.name(place.kind), detail: isSeveral ? String(localized: "Choisir") : String(localized: "Enregistrer"), isDetailAction: true, place: name)
            }
            .accessibilityElement(children: .combine)
        case .unknown:
            // The announcement is brand new: the spool is there, the app is not looking for it yet.
            SpoolRow(kind: place.kind, title: Texts.name(place.kind), detail: String(localized: "Non enregistrée"), place: name, hasChevron: false).accessibilityElement(children: .combine)
        }
    }

    // MARK: Only one

    @ViewBuilder private var single: some View {
        let others = spools.filter { $0.id != mounted?.id }, hasFirst = mounted != nil || unsaved != nil
        let top: CGFloat = hasFirst ? 155.5 : Theme.contentTop
        let list = RowsHeight.fitting(others.count, in: height - 39 - top - 49.5)
        if hasFirst {
            Color.clear.frame(width: Theme.cardWidth, height: 101.5).card().placed(y: Theme.contentTop)
            title("Sur l'imprimante", y: 57)
            Group {
                if let mounted { row(mounted) } else if let unsaved { newRow(unsaved) }
            }
            .placed(x: 26, y: 83.5)
        }
        if !others.isEmpty {
            Color.clear.frame(width: Theme.cardWidth, height: list + 49.5).card().placed(y: top)
            title("Dans ta bibliothèque", y: top + 11)
            Rows(items: others, height: list, row: row).placed(x: 26, y: top + 37.5)
        }
        if hasFirst || !others.isEmpty {
            note.pageNote(y: others.isEmpty ? 156.5 : top + list + 58.5)
        } else {
            note.style(.body).foregroundStyle(Theme.secondary).frame(width: Theme.cardWidth, height: height - 60).card().placed(y: Theme.contentTop)
        }
    }

    private var note: Text { Text("Une bobine s'enregistre quand elle est sur l'imprimante.") }

    private func title(_ text: LocalizedStringKey, y: CGFloat) -> some View { Text(text).style(.body).foregroundStyle(Theme.secondary).placed(x: 30, y: y) }

    private func row(_ spool: FilamentSpool) -> some View {
        Button { onSpool(spool.id) } label: { SpoolRow(kind: spool.kind, title: Texts.title(spool), detail: Texts.left(spool)) }
            .accessibilityLabel(Text(verbatim: Texts.spoken(spool)))
    }

    private func newRow(_ kind: SpoolKind) -> some View {
        Button { if let place = places.first { onPlace(place.state) } else { onSpool(nil) } } label: {
            SpoolRow(kind: kind, title: Texts.name(kind), detail: String(localized: "Non enregistrée"), action: String(localized: "Enregistrer"))
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Which one is in place?

enum SpoolQuestion: Hashable {
    /// Several identical spools: the app cannot know.
    case identical
    /// The app guessed the wrong one. Or, in an AMS slot, no identical one is free: it may be another one, or a new one.
    case notThisOne
    /// The setting was changed on the printer.
    case oneOfMine
}

/// Three blocks, shown or not: the identical ones, a new one, the others of the same material. One click is enough, with no button to confirm.
struct SpoolQuestionScreen: View {
    let question: SpoolQuestion
    let kind: SpoolKind
    let identical: [FilamentSpool]
    let sameMaterial: [FilamentSpool]
    /// The place we speak of and its module, "Slot 2" and "AMS 2 Pro". Nil: the only spool of the machine.
    var place: String?
    var module: String?
    /// "slot 1", for a spool already linked elsewhere. Choosing it moves it.
    var elsewhere: (FilamentSpool) -> String? = { _ in nil }
    let height: CGFloat
    var onPick: (FilamentSpool) -> Void = { _ in }
    var onNew: () -> Void = {}
    var onBack: () -> Void = {}

    private static let top: CGFloat = 116
    /// Around the last list: its title and its margin, then the note.
    private static let titled: CGFloat = 49.5, untitled: CGFloat = 24, foot: CGFloat = 39

    var body: some View {
        let hasFirst = question != .oneOfMine
        // Four identical ones at most, fewer if room is needed to see that others follow.
        let rest = sameMaterial.isEmpty ? 0 : 8 + Self.titled + min(RowsHeight.full(sameMaterial.count), 90)
        let space = min(232, height - Self.foot - Self.top - 72 - rest)
        let first = identical.isEmpty ? 0 : identical.count > 4 && space == 232 ? space : RowsHeight.fitting(identical.count, in: space)
        let new = Self.top + 12 + (identical.isEmpty ? 0 : first + 8)
        let second = hasFirst ? new + 60 : Self.top, frame = hasFirst ? Self.titled : Self.untitled
        let list = RowsHeight.fitting(sameMaterial.count, in: height - Self.foot - second - frame)
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Laquelle est en place ?"), trailing: place, back: onBack)
            SpoolKindCard(kind: kind, detail: module).placed(y: Theme.contentTop)
            if hasFirst {
                Color.clear.frame(width: Theme.cardWidth, height: new + 52 - Self.top).card().placed(y: Self.top)
                if !identical.isEmpty { Rows(items: identical, height: first, row: row).placed(x: 26, y: Self.top + 12) }
                Button(action: onNew) {
                    HStack(spacing: 0) {
                        Text("Enregistrer une nouvelle bobine").style(.body)
                        Spacer(minLength: 0)
                        IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 11)
                    .frame(width: 323, height: 40)
                    .overlay { RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
                    .contentShape(Rectangle())
                }
                .placed(x: 26, y: new)
            }
            if !sameMaterial.isEmpty {
                Color.clear.frame(width: Theme.cardWidth, height: list + frame).card().placed(y: second)
                if hasFirst { Text("C'est une de mes bobines").style(.body).foregroundStyle(Theme.secondary).placed(x: 30, y: second + 11) }
                Rows(items: sameMaterial, height: list, row: row).placed(x: 26, y: second + frame - 12)
                Text("Elle deviendra \(Texts.plainName(kind)).").pageNote(y: second + list + frame + 9)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    private func row(_ spool: FilamentSpool) -> some View {
        let use = elsewhere(spool) ?? Texts.lastUse(spool)
        return Button { onPick(spool) } label: {
            SpoolRow(kind: spool.kind, title: Texts.title(spool), detail: Texts.list(Texts.weight(spool), use), hasChevron: spool.isEmpty)
        }
        .accessibilityLabel(spool.isEmpty ? Text("\(Texts.spoken(spool)), donner son poids") : Text("\(Texts.spoken(spool)), \(use), dire que c'est elle"))
    }
}
