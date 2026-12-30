import BlackBambuCore
import SwiftUI

/// What happened to a spool (docs/DESIGN.md): what each print withdrew from it, and what the person wrote.
/// A page to read. No total: the remaining weight is the only truth, the list does not work it out again.
struct SpoolHistoryScreen: View {
    let spool: FilamentSpool
    /// From the most recent to the oldest.
    let events: [SpoolEvent]
    var uncounted: [UncountedPrint] = []
    /// One of its prints comes from a model whose weight leaves out the preparation.
    var isPreparationMissing = false
    let height: CGFloat
    var image: (JobRecord) -> FileImage? = { _ in nil }
    var onEdit: () -> Void = {}
    var onUncounted: () -> Void = {}
    var onBack: () -> Void = {}

    private static let card: CGFloat = 116

    var body: some View {
        let top = Self.card + (uncounted.isEmpty ? 37.5 : 73.5)
        let notes = [isPreparationMissing ? String(localized: "Le filament de préparation n'est pas compté.") : nil,
                     spool.hasOlderEntries ? String(localized: "Les saisies d'avant cette version ne sont pas détaillées.") : nil].compactMap { $0 }
        // The bottom sentence needs 39, and a second one 16. Otherwise the card can go down to the margin.
        let space = height - (notes.isEmpty ? 12 : 23 + 16 * CGFloat(notes.count)) - 12 - top
        let list = events.isEmpty ? min(120, space) : RowsHeight.fitting(events.count, in: space)
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Historique de la bobine"), back: onBack)
            Button(action: onEdit) { SpoolTitleCard(spool: spool) }
                .accessibilityLabel(Text("Modifier \(Texts.title(spool))"))
                .placed(y: Theme.contentTop)
            Color.clear.frame(width: Theme.cardWidth, height: top + list + 12 - Self.card).card().placed(y: Self.card)
            RestText(remaining: spool.remaining, of: spool.full).placed(x: 28, y: Self.card + 10.5)
            if !uncounted.isEmpty {
                Rectangle().fill(Theme.line).placed(x: 28, y: Self.card + 36, width: 319, height: 1)
                Button(action: onUncounted) { UncountedLine(prints: uncounted) }.placed(x: 28, y: Self.card + 37)
            }
            if events.isEmpty {
                Text("Ses impressions et tes saisies s'afficheront ici.").style(.body).foregroundStyle(Theme.secondary)
                    .frame(width: 323, height: list).placed(x: 26, y: top)
            } else {
                Rows(items: events, height: list, row: row).placed(x: 26, y: top)
            }
            ForEach(Array(notes.enumerated()), id: \.offset) { i, note in
                Text(verbatim: note).pageNote(y: top + list + 21 + 16 * CGFloat(i))
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    private func row(_ event: SpoolEvent) -> some View {
        RecordRow(title: Texts.title(event), details: [Texts.detail(event)]) {
            switch event.what {
            case .print(let job, _): JobThumbnail(job: job, image: image(job), size: 36)
            case .note(let note): NoteTile(kind: note.kind)
            }
        } value: {
            Text(Texts.grams(event)).style(.value)
        }
        .padding(.horizontal, 12)
        .frame(width: 323, height: 52)
        .background { RoundedRectangle(cornerRadius: Theme.fieldCorner, style: .continuous).fill(Theme.raised) }
        .contentShape(Rectangle())
        .help(Text(verbatim: Texts.title(event)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.spoken(event)))
    }
}

/// Which spool we speak of, and the entry of its page to correct.
private struct SpoolTitleCard: View {
    let spool: FilamentSpool

    var body: some View {
        HStack(spacing: 11) {
            SpoolDot(kind: spool.kind, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(Texts.title(spool)).style(.value)
                // Without a name, the first line already says it.
                if spool.name != nil { Text(Texts.name(spool.kind)).style(.detail).foregroundStyle(Theme.detail) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Text("Modifier").style(.body).fixedSize()
                IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: Theme.cardWidth, height: 62)
        .card()
        .contentShape(Rectangle())
    }
}

/// In place of the image of a print: the same tile, with what the person did.
private struct NoteTile: View {
    let kind: SpoolNote.Kind

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        let icon: Icon = switch kind {
        case .saved: .filament
        case .weight: .weight
        case .used: .entry
        }
        ZStack {
            shape.fill(Theme.background)
            shape.strokeBorder(Theme.line, lineWidth: 1)
            IconView(icon: icon, size: 18).foregroundStyle(Theme.secondary)
        }
        .frame(width: 36, height: 36)
    }
}
