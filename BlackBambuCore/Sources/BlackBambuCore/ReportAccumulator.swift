import BambuCore
import Foundation

/// The state kept from one report to the next. The A1 and P1 only send what changed: we merge.
/// `Codable` to survive a restart of the app without asking for the full state again too early.
public struct ReportState: Codable, Equatable, Sendable {
    var print: JSON = .object([:])
    var stickyError: UInt32 = 0
    /// When `mc_remaining_time` last changed.
    var remainingChangedAt: Date?
    /// Start seen by the app itself, when the printer does not give it.
    var observedStart: Date?
    var observedJobKey: String?
    /// End seen by the app itself.
    public internal(set) var observedEnd: Date?
    /// When the person saw the failure shown in the panel.
    var failureSeenAt: Date?
    var lastMessage: Date?
    /// What the temperatures were doing at the last report.
    var trends: HeatTrends?
    /// The machine that speaks: the same message does not mean the same thing on all of them. Nil: not known.
    var model: PrinterModel?
    /// On a machine with two nozzles, the last one at work.
    var lastNozzle: Int?

    public init(model: PrinterModel? = nil) { self.model = model }

    public var report: PrinterReport {
        var r = PrinterReport(print: print, model: model, lastNozzle: lastNozzle, stickyError: stickyError, now: lastMessage ?? Date())
        if r.jobStart == nil, r.phase.isWorking || r.phase == .finished, r.jobKey == observedJobKey {
            r.jobStart = observedStart
            r.jobStartOrigin = observedStart == nil ? nil : .observed
        }
        r.follow(trends)
        return r
    }

    /// Total duration of a finished print, pauses included. Always worked out by the app, and only
    /// if it saw the end: the printer gives neither a duration nor an end time.
    public var jobDuration: TimeInterval? {
        let r = report
        guard r.phase == .finished, let start = r.jobStart, let end = observedEnd, end > start else { return nil }
        return end.timeIntervalSince(start)
    }

    /// When the home screen replaces the page of this finished print. End not seen by the app: right away.
    /// A failure waits until it has been seen, not to disappear by itself.
    public var homeAt: Date? {
        switch report.phase {
        case .finished, .cancelled: observedEnd.map { $0 + EndedPage.delay } ?? .distantPast
        case .failed: failureSeenAt.map { $0 + EndedPage.delay }
        default: nil
        }
    }

    /// True if it is the first time.
    mutating func markFailureSeen(_ now: Date) -> Bool {
        guard case .failed = report.phase, failureSeenAt == nil else { return false }
        failureSeenAt = now
        return true
    }

    /// Beyond this, a transition is no longer "seen": the app may have missed the real start.
    static let observationGap: TimeInterval = 120

    /// Applies a received message. Returns false if it is not a state report.
    @discardableResult
    public mutating func apply(_ payload: Data, now: Date = Date()) -> Bool {
        guard let message = try? JSON.parse(payload), let delta = message["print"], delta.isObject else { return false }
        // The same topic also carries the answers to the commands of other apps: those are not states.
        if let command = delta["command"].text, command != "push_status" { return false }

        let before = report
        let previousMessage = lastMessage
        let previous = print
        let previousRemaining = print["mc_remaining_time"].int
        print = Self.merge(print, delta)
        forgetSpeedPercent(of: previous, except: delta)
        lastMessage = now
        lastNozzle = TwoNozzles.working(print) ?? lastNozzle

        let remaining = print["mc_remaining_time"].int
        if remaining != previousRemaining || remainingChangedAt == nil { remainingChangedAt = remaining == nil ? nil : now }

        // Another job started and finished while the app was away: what it knows about the end does not belong to this one.
        if Self.isAnotherJob(previous, print) { (observedEnd, failureSeenAt, stickyError) = (nil, nil, 0) }

        let error = print["print_error"].code
        let state = print["gcode_state"].text?.uppercased()
        if error != 0 {
            stickyError = error
        } else if state == "RUNNING" || state == "PREPARE" || state == "SLICING" {
            stickyError = 0
        }

        var after = PrinterReport(print: print, model: model, lastNozzle: lastNozzle, stickyError: stickyError, now: now)
        after.follow(trends)
        trends = after.trends
        // A transition only counts if the app was listening just before: otherwise the time would be invented.
        let listening = previousMessage.map { now.timeIntervalSince($0) <= Self.observationGap } ?? false
        switch (before.phase.isWorking, after.phase.isWorking) {
        case (false, true):
            (observedEnd, failureSeenAt) = (nil, nil)
            forgetProgress(except: delta)
            let seen = listening && before.phase != .unknown
            observedStart = seen ? now : nil
            observedJobKey = seen ? after.jobKey : nil
        case (true, true):
            // The name sometimes comes just after the state: it is the same job, we follow the key.
            if after.jobKey != observedJobKey, let start = observedStart {
                if now.timeIntervalSince(start) <= Self.observationGap { observedJobKey = after.jobKey } else { observedStart = nil }
            }
        case (true, false):
            observedEnd = listening ? now : nil
            failureSeenAt = nil
        case (false, false):
            break
        }
        return true
    }

    enum News { case full, change }

    /// Does this message give the state of the print, and is it a full report (`msg` at 0) or a change (`msg` at 1)?
    static func news(_ payload: Data) -> News? {
        guard let print = (try? JSON.parse(payload))?["print"], print["gcode_state"].text != nil else { return nil }
        return print["msg"].int == 1 ? .change : .full
    }

    /// The printer announces the new print before its progress: what is not in this message comes from the previous one.
    private mutating func forgetProgress(except delta: JSON) {
        guard case .object(var fields) = print else { return }
        for key in ["mc_percent", "mc_remaining_time", "layer_num", "total_layer_num"] where delta[key] == nil { fields[key] = nil }
        print = .object(fields)
        if fields["mc_remaining_time"] == nil { remainingChangedAt = nil }
    }

    /// The level changed and its percentage is not in the message: the old one is no longer valid.
    private mutating func forgetSpeedPercent(of previous: JSON, except delta: JSON) {
        guard delta["spd_mag"] == nil, print["spd_lvl"].int != previous["spd_lvl"].int, case .object(var fields) = print else { return }
        fields["spd_mag"] = nil
        print = .object(fields)
    }

    /// A state too old to be shown, but which still knows how and when THIS job ended.
    var memory: ReportState {
        var m = ReportState(model: model)
        m.print = .object((print.objectValue ?? [:]).filter { ["task_id", "job_id", "subtask_name"].contains($0.key) })
        (m.stickyError, m.observedStart, m.observedJobKey) = (stickyError, observedStart, observedJobKey)
        (m.observedEnd, m.failureSeenAt) = (observedEnd, failureSeenAt)
        return m
    }

    /// A job number that goes away after the end is not enough: it takes another number, or failing that another name.
    private static func isAnotherJob(_ old: JSON, _ new: JSON) -> Bool {
        func number(_ p: JSON) -> String? {
            let id = p["task_id"].text ?? p["task_id"].int.map(String.init) ?? p["job_id"].text ?? p["job_id"].int.map(String.init)
            return id == "0" ? nil : id
        }
        if let a = number(old), let b = number(new) { return a != b }
        guard let a = old["subtask_name"].text, let b = new["subtask_name"].text else { return false }
        return a != b
    }

    /// Merge: objects are merged, values are replaced, and the lists of units, slots,
    /// external spools, nozzles and tool holders are merged by number, so that a partial report does not erase the rest.
    static func merge(_ base: JSON, _ delta: JSON) -> JSON {
        removingWhatLeft(merge(base, delta, inside: ""), delta: delta)
    }

    /// The lists to merge (object that contains them, name of the list) and the field that numbers or names their elements.
    private static let numberedLists = [
        "ams.ams": "id", "ams.tray": "id", "ams.zone_info": "zone_id", ".vir_slot": "id", "extruder.info": "id",
        ".lights_report": "node", "airduct.parts": "id",
        // Only the tool holders of the H3C and P3C have an `addr_id`. The rack of the H2C has none: its list, sent whole, is replaced.
        "nozzle.info": "addr_id",
    ]

    private static func merge(_ base: JSON, _ delta: JSON, inside parent: String) -> JSON {
        guard case .object(var out) = base, case .object(let changes) = delta else { return delta }
        for (key, new) in changes {
            if let old = out[key], old.isObject, new.isObject {
                out[key] = merge(old, new, inside: key)
            } else if let number = numberedLists["\(parent).\(key)"],
                      let old = out[key]?.arrayValue, let list = new.arrayValue, !list.isEmpty {
                out[key] = .array(merge(old, list, by: number) { before, after in
                    key == "tray" && Self.forgetsItsSpool(after) ? after : merge(before, after, inside: parent)
                })
            } else {
                out[key] = new
            }
        }
        return .object(out)
    }

    private static func merge(_ old: [JSON], _ new: [JSON], by number: String, _ combine: (JSON, JSON) -> JSON) -> [JSON] {
        var out = old
        func id(_ item: JSON) -> String? { number == "node" ? item[number].text : item[number].int.map(String.init) }
        for item in new {
            guard let wanted = id(item) else { return new }
            if let i = out.firstIndex(where: { id($0) == wanted }) {
                out[i] = combine(out[i], item)
            } else {
                out.append(item)
            }
        }
        return out
    }

    /// A slot reduced to its "id", or whose `state` says that it is empty (bit 0) or that the spool
    /// is not recognized yet (bit 1): the previous material and colour are no longer valid.
    private static func forgetsItsSpool(_ tray: JSON) -> Bool {
        if let state = tray["state"].int { return state & 0b11 != 0b11 }
        return (tray.objectValue?.count ?? 0) <= 1
    }

    /// An unplugged unit or a removed spool may only show in the bit fields.
    private static func removingWhatLeft(_ merged: JSON, delta: JSON) -> JSON {
        guard case .object(var out) = merged, case .object(var ams)? = out["ams"], var units = ams["ams"]?.arrayValue
        else { return merged }
        let changes = delta["ams"]
        if let present = changes?["ams_exist_bits"].hex {
            let announced = (changes?["ams"]?.arrayValue ?? []).compactMap { $0["id"].int }
            units.removeAll { unit in
                guard let id = unit["id"].int, !announced.contains(id) else { return false }
                return present == 0 || AMSUnit.existBit(of: unit).map { present >> $0 & 1 == 0 } ?? false
            }
        }
        if let filled = changes?["tray_exist_bits"].hex {
            units = units.map { unit in
                guard case .object(var fields) = unit, let trays = unit["tray"]?.arrayValue else { return unit }
                fields["tray"] = .array(trays.map { tray in
                    guard let slot = tray["id"].int, let bit = AMSUnit.existBit(slot: slot, of: unit), filled >> bit & 1 == 0
                    else { return tray }
                    return .object(["id": .number(Double(slot))])
                })
                return .object(fields)
            }
        }
        ams["ams"] = .array(units)
        out["ams"] = .object(ams)
        return .object(out)
    }
}

/// End time and remaining time.
public enum Estimate {
    /// The printer counts in whole minutes and only sends the value again when it changes.
    /// We start from the moment of the change, then stay within a minute of what the value says now.
    public static func end(remainingMinutes: Int?, changedAt: Date?, phase: PrintPhase, now: Date) -> Date? {
        guard let minutes = remainingMinutes, minutes > 0, let changedAt else { return nil }
        switch phase {
        case .printing, .preparing: break
        default: return nil   // while paused, the end time keeps moving back: we do not guess it
        }
        let m = Double(minutes) * 60
        let anchored = changedAt.addingTimeInterval(m)
        return min(max(anchored, now.addingTimeInterval(m - 60)), now.addingTimeInterval(m + 60))
    }

    public enum Remaining: Equatable, Sendable {
        case lessThanAMinute
        case duration(hours: Int, minutes: Int)
    }

    public static func remaining(_ r: PrinterReport) -> Remaining? {
        guard r.phase.isWorking, let minutes = r.remainingMinutes else { return nil }
        if minutes > 0 { return .duration(hours: minutes / 60, minutes: minutes % 60) }
        // Zero at the very beginning means "not worked out yet", not "done".
        return (r.percent ?? 0) >= 95 ? .lessThanAMinute : nil
    }
}
