import AppKit
import BlackBambuCore
import Observation
import SwiftUI

/// Where the arrow must point, when the panel is shifted to stay on the screen.
@MainActor
@Observable
final class PanelPlacement { var arrowX: CGFloat = Theme.width / 2 }

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }   // to be able to type the access code
    var onCancel: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

/// The icon in the menu bar and the panel that opens under it.
@MainActor
final class PanelController: NSObject {
    private let model: AppModel
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let placement = PanelPlacement()
    let panel: NSPanel
    private var outsideClicks: Any?
    private var closedAt = Date.distantPast
    private var shownHeight: CGFloat = 0
    private var shownLeaf: MenuBarLeaf?

    init(model: AppModel) {
        self.model = model
        // The window always has the largest height: only the drawing changes, held by the top.
        // Under a shorter panel it is transparent, and macOS lets the clicks through.
        let size = NSSize(width: Theme.width, height: Theme.printHeight + Theme.arrowHeight)
        let panel = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        self.panel = panel
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)   // always dark, like the model
        panel.animationBehavior = .utilityWindow
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.onCancel = { [weak self] in self?.escape() }
        let host = NSHostingView(rootView: PanelView(model: model, placement: placement, onClose: { [weak self] in self?.close() }))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host

        if let button = item.button {
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        refreshItem()
    }

    /// Draws the text of the menu bar again at each observed change.
    private func refreshItem() {
        let (state, height) = withObservationTracking { (model.panelState, model.panelHeight) } onChange: { [weak self] in
            Task { @MainActor in self?.refreshItem() }
        }
        if height != shownHeight {
            shownHeight = height
            refreshShadow()
        }
        guard let button = item.button else { return }
        if state.menuBarLeaf != shownLeaf {
            shownLeaf = state.menuBarLeaf
            button.image = MenuBarIcon.image(state.menuBarLeaf)
        }
        let text = state.menuBarText
        button.attributedTitle = NSAttributedString(
            string: text.map { " " + $0 } ?? "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)])
        button.imagePosition = text == nil ? .imageOnly : .imageLeading
        button.appearsDisabled = state.printerName != nil && state.dimmed
        button.setAccessibilityLabel("Black Bambu")
        button.setAccessibilityValue(model.isLocked ? String(localized: "Ta clé de licence") : state.spokenStatus)
    }

    /// macOS works out the shadow once: it has to be made again while the bottom of the panel moves.
    private func refreshShadow() {
        guard panel.isVisible else { return }
        Task { [panel] in
            for _ in 0..<12 {
                panel.invalidateShadow()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    /// Escape: the previous page first, then closing.
    private func escape() {
        if model.pages.isEmpty { close() } else { model.back() }
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseDown { return showMenu() }
        if panel.isVisible { return close() }
        // The click that has just closed the panel must not open it again.
        if Date().timeIntervalSince(closedAt) < 0.25 { return }
        open()
    }

    func open() {
        guard let button = item.button, let window = button.window else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = window.screen ?? NSScreen.main
        let size = panel.frame.size
        var x = anchor.midX - size.width / 2
        if let visible = screen?.visibleFrame { x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8) }
        placement.arrowX = min(max(anchor.midX - x, 27), size.width - 27)
        panel.setFrameOrigin(NSPoint(x: x.rounded(), y: anchor.minY - size.height - 1))
        // The right page is drawn before the panel shows.
        model.refreshEndedPage()
        panel.contentView?.layoutSubtreeIfNeeded()
        model.isPanelOpen = true
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [panel] in panel.invalidateShadow() }   // the shadow follows the arrow
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
    }

    func close() {
        guard panel.isVisible else { return }
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        closedAt = Date()
        panel.orderOut(nil)
        model.panelClosed()
    }

    /// Like the line in the settings, at any time and even after a "No thanks".
    @objc private func checkForUpdates() { model.updates?.check() }

    private func showMenu() {
        close()
        let menu = NSMenu()
        if model.updates != nil {
            menu.addItem(withTitle: String(localized: "Chercher une mise à jour"), action: #selector(checkForUpdates), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: String(localized: "Quitter Black Bambu"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        guard let button = item.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }
}
