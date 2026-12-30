import BlackBambuCore
import SwiftUI

/// Measures, in points, and colours. What each one is for: docs/DESIGN.md.
enum Theme {
    static let width: CGFloat = 375
    /// Two heights only: a print, and everything else.
    static let printHeight: CGFloat = 544
    static let homeHeight: CGFloat = 488
    static let arrowHeight: CGFloat = 8
    static let corner: CGFloat = 14
    static let cardCorner: CGFloat = 8
    static let fieldCorner: CGFloat = 7
    static let margin: CGFloat = 14
    static let cardWidth: CGFloat = 347
    /// Under the header.
    static let contentTop: CGFloat = 46

    static let background = Color(hex: 0x141414)
    static let card = Color(hex: 0x242424)
    static let raised = Color(hex: 0x333333)
    static let line = Color(hex: 0x3A3A3A)
    static let track = Color(hex: 0x404040)
    static let off = Color(hex: 0x4A4A4A)
    static let wire = Color(hex: 0x5A5A5A)
    static let text = Color(hex: 0xF4F4F4)
    static let secondary = Color(hex: 0xA6A6A6)
    static let detail = Color(hex: 0xBDBDBD)
    static let disabled = Color(hex: 0x7C7C7C)
    /// Behind the image of the file, everywhere.
    static let plate = LinearGradient(colors: [Color(hex: 0x8A8A88), Color(hex: 0x686866)], startPoint: .top, endPoint: .bottom)
    /// Behind a part in a mid grey, which would blend into the other one.
    static let darkPlate = LinearGradient(colors: [Color(hex: 0x545452), Color(hex: 0x3C3C3A)], startPoint: .top, endPoint: .bottom)
    static let pill = Color(hex: 0x1C1C1C)
    static let green = Color(hex: 0xA5F960)
    static let amber = Color(hex: 0xFFC24B)
    static let red = Color(hex: 0xFF6259)
    /// Only the number of a temperature that rises to its target, or comes back down.
    static let heating = Color(hex: 0xFF8F3F)
    static let cooling = Color(hex: 0x6DB8FF)
    static let onGreen = Color(hex: 0x16210B)
    static let onLight = Color(hex: 0x17120F)
}

/// The text styles. Figtree is a variable font whose default weight is Light:
/// the weight is always asked for, never left to the file.
enum TextStyle: Hashable {
    case bigTitle, percent, percentSign, title, value, body, detail, small, smallRegular, tile, number, numberRegular, numberExt

    var size: CGFloat {
        switch self {
        case .bigTitle: 22
        case .percent: 26
        case .percentSign, .title: 15
        case .value: 14
        case .body, .tile: 13
        case .detail: 12.5
        case .small, .smallRegular: 12
        case .number, .numberRegular: 11
        case .numberExt: 10
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .bigTitle: 27
        case .percent: 30
        case .percentSign, .title, .value, .body, .tile: 18
        case .detail: 17
        case .small, .smallRegular: 16
        case .number, .numberRegular, .numberExt: 14
        }
    }

    var weight: Int {
        switch self {
        case .bigTitle, .percent, .title, .value, .tile, .number, .numberExt: 600
        case .percentSign, .small: 500
        case .body, .detail, .smallRegular, .numberRegular: 400
        }
    }

    var tracking: CGFloat {
        switch self {
        case .bigTitle: -0.2
        case .percent: -0.3
        default: 0
        }
    }
}

@MainActor
enum Figtree {
    private static let descriptor: CTFontDescriptor? = {
        guard let url = Bundle.main.url(forResource: "Figtree", withExtension: "ttf") else { return nil }
        return (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    }()
    private static var fonts: [TextStyle: CTFont] = [:]

    /// macOS thickens light text on a dark background: "Regular" looks like a 500 weight.
    /// Set for this app only, at launch, without writing anything in its settings.
    static func useTrueWeights() { UserDefaults.standard.register(defaults: ["AppleFontSmoothing": 0]) }

    /// Nil if the file is missing: the system font takes over.
    static func font(_ style: TextStyle) -> CTFont? {
        if let font = fonts[style] { return font }
        guard let descriptor else { return nil }
        let weightAxis = 0x7767_6874   // "wght"
        let attributes = [kCTFontVariationAttribute: [weightAxis: style.weight]] as CFDictionary
        let font = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(descriptor, attributes), style.size, nil)
        fonts[style] = font
        return font
    }

    /// The room a text takes on one line.
    static func width(_ text: String, _ style: TextStyle) -> CGFloat {
        let font = font(style) ?? CTFontCreateUIFontForLanguage(.system, style.size, nil)!
        return NSAttributedString(string: text, attributes: [.font: font, .tracking: style.tracking]).size().width.rounded(.up)
    }

    /// The height of a line as the font gives it.
    static func naturalLine(_ style: TextStyle) -> CGFloat {
        guard let font = font(style) else { return style.size * 1.2 }
        return CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
    }
}

extension TextStyle {
    @MainActor var font: Font { Figtree.font(self).map(Font.init) ?? .system(size: size, weight: weight == 400 ? .regular : weight == 500 ? .medium : .semibold) }
}

private struct StyledText: ViewModifier {
    let style: TextStyle

    func body(content: Content) -> some View {
        let extra = style.lineHeight - Figtree.naturalLine(style)
        content
            .font(style.font)
            .tracking(style.tracking)
            .lineSpacing(max(0, extra))
            .padding(.vertical, extra / 2)
            .offset(y: style.size > 20 ? -0.5 : 0.5)   // the alignment of the mock-ups, to half a point
    }
}

extension View {
    func style(_ style: TextStyle) -> some View { modifier(StyledText(style: style)) }

    /// Places a block at a position measured from the top left corner of the panel.
    func placed(x: CGFloat = Theme.margin, y: CGFloat, width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .topLeading) -> some View {
        frame(width: width, height: height, alignment: alignment).offset(x: x, y: y)
    }

    /// A pill laid on the drawing, the preview or the video.
    func pill(_ shape: some InsettableShape = Capsule()) -> some View {
        background {
            // Two solid shapes: a stroked outline leaves a small vertical line at each end.
            shape.fill(Theme.off)
            shape.inset(by: 1).fill(Theme.pill)
        }
    }

    func card() -> some View { background { RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).fill(Theme.card) } }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init?(hexString: String?) {
        guard let hexString, let v = UInt32(hexString, radix: 16) else { return nil }
        self.init(hex: v)
    }
}

/// The colour of a filament, with what it takes to stay readable on a dark background.
struct FilamentPaint: Equatable {
    var color: Color
    var luminance: Double
    /// 0.299 R + 0.587 G + 0.114 B, out of 255.
    var brightness: Double

    init?(_ spool: Spool) { self.init(hex: spool.colorHex, isTransparent: spool.isTransparent) }

    init?(hex: String?, isTransparent: Bool) {
        guard let hex, let v = UInt32(hex, radix: 16) else { return nil }
        func linear(_ shift: UInt32) -> Double {
            let c = Double(v >> shift & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
        brightness = 0.299 * Double(v >> 16 & 0xFF) + 0.587 * Double(v >> 8 & 0xFF) + 0.114 * Double(v & 0xFF)
        color = Color(hex: v).opacity(isTransparent ? 0.3 : 1)
        if isTransparent { (luminance, brightness) = (luminance * 0.3, brightness * 0.3) }
    }

    /// The number written on it: the shade that contrasts the most.
    var ink: Color { (luminance + 0.05) / 0.058 > 1.05 / (luminance + 0.05) ? Theme.onLight : .white }
    /// A dark filament disappears on the card: it needs an outline in the `disabled` grey.
    var needsOutline: Bool { brightness < 45 }
    /// The outline of a colour dot.
    var rim: Color { needsOutline ? Theme.disabled : .white.opacity(0.22) }
}

extension FilamentPaint? {
    var rim: Color { self?.rim ?? .white.opacity(0.22) }
}

private struct LiveKey: EnvironmentKey { static let defaultValue = true }
private struct VisibleKey: EnvironmentKey { static let defaultValue = true }
private struct CoveredKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// False in captures: the 3D drawing becomes a still image.
    var isLive: Bool {
        get { self[LiveKey.self] }
        set { self[LiveKey.self] = newValue }
    }
    /// False when the panel is closed: nothing moves any more.
    var isPanelVisible: Bool {
        get { self[VisibleKey.self] }
        set { self[VisibleKey.self] = newValue }
    }
    /// True when a secondary page is laid on top: the drawing stops, the light stays.
    var isCovered: Bool {
        get { self[CoveredKey.self] }
        set { self[CoveredKey.self] = newValue }
    }
}
