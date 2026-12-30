#if DEBUG && DISTRIBUTION
import AppKit
import BlackBambuCore
import Security
import SwiftUI

/// The licence from end to end, in the real panel and the real sandbox, against a website that runs on this Mac: "Black Bambu" --license <step> <step>...
/// It says what the app shows and does after each step. Nothing appears on the screen, and macOS cannot ask for the keychain. Does not exist in the normal app.
///   state            nothing more than what is said after every step
///   printer          adds the printer of tools/fake_printer.py
///   key=<text>       types it in the field, then presses Return
///   return           presses Return: "Continue", "Try again"
///   settings         opens the settings, then the page of the licence
///   withdraw         asks to withdraw the licence of this Mac
///   wait=<seconds>
///   clean            erases what the trial kept, licence included, and asks the website nothing
@MainActor
enum LicenseTrial {
    static let isAsked = CommandLine.arguments.contains("--license")
    private static let printer = SavedPrinter(serial: "0300AA000000000", host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
    private static var app: (model: AppModel, window: NSWindow)?

    static func start() {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard AppIdentity.identifier.contains("trial") else { print("FAILED this trial needs an identifier of its own"); exit(2) }
        SecKeychainSetUserInteractionAllowed(false)   // an entry that belongs to another signature is an error, not a question on the screen
        let defaults = UserDefaults(suiteName: "license-trial")!, folder = FileManager.default.temporaryDirectory.appendingPathComponent("license-trial")
        let model = AppModel(defaults: defaults, folder: folder, alerts: Trials.Printed())
        model.licensing = Licensing(info: Bundle.main.infoDictionary ?? [:], allowsThisMac: true)
        let window = Trials.HiddenWindow(contentRect: NSRect(x: 0, y: 0, width: Theme.width, height: Theme.printHeight + Theme.arrowHeight), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: PanelView(model: model, placement: PanelPlacement()))
        app = (model, window)
        model.connect()
        Task {
            model.isPanelOpen = true
            await wait(1)
            say("launch")
            for step in CommandLine.arguments.drop(while: { $0 != "--license" }).dropFirst() {
                let value = String(step.drop { $0 != "=" }.dropFirst())
                switch step.prefix(while: { $0 != "=" }) {
                case "state": break
                case "printer": do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error) }
                case "key": await type(value); press()
                case "return": press()
                case "settings": model.open(.settings); await wait(0.5); model.open(.license)
                case "withdraw": await model.licensing?.withdraw()
                case "wait": await wait(Double(value) ?? 1)
                case "clean":
                    model.remove(printer)
                    SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: AppIdentity.identifier + ".licence"] as CFDictionary)
                    defaults.removePersistentDomain(forName: "license-trial")
                    try? FileManager.default.removeItem(at: folder)
                default: print("FAILED unknown step", step); exit(2)
                }
                await wait(0.5)
                while model.licensing?.isAsking == true { await wait(0.1) }
                say(String(step.prefix { $0 != "=" }))
            }
            model.shutdown()
            exit(0)
        }
    }

    private static func say(_ step: String) {
        guard let (model, _) = app else { return }
        let license = model.licensing, screen = !model.showsLicense ? model.pages.last.map { "\($0)" } ?? "main" : license?.isWelcoming == true ? "welcome" : license?.state == .unreadable ? "unreadable" : "key"
        print("\(step): license \(license.map { "\($0.state)" } ?? "not asked for"), screen \(screen), problem \(license?.problem.map { "\($0)" } ?? "none"), places \(license?.places.map { "\($0.taken) of \($0.total)" } ?? "-"),",
              "printer \(model.link.map { "\($0.status)" } ?? "not connected"), menu bar \(model.panelState.menuBarText ?? "-")")
    }

    private static func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private static func type(_ text: String) async {
        func find(_ view: NSView?) -> NSTextField? { (view as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? view?.subviews.lazy.compactMap(find).first }
        guard let window = app?.window, let field = find(window.contentView) else { return print("FAILED no field on this screen") }
        window.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
        (field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        await wait(0.4)
    }

    /// The Return key: the green button.
    private static func press() {
        guard let window = app?.window, let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                                     context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) else { return }
        if !window.performKeyEquivalent(with: event) { print("FAILED no button answers to Return") }
    }
}
#endif
