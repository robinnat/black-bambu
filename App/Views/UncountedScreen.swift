import BlackBambuCore
import SwiftUI

// The finished prints no spool has paid for (docs/DESIGN.md): a row on "Your spool", and the page where one ticks those to withdraw.

/// "3 prints not counted", their weight, a chevron.
struct UncountedLine: View {
    let prints: [UncountedPrint]

    var body: some View {
        let grams = prints.reduce(0) { $0 + $1.grams }
        HStack(spacing: 6) {
            Text(Texts.uncounted(prints.count)).style(.body)
            Spacer(minLength: 0)
            Text(Texts.grams(grams)).style(.body).foregroundStyle(Theme.secondary)
            IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary)
        }
        .lineLimit(1)
        .frame(width: 319, height: 32)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(Texts.uncounted(prints.count), Texts.spokenGrams(grams))))
    }
}

/// Nothing is ticked in advance: they may come from two identical spools, or be already counted in a weight typed since.
struct UncountedScreen: View {
    let spool: FilamentSpool
    /// From the most recent to the oldest.
    let prints: [UncountedPrint]
    let height: CGFloat
    /// The file image of each print, if the app could read it.
    var image: (JobRecord) -> FileImage? = { _ in nil }
    var onSubtract: (Set<UUID>) -> Void = { _ in }
    var onBack: () -> Void = {}
    @State var checked: Set<UUID> = []

    private var chosen: [UncountedPrint] { prints.filter { checked.contains($0.id) } }
    private var grams: Double { chosen.reduce(0) { $0 + $1.grams } }
    private var rest: SpoolRest? { SpoolRest(spool.remaining, minus: grams) }

    var body: some View {
        // Date of the last entry unknown: the sentence warns, but no row can say it.
        let mayBeCounted = prints.contains { $0.isBeforeEntry != false }
        let top: CGFloat = mayBeCounted ? 100.5 : 83.5
        let rows = prints.map(UncountedRow.height)
        let list = RowsHeight.fitting(rows, in: height - 108 - top), end = top + list
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Impressions non comptées"), trailing: Texts.title(spool), trailingWidth: 200, back: onBack)
            Color.clear.frame(width: Theme.cardWidth, height: end + 94 - Theme.contentTop).card().placed(y: Theme.contentTop)
            Text("Coche ce qu'il faut retirer de cette bobine.").style(.body).foregroundStyle(Theme.secondary).placed(x: 30, y: 57)
            if mayBeCounted {
                Text("Celles d'avant ta dernière saisie sont peut-être déjà comptées.").style(.smallRegular).foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85).placed(x: 30, y: 76, width: 315)
            }
            Rows(items: prints, height: list, full: RowsHeight.full(rows), row: row).placed(x: 26, y: top)
            total.placed(x: 30, y: end + 9.5)
            Button { onSubtract(Set(chosen.map(\.id))) } label: { Text("Retirer \(Texts.grams(grams))") }
                .buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
                .disabled(!canSubtract)
                .accessibilityLabel(Text("Retirer \(Texts.spokenGrams(grams)) de \(Texts.title(spool))"))
                .placed(x: 28, y: end + 38, width: 319)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onChange(of: checked) { AccessibilityNotification.Announcement(spokenTotal).post() }
    }

    private var canSubtract: Bool {
        switch rest {
        case nil, .tooMuch: false
        case .left, .empty: true
        }
    }

    @ViewBuilder private var total: some View {
        Group {
            switch rest {
            case nil: RestText(sentence: String(localized: "Il reste \(Texts.grams(spool.remaining))"), grams: Texts.grams(spool.remaining))
            case .tooMuch: Text("Il ne reste que \(Texts.grams(spool.remaining)) sur cette bobine.").style(.detail).foregroundStyle(Theme.red).padding(.top, 1)
            case let rest?: RestText(rest: rest)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenTotal))
    }

    private var spokenTotal: String {
        let left = Texts.spokenGrams(spool.remaining)
        return switch rest {
        case nil: String(localized: "Il reste \(left)")
        case .tooMuch: String(localized: "Il ne reste que \(left) sur cette bobine.")
        case let rest?: Texts.spoken(rest)
        }
    }

    private func row(_ print: UncountedPrint) -> some View {
        let isOn = Binding { checked.contains(print.id) } set: { if $0 { checked.insert(print.id) } else { checked.remove(print.id) } }
        return Toggle(isOn: isOn) { UncountedRow(print: print, image: image(print.job)) }.toggleStyle(RowToggleStyle(height: UncountedRow.height(print)))
            .accessibilityLabel(Text(verbatim: Texts.spoken(print)))
    }
}

private struct UncountedRow: View {
    let print: UncountedPrint
    let image: FileImage?

    /// Between the image and the circle to tick.
    private static let width: CGFloat = 227

    /// What does not fit on one line takes two: the result is never cut.
    private static func details(_ print: UncountedPrint) -> [String] {
        let line = Texts.detail(print)
        return Figtree.width(line, .smallRegular) <= width ? [line] : Texts.details(print)
    }

    static func height(_ print: UncountedPrint) -> CGFloat { 52 + 16 * CGFloat(details(print).count - 1) }

    var body: some View {
        RecordRow(title: print.job.name ?? "-", details: Self.details(print)) {
            JobThumbnail(job: print.job, image: image, size: 36)
        } value: {
            if print.job.isEstimate { EstimateText(value: Texts.grams(print.grams)) } else { Text(Texts.grams(print.grams)).style(.value) }
        }
    }
}

/// Thumbnail of 36, name and grams, then a smaller line, or two.
struct RecordRow<Picture: View, Value: View>: View {
    let title: String
    let details: [String]
    @ViewBuilder let picture: Picture
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 10) {
            picture
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(title).style(.value).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    value.fixedSize()
                }
                ForEach(Array(details.enumerated()), id: \.offset) { Text($1).style(.smallRegular).foregroundStyle(Theme.secondary).lineLimit(1) }
            }
        }
    }
}

/// The whole row ticks and unticks. Ticked: like a chosen printer.
private struct RowToggleStyle: ToggleStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous)
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                configuration.label
                if configuration.isOn {
                    IconView(icon: .ok, size: 16).foregroundStyle(Theme.green)
                } else {
                    Circle().strokeBorder(Theme.disabled, lineWidth: 1.5).frame(width: 16, height: 16)
                }
            }
            .padding(.horizontal, 12)
            .frame(width: 323, height: height)
            .background { shape.fill(Theme.raised) }
            .overlay { if configuration.isOn { shape.strokeBorder(Theme.green, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
