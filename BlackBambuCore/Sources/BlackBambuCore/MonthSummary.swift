import Foundation

/// The summary of a month. Sums of what is known, and the number of what is missing: nothing is filled in.
public struct MonthSummary: Equatable, Sendable {
    /// Every print of the month, even cancelled or without a known end.
    public private(set) var count = 0
    public private(set) var finished = 0
    public private(set) var failed = 0
    public private(set) var cancelled = 0
    public private(set) var unknown = 0
    /// Sum of the known durations, nil if none is known.
    public private(set) var duration: TimeInterval?
    /// Grams, and the cost frozen at the end of each print. Nil if none is known.
    public private(set) var grams: Double?
    public private(set) var cost: Double?
    /// Those that are neither in the filament nor in the cost.
    public private(set) var withoutWeight = 0
    /// Those that are in the filament, but not in the cost.
    public private(set) var withoutPrice = 0

    /// - Parameter month: any moment of that month.
    public init(_ jobs: [JobRecord], month: Date, calendar: Calendar = .current) {
        for job in jobs where job.result != .running && calendar.isDate(job.day, equalTo: month, toGranularity: .month) {
            count += 1
            switch job.result {
            case .finished: finished += 1
            case .failed: failed += 1
            case .cancelled: cancelled += 1
            case .unknown, .running: unknown += 1
            }
            if let seconds = job.duration { duration = (duration ?? 0) + seconds }
            guard let used = job.usedGrams else { withoutWeight += 1; continue }
            grams = (grams ?? 0) + used
            if let paid = job.cost { cost = (cost ?? 0) + paid } else { withoutPrice += 1 }
        }
    }

    /// Those that say whether the printer succeeds. A cancelled one or an unknown end says nothing about it.
    public var judged: Int { finished + failed }

    /// The first day of each month to show, from the month of the first noted print to the current month.
    public static func months(_ jobs: [JobRecord], now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        func start(_ date: Date) -> Date { calendar.dateInterval(of: .month, for: date)?.start ?? date }
        let current = start(now)
        guard let first = jobs.lazy.filter({ $0.result != .running }).map(\.day).min() else { return [current] }
        var months: [Date] = [], month = start(first)
        // A wrong date, from a badly set clock, must not create centuries of empty months.
        month = max(month, start(calendar.date(byAdding: .year, value: -20, to: current) ?? month))
        while month < current {
            months.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return months + [current]
    }
}
