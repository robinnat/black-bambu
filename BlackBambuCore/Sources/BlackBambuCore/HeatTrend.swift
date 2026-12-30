import Foundation

/// What a temperature does: it rises to its target, it goes down, or it no longer moves.
public enum HeatTrend: String, Codable, Equatable, Sendable {
    case stable, heating, cooling

    /// Distance to the target, in °C, beyond which it heats or cools.
    static let start = 5.0
    /// Distance from which the target is reached. In between, the previous state stays: the colour does not blink.
    static let settled = 2.0
    /// Without a target, in °C: above this, it is still cooling.
    static let cold = 40.0

    /// `canCool` is false for the chamber: it warms up by itself with the bed.
    static func next(after before: HeatTrend?, _ t: Temperature, canCool: Bool = true) -> HeatTrend {
        guard let current = t.current else { return .stable }
        let cooling: HeatTrend = canCool ? .cooling : .stable
        guard let target = t.target, target > 0 else { return current > cold ? cooling : .stable }
        let gap = abs(target - current)
        let direction = current < target ? .heating : cooling
        if gap > start { return direction }
        // Once on the other side of the target, it no longer heats (or cools).
        return gap > settled && before == direction ? direction : .stable
    }
}

/// The trends of a report, kept from one report to the next.
struct HeatTrends: Codable, Equatable, Sendable {
    var nozzle: HeatTrend
    /// One per nozzle, from left to right, on a machine that has two: changing nozzles must not pass for heating.
    var nozzles: [HeatTrend]?
    /// One per tool holder, in the order of their numbers.
    var tools: [HeatTrend]?
    var bed: HeatTrend
    var chamber: HeatTrend?
}

extension PrinterReport {
    var trends: HeatTrends { HeatTrends(nozzle: nozzle.trend, nozzles: nozzles.isEmpty ? nil : nozzles.map(\.temperature.trend),
                                              tools: toolHolders.isEmpty ? nil : toolHolders.map(\.temperature.trend), bed: bed.trend, chamber: chamber?.trend) }

    /// Gives each temperature its trend, from those of the previous report (nil for the first).
    mutating func follow(_ before: HeatTrends?) {
        for i in nozzles.indices {
            let known = before?.nozzles.flatMap { $0.indices.contains(i) ? $0[i] : nil }
            nozzles[i].temperature.trend = .next(after: known, nozzles[i].temperature)
        }
        for i in toolHolders.indices {
            let known = before?.tools.flatMap { $0.indices.contains(i) ? $0[i] : nil }
            toolHolders[i].temperature.trend = .next(after: known, toolHolders[i].temperature)
        }
        nozzle.trend = nozzles.first(where: \.isWorking)?.temperature.trend ?? .next(after: before?.nozzle, nozzle)
        bed.trend = .next(after: before?.bed, bed)
        if let t = chamber { chamber?.trend = .next(after: before?.chamber, t, canCool: false) }
    }

    /// The trends of a first report, for example data.
    public mutating func followFromScratch() { follow(nil) }
}
