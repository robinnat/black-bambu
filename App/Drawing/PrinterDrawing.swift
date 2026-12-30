import BlackBambuCore
import SceneKit
import SwiftUI

struct PrinterDrawing: View {
    let machine: Machine
    let pose: PrinterPose
    var lit = true
    var playing = false
    /// False: a still image, for captures and previews.
    @Environment(\.isLive) private var isLive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isLive {
                LiveDrawing(machine: machine, pose: pose, lit: lit, playing: playing, animated: !reduceMotion).id(machine)
            } else {
                GeometryReader { geo in
                    Image(nsImage: Self.still(machine: machine, pose: pose, lit: lit, moving: playing, size: geo.size)).resizable()
                }
            }
        }
        .accessibilityHidden(true)
    }

    @MainActor
    static func still(machine: Machine, pose: PrinterPose, lit: Bool, moving: Bool, size: CGSize) -> NSImage {
        let stage = PrinterStage(machine: machine)
        stage.setLit(lit, duration: 0)
        stage.apply(pose, animated: false)
        if moving { stage.freezeMidMove() }
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice())
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
        // Rendered at 4x then reduced: sharp edges at 2x.
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: size.width * 4, height: size.height * 4), antialiasingMode: .multisampling4X)
        image.size = size
        return image
    }
}

private struct LiveDrawing: NSViewRepresentable {
    let machine: Machine
    let pose: PrinterPose
    let lit: Bool
    let playing: Bool
    let animated: Bool

    final class StageView: SCNView {
        var stage: PrinterStage?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> StageView {
        let view = StageView(frame: .zero)
        let stage = PrinterStage(machine: machine)
        view.stage = stage
        view.scene = stage.scene
        view.pointOfView = stage.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.rendersContinuously = false
        stage.apply(pose, animated: false)
        stage.setLit(lit, duration: 0)
        return view
    }

    func updateNSView(_ view: StageView, context: Context) {
        view.stage?.apply(pose, animated: animated)
        view.stage?.setLit(lit, duration: !animated ? 0 : lit ? 0.35 : 0.6)
        view.stage?.setPlaying(playing)
        view.isPlaying = playing   // panel closed or print stopped: no frame is worked out any more
    }
}
