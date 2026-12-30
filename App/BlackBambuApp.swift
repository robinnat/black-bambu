import AppKit
import BlackBambuCore
import OSLog
import ServiceManagement

@main
@MainActor
final class BlackBambuApp: NSObject, NSApplicationDelegate {
    private static let delegate = BlackBambuApp()
    private var model: AppModel!
    private var controller: PanelController!
    private var onlyOne: OnlyOne?

    static func main() {
        Figtree.useTrueWeights()
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if Trials.startIfAsked() { return }
        #endif
        // Before anything else: a second copy of the app reads nothing, does not connect and sends no alert.
        if let folder = AppModel.supportFolder {
            onlyOne = OnlyOne(directory: folder)
            if onlyOne == nil {
                Logger(subsystem: AppIdentity.identifier, category: "app").notice("the app is already open: this copy closes")
                exit(0)
            }
        }
        // What macOS thinks of opening the app at login can be read here.
        let opensAtLogin = SMAppService.mainApp.status == .enabled
        Logger(subsystem: AppIdentity.identifier, category: "app").notice("opens at login: \(opensAtLogin ? "yes" : "no", privacy: .public)")
        model = AppModel()
        #if DEBUG
        // Example data, only on request: "Black Bambu" --demo print
        if let i = CommandLine.arguments.firstIndex(of: "--demo"), i + 1 < CommandLine.arguments.count {
            model.demo = DemoStates.named(CommandLine.arguments[i + 1])
        }
        #endif
        readLicense()
        controller = PanelController(model: model)
        installEditMenu()
        model.connect()
        offerUpdates()
        #if DEBUG
        Trials.checkPanelIfAsked(controller, model)
        #endif
        if model.printers.isEmpty || model.isLocked, model.demo == nil {
            // First launch, or no licence yet: we show where the app is.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [controller] in controller?.open() }
        }

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))   // the Wi-Fi comes back after the wake-up
                self?.model.link?.reconnect()
            }
        }
        // The panel was left open, but nobody is in front of it any more: the video stops.
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.camera.stop() }
            }
        }
    }

    /// Only in the app sold on the website: it alone knows an address and a public key for it. Read before the first connection.
    private func readLicense() {
        #if DISTRIBUTION
        #if DEBUG
        let allowsThisMac = true   // the server of a trial
        #else
        let allowsThisMac = false
        #endif
        model.licensing = Licensing(info: Bundle.main.infoDictionary ?? [:], allowsThisMac: allowsThisMac)
        Logger(subsystem: AppIdentity.identifier, category: "app").notice("license: \(self.model.licensing == nil ? "not asked for" : self.model.isLocked ? "none" : "active", privacy: .public)")
        #endif
    }

    /// Only in the app given to other Macs, and only if it knows an address and a key.
    private func offerUpdates() {
        #if DISTRIBUTION
        model.updates = Updates(info: Bundle.main.infoDictionary ?? [:]) { SparkleEngine() }
        #endif
        guard let updates = model.updates, updates.shouldAsk(isSetUp: !model.printers.isEmpty && !model.isLocked) else { return }
        // A timer and not the main queue: the printer is still followed during the question.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard updates.shouldAsk(isSetUp: true) else { return }
                self?.controller.close()
                updates.isAutomatic = UpdateQuestion.ask()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) { model?.shutdown() }

    /// Without a visible menu bar, an Edit menu is still needed for Cmd V to work in the fields.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let holder = NSMenuItem()
        holder.submenu = edit
        let main = NSMenu()
        main.addItem(holder)
        NSApp.mainMenu = main
    }
}
