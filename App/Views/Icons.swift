import AppKit
import BlackBambuCore
import SwiftUI

/// The icons of docs/design, in the image catalogue.
enum Icon: String {
    case alert, emptySpool = "empty-spool", nozzle, right = "chevron-right", left = "chevron-left"
    case printer, filament, ok, plate, settings, sync, speed, fan, chamber
    case history, cancelled, unknown, camera, close, entry, weight
    case lightOff = "light-off", lightOn = "light-on", humidity, drying
    case wifi1 = "wifi-1", wifi2 = "wifi-2", wifi3 = "wifi-3", wifiOff = "wifi-off"
}

struct IconView: View {
    let icon: Icon
    var size: CGFloat = 18

    var body: some View {
        Image(icon.rawValue).resizable().renderingMode(.template).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// The sync icon, which turns as long as the panel is open.
struct SyncIcon: View {
    var size: CGFloat = 18
    @Environment(\.isLive) private var isLive
    @Environment(\.isPanelVisible) private var isVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let turns = isLive && isVisible && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !turns)) { context in
            let t = context.date.timeIntervalSinceReferenceDate / 1.2
            IconView(icon: .sync, size: size).rotationEffect(.degrees(turns ? (t - t.rounded(.down)) * 360 : 0))
        }
    }
}

/// The leaf of the menu bar, never resized. "template": macOS chooses black or white.
@MainActor
enum MenuBarIcon {
    private static let size = NSSize(width: 18, height: 18)

    static func image(_ leaf: MenuBarLeaf) -> NSImage? {
        let image: NSImage? = switch leaf {
        case .rest: named("leaf-idle")
        case .done: named("leaf-done")
        case .printing: printing(fillEdge: leaf.fillEdge)
        }
        image?.isTemplate = true
        return image
    }

    private static func named(_ name: String) -> NSImage? {
        let image = NSImage(named: name)?.copy() as? NSImage
        image?.size = size
        return image
    }

    /// The outline, then the inside cut at an angle.
    private static func printing(fillEdge: Double?) -> NSImage? {
        guard let outline = named("leaf-outline"), let inside = named("leaf-inside") else { return nil }
        guard let fillEdge else { return outline }
        return NSImage(size: size, flipped: false) { rect in
            outline.draw(in: rect)
            let kept = NSBezierPath()
            kept.move(to: NSPoint(x: -20, y: -20))
            kept.line(to: NSPoint(x: fillEdge + 20, y: -20))
            kept.line(to: NSPoint(x: -20, y: fillEdge + 20))
            kept.close()
            kept.addClip()
            inside.draw(in: rect)
            return true
        }
    }
}
