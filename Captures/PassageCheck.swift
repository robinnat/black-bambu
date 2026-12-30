import AppKit
import BlackBambuCore
import SceneKit
import SwiftUI

/// BlackBambuCaptures <folder> transitions: plays the changes from one screen to another, as in the panel, then compares the final image with the one of the same state drawn directly.
/// The other captures draw a state: they do not see what stays askew after a change. The images of the failed changes are kept in the folder.
@MainActor
enum PassageCheck {
    @MainActor @Observable final class Box {
        var state: PanelState
        var isOpen = true
        /// A page is open on top, the settings for instance.
        var isCovered = false
        init(_ state: PanelState) { self.state = state }
    }

    /// As in PanelView, with the real 3D view: that is what splits the page into several layers.
    private struct Page: View {
        let box: Box
        var body: some View {
            let state = box.state
            PanelFrame(height: state.height, hasGlow: state.hasGlow, glowFloor: state.glowFloor, hasGrid: state.hasGrid) {
                TimelineView(.periodic(from: .now, by: 20)) { _ in MainScreen(state: box.state) }
                    .frame(width: Theme.width, height: state.height, alignment: .topLeading)
                    .environment(\.isCovered, box.isCovered)
                    .opacity(box.isCovered ? 0 : 1)
                    .offset(x: box.isCovered ? -24 : 0)
            }
            .animation(box.isOpen ? .easeOut(duration: 0.18) : nil, value: box.isCovered)
            .animation(box.isOpen ? .easeInOut(duration: 0.25) : nil, value: state.height)
            .frame(maxHeight: .infinity, alignment: .top)
            .environment(\.isPanelVisible, box.isOpen)
            .environment(\.controlActiveState, .key)
        }
    }

    /// A window like the one of the panel, far from the screen.
    @MainActor private final class Panel {
        private let box: Box, window: CaptureWindow, host: NSHostingView<Page>

        init(_ state: PanelState) {
            box = Box(state)
            let size = NSSize(width: Theme.width, height: Theme.printHeight + Theme.arrowHeight)
            window = CaptureWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.appearance = NSAppearance(named: .darkAqua)
            host = NSHostingView(rootView: Page(box: box))
            host.sizingOptions = []
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.orderFrontRegardless()
        }

        func play(_ step: Step) {
            switch step {
            case .show(let state): box.state = state
            case .cover: box.isCovered = true
            case .uncover: box.isCovered = false
            case .close: window.orderOut(nil); box.isOpen = false
            case .open: host.layoutSubtreeIfNeeded(); box.isOpen = true; window.orderFrontRegardless()
            case .wait(let seconds): RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            }
        }

        func end() { window.orderOut(nil); window.contentView = nil }

        /// Without the 3D drawing, which macOS does not put in the image: its place is compared separately.
        func picture() -> NSBitmapImageRep {
            let size = host.bounds.size
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = size
            host.cacheDisplay(in: host.bounds, to: rep)
            return rep
        }

        func stages() -> [NSRect] {
            func find(_ view: NSView) -> [NSRect] { (view is SCNView ? [view.convert(view.bounds, to: host).integral] : []) + view.subviews.flatMap(find) }
            return find(host)
        }
    }

    enum Step { case show(PanelState), cover, uncover, close, open, wait(Double) }

    /// The share of the pixels that are not the same, in percent.
    private static func gap(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Double {
        guard let p = a.bitmapData, let q = b.bitmapData, a.bytesPerRow == b.bytesPerRow, a.pixelsHigh == b.pixelsHigh else { return 100 }
        var count = 0
        for y in 0..<a.pixelsHigh {
            for x in 0..<a.pixelsWide {
                let i = y * a.bytesPerRow + x * 4
                if (0..<4).contains(where: { abs(Int(p[i + $0]) - Int(q[i + $0])) > 6 }) { count += 1 }
            }
        }
        return Double(count) * 100 / Double(a.pixelsWide * a.pixelsHigh)
    }

    static func run(to folder: URL) -> Never {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func demo(_ name: String) -> PanelState { DemoStates.named(name)! }
        func bare(_ state: PanelState) -> PanelState { DemoStates.with(state) { $0.preview = nil } }
        func live(_ state: PanelState) -> PanelState { DemoStates.with(state) { $0.camera = FakeCamera.stand } }
        let home = demo("idle"), preparing = bare(demo("preparing")), zero = DemoStates.with(preparing) { $0.report.phase = .printing }, image = demo("print")
        let pause = demo("pause"), failed = demo("failed"), over = demo("finished"), lost = demo("unreachable")
        let bigHome = demo("home-h2d-full"), big = demo("print-h2d-compact"), bigPause = demo("print-h2d-compact-pause"), bigImage = demo("print-h2d")
        let beat = Step.wait(1), blink = Step.wait(0.1)
        let passages: [(String, [Step])] = [
            ("home, preparation", [.show(preparing)]),
            ("home, preparation, 0%", [.show(preparing), beat, .show(zero)]),
            ("home, preparation, 0%, image received", [.show(preparing), beat, .show(zero), beat, .show(image)]),
            ("home, preparation and 0% in quick succession", [.show(preparing), blink, .show(zero)]),
            ("home, preparation, image received during the change", [.show(preparing), blink, .show(image)]),
            ("home, print with its image", [.show(image)]),
            ("panel closed during the change", [.close, .wait(0.3), .show(zero), .wait(0.3), .open]),
            ("panel closed in the middle of the change", [.show(zero), blink, .close, .wait(0.5), .open]),
            ("failure, then panel closed and opened again", [.show(zero), beat, .close, .wait(0.5), .open]),
            ("page open, preparation, back", [.cover, beat, .show(preparing), beat, .uncover]),
            ("page open, print with its image, back", [.cover, beat, .show(image), beat, .uncover]),
            ("0% without an image, page open then back", [.show(zero), beat, .cover, beat, .uncover]),
            ("page open, end of the print and home, back", [.show(image), beat, .cover, beat, .show(over), beat, .show(home), beat, .uncover]),
            ("0% without an image, pause", [.show(zero), beat, .show(bare(pause))]),
            ("0% without an image, pause, resume", [.show(zero), beat, .show(bare(pause)), beat, .show(zero)]),
            ("image, pause", [.show(image), beat, .show(pause)]),
            ("image, pause, resume", [.show(image), beat, .show(pause), beat, .show(image)]),
            ("0% without an image, camera open", [.show(zero), beat, .show(live(zero))]),
            ("0% without an image, camera open then closed", [.show(zero), beat, .show(live(zero)), beat, .show(zero)]),
            ("image, camera open then closed", [.show(image), beat, .show(live(image)), beat, .show(image)]),
            ("home, camera open then closed", [.show(live(home)), beat, .show(home)]),
            ("home, camera open, preparation", [.show(live(home)), beat, .show(live(preparing))]),
            ("print finished", [.show(image), beat, .show(over)]),
            ("print finished, back to home", [.show(image), beat, .show(over), beat, .show(home)]),
            ("print finished without an image, back to home", [.show(zero), beat, .show(bare(over)), beat, .show(home)]),
            ("failure without an image, back to home, another print", [.show(zero), beat, .show(bare(failed)), beat, .show(home), beat, .show(zero)]),
            ("connection lost then back", [.show(zero), beat, .show(lost), beat, .show(zero)]),
            ("H2D: home, print without an image", [.show(bigHome), beat, .show(big)]),
            ("H2D: home, print without an image, pause", [.show(bigHome), beat, .show(big), beat, .show(bigPause)]),
            ("H2D: home, print without an image, image received", [.show(bigHome), beat, .show(big), beat, .show(bigImage)]),
        ]
        var isGood = true
        for (i, (name, steps)) in passages.enumerated() {
            let panel = Panel(home)
            panel.play(beat)
            var last = home
            for step in steps {
                panel.play(step)
                if case .show(let state) = step { last = state }
            }
            panel.play(beat)
            let direct = Panel(last)
            direct.play(beat)
            let (a, b) = (panel.picture(), direct.picture()), gap = gap(a, b), isInPlace = panel.stages() == direct.stages(), isRight = gap < 0.02 && isInPlace
            print(isRight ? "ok " : "NO", name, isRight ? "" : String(format: ": %.2f %% of the image", gap) + (isInPlace ? "" : ", printer \(panel.stages()) instead of \(direct.stages())"))
            if !isRight {
                for (suffix, rep) in [("", a), ("-direct", b)] { try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("transition-\(i + 1)\(suffix).png")) }
            }
            isGood = isGood && isRight
            panel.end()
            direct.end()
        }
        exit(isGood ? 0 : 1)
    }
}
