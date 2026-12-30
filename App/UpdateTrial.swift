#if DEBUG && DISTRIBUTION
import AppKit
import BlackBambuCore
import Sparkle

/// The updates from end to end, against a server on this Mac and with a throwaway key. The build that runs it gives the app another identifier,
/// ending in ".update-trial": the data, settings and keychain entries of the installed app are out of reach. Does not exist in the normal app.
@MainActor
enum UpdateTrial {
    static let isAsked = AppIdentity.identifier.hasSuffix(".update-trial")
    private static var updates: Updates?

    /// No printer, no panel, no window: only the engine.
    static func start() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let info = Bundle.main.infoDictionary ?? [:], version = info["CFBundleShortVersionString"] as? String ?? "-"
        guard let i = CommandLine.arguments.firstIndex(of: "--updates"), i + 2 < CommandLine.arguments.count else { return tell(info, version) }
        let answer = CommandLine.arguments[i + 1], seconds = Double(CommandLine.arguments[i + 2]) ?? 8
        if answer != "again" { UserDefaults.standard.removePersistentDomain(forName: AppIdentity.identifier) }
        var made = false
        updates = Updates(info: info) {
            made = true
            // Without an answer, Sparkle's real driver: it must show nothing. Otherwise, a driver that says yes to everything.
            return answer == "none" ? SparkleEngine() : SparkleEngine(driver: YesDriver())
        }
        print("version \(version), Sparkle created:", made, ", question to ask:", updates?.shouldAsk(isSetUp: true) as Any)
        switch answer {
        case "yes": updates?.isAutomatic = true
        case "no": updates?.isAutomatic = false
        case "click": updates?.isAutomatic = false; updates?.check()
        default: break
        }
        Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
            MainActor.assumeIsolated { print("end, checks every day:", updates?.isAutomatic as Any, ", found:", updates?.found ?? "-"); exit(0) }
        }
    }

    /// Restarted by the installer, without options: the new version tells the trial server it is there, then quits.
    private static func tell(_ info: [String: Any], _ version: String) {
        guard let feed = UpdateFeed(info: info), let url = URL(string: "/restarted-\(version)", relativeTo: feed.address) else { exit(1) }
        URLSession.shared.dataTask(with: url) { _, _, _ in exit(0) }.resume()
    }
}

/// Answers in place of the person and writes each step. No window.
private final class YesDriver: NSObject, SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) { print("FAULT: Sparkle asks its own question"); exit(3) }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { print("step: check requested") }
    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        print("step: \(item.displayVersionString) found, asked by the person:", state.userInitiated)
        print("release notes:", (item.itemDescription ?? "-").replacingOccurrences(of: "\n", with: " / "))
        reply(.install)
    }
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) { print("FAULT: release notes downloaded separately") }
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) { print("FAULT: release notes downloaded separately") }
    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) { print("step: nothing new"); acknowledgement() }
    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        let cause = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError
        print("step: refused, \(error.localizedDescription) \(cause?.localizedDescription ?? "")")
        acknowledgement()
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) { print("step: download") }
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() { print("step: opening the image") }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { print("step: ready to install"); reply(.install) }
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) { print("step: installing") }
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { print("step: installed"); acknowledgement() }
    func dismissUpdateInstallation() {}
}
#endif
