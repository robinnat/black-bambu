#if DISTRIBUTION
import BlackBambuCore
import OSLog
import Sparkle

/// Sparkle, behind what the app shows of it. Its window, its texts and its installer are its own.
@MainActor
final class SparkleEngine: NSObject, UpdateEngine {
    var onFound: ((String?) -> Void)?
    private var updater: SPUUpdater!

    /// Nil if Sparkle refuses its settings. Starting sends nothing as long as the person has not said yes.
    init?(driver: (any SPUUserDriver)? = nil) {
        super.init()
        updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver ?? SPUStandardUserDriver(hostBundle: .main, delegate: self), delegate: self)
        // macOS adds the person's language to every request: the same for everyone teaches the website nothing.
        updater.httpHeaders = ["Accept-Language": "en"]
        do { try updater.start() } catch {
            Logger(subsystem: AppIdentity.identifier, category: "app").error("updates are off: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Sparkle keeps the answer itself, under this name. Without an answer, it reads "no" in the settings of the app.
    var isAutomatic: Bool? {
        get { UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") as? Bool }
        set { updater.automaticallyChecksForUpdates = newValue ?? false }
    }

    /// A version already found and left behind the other windows comes back to the front.
    func check() { updater.checkForUpdates() }
}

extension SparkleEngine: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) { onFound?(item.displayVersionString) }
    func updaterDidNotFindUpdate(_ updater: SPUUpdater) { onFound?(nil) }
    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { onFound?(nil) }
    }
}

extension SparkleEngine: @MainActor SPUStandardUserDriverDelegate {
    /// The app has neither a Dock icon nor menus: a version found while someone is working opens behind, and can be read in the settings.
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
#endif
