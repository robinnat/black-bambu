import Foundation

/// When to warn about a pause, and when to withdraw the alert. Only a rule: it does not read the clock and shows nothing.
public struct PauseAlert: Sendable {
    public enum Action: Equatable, Sendable {
        case none
        /// Warn now. Nil: the printer did not say why.
        case show(Incident?)
        /// The cause is not there yet: ask again at this date.
        case wait(until: Date)
        case withdraw
    }

    /// The cause sometimes comes just after the state. Warning too early would raise an alert for a pause asked by hand.
    static let causeDelay: TimeInterval = 10
    /// A pause that comes back this soon after resuming, for the same cause, is the same story.
    static let repeatDelay: TimeInterval = 60

    private struct Pause: Sendable {
        var start: Date
        /// Found on arrival: it started without the app, so no alert.
        var isSeen: Bool
        /// Already announced, or kept silent because it repeats the previous one.
        var isSettled = false
        var cause: Incident?
    }

    private var pause: Pause?
    private var last: (cause: Incident?, end: Date)?
    /// An alert from a previous launch may still be on screen.
    private var mayHaveLeftover = true

    public init() {}

    /// To call with each report, and at the date returned by `wait`.
    /// - Parameter isLive: the previous state was really received during this launch, it does not come from the cache.
    public mutating func update(from old: PrintPhase, to new: PrintPhase, isLive: Bool, now: Date) -> Action {
        switch new {
        case .paused(let cause):
            var current = pause ?? Pause(start: now, isSeen: isLive && old.isWorking && !old.isPaused)
            defer { pause = current }
            guard current.isSeen else { return .none }
            if cause == .user {
                // The person is at the printer. An alert sent without a cause no longer makes sense.
                defer { (current.isSettled, current.cause) = (false, .user) }
                return current.isSettled ? .withdraw : .none
            }
            // The printer can erase the reason while the pause lasts: it remains one asked by hand.
            guard !current.isSettled, cause != nil || current.cause != .user else { return .none }
            let limit = current.start + Self.causeDelay
            if cause == nil, now < limit { return .wait(until: limit) }
            (current.isSettled, current.cause) = (true, cause)
            if let last, last.cause == cause, current.start.timeIntervalSince(last.end) < Self.repeatDelay { return .none }
            return .show(cause)

        case .unknown:
            return .none

        default:
            guard pause != nil || (mayHaveLeftover && isLive) else { return .none }
            if let pause { last = pause.isSettled ? (pause.cause, now) : nil }
            (pause, mayHaveLeftover) = (nil, false)
            return .withdraw
        }
    }
}

extension PrintPhase {
    var isPaused: Bool { if case .paused = self { true } else { false } }
}
