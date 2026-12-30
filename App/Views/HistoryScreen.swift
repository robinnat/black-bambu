import BlackBambuCore
import SwiftUI

/// The prints seen by the app (docs/DESIGN.md).
struct HistoryScreen: View {
    let jobs: [JobRecord]
    let printerName: String?
    let height: CGFloat
    var image: (JobRecord) -> FileImage? = { _ in nil }
    var onSummary: () -> Void = {}
    var onBack: () -> Void = {}

    var body: some View {
        // The summary takes the top place, as soon as there is a print to count.
        let top = jobs.isEmpty ? Theme.contentTop : 100
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Historique"), trailing: printerName, back: onBack)
            if !jobs.isEmpty {
                Button(action: onSummary) {
                    HStack(spacing: 8) {
                        Text("Bilan du mois").style(.body)
                        Spacer(minLength: 0)
                        Text(Texts.prints(MonthSummary(jobs, month: Date()).count)).style(.body).foregroundStyle(Theme.secondary)
                        IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(width: Theme.cardWidth, height: 46)
                    .card()
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(QuietButtonStyle())
                .placed(y: Theme.contentTop)
            }
            Group {
                if jobs.isEmpty {
                    EmptyJobs(title: String(localized: "Aucune impression pour l'instant"))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(jobs) { job in
                                JobRow(job: job, image: image(job))
                                if job.id != jobs.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 12).frame(height: 0, alignment: .top).zIndex(1) }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
            .frame(width: Theme.cardWidth, height: height - top - 39)
            .card()
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .placed(y: top)
            HistoryNote(height: height)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
    }
}

/// What fills the card when there is nothing to show.
struct EmptyJobs: View {
    let title: String
    var hasHint = true

    var body: some View {
        VStack(spacing: 0) {
            IconView(icon: .history, size: 26).foregroundStyle(Theme.secondary).frame(width: 52, height: 52).background { Circle().fill(Theme.background) }
            Text(title).style(.title).padding(.top, 14)
            if hasHint { Text("Tes prochaines impressions s'afficheront ici.").style(.body).foregroundStyle(Theme.detail).padding(.top, 4) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Under the last card of the page.
struct HistoryNote: View {
    let height: CGFloat

    var body: some View {
        Text("Black Bambu note les impressions quand elle est ouverte.")
            .style(.smallRegular)
            .foregroundStyle(Theme.secondary)
            .placed(y: height - 30, width: Theme.cardWidth, alignment: .top)
    }
}

private struct JobRow: View {
    let job: JobRecord
    let image: FileImage?

    var body: some View {
        let dots = ColorDots(job.filaments)
        HStack(spacing: 11) {
            JobThumbnail(job: job, image: image)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(job.name ?? "-").style(.value).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Texts.day(job.day)).style(.detail).foregroundStyle(Theme.secondary).fixedSize()
                }
                .frame(height: 18)
                HStack(spacing: 5) {
                    ResultIcon(result: job.result, size: 14)
                    Text(Texts.result(job.result)).style(.detail).foregroundStyle(job.result == .failed ? Theme.red : Theme.text)
                    Spacer(minLength: 8)
                    Text(job.duration.map(Texts.duration) ?? "-").style(.detail).foregroundStyle(Theme.secondary)
                }
                .frame(height: 18)
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        if !dots.isEmpty { dots }
                        Text(Texts.filament(job)).style(.detail).foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(Texts.spokenFilament(job)))
                    HStack(spacing: 3.5) {
                        if job.cost != nil, job.isEstimate { Text("environ").foregroundStyle(Theme.secondary) }
                        Text(job.cost.map(Texts.money) ?? "-")
                    }
                    .style(.detail)
                    .fixedSize()
                }
                .lineLimit(1)
                .frame(height: 18)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 72)
        .contentShape(Rectangle())
        .help(Text(verbatim: "\(job.name ?? "-")\n\(Texts.span(job))\n\(String(localized: "Coût du filament seulement"))"))
        .accessibilityElement(children: .combine)
    }
}

struct ResultIcon: View {
    let result: JobRecord.Result
    let size: CGFloat

    var body: some View {
        switch result {
        case .finished: IconView(icon: .ok, size: size).foregroundStyle(Theme.green)
        case .failed: IconView(icon: .alert, size: size).foregroundStyle(Theme.red)
        case .cancelled: IconView(icon: .cancelled, size: size).foregroundStyle(Theme.secondary)
        case .unknown, .running: IconView(icon: .unknown, size: size).foregroundStyle(Theme.secondary)
        }
    }
}
