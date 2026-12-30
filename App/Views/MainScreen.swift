import BlackBambuCore
import SwiftUI

/// The main page: a print, or the home screen. What each page answers is in docs/DESIGN.md.
struct MainScreen: View {
    let state: PanelState
    var onRepair: (PanelState.Repair) -> Void = { _ in }
    var onSettings: () -> Void = {}
    var onFilament: () -> Void = {}
    var onHistory: () -> Void = {}
    var onSpools: () -> Void = {}
    var onCamera: () -> Void = {}
    var onLight: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPanelVisible) private var isVisible
    @Environment(\.isCovered) private var isCovered
    /// Panel closed, the page changes at once: nothing moves when it opens again.
    private var isStill: Bool { reduceMotion || !isVisible }

    var body: some View {
        let print = PrintLayout(hasBanner: state.banner != nil, hasVideo: state.video != nil, hasTwoNozzles: state.hasTwoNozzles)
        ZStack(alignment: .topLeading) {
            if state.isPrint {
                Color.clear.frame(width: Theme.cardWidth, height: print.card).card().placed(y: print.top)
            }
            scene(print)
            video(print)
            if state.isPrint {
                PrintPage(state: state, layout: print, onFilament: onFilament).transition(.opacity)
            } else {
                HomePage(state: state, onRepair: onRepair, onFilament: onFilament, onHistory: onHistory).transition(.opacity)
            }
            // 8 from the edge of the preview or the video. On the home screen of the large machines, under the pill of the bed.
            let buttons = state.isPrint ? print.top + 8 : state.video != nil || state.isDrawnSmall ? 54 : state.hasTwoNozzles ? 78 : 82
            if state.camera != .hidden {
                CameraButton(camera: state.camera, isPrint: state.isPrint, action: onCamera).placed(x: 325, y: buttons).transition(.opacity)
            }
            if let light = state.light {
                LightButton(light: light, action: onLight).placed(x: state.camera == .hidden ? 325 : 289, y: buttons).transition(.opacity)
            }
            MainHeader(title: state.title, signal: state.signal, hasSpools: state.printerName != nil, hasHistory: state.isPrint,
                       onSpools: onSpools, onHistory: onHistory, onSettings: onSettings)
        }
        .frame(width: Theme.width, alignment: .topLeading)
        .animation(isStill ? nil : .easeInOut(duration: 0.25), value: state.video != nil)
        .animation(isStill ? nil : .easeInOut(duration: 0.2), value: print)
        .animation(isStill ? nil : .easeInOut(duration: 0.2), value: state.buttons)
        .onChange(of: state.lightNote) {
            if let note = $1 { AccessibilityNotification.Announcement(note).post() }
        }
        .animation(isStill ? nil : .easeInOut(duration: 0.25), value: state.isPrint)
    }

    /// A single 3D view for the two pages: it changes place and size, without lighting up again.
    private func scene(_ print: PrintLayout) -> some View {
        // On the home screen the scene goes down to the message card; the foot of the machine is 22 higher.
        let home: CGFloat = state.message.button == nil ? 270 : 320
        return ZStack(alignment: .topLeading) {
            if state.isPrint { plate(print).transition(.opacity) }
            if state.printerName != nil, let machine = state.machine, !state.isPrint || state.preview == nil {
                LitPrinter(
                    machine: machine, state: state, printerWidth: state.isPrint ? print.printer(machine) : 164,
                    foot: state.isPrint ? print.preview - print.foot : home - 22)
                    .placed(x: state.isPrint ? Theme.margin : 0, y: state.isPrint ? print.top : 0,
                            width: state.isPrint ? Theme.cardWidth : Theme.width, height: state.isPrint ? print.preview : home)
                    .transition(.opacity)
            }
        }
        .animation(isStill ? nil : .easeInOut(duration: 0.2), value: state.preview)
        // Under the video, the drawing stays in place but stops: on the way back, the light is already on.
        .environment(\.isCovered, isCovered || state.video != nil)
        .opacity(state.video != nil && !state.isPrint ? 0 : 1)
    }

    /// The background of the preview, and the image of the file when it is there. Never clipped with the 3D view: from home to print,
    /// SwiftUI would leave the clip where the home screen was (`BlackBambuCaptures <folder> transitions`).
    private func plate(_ print: PrintLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
        return ZStack {
            LinearGradient(colors: [Color(hex: 0x343434), Color(hex: 0x2E2E2E)], startPoint: .top, endPoint: .bottom)
            PlateGrid()   // in the same place as behind the part: nothing jumps when its image arrives
            if let image = state.preview {
                FilePreview(image: image, pill: state.namePill, buttons: state.buttons, height: print.preview).transition(.opacity)
            }
        }
        .frame(width: Theme.cardWidth, height: print.preview)
        .clipShape(shape)
        .overlay { shape.strokeBorder(state.preview == nil ? Theme.line : .white.opacity(0.16), lineWidth: 1) }
        .placed(y: print.top)
    }

    /// The video takes the place of the preview, or of the scene on the home screen: the frame is filled, the image cropped to its centre.
    @ViewBuilder private func video(_ print: PrintLayout) -> some View {
        if let image = state.video {
            let shape = RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
            Color.clear
                .overlay { Image(decorative: image.picture, scale: 2).resizable().interpolation(.high).aspectRatio(contentMode: .fill) }
                .clipShape(shape)
                .overlay { shape.strokeBorder(Theme.line, lineWidth: 1) }
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel(Text("Image de la caméra"))
                .placed(y: state.isPrint ? print.top : Theme.contentTop, width: Theme.cardWidth, height: state.isPrint ? print.preview : 216)
                .transition(isStill ? .identity : .opacity.animation(.easeInOut(duration: 0.2)))
        }
    }
}

/// A card for the print: the preview, the progress and its three lines. Another one for the printer.
/// The banner takes the place of the Speed card and 22 points of the preview; the video, that of the Speed card. The height of the panel does not change.
struct PrintLayout: Equatable {
    let hasBanner: Bool
    let hasVideo: Bool
    /// One more line of measures: the printer card takes 16 points from the preview.
    var hasTwoNozzles = false
    var top: CGFloat { hasBanner ? 122 : Theme.contentTop }
    var preview: CGFloat { (hasBanner ? 118 : hasVideo ? 194 : 140) - (hasTwoNozzles ? 16 : 0) }
    /// The fallback: the width of our drawing of the printer. At the end of a print, the tube of the A1 mini goes higher than everything else.
    func printer(_ machine: Machine) -> CGFloat {
        if hasTwoNozzles { return hasBanner ? 73 : 91 }
        return machine == .a1mini ? (hasBanner ? 82 : 98) : hasBanner ? 86 : 104
    }
    var foot: CGFloat { hasBanner ? 9 : 10 }
    var card: CGFloat { preview + 175 }
    /// The printer card.
    var details: CGFloat { top + card + 8 }
    var detailsHeight: CGFloat { hasTwoNozzles ? 123 : 107 }
}

extension PanelState.Tone {
    var color: Color {
        switch self {
        case .plain: Theme.text
        case .good: Theme.green
        case .waiting: Theme.amber
        case .bad: Theme.red
        case .off: Theme.secondary
        }
    }

    /// A print that moves on is green, even if its text stays white.
    var bar: Color { self == .plain ? Theme.green : self == .off ? Theme.disabled : color }
}

// MARK: Print

private struct PrintPage: View {
    let state: PanelState
    let layout: PrintLayout
    let onFilament: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let banner = state.banner { BannerCard(banner: banner).placed(y: Theme.contentTop).transition(.opacity) }
            if let pill = state.namePill {
                PieceName(pill: pill, image: layout.hasVideo ? nil : state.preview, widest: nameWidth, buttons: state.buttons, height: layout.preview)
                    .placed(y: layout.top)
            }
            progress
            if let note = state.lightNote ?? cameraNote {
                self.note(note)
            } else if state.isFileMissing, state.preview == nil {
                note(String(localized: "Fichier introuvable"), color: Theme.secondary, help: String(localized: "L'impression est suivie, sans image ni poids."))
            }
            rows
            printer.placed(y: layout.details)
            if !layout.hasBanner, !layout.hasVideo {
                IconCard(icon: .speed, label: String(localized: "Vitesse"), value: Texts.speed(state.report.speed), detail: state.report.speedPercent.map(Texts.percent), trailing: 12)
                    .placed(y: 484).transition(.opacity)
            }
        }
        .onChange(of: state.camera == .silent, initial: true) {
            if $1, let note = cameraNote { AccessibilityNotification.Announcement(note).post() }
        }
    }

    /// On the right of the percentage.
    private func note(_ text: String, color: Color = Theme.detail, help: String = "") -> some View {
        Text(text).style(.detail).foregroundStyle(color).lineLimit(1)
            .help(Text(verbatim: help))
            .placed(x: 119, y: layout.top + layout.preview + 15, width: 230, alignment: .topTrailing)
            .transition(.opacity)
    }

    /// The video has nothing to avoid. The drawing of the printer is in the middle: the pill stops before it.
    private var nameWidth: CGFloat {
        if layout.hasVideo || state.preview != nil { return PiecePlacement.nameWidest }
        return switch state.machine {
        case .a1mini: 130
        case .a1: 126
        case .a2l, .p3c, .h3c: 122
        case .p1p, .p1s, .p2s, .x1, .x1Carbon, .x1e, .x2d, .h2s, .h2d, .h2dPro, .h2c: 102
        case nil: PiecePlacement.nameWidest
        }
    }

    /// On the right of the percentage, outside the image. In grey: the print needs nobody.
    private var cameraNote: String? {
        switch state.camera {
        case .connecting: String(localized: "Connexion...")
        case .silent: String(localized: "La caméra ne répond pas.")
        case .hidden, .ready, .live: nil
        }
    }

    private var progress: some View {
        let y = layout.top + layout.preview
        let step = state.step
        return ZStack(alignment: .topLeading) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(state.percentText).style(.percent).contentTransition(.numericText())
                Text(verbatim: "%").style(.percentSign).foregroundStyle(Theme.secondary)
            }
            .animation(.default, value: state.percentText)
            .accessibilityHidden(true)   // the bar already says the progress
            .placed(x: 26, y: y + 7)
            ProgressBar(value: state.progress, color: step.tone.bar).placed(x: 26, y: y + 46, width: 323)
            HStack(spacing: 0) {
                if step.tone == .good { IconView(icon: .ok, size: 14).foregroundStyle(Theme.green).padding(.trailing, 4) }
                Text(step.text).style(.small).foregroundStyle(step.tone.color)
                if let detail = step.detail {
                    Text(" : \(detail)").style(.smallRegular).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                Text("Début \(state.startText)").style(.smallRegular).foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .placed(x: 26, y: y + 60, width: 323)
        }
    }

    /// What depends on the print, in the same card.
    private var rows: some View {
        let y = layout.top + layout.preview
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.line).placed(x: 26, y: y + 87, width: 323, height: 1)
            VStack(spacing: 0) {
                ForEach(state.rows, id: \.label) { ValueRow(label: $0.label, value: $0.value) }
            }
            .placed(x: 26, y: y + 95, width: 323)
        }
    }

    /// The printer card: the filament, and what the printer measures.
    private var printer: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.line).placed(x: 142, y: 10, width: 1, height: layout.detailsHeight - 20)
            Button(action: onFilament) {
                if state.hasTwoNozzles { TwoFilamentsColumn(state: state) } else { FilamentColumn(state: state) }
            }
            .buttonStyle(QuietButtonStyle())
            .placed(x: 0, y: 0, width: 142, height: layout.detailsHeight)
            measures
        }
        .frame(width: Theme.cardWidth, height: layout.detailsHeight, alignment: .topLeading)
        .card()
    }

    /// One line per measure the printer gives: the chamber and the fan are only there if they arrive.
    private var measures: some View {
        let report = state.report
        let nozzles = state.nozzles
        let count = (nozzles.isEmpty ? 2 : 3) + (report.chamber == nil ? 0 : 1) + (report.fanPercent == nil ? 0 : 1)
        let pitch: CGFloat = nozzles.isEmpty ? (count > 3 ? 23 : 34.5) : 86 / CGFloat(count - 1)
        return VStack(spacing: 0) {
            if nozzles.isEmpty {
                // A machine with tool holders says which one is working.
                let tool = state.takenTool.map { Texts.tool($0.number) }
                row(icon: .nozzle, label: tool ?? AttributedString(String(localized: "Buse")), pitch: pitch, spoken: Texts.spoken(report.nozzle)) { TemperatureText(temperature: report.nozzle) }
            }
            ForEach(nozzles, id: \.side) { nozzle in
                let role = state.role(nozzle)
                row(icon: .nozzle, label: AttributedString(nozzle.side == .left ? String(localized: "Gauche") : String(localized: "Droite")), pitch: pitch, isWorking: role == .working,
                    spoken: Texts.nozzle(nozzle.side, nozzle.temperature, isWorking: role == .working), isNamed: false) {
                    TemperatureText(temperature: nozzle.temperature, isResting: role == .resting)
                }
            }
            row(report.bed, icon: .plate, label: String(localized: "Plateau"), pitch: pitch)
            if let chamber = report.chamber { row(chamber, icon: .chamber, label: String(localized: "Caisson"), pitch: pitch) }
            if let fan = report.fanPercent {
                row(icon: .fan, label: AttributedString(String(localized: "Ventilateur")), pitch: pitch, spoken: String(localized: "\(fan) pour cent")) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: "\(fan)").style(.value)
                        Text(verbatim: "%").style(.body).foregroundStyle(Theme.secondary)
                    }
                }
            }
        }
        .placed(x: 157, y: nozzles.isEmpty ? 53.5 - pitch * CGFloat(count) / 2 : 18.5 - pitch / 2, width: 178)
    }

    private func row(_ t: Temperature, icon: Icon, label: String, pitch: CGFloat) -> some View {
        row(icon: icon, label: AttributedString(label), pitch: pitch, spoken: Texts.spoken(t)) { TemperatureText(temperature: t) }
    }

    /// - Parameters:
    ///   - isWorking: the working nozzle, when there are two.
    ///   - isNamed: the spoken sentence starts with the label.
    private func row<Value: View>(icon: Icon, label: AttributedString, pitch: CGFloat, isWorking: Bool = false, spoken: String, isNamed: Bool = true, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 0) {
            IconView(icon: icon).foregroundStyle(isWorking ? Theme.text : Theme.secondary).padding(.trailing, 8)
            // "Werkzeug 3" and "240 / 240 °C" are slightly too wide: the value stays whole, the label shrinks.
            Text(label).style(.body).foregroundStyle(isWorking ? Theme.text : Theme.secondary).minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            value().layoutPriority(1)
        }
        .lineLimit(1)
        .frame(height: pitch)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: isNamed ? Texts.list(String(label.characters), spoken) : spoken))
    }
}

/// A round button laid on the preview, the video or the drawing.
private struct RoundButton<Content: View>: View {
    let label: String
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content().foregroundStyle(Theme.secondary).frame(width: 28, height: 28).pill().contentShape(Circle())
        }
        .buttonStyle(QuietButtonStyle())
        .help(Text(verbatim: label))
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// The light of the printer. The bulb shows the announced state, filled when it is on.
private struct LightButton: View {
    let light: PrinterLight
    let action: () -> Void

    var body: some View {
        RoundButton(label: light.isOn ? String(localized: "Éteindre la lumière") : String(localized: "Allumer la lumière"), action: action) {
            if light.step == .waiting {
                SyncIcon(size: 16)
            } else if light.isOn {
                IconView(icon: .lightOn, size: 17).foregroundStyle(Theme.text)
            } else {
                IconView(icon: .lightOff, size: 17)
            }
        }
    }
}

/// The round button of the camera. It only changes what the app shows, never the printer.
private struct CameraButton: View {
    let camera: CameraFeed.State
    let isPrint: Bool
    let action: () -> Void

    var body: some View {
        RoundButton(label: label, action: action) {
            switch camera {
            case .connecting: SyncIcon(size: 16)
            case .live: IconView(icon: .close, size: 16).foregroundStyle(Theme.text)
            case .hidden, .ready, .silent: IconView(icon: .camera, size: 17)
            }
        }
    }

    private var label: String {
        switch camera {
        case .connecting: String(localized: "Connexion à la caméra")
        case .live: isPrint ? String(localized: "Revenir au fichier") : String(localized: "Revenir au dessin")
        case .hidden, .ready, .silent: String(localized: "Voir la caméra")
        }
    }
}

/// The pause or failure banner. Never a button: everything happens on the printer.
private struct BannerCard: View {
    let banner: PanelState.Banner

    var body: some View {
        HStack(spacing: 11) {
            IconView(icon: banner.icon, size: 19)
                .foregroundStyle(banner.isFailure ? Theme.red : Theme.amber)
                .frame(width: 32, height: 32)
                .background { Circle().fill(Theme.background) }
            VStack(alignment: .leading, spacing: 0) {
                Text(banner.title).style(.value).lineLimit(1)
                Text(banner.text).style(.detail).foregroundStyle(Theme.detail).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(width: Theme.cardWidth, height: 68)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// The whole column opens the Filament page.
private struct FilamentColumn: View {
    let state: PanelState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPanelVisible) private var isVisible

    var body: some View {
        let feeds = state.feeds
        let shown = feeds[0]
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                SignedLabel(text: String(localized: "Filament"), style: .body, hasSign: state.spoolSign != nil, spacing: 7.5, drop: 1)
                Spacer(minLength: 0)
                IconView(icon: .right, size: 13)
            }
            .foregroundStyle(Theme.secondary)
            .placed(x: 12, y: 10, width: 116)
            HStack(spacing: 10) {
                FilamentGlyph(label: shown.label, paint: FilamentPaint(shown.spool), isEmpty: shown.isEmpty, machine: state.machine)
                VStack(alignment: .leading, spacing: 0) {
                    Text(shown.isEmpty ? String(localized: "Vide") : shown.spool.material ?? "-")
                        .style(.value)
                        .foregroundStyle(shown.isEmpty && state.step.tone == .waiting ? Theme.amber : Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let missing = state.shortage {
                        // Someone is needed, but the print goes on: the bar and the stage stay as they are.
                        MissingText(grams: missing, tag: state.otherShortTag).fixedSize(horizontal: state.otherShortTag == nil, vertical: true).transition(.opacity)
                    }
                }
                .animation(reduceMotion || !isVisible ? nil : .easeInOut(duration: 0.2), value: state.shortage)
            }
            .placed(x: 12, y: 35, width: 124, height: 58, alignment: .leading)
        }
        .frame(width: 142, height: 107, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(String(localized: "Filament"), shown.label, shown.isEmpty ? String(localized: "Vide") : shown.spool.material, state.spoolSign, state.otherShortTag?.label, state.shortage.map(MissingText.spoken))))
        .accessibilityAddTraits(.isButton)
    }
}

/// The same column on a machine with two nozzles: one half for each, in its place. A white outline for the working spool.
private struct TwoFilamentsColumn: View {
    let state: PanelState

    var body: some View {
        let feeds = state.feeds, nozzles = state.nozzles
        // The card does not grow: what is missing takes the place of the two materials, which stay on the Filament page.
        let shortage = state.shortage.map { ShortageLine(grams: $0, tag: state.otherShortTag, style: .smallRegular) }
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                SignedLabel(text: String(localized: "Filament"), style: .body, hasSign: state.spoolSign != nil, spacing: 7.5, drop: 1)
                Spacer(minLength: 0)
                IconView(icon: .right, size: 13)
            }
            .foregroundStyle(Theme.secondary)
            .placed(x: 12, y: 10, width: 116)
            ForEach(Array(feeds.enumerated()), id: \.offset) { i, feed in
                let isResting = nozzles.indices.contains(i) && state.role(nozzles[i]) == .resting
                ZStack(alignment: .top) {
                    FilamentGlyph(label: feed.label, paint: FilamentPaint(feed.spool), isEmpty: feed.isEmpty, isOutlined: feed.isOutlined, machine: state.machine)
                    if shortage == nil {
                        Text(feed.isEmpty ? String(localized: "Vide") : feed.spool.material ?? "-")
                            .style(.tile)
                            .foregroundStyle(feed.isEmpty && state.step.tone == .waiting ? Theme.amber : isResting ? Theme.secondary : Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.top, 60)
                    }
                }
                .placed(x: i == 0 ? 12 : 70, y: 34, width: 58, height: 78, alignment: .top)
            }
            shortage.minimumScaleFactor(0.8).placed(x: 12, y: 97, width: 122, alignment: .top)
        }
        .frame(width: 142, height: 123, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list([String(localized: "Filament")] + zip(feeds, nozzles).flatMap { feed, nozzle in
            [Texts.nozzle(nozzle.side), feed.label, feed.isEmpty ? String(localized: "Vide") : feed.spool.material]
        } + [state.spoolSign, state.otherShortTag?.label, state.shortage.map(MissingText.spoken)])))
        .accessibilityAddTraits(.isButton)
    }
}

/// "About 40 g missing", in amber, on two lines.
struct MissingText: View {
    let grams: Int
    /// Before the first line, if it is not the spool shown next to it.
    var tag: PlaceTag?

    var body: some View {
        // A single sentence to translate: in Japanese, the weight is on the first line.
        let text = String(localized: "Il manque\nenviron \(Texts.grams(grams))")
        Group {
            if let tag {
                let lines = text.split(separator: "\n", maxSplits: 1)
                VStack(alignment: .leading, spacing: 0) {
                    // "8-Ext" is wide: the sentence tightens a little.
                    HStack(spacing: tag.label.count > 4 ? 3 : 5) {
                        tag
                        Text(verbatim: String(lines[0])).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    if lines.count > 1 { Text(verbatim: String(lines[1])).lineLimit(1).minimumScaleFactor(0.8) }
                }
            } else {
                Text(verbatim: text)
            }
        }
        .style(.detail)
        .foregroundStyle(Theme.amber)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.spoken(grams)))
    }

    static func spoken(_ grams: Int) -> String { String(localized: "il manque environ \(grams) grammes") }
}

/// "40 g missing", on one line, where "about" does not fit: the tooltip and VoiceOver say it.
struct ShortageLine: View {
    let grams: Int
    let tag: PlaceTag?
    var style = TextStyle.body

    var body: some View {
        HStack(spacing: 5) {
            tag
            Text("Il manque \(Texts.grams(grams))").style(style).foregroundStyle(Theme.amber).lineLimit(1)
        }
        .help(Text(verbatim: MissingText.spoken(grams)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(tag?.label, MissingText.spoken(grams))))
    }
}

// MARK: Home

private struct HomePage: View {
    let state: PanelState
    let onRepair: (PanelState.Repair) -> Void
    let onFilament: () -> Void
    let onHistory: () -> Void

    var body: some View {
        let message = state.message
        ZStack(alignment: .topLeading) {
            if let title = message.button, let repair = message.repair {
                VStack(alignment: .leading, spacing: 5) {
                    Text(message.title).style(.bigTitle)
                    Text(message.text).style(.body).foregroundStyle(Theme.detail).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 2)
                .frame(width: Theme.cardWidth, height: 104, alignment: .leading)
                .card()
                .accessibilityElement(children: .combine)
                .placed(y: 320)
                Button(title) { onRepair(repair) }.buttonStyle(GreenButtonStyle()).placed(y: 432, width: Theme.cardWidth)
            } else {
                let shown = state.hasLiveData ? state.report : PrinterReport()
                // Free places even with a three-digit target: the pill does not jump when heating starts.
                // The A1 and the enclosed machines take the whole width, only the top is left.
                // On the video, they go to the bottom, 8 from the edges.
                let pills: (nozzle: CGFloat, bed: CGFloat) = state.video != nil ? (226, 226) : state.isDrawnSmall ? (150, 186) : (46, 46)
                let inset: CGFloat = state.video == nil ? 0 : 8
                let bed = TemperaturePill(icon: .plate, label: String(localized: "Plateau"), temperature: shown.bed, dimmed: state.dimmed)
                if state.hasTwoNozzles {
                    HStack(spacing: 8) {
                        NozzlesPill(nozzles: state.nozzles, dimmed: state.dimmed)
                        Spacer(minLength: 0)
                        bed.fixedSize()
                    }
                    .placed(x: Theme.margin + inset, y: state.video == nil ? 42 : 226, width: Theme.cardWidth - 2 * inset)
                } else {
                    TemperaturePill(icon: .nozzle, label: String(localized: "Buse"), temperature: shown.nozzle, dimmed: state.dimmed)
                        .placed(x: Theme.margin + inset, y: pills.nozzle)
                    bed.placed(x: Theme.margin - inset, y: pills.bed, width: Theme.cardWidth, alignment: .topTrailing)
                }
                ZStack(alignment: .topLeading) {
                    Text(message.title).style(.bigTitle).placed(x: 0, y: 16)
                    Text(message.text).style(.body).foregroundStyle(Theme.detail).lineLimit(1).minimumScaleFactor(0.85).placed(x: 0, y: 48, width: 319, alignment: .leading)
                    if let status = message.status { Text(status).style(.detail).foregroundStyle(Theme.secondary).placed(x: 0, y: 73) }
                }
                .padding(.leading, 16)
                .frame(width: Theme.cardWidth, height: 104, alignment: .topLeading)
                .card()
                .accessibilityElement(children: .combine)
                .placed(y: 270)
                Button(action: onHistory) { LastJobCard(job: state.lastJob, image: state.lastImage) }.buttonStyle(QuietButtonStyle()).placed(y: 382)
                Button(action: onFilament) { FilamentCard(state: state) }.buttonStyle(QuietButtonStyle()).disabled(state.dimmed).placed(x: 251, y: 382)
            }
        }
    }
}

/// A temperature laid on the drawing of the printer.
private struct TemperaturePill: View {
    let icon: Icon
    let label: String
    let temperature: Temperature
    let dimmed: Bool

    var body: some View {
        HStack(spacing: 6) {
            IconView(icon: icon, size: 16).foregroundStyle(dimmed ? Theme.disabled : Theme.secondary)
            TemperatureText(temperature: temperature, dimmed: dimmed)
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(height: 28)
        .pill()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(label, Texts.spoken(temperature))))
    }
}

/// The two nozzles in a single pill: "L 27  R 31 °C". Too wide with the targets: without them, the colour still says what is heating.
private struct NozzlesPill: View {
    let nozzles: [NozzleFeed]
    let dimmed: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            pill(hasTargets: true)
            pill(hasTargets: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Texts.list(nozzles.map { Texts.nozzle($0.side, $0.temperature) })))
    }

    private func pill(hasTargets: Bool) -> some View {
        HStack(spacing: 6) {
            IconView(icon: .nozzle, size: 16).foregroundStyle(dimmed ? Theme.disabled : Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                ForEach(nozzles, id: \.side) { nozzle in
                    let t = nozzle.temperature
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(nozzle.side == .left ? "G" : "D").style(.body).foregroundStyle(dimmed ? Theme.disabled : Theme.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(verbatim: t.current.map { String(Int($0.rounded())) } ?? "-").style(.value).foregroundStyle(t.color(dimmed: dimmed))
                            if hasTargets, t.current != nil, let target = t.target, target > 0 {
                                Text(verbatim: "/ \(Int(target.rounded()))").style(.body).foregroundStyle(Theme.secondary)
                            }
                            if nozzle.side == .right, nozzles.contains(where: { $0.temperature.current != nil }) {
                                Text(verbatim: "°C").style(.body).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(height: 28)
        .pill()
    }
}

/// A 92-point card at the bottom of the home screen: label, chevron, content.
private struct HomeCard<Content: View>: View {
    let label: String
    let width: CGFloat
    var isActive = true
    var hasSign = false
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                SignedLabel(text: label, style: .smallRegular, hasSign: hasSign)
                Spacer(minLength: 0)
                if isActive { IconView(icon: .right, size: 13) }
            }
            .foregroundStyle(isActive ? Theme.secondary : Theme.disabled)
            .placed(x: 12, y: 7, width: width - 24, height: 16, alignment: .leading)
            content.placed(x: 12, y: 32, width: width - 24, height: 48, alignment: .leading)
        }
        .frame(width: width, height: 92, alignment: .topLeading)
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? .isButton : [])
    }
}

private struct LastJobCard: View {
    let job: JobRecord?
    let image: FileImage?

    var body: some View {
        HomeCard(label: String(localized: "Dernière impression"), width: 229) {
            if let job {
                HStack(spacing: 10) {
                    JobThumbnail(job: job, image: image, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(job.name ?? "-").style(.value).lineLimit(1)
                        HStack(spacing: 4) {
                            ResultIcon(result: job.result, size: 13)
                            Text(Texts.lastResult(job)).style(.detail).foregroundStyle(job.result == .failed ? Theme.red : Theme.detail).lineLimit(1).minimumScaleFactor(0.85)
                        }
                    }
                }
            } else {
                Text("Aucune pour l'instant").style(.detail).foregroundStyle(Theme.detail)
            }
        }
    }
}

private struct FilamentCard: View {
    let state: PanelState

    var body: some View {
        HomeCard(label: String(localized: "Filament"), width: 110, isActive: !state.dimmed, hasSign: state.spoolSign != nil) {
            if let unit = state.shownUnit {
                // One capsule per slot, a grey outline if it is empty.
                HStack(spacing: 4) {
                    ForEach(unit.shownSlots) { SpoolCapsule(isEmpty: $0.isEmpty == true, paint: FilamentPaint($0.spool)) }
                }
            } else if let external = state.externalSpools.first(where: { $0.side == state.activeExternalSide }) ?? state.externalSpools.first {
                HStack(spacing: 10) {
                    SpoolCapsule(isEmpty: false, paint: FilamentPaint(external.spool))
                    Text(external.spool.material ?? "-").style(.value).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityLabel(Text(verbatim: Texts.list(external.spool.material ?? "-", state.spoolSign)))
                }
            } else {
                Text(verbatim: "-").style(.value).foregroundStyle(state.dimmed ? Theme.disabled : Theme.text)
            }
        }
    }
}
