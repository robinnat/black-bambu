import BlackBambuCore
import SwiftUI

// MARK: Headers

/// The header of the main page: the name of the printer, Wi-Fi, spools, history during a print, settings.
struct MainHeader: View {
    let title: String
    let signal: PanelState.Signal?
    var hasSpools = false
    var hasHistory = false
    var onSpools: () -> Void = {}
    var onHistory: () -> Void = {}
    var onSettings: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            Text(title).style(.title).lineLimit(1).truncationMode(.tail).help(Text(verbatim: title))
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if let signal { SignalIcon(signal: signal) }
                if hasSpools { button(.filament, String(localized: "Mes bobines"), onSpools) }
                if hasHistory { button(.history, String(localized: "Historique"), onHistory).transition(.opacity) }
                button(.settings, String(localized: "Réglages"), onSettings)
            }
            .foregroundStyle(Theme.secondary)
        }
        .placed(y: 12, width: Theme.cardWidth, height: 24, alignment: .leading)
    }

    private func button(_ icon: Icon, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { IconView(icon: icon, size: 20).frame(width: 28, height: 28).contentShape(Rectangle()) }
            .buttonStyle(QuietButtonStyle())
            .padding(-4)
            .help(Text(verbatim: label))
            .accessibilityLabel(Text(verbatim: label))
    }
}

struct SignalIcon: View {
    let signal: PanelState.Signal

    var body: some View {
        Group {
            switch signal {
            case .off: IconView(icon: .wifiOff)
            case .syncing: SyncIcon()
            case .bars(let level): IconView(icon: level == .strong ? .wifi3 : level == .medium ? .wifi2 : .wifi1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    private var label: Text {
        switch signal {
        case .off: Text("Non connecté")
        case .syncing: Text("Synchronisation...")
        case .bars(let level): Text("Wi-Fi, \(level.rawValue) sur 3")
        }
    }
}

/// The header of a secondary page: the chevron and the title are a single button.
struct PageHeader: View {
    let title: String
    var trailing: String?
    var trailingWidth: CGFloat = 110
    let back: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                HStack(spacing: 8) {
                    IconView(icon: .left)
                    Text(title).style(.title).lineLimit(1)
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.leading, -4)
            .layoutPriority(1)
            .accessibilityLabel(Text("Retour, \(title)"))
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).style(.body).foregroundStyle(Theme.secondary).lineLimit(1).frame(maxWidth: trailingWidth, alignment: .trailing)
            }
        }
        .placed(y: 12, width: Theme.cardWidth, height: 24, alignment: .leading)
    }
}

// MARK: Cards

/// Label on the left, value on the right, read out in one go.
struct ValueRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Text(label).style(.body).foregroundStyle(Theme.secondary)
            Spacer(minLength: 0)
            Text(value).style(.value).lineLimit(1)
        }
        .frame(height: 24)
        .accessibilityElement(children: .combine)
    }
}

/// The 46-point card at the bottom: an icon in a circle, a label, a value, or a chevron if it opens a page.
struct IconCard: View {
    let icon: Icon
    let label: String
    var value: String?
    /// In grey, after the value.
    var detail: String?
    /// Before the chevron.
    var shortage: ShortageLine?
    var trailing: CGFloat = 14

    var body: some View {
        HStack(spacing: 10) {
            IconView(icon: icon).frame(width: 30, height: 30).background { Circle().fill(Theme.background) }
            Text(label).style(.body)
            Spacer(minLength: 0)
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value).style(.value)
                    if let detail { Text(detail).style(.body).foregroundStyle(Theme.secondary) }
                }
                .lineLimit(1)
            } else {
                shortage.padding(.trailing, -2)
                IconView(icon: .right, size: 14).foregroundStyle(Theme.secondary)
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, trailing)
        .frame(width: Theme.cardWidth, height: 46)
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The thin progress bar.
struct ProgressBar: View {
    var value: Double
    var color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
            let width = geo.size.width * min(1, max(0, value))
            shape.fill(Theme.track)
            // Never narrower than its corners, otherwise it gets squashed.
            if value > 0 { shape.fill(color).frame(width: max(6, width)) }
        }
        .frame(height: 6)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: value)
        .accessibilityElement()
        .accessibilityLabel(Text("Avancement"))
        .accessibilityValue(Text(Texts.percent(Int((value * 100).rounded()))))
    }
}

/// A temperature: "219" as the value, "/ 220 °C" in grey. Only the number takes the colour of what it is doing.
struct TemperatureText: View {
    let temperature: Temperature
    var dimmed = false
    /// The other nozzle is working: the number fades, unless it is heating or cooling.
    var isResting = false

    var body: some View {
        let t = Texts.temperature(temperature)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(t.current).style(.value).foregroundStyle(temperature.color(dimmed: dimmed, isResting: isResting))
            if !t.rest.isEmpty { Text(t.rest).style(.body).foregroundStyle(Theme.secondary) }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.spoken(temperature)))
    }
}

extension Temperature {
    /// The colour of the number.
    func color(dimmed: Bool = false, isResting: Bool = false) -> Color {
        if dimmed { return Theme.disabled }
        return switch trend {
        case .heating: Theme.heating
        case .cooling: Theme.cooling
        case .stable: isResting ? Theme.secondary : Theme.text
        }
    }
}

/// "about 640 g": an estimate, and called one.
struct EstimateText: View {
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3.5) {
            Text("environ").style(.body).foregroundStyle(Theme.secondary)
            Text(value).style(.value)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// What a withdrawal leaves on a spool.
enum SpoolRest: Equatable {
    case left(Double), empty
    /// More than there is: here is what there is.
    case tooMuch(Double)

    /// Nil: nothing to withdraw.
    init?(_ weight: Double, minus used: Double) {
        guard used > 0 else { return nil }
        self = switch SpoolEntry.left(weight, minus: used) {
        case nil: .tooMuch(weight)
        case 0: .empty
        case let left?: .left(left)
        }
    }
}

/// "660 g will be left", "It will be empty". The sentence is grey, the weight stands out. The weight goes where the translation puts it.
struct RestText: View {
    let sentence: String
    var grams: String?

    init(rest: SpoolRest) {
        switch rest {
        case .left(let g): self.init(sentence: String(localized: "Il restera \(Texts.grams(g))"), grams: Texts.grams(g))
        case .empty: self.init(sentence: String(localized: "Elle sera vide"))
        case .tooMuch(let g): self.init(sentence: String(localized: "\(Texts.grams(g)) au plus"))
        }
    }

    init(sentence: String, grams: String? = nil) { (self.sentence, self.grams) = (sentence, grams) }

    /// "698 g left of 1000 g". Two weights in the sentence: an invisible mark before the first one says which stands out, whatever the word order.
    init(remaining: Double, of full: Double?) {
        let left = "\u{2060}" + Texts.grams(remaining)
        self.init(sentence: full.map { String(localized: "Il reste \(left) sur \(Texts.grams($0))") } ?? String(localized: "Il reste \(left)"), grams: left)
    }

    private var text: AttributedString {
        var text = AttributedString(sentence)
        (text.font, text.foregroundColor) = (TextStyle.body.font, grams == nil ? Theme.text : Theme.secondary)
        if let range = grams.flatMap({ text.range(of: $0) }) { (text[range].font, text[range].foregroundColor) = (TextStyle.value.font, Theme.text) }
        return text
    }

    var body: some View { Text(text).style(.value).lineLimit(1) }
}

// MARK: Buttons and rows

/// A spool to save, or to point out. White, never amber: amber means that filament is missing.
struct SpoolSign: View {
    var body: some View { Circle().fill(Theme.text).frame(width: 7, height: 7).accessibilityHidden(true) }
}

/// A word, and the sign right after it, whatever its length. The sign always keeps its place: in Japanese, the word shrinks a little.
struct SignedLabel: View {
    let text: String
    let style: TextStyle
    let hasSign: Bool
    var spacing: CGFloat = 5
    var drop: CGFloat = 0

    var body: some View {
        HStack(spacing: spacing) {
            Text(verbatim: text).style(style).lineLimit(1).minimumScaleFactor(hasSign ? 0.8 : 1)
            if hasSign { SpoolSign().offset(y: drop).padding(.trailing, 2) }
        }
    }
}

/// The green button, grey when it cannot be used.
struct GreenButtonStyle: ButtonStyle {
    var height: CGFloat = 42
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .style(.value)
            .foregroundStyle(isEnabled ? Theme.onGreen : Theme.disabled)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).fill(isEnabled ? Theme.green : Theme.raised) }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// The style of clickable areas: they fade under the finger, but not when a page covers them.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}

/// A 44-point row in a settings card. It lights up when pressed.
struct LineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
            .background(configuration.isPressed ? Theme.raised : .clear)
            .contentShape(Rectangle())
    }
}

/// The content of a row: text, grey value, chevron.
struct Line<Leading: View>: View {
    let title: String
    var detail: String?
    var color = Theme.text
    var hasChevron = true
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 8) {
            leading
            Text(title).style(.body).foregroundStyle(color).lineLimit(1)
            Spacer(minLength: 0)
            if let detail { Text(detail).style(.body).foregroundStyle(Theme.secondary).lineLimit(1) }
            if hasChevron { IconView(icon: .right, size: 13).foregroundStyle(Theme.secondary) }
        }
    }
}

extension Line where Leading == EmptyView {
    init(title: String, detail: String? = nil, color: Color = Theme.text, hasChevron: Bool = true) {
        self.init(title: title, detail: detail, color: color, hasChevron: hasChevron) { EmptyView() }
    }
}

/// The switch of the mock-ups. The system one changes size from one version of macOS to the next, and loses its green
/// when the panel does not have the keyboard. For VoiceOver and the keyboard, it stays an ordinary switch.
struct SwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Theme.green : Theme.off)
                    .frame(width: 36, height: 21)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(Theme.text).padding(2) }
                    .animation(.easeOut(duration: 0.15), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// The thin line between two rows of a card: it lies on the row below, without taking any room.
struct Divider: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14).frame(height: 0, alignment: .top) }
}
