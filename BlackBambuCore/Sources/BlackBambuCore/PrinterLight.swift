import BambuCore
import Foundation

/// The light of the machine, as the printer announces it, and where the last click stands.
public struct PrinterLight: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case idle
        /// Asked, not confirmed by a report yet.
        case waiting
        /// The printer said no.
        case refused
        /// No report confirmed it in time.
        case silent
    }

    /// Always the announced state, never the one we asked for.
    public var isOn: Bool
    public var step: Step

    public init(isOn: Bool, step: Step = .idle) { (self.isOn, self.step) = (isOn, step) }

    /// Its name in the reports and in the request.
    static let node = "chamber_light"

    /// Nil if the printer does not mention it, or in an unknown state. A blinking light is on.
    static func isOn(_ lights: JSON?) -> Bool? {
        guard let light = lights?.arrayValue?.first(where: { $0["node"].text == node }) else { return nil }
        return switch light["mode"].text?.lowercased() {
        case "on", "flashing": true
        case "off": false
        default: nil
        }
    }
}
