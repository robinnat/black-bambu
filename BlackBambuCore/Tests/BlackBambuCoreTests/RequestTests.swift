import BambuCore
import BambuLAN
import XCTest
@testable import BlackBambuCore

/// Everything the app can publish. Adding a case to `PrinterRequest` without writing it here makes these tests fail.
final class RequestTests: XCTestCase {
    func testEveryMessageTheAppCanSend() throws {
        let light: (String) -> [String: NSDictionary] = { mode in
            ["system": ["sequence_id": "7", "command": "ledctrl", "led_node": "chamber_light", "led_mode": mode,
                        "led_on_time": 500, "led_off_time": 500, "loop_times": 1, "interval_time": 1000]]
        }
        let expected: [[String: NSDictionary]] = [
            ["pushing": ["sequence_id": "7", "command": "pushall", "version": 1, "push_target": 1]], light("on"), light("off"),
        ]
        let sent = try PrinterRequest.allCases.map { try JSONSerialization.jsonObject(with: $0.payload(sequence: "7")) as? NSDictionary }
        XCTAssertEqual(sent, expected.map { $0 as NSDictionary })
        for request in PrinterRequest.allCases {
            switch request {   // without "default": one more case does not compile
            case .state, .light: break
            }
        }
    }

    /// A single place in the code publishes, and it can only send a `PrinterRequest`.
    func testNothingElsePublishes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var found: [String] = [], read = 0
        for folder in ["App", "BlackBambuCore/Sources"] {
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift" else { continue }
                read += 1
                for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") where line.contains("publish(") || line.contains("BambuPrinter(") || line.contains("requestTopic") {
                    found.append(file.lastPathComponent + " : " + line.trimmingCharacters(in: .whitespaces))
                }
            }
        }
        XCTAssertGreaterThan(read, 40)
        XCTAssertEqual(found, ["PrinterRequest.swift : publish(BambuMQTT.requestTopic(serial: serial), request.payload(sequence: sequence))"])
    }

    /// The log keeps what it takes to understand an answer, without copying anything from the message.
    func testShapeOfAReply() {
        func shape(_ json: String) -> String? { RequestReply(Fixtures.data(json))?.shape }
        XCTAssertEqual(shape("{\"system\":{\"command\":\"ledctrl\",\"sequence_id\":\"7\",\"result\":\"failed\",\"reason\":\"mqtt message verify failed\",\"err_code\":84033543}}"), "result failed, code 5024007")
        XCTAssertEqual(shape("{\"system\":{\"command\":\"ledctrl\",\"led_node\":\"secret\"}}"), "result none, code none")
        XCTAssertEqual(shape("{\"system\":{\"command\":\"ledctrl\",\"result\":\"\(String(repeating: "a", count: 300))\"}}")?.count, 38)
        XCTAssertNil(shape("{\"print\":{\"command\":\"print_speed\",\"result\":\"success\"}}"), "the answer to another app")
        XCTAssertNil(shape("{\"print\":{\"command\":\"push_status\",\"result\":\"success\"}}"))
    }

    func testLightInTheReport() {
        func light(_ lights: String) -> Bool? {
            var state = ReportState()
            state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"lights_report\":\(lights)}}"))
            return state.report.isLightOn
        }
        XCTAssertEqual(light("[{\"node\":\"chamber_light\",\"mode\":\"on\"}]"), true)
        XCTAssertEqual(light("[{\"mode\":\"flashing\",\"node\":\"work_light\"},{\"mode\":\"off\",\"node\":\"chamber_light\"}]"), false)
        XCTAssertEqual(light("[{\"node\":\"chamber_light\",\"mode\":\"flashing\"}]"), true)
        XCTAssertNil(light("[{\"node\":\"work_light\",\"mode\":\"on\"}]"), "another light does not count")
        XCTAssertNil(light("[{\"node\":\"chamber_light\",\"mode\":\"?\"}]"))
        XCTAssertNil(light("[]"))
        XCTAssertNil(light("null"))
    }

    /// A change that only speaks of one light does not erase the other.
    func testLightsAreMergedByName() {
        var state = ReportState()
        for lights in ["{\"node\":\"chamber_light\",\"mode\":\"on\"},{\"node\":\"work_light\",\"mode\":\"off\"}", "{\"node\":\"work_light\",\"mode\":\"flashing\"}"] {
            state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"lights_report\":[\(lights)]}}"))
        }
        XCTAssertEqual(state.report.isLightOn, true)
        state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"lights_report\":[{\"node\":\"chamber_light\",\"mode\":\"off\"}]}}"))
        XCTAssertEqual(state.report.isLightOn, false)
    }
}
