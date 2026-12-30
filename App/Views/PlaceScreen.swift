import BlackBambuCore
import SwiftUI

/// The spool linked to an AMS slot or a spool holder (docs/DESIGN.md): what the printer announces, the spool of the
/// person, and what the current print asks of it.
struct PlaceScreen: View {
    let panel: PanelState
    let place: PlaceState
    let spool: FilamentSpool
    let height: CGFloat
    var onSpool: () -> Void = {}
    var onNotThisOne: () -> Void = {}
    var onBack: () -> Void = {}

    private static let card: CGFloat = 116, first: CGFloat = 217.5

    var body: some View {
        let grams = place.use?.grams, missing = panel.shortage(at: place)
        let missingY = Self.first + (grams == nil ? 0 : 23)
        // The last line and its height: the card stops 8 lower. Without a print, 12 under the spool.
        let preparationY = grams != nil && panel.isPreparationMissing ? (missing == nil ? Self.first : missingY) + 20 : nil
        let end = preparationY.map { $0 + 24 } ?? (missing != nil ? missingY + 25 : grams != nil ? Self.first + 25 : Self.first)
        ZStack(alignment: .topLeading) {
            PageHeader(title: panel.longName(of: place.place), trailing: panel.printerName, back: onBack)
            SpoolKindCard(kind: place.kind, detail: panel.moduleName(of: place.place)).placed(y: Theme.contentTop)
            Color.clear.frame(width: Theme.cardWidth, height: end - Self.card).card().placed(y: Self.card)
            title
            Button(action: onNotThisOne) {
                HStack(spacing: 2) {
                    Text("Ce n'est pas elle ?").style(.smallRegular)
                    IconView(icon: .right, size: 12)
                }
                .foregroundStyle(Theme.secondary)
                .frame(height: 24)
                .contentShape(Rectangle())
            }
            .placed(x: 169, y: 123.5, width: 180, alignment: .topTrailing)
            Button(action: onSpool) { SpoolRow(kind: spool.kind, title: Texts.title(spool), detail: Texts.left(spool)) }
                .accessibilityLabel(Text(verbatim: Texts.spoken(spool)))
                .placed(x: 26, y: 153.5)
            if let grams {
                line(y: Self.first) {
                    Text("Cette impression").style(.body).foregroundStyle(Theme.secondary)
                } value: {
                    Text(Texts.grams(grams)).style(.value)
                }
            }
            if let missing {
                line(y: missingY) { Text("Il manque").style(.body) } value: { Text("environ \(Texts.grams(missing))").style(.body) }
                    .foregroundStyle(Theme.amber)
            }
            if let preparationY {
                Text("Préparation non comptée").style(.smallRegular).foregroundStyle(Theme.secondary).lineLimit(1).placed(x: 30, y: preparationY, width: 315, alignment: .leading)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    /// Only once, after the app has taken a spool back by itself: it may have got it wrong.
    @ViewBuilder private var title: some View {
        if place.isBack {
            IconView(icon: .ok, size: 14).foregroundStyle(Theme.green).accessibilityHidden(true).placed(x: 28, y: 129)
            Text("Reprise de ta bibliothèque").style(.smallRegular).foregroundStyle(Theme.secondary).placed(x: 46, y: 128)
        } else {
            Text("Ta bobine").style(.body).foregroundStyle(Theme.secondary).placed(x: 30, y: 127)
        }
    }

    private func line<Label: View, Value: View>(y: CGFloat, @ViewBuilder label: () -> Label, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 8) {
            label()
            Spacer(minLength: 0)
            value()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .placed(x: 30, y: y, width: 315, height: 18)
    }
}
