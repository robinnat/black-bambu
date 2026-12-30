import BlackBambuCore
import Foundation
import Observation
import UserNotifications
import os

/// Where the alerts go: Notification Centre, or the standard output during a trial.
protocol AlertOutlet: Sendable {
    func askPermission()
    func show(id: String, title: String, body: String)
    func withdraw(id: String)
}

struct NotificationCenterOutlet: AlertOutlet {
    func askPermission() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }

    func show(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.sound) = (title, body, .default)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
            if error != nil { Logger(subsystem: AppIdentity.identifier, category: "notifications").error("notification refused") }
        }
    }

    func withdraw(id: String) { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id]) }
}

/// Warns when a print pauses, finishes, fails or is about to run out of filament. Local notifications, without a server.
@MainActor
@Observable
final class Notifier {
    private static let key = SavedNames.notifications
    /// Always the same: a single pause alert at a time, which can be withdrawn even after a restart of the app.
    private static let pauseID = SavedNames.pauseAlert
    private static let missingID = SavedNames.shortageAlert
    private let defaults: UserDefaults
    private let outlet: any AlertOutlet
    @ObservationIgnored private var pause = PauseAlert()
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored private var followed: String?
    @ObservationIgnored private let log = Logger(subsystem: AppIdentity.identifier, category: "notifications")

    init(defaults: UserDefaults = .standard, outlet: any AlertOutlet = NotificationCenterOutlet()) {
        (self.defaults, self.outlet) = (defaults, outlet)
        defaults.register(defaults: [Self.key: true])
        enabled = defaults.bool(forKey: Self.key)
    }

    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.key)
            if enabled { askPermissionIfNeeded() }
        }
    }

    /// macOS only asks the question once; afterwards this call does nothing.
    func askPermissionIfNeeded() {
        guard enabled else { return }
        outlet.askPermission()
    }

    func phaseChanged(from old: PrinterReport, to new: PrinterReport) {
        guard enabled, old.phase.isWorking, !new.phase.isWorking else { return }
        switch new.phase {
        case .finished:
            outlet.show(id: UUID().uuidString, title: String(localized: "Impression terminée"), body: new.jobName ?? "")
        case .failed(let incident):
            outlet.show(id: UUID().uuidString, title: String(localized: "L'impression a échoué"), body: Self.body(new, incident))
        default:
            return   // cancelled by the person: they already know
        }
    }

    /// With each report.
    /// - Parameter isLive: see `PrinterLink.isFollowing`.
    func pauseChanged(from old: PrinterReport, to new: PrinterReport, isLive: Bool, now: Date = Date()) {
        wake?.cancel()
        wake = nil
        switch pause.update(from: old.phase, to: new.phase, isLive: isLive, now: now) {
        case .none:
            break
        case .show(let cause):
            log.notice("pause: \(self.enabled ? "alert" : "alert turned off in the settings", privacy: .public)")
            guard enabled else { return }
            let isRunout = cause == .filamentRunout
            outlet.show(id: Self.pauseID, title: isRunout ? String(localized: "Plus de filament") : String(localized: "Impression en pause"),
                        body: Self.body(new, isRunout ? nil : cause))
        case .wait(let date):
            wake = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow) + 0.1))
                if !Task.isCancelled { self?.pauseChanged(from: new, to: new, isLive: true) }
            }
        case .withdraw:
            log.notice("pause: alert withdrawn")
            outlet.withdraw(id: Self.pauseID)
        }
    }

    /// Only once per print: the history remembers it.
    /// - Parameter place: "Slot A3". Nil: the machine has only one spool.
    func filamentMissing(_ grams: Int, place: String?, jobName: String?) {
        log.notice("filament missing: \(self.enabled ? "alert" : "alert turned off in the settings", privacy: .public)")
        guard enabled else { return }
        outlet.show(id: Self.missingID, title: String(localized: "Il manque environ \(Texts.grams(grams)) de filament"), body: Texts.list(place, jobName))
    }

    /// Weight corrected, another spool or print finished: the alert no longer makes sense.
    func filamentIsEnough() { outlet.withdraw(id: Self.missingID) }

    /// The app follows another printer, or none: it would not see the previous one resume.
    func follow(_ serial: String?) {
        defer { followed = serial }
        guard let followed, followed != serial else { return }
        wake?.cancel()
        pause = PauseAlert()
        outlet.withdraw(id: Self.pauseID)
        filamentIsEnough()
    }

    /// "Headphone stand: Clogged nozzle". What is not known is left out, with nothing in its place.
    private static func body(_ report: PrinterReport, _ incident: Incident?) -> String {
        guard let name = report.jobName, let incident else { return report.jobName ?? incident.map(Texts.incident) ?? "" }
        return String(localized: "\(name) : \(Texts.incident(incident))")
    }
}
