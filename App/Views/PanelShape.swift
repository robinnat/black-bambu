import SwiftUI

/// The panel and its small arrow, in a single path so that the outline follows both.
struct PanelShape: Shape {
    /// Position of the arrow from the left edge.
    var arrowX: CGFloat

    func path(in rect: CGRect) -> Path {
        let top = rect.minY + Theme.arrowHeight
        let body = Path(
            roundedRect: CGRect(x: rect.minX, y: top, width: rect.width, height: rect.height - Theme.arrowHeight),
            cornerRadius: Theme.corner, style: .continuous
        )
        let x = rect.minX + arrowX
        var arrow = Path()
        arrow.move(to: CGPoint(x: x - 13, y: top + 1))
        arrow.addLine(to: CGPoint(x: x - 13, y: top))
        arrow.addQuadCurve(to: CGPoint(x: x - 7.4, y: top - 2.6), control: CGPoint(x: x - 9.6, y: top))
        arrow.addLine(to: CGPoint(x: x - 2.4, y: top - 7))
        arrow.addQuadCurve(to: CGPoint(x: x + 2.4, y: top - 7), control: CGPoint(x: x, y: top - 9))
        arrow.addLine(to: CGPoint(x: x + 7.4, y: top - 2.6))
        arrow.addQuadCurve(to: CGPoint(x: x + 13, y: top), control: CGPoint(x: x + 9.6, y: top))
        arrow.addLine(to: CGPoint(x: x + 13, y: top + 1))
        arrow.closeSubpath()
        return body.union(arrow)
    }
}

/// The background shared by all pages. The top never moves: only the bottom follows `height`.
struct PanelFrame<Content: View>: View {
    let height: CGFloat
    var arrowX: CGFloat = Theme.width / 2
    /// The grey gradient of the home screen. The other pages keep the plain background.
    var hasGlow = false
    var glowFloor: CGFloat = 262
    /// It fades with the page, or slowly when the connection is lost.
    var glowFadeOut: TimeInterval = 0.25
    var hasGrid = false
    @ViewBuilder var content: Content

    var body: some View {
        let shape = PanelShape(arrowX: arrowX)
        ZStack(alignment: .topLeading) { content }
            .frame(width: Theme.width, height: height, alignment: .topLeading)
            .padding(.top, Theme.arrowHeight)
            .background { HomeGlow(isOn: hasGlow, fadeOut: glowFadeOut, floor: glowFloor, hasGrid: hasGrid) }
            .background(Theme.background)
            .overlay { shape.stroke(.white.opacity(0.14), lineWidth: 2).allowsHitTesting(false) }   // the outer half is cut off: 1 pt visible
            .clipShape(shape)
            .foregroundStyle(Theme.text)
            .environment(\.colorScheme, .dark)
    }
}
