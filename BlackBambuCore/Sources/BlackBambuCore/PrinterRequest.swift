import BambuCore
import BambuLAN
import Foundation

/// Everything the app can send to a printer: its state request, and the light.
/// A closed type, without free text: no other command can leave. `RequestTests` reads every message again.
public enum PrinterRequest: Equatable, Sendable, CaseIterable {
    /// "pushall": the full state. Its rhythm is kept by `PushAllGate`.
    case state
    /// The light of the machine, `chamber_light`. Only on a click of the person.
    case light(on: Bool)

    public static let allCases: [PrinterRequest] = [.state, .light(on: true), .light(on: false)]

    func payload(sequence: String) -> Data {
        switch self {
        case .state: return BambuMQTT.pushAllPayload(sequence: sequence)
        case .light(let isOn):
            // The four durations only serve for blinking, but the documentation (OpenBambuAPI) says to always give them.
            let json: JSON = ["system": [
                "sequence_id": .string(sequence), "command": "ledctrl", "led_node": .string(PrinterLight.node), "led_mode": isOn ? "on" : "off",
                "led_on_time": 500, "led_off_time": 500, "loop_times": 1, "interval_time": 1000,
            ]]
            return (try? json.serialized()) ?? Data()
        }
    }
}

/// The answer to the light. Another app that controls the same printer receives its own on the same topic, with another number.
struct RequestReply: Equatable {
    let sequence: String?
    let result: String?
    /// Why the printer refuses, when it says so.
    let errorCode: Int?

    init?(_ payload: Data) {
        guard let parts = (try? JSON.parse(payload))?.objectValue?.values, let body = parts.first(where: { $0["command"].text == "ledctrl" }) else { return nil }
        (sequence, result, errorCode) = (body["sequence_id"].text ?? body["sequence_id"].int.map(String.init), body["result"].text, body["err_code"].int)
    }

    var isRefused: Bool { result.map { $0.lowercased() != "success" } ?? false }

    /// What the log keeps of it: the result and the code, never the rest of the message.
    var shape: String { "result \(result.map { String($0.prefix(20)) } ?? "none"), code \(errorCode.map { String($0, radix: 16) } ?? "none")" }
}

/// What the connection needs. `MQTTSession` for real, a fake one in the tests. Sending a message written by hand is not possible here.
public protocol PrinterTransport: AnyObject, Sendable {
    var events: AsyncStream<MQTTSession.Event> { get }
    func start()
    func stop()
    func subscribe(_ topic: String)
    func send(_ request: PrinterRequest, serial: String, sequence: String)
}

extension MQTTSession: PrinterTransport {
    public func send(_ request: PrinterRequest, serial: String, sequence: String) {
        publish(BambuMQTT.requestTopic(serial: serial), request.payload(sequence: sequence))
    }
}
