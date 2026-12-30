import BlackBambuCore
import SwiftUI

/// The summary of a month (docs/DESIGN.md). Five numbers, and what they leave out.
struct SummaryScreen: View {
    let jobs: [JobRecord]
    let printerName: String?
    let height: CGFloat
    var now = Date()
    /// On this printer, the weight of a print leaves out the preparation.
    var isPreparationMissing = false
    var onBack: () -> Void = {}
    /// How many months back.
    @State private var back: Int

    init(jobs: [JobRecord], printerName: String?, height: CGFloat, now: Date = Date(), back: Int = 0, isPreparationMissing: Bool = false, onBack: @escaping () -> Void = {}) {
        (self.jobs, self.printerName, self.height, self.now, self.isPreparationMissing, self.onBack) = (jobs, printerName, height, now, isPreparationMissing, onBack)
        _back = State(initialValue: back)
    }

    var body: some View {
        let months = MonthSummary.months(jobs, now: now), index = max(0, months.count - 1 - back)
        let summary = MonthSummary(jobs, month: months[index])
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Bilan du mois"), trailing: printerName, back: onBack)
            HStack(spacing: 6) {
                Text(Texts.month(months[index])).style(.value).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                step(.left, String(localized: "Mois précédent"), isPossible: index > 0) { back += 1 }
                step(.right, String(localized: "Mois suivant"), isPossible: index < months.count - 1) { back -= 1 }
            }
            .padding(.leading, 14)
            .padding(.trailing, 9)
            .frame(width: Theme.cardWidth, height: 46)
            .card()
            .placed(y: Theme.contentTop)
            if summary.count == 0 {
                EmptyJobs(title: Texts.nothing(in: months[index]), hasHint: index == months.count - 1)
                    .frame(width: Theme.cardWidth, height: height - 139)
                    .card()
                    .placed(y: 100)
                HistoryNote(height: height)
            } else {
                VStack(spacing: 8) {
                    VStack(spacing: 0) {
                        row("Impressions") { Text(verbatim: "\(summary.count)").style(.value) }
                        Divider().zIndex(1)
                        row("Réussites", note: Texts.notJudged(summary)) { Text(Texts.successes(summary)).style(.value) }
                        Divider().zIndex(1)
                        row("Heures d'impression") { Text(summary.duration.map(Texts.duration) ?? "-").style(.value) }
                    }
                    .card()
                    VStack(spacing: 0) {
                        row("Filament") { estimate(summary.grams.map(Texts.grams)) }
                        Divider().zIndex(1)
                        row("Coût") { estimate(summary.cost.map(Texts.money)) }
                        Divider().zIndex(1)
                        Text(Texts.notes(summary, isPreparationMissing: isPreparationMissing).joined(separator: "\n"))
                            .style(.detail)
                            .foregroundStyle(Theme.detail)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                    .card()
                }
                .placed(y: 100, width: Theme.cardWidth)
            }
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }

    private func step(_ icon: Icon, _ label: String, isPossible: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            IconView(icon: icon, size: 16)
                .foregroundStyle(isPossible ? Theme.text : Theme.disabled)
                .frame(width: 30, height: 30)
                .background { Circle().fill(Theme.background) }
                .contentShape(Circle())
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(!isPossible)
        .help(Text(verbatim: label))
        .accessibilityLabel(Text(verbatim: label))
    }

    private func row<Value: View>(_ label: LocalizedStringKey, note: String? = nil, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).style(.body).foregroundStyle(Theme.secondary)
                if let note { Text(note).style(.smallRegular).foregroundStyle(Theme.secondary) }
            }
            Spacer(minLength: 0)
            value()
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: note == nil ? 44 : 58)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func estimate(_ value: String?) -> some View {
        if let value { EstimateText(value: value) } else { Text(verbatim: "-").style(.value) }
    }
}
