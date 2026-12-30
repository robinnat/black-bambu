import BlackBambuCore
import SwiftUI

/// The spool in place and its path to the toolhead (docs/DESIGN.md). With an AMS, two nozzles or tool holders, `SlotsPage`.
struct FilamentScreen: View {
    let state: PanelState
    let height: CGFloat
    /// The group open at first, for captures. Nil: the one of the working spool.
    var group: Int?
    var onAction: (Action) -> Void = { _ in }
    var onBack: () -> Void = {}

    /// Only shows what the app knows: neither "Load" nor "Unload", which are commands to the printer.
    enum Action { case save, later, ask(SpoolQuestion), edit(UUID), library, place(PlaceState) }

    private static let center = Theme.width / 2

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Filament"), trailing: state.printerName, back: onBack)
            Color.clear.frame(width: Theme.cardWidth, height: height - 114).card().placed(y: Theme.contentTop)
            if hasSlots {
                SlotsPage(state: state, height: height, picked: group, onPlace: { onAction(.place($0)) })
            } else if state.externalSpools.isEmpty {
                Text("L'imprimante n'a pas encore donné ses bobines.")
                    .style(.body)
                    .foregroundStyle(Theme.secondary)
                    .placed(y: Theme.contentTop, width: Theme.cardWidth, height: height - 114, alignment: .center)
            } else {
                alone(state.externalSpools[0])
            }
            Button { onAction(.library) } label: {
                IconCard(icon: .filament, label: String(localized: "Mes bobines"), shortage: hasSlots ? state.shortage.map { ShortageLine(grams: $0, tag: state.shortTag) } : nil)
            }
            .buttonStyle(QuietButtonStyle())
            .placed(y: height - 60)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    /// Several spools to show: those of the AMS units, the two external ones of a machine with two nozzles, or those of the tool holders.
    private var hasSlots: Bool { !state.spoolGroups.isEmpty || !state.tools.isEmpty }

    // MARK: Without an AMS

    /// A single spool, in large: the spool, its filament and the toolhead.
    @ViewBuilder private func alone(_ external: ExternalSpool) -> some View {
        let tall = height > 500
        let top: CGFloat = tall ? 92 : 84, headY: CGFloat = tall ? 322 : 286
        let paint = FilamentPaint(external.spool)
        let isLoaded = external.isInUse != false
        let thread = Path { p in
            let start = CGPoint(x: 154, y: top + 138), bend = CGPoint(x: Self.center, y: headY - (tall ? 18 : 12))
            let half = (bend.y - start.y) / 2
            p.move(to: start)
            p.addCurve(to: bend, control1: CGPoint(x: start.x, y: start.y + half), control2: CGPoint(x: bend.x, y: bend.y - half))
            p.addLine(to: CGPoint(x: Self.center, y: headY + SlotsPage.inlet))
        }
        spoolStatus
        Group {
            if isLoaded {
                ThreadView(path: thread, paint: paint, width: 3.2, unknown: Theme.wire)
            } else {
                thread.stroke(Theme.wire, lineWidth: 1.6)   // the spool is there, but its filament is not in the toolhead
            }
        }
        .accessibilityHidden(true)
        BigSpool(paint: paint).placed(x: 107, y: top)
        PrintHead(scale: aloneScale, machine: state.machine).placed(x: Self.center - PrintHead.grid.width * aloneScale / 2, y: headY)
        nozzleText.placed(x: 28, y: headY + 105 * aloneScale - 18, width: 120, alignment: .topLeading)
        // Centred in height on the spool, without ever going up under the link: it then grows downwards.
        Beside(center: top + 75, top: linkY.map { $0 - 4 + Self.linkHeight + 8 } ?? 0) {
            VStack(alignment: .leading, spacing: 12) {
                fact("Matière") { Text(external.spool.material ?? "-").style(.value).lineLimit(1).minimumScaleFactor(0.7) }
                spoolBlock
                if let grams = state.jobGrams {
                    VStack(alignment: .leading, spacing: 2) {
                        VStack(alignment: .leading, spacing: 3) {
                            fact("Cette impression") { Text(Texts.grams(grams)).style(.value) }
                            if let missing = state.shortage { MissingText(grams: missing) }
                        }
                        if state.isPreparationMissing { Text("Préparation\nnon comptée").style(.smallRegular).foregroundStyle(Theme.secondary) }
                    }
                }
            }
        }
        .placed(x: 245, y: 0, width: 114, height: height)
    }

    private static let linkHeight: CGFloat = 24
    /// Where the top link is: under the name of the spool, or in its place. Nil: no link.
    private var linkY: CGFloat? {
        switch state.spool {
        case .one: 76
        case .unsaved where state.hasSameMaterial: 57
        case .unsaved, .several, .unknown: nil
        }
    }

    /// At the top: what the app knows about this spool, and how to correct it if it is wrong.
    @ViewBuilder private var spoolStatus: some View {
        let isBack = state.isSpoolBack
        if isBack { IconView(icon: .ok, size: 14).foregroundStyle(Theme.green).accessibilityHidden(true).placed(x: 26, y: 58) }
        Group {
            switch state.spool {
            case .one where isBack: Text("Reprise de ta bibliothèque")
            case .unsaved(isLater: false): Text("Bobine non enregistrée").foregroundStyle(Theme.text)
            case .several where state.identicalSpools == 2: Text("Deux bobines identiques").foregroundStyle(Theme.text)
            case .several: Text("Bobines identiques").foregroundStyle(Theme.text)
            case .one, .unsaved, .unknown: Text("Bobine externe")
            }
        }
        .style(.smallRegular).foregroundStyle(Theme.secondary)
        .placed(x: isBack ? 44 : 28, y: 57)
        switch state.spool {
        case .one(let spool):
            let width: CGFloat = isBack ? 139 : 220
            Text(Texts.title(spool)).style(.value).lineLimit(1).placed(x: 347 - width, y: 56, width: width, alignment: .topTrailing)
            link("Ce n'est pas elle ?", .notThisOne)
        case .unsaved where state.hasSameMaterial:
            link("C'est une de mes bobines", .oneOfMine)
        case .unsaved, .several, .unknown:
            EmptyView()
        }
    }

    private func link(_ text: LocalizedStringKey, _ question: SpoolQuestion) -> some View {
        Button { onAction(.ask(question)) } label: {
            HStack(spacing: 2) {
                Text(text).style(.smallRegular)
                IconView(icon: .right, size: 12)
            }
            .foregroundStyle(Theme.secondary)
            .frame(height: Self.linkHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .placed(x: 149, y: (linkY ?? 0) - 4, width: 200, alignment: .topTrailing)
    }

    /// What is left, before the current print. Otherwise, in the same place, the way to tell the app.
    @ViewBuilder private var spoolBlock: some View {
        switch state.spool {
        case .one(let spool):
            Button { onAction(.edit(spool.id)) } label: {
                fact("Il reste", hasChevron: true) { EstimateText(value: Texts.grams(Grams.remaining(spool.remaining))) }.contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle())
        case .unsaved(isLater: false):
            VStack(spacing: 8) {
                Button("Enregistrer") { onAction(.save) }.buttonStyle(GreenButtonStyle(height: 32))
                Button { onAction(.later) } label: {
                    Text("Pas maintenant").style(.smallRegular).foregroundStyle(Theme.secondary).frame(width: 102, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.vertical, -6)
            }
            .frame(width: 102)
        case .unsaved:
            Button { onAction(.save) } label: {
                HStack(spacing: 9) {
                    Text("Enregistrer").style(.value)
                    IconView(icon: .right, size: 13).foregroundStyle(Theme.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle())
        case .several:
            Button("Choisir") { onAction(.ask(.identical)) }.buttonStyle(GreenButtonStyle(height: 32)).frame(width: 102)
        case .unknown:
            EmptyView()
        }
    }

    private func fact<Value: View>(_ label: LocalizedStringKey, hasChevron: Bool = false, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(label).style(.body)
                if hasChevron { IconView(icon: .right, size: 13) }
            }
            .foregroundStyle(Theme.secondary)
            value()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Parts

    /// Without an AMS, there is room to draw it in large.
    private var aloneScale: CGFloat { height > 500 ? 1 : 0.875 }

    /// At the height of the heater block.
    private var nozzleText: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Buse").style(.body).foregroundStyle(Theme.secondary)
            TemperatureText(temperature: state.hasLiveData ? state.report.nozzle : Temperature(current: nil, target: nil))
        }
        .accessibilityElement(children: .combine)
    }

}

/// Places its content centred on `center`, but never higher than `top`.
private struct Beside: Layout {
    let center: CGFloat, top: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = ProposedViewSize(width: bounds.width, height: nil)
        for view in subviews {
            view.place(at: CGPoint(x: bounds.minX, y: bounds.minY + max(top, center - view.sizeThatFits(size).height / 2)), proposal: size)
        }
    }
}

/// The loaded filament: round, lit from the top left. A dark filament has a grey outline instead of the light line.
struct ThreadView: View {
    let path: Path
    let paint: FilamentPaint?
    let width: CGFloat
    /// The colour of the line when the printer does not give the one of the filament.
    let unknown: Color

    var body: some View {
        ZStack {
            if let paint {
                if paint.needsOutline { path.stroke(Theme.disabled, lineWidth: width + 2) }
                path.stroke(paint.color, lineWidth: width)
                if !paint.needsOutline { path.offsetBy(dx: -0.6, dy: -0.4).stroke(.white.opacity(0.24), lineWidth: 1) }
            } else {
                path.stroke(unknown, lineWidth: width)
            }
        }
        .accessibilityHidden(true)
    }
}
