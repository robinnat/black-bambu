import BlackBambuCore
import SwiftUI

/// Lights up in 350 ms, goes off in 600: when the panel opens, and when the connection is lost.
struct LightSwitch<Content: View>: View {
    let isOn: Bool
    var fadeOut: TimeInterval = 0.6
    @ViewBuilder let content: (Bool) -> Content
    @Environment(\.isPanelVisible) private var isVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLive) private var isLive
    @State private var isLit = false

    var body: some View {
        content(isLive ? isLit : isOn)
            .onAppear { set(isOn && isVisible) }
            .onChange(of: isOn && isVisible) { _, on in set(on) }
    }

    private func set(_ on: Bool) {
        withAnimation(reduceMotion || !isVisible ? nil : on ? .easeOut(duration: 0.35) : .easeInOut(duration: fadeOut)) { isLit = on }
    }
}

/// The background of the home screen, arrow included: an almost plain grey down to the floor, then the black of the panel behind the first card.
struct HomeGlow: View {
    let isOn: Bool
    var fadeOut: TimeInterval = 0.6
    /// The floor, in the frame of the panel: 8 above the first card.
    var floor: CGFloat = 262
    /// The grid of the logo, only behind a drawn printer.
    var hasGrid = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        let ground = floor + Theme.arrowHeight, height = ground + 112
        LightSwitch(isOn: isOn, fadeOut: fadeOut) { lit in
            LinearGradient(stops: [
                .init(color: Color(hex: 0x3A3A3A), location: 0), .init(color: Color(hex: 0x343434), location: ground / height), .init(color: Theme.background, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: height)
            .overlay(alignment: .top) { grid(ground).opacity(hasGrid ? 1 : 0).animation(.easeInOut(duration: 0.25), value: hasGrid) }
            .frame(maxHeight: .infinity, alignment: .top)
            .opacity(lit ? 1 : 0)
        }
    }

    /// It fades out under the title, then before the shadow of the machine: the shadow stays in one piece.
    private func grid(_ ground: CGFloat) -> some View {
        HomeGrid(scale: scale).fill(.white.opacity(0.06)).frame(height: ground)
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 40 / ground), .init(color: .black, location: 84 / ground),
                    .init(color: .black, location: 1 - 92 / ground), .init(color: .clear, location: 1 - 16 / ground),
                ], startPoint: .top, endPoint: .bottom)
            }
    }
}

/// Ten squares across the width, centred, without a line stuck to the edge. Solid bands of 1 point, laid on the pixels of the screen.
private struct HomeGrid: Shape {
    let scale: CGFloat

    func path(in rect: CGRect) -> Path {
        let step = rect.width / 10
        func snapped(_ line: CGFloat) -> CGFloat { ((line - 0.5) * scale).rounded() / scale }
        return Path { p in
            for i in 1..<10 { p.addRect(CGRect(x: rect.minX + snapped(CGFloat(i) * step), y: rect.minY, width: 1, height: rect.height)) }
            for i in 1..<Int((rect.height / step).rounded(.up)) { p.addRect(CGRect(x: rect.minX, y: rect.minY + snapped(CGFloat(i) * step), width: rect.width, height: 1)) }
        }
    }
}

/// The printer under its light, at the asked place and size. Off, only a silhouette is left.
struct LitPrinter: View {
    let machine: Machine
    let state: PanelState
    let printerWidth: CGFloat
    let foot: CGFloat
    @Environment(\.isPanelVisible) private var isVisible
    @Environment(\.isCovered) private var isCovered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LightSwitch(isOn: !state.dimmed) { lit in
            GeometryReader { geo in
                PrinterDrawing(machine: machine, pose: .init(state), lit: lit, playing: isVisible && !isCovered && state.isMoving && !reduceMotion)
                    .frame(width: printerWidth * PrinterStage.width(state.drawnView), height: printerWidth * PrinterStage.frame.height)
                    .opacity(lit ? 1 : PrinterStage.dimOpacity)
                    .position(x: geo.size.width / 2, y: foot + printerWidth * (PrinterStage.frame.foot - PrinterStage.frame.height / 2))
            }
        }
        .accessibilityHidden(true)
    }
}
