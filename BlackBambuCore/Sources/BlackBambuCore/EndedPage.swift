import Foundation

/// The page of a finished print gives way to the home screen after a while: the printer itself stays on "Finished".
public struct EndedPage: Equatable, Sendable {
    /// How long the page stays after the end, or after the moment a failure was seen.
    public static let delay: TimeInterval = 10 * 60

    /// The home screen took its place.
    public private(set) var isOver = false

    public init() {}

    /// - Parameters:
    ///   - homeAt: `ReportState.homeAt`. Nil: a job is running, or a failure has not been seen yet.
    ///   - isOnScreen: the person is looking at the print page. It does not change at that moment.
    public mutating func update(homeAt: Date?, isOnScreen: Bool, now: Date = Date()) {
        guard let homeAt, now >= homeAt else { isOver = false; return }
        if !isOnScreen { isOver = true }
    }
}
