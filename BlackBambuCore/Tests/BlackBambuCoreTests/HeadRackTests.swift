import XCTest
@testable import BlackBambuCore

/// The rack of the H2C, and the tool holders of the H3C and P3C. Written from the documentation: never tried on a real machine.
final class HeadRackTests: XCTestCase {
    /// A partial message that only speaks of the toolheads.
    private func partial(_ nozzle: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["print": ["command": "push_status", "msg": 1, "device": ["nozzle": nozzle]]])
    }

    private func report(_ code: String, _ title: String, then nozzle: [String: Any]...) throws -> PrinterReport {
        var state = try InventedReports.state(code, title)
        for fields in nozzle { XCTAssertTrue(state.apply(try partial(fields), now: Date(timeIntervalSince1970: 1_798_000_010))) }
        return state.report
    }

    // MARK: Rack of the H2C

    func testSixPlacesOfAnH2C() throws {
        let report = try report("O1C", "h2c")
        XCTAssertEqual(report.rack, [
            RackPlace(number: 1, content: .head, tip: NozzleTip(diameter: 0.4, material: .hardened), lastFilament: Spool(colorHex: "FFFFFF", profile: "GFA00"), isFaulty: false),
            RackPlace(number: 2, content: .head, tip: NozzleTip(diameter: 0.4, material: .hardened, isHighFlow: true), isFaulty: false),
            RackPlace(number: 3, content: .head, tip: NozzleTip(diameter: 0.6, material: .hardened), isFaulty: false),
            RackPlace(number: 4, content: .head, tip: NozzleTip(diameter: 0.2, material: .stainless), isFaulty: false),
            RackPlace(number: 5, content: .mounted, tip: NozzleTip(diameter: 0.4, material: .hardened), lastFilament: Spool(colorHex: "C8102E", profile: "GFA00"), isFaulty: false),
            RackPlace(number: 6, content: .head, tip: NozzleTip(diameter: 0.8, material: .hardened), isFaulty: false),
        ])
        XCTAssertEqual(report.toolHolders, [])
        XCTAssertEqual(report.nozzles.map(\.side), [.left, .right], "its two nozzles do not change")
    }

    /// The list arrives whole: a removed toolhead does not stay on screen.
    func testAHeadLeavesTheRack() throws {
        let left: [[String: Any]] = [["id": 0, "diameter": 0.4, "type": "HS01"], ["id": 1, "diameter": 0.4, "type": "HS01"], ["id": 16, "diameter": 0.4, "type": "HS01"]]
        XCTAssertEqual(try report("O1C", "h2c", then: ["exist": 0x10003, "info": left]).rack.map(\.content), [.head, .empty, .empty, .empty, .mounted, .empty])
        XCTAssertEqual(try report("O1C", "h2c", then: ["exist": 0x10003]).rack.map(\.content), [.head, .empty, .empty, .empty, .mounted, .empty], "`exist` alone is enough")
    }

    func testChangingHead() throws {
        // It goes to fetch toolhead 2, still in its place: the one of place 5 is still mounted.
        XCTAssertEqual(try report("O1C", "h2c", then: ["src_id": 20, "tar_id": 17]).rack.map(\.content), [.head, .head, .head, .head, .mounted, .head])
        // It has taken it, and 5 is back.
        let taken = try report("O1C", "h2c", then: ["src_id": 17, "tar_id": 17, "exist": 0x3D0003]).rack
        XCTAssertEqual(taken.map(\.content), [.head, .mounted, .head, .head, .head, .head])
        XCTAssertEqual(taken[4].tip, NozzleTip(), "put away, but not described yet: we do not guess")
        // No place named: we say empty, not mounted.
        XCTAssertEqual(try report("O1C", "h2c", then: ["src_id": 255, "tar_id": 255]).rack.map(\.content), [.head, .head, .head, .head, .empty, .head])
    }

    func testAFaultyHead() throws {
        let heads: [[String: Any]] = [["id": 16, "stat": 2], ["id": 17, "stat": 4], ["id": 18]]
        XCTAssertEqual(try report("O1C", "h2c", then: ["info": heads]).rack.prefix(3).map(\.isFaulty), [true, nil, nil])
    }

    func testMachinesWithoutARack() throws {
        for (code, title) in [("O1D", "h2d"), ("N6", "x2d"), ("BL-P001", "x1c-three-ams"), ("N2S", "a1-ams-lite"), ("C12", "p1s-old-ams")] {
            let report = try report(code, title)
            XCTAssertEqual(report.rack, [], title)
            XCTAssertEqual(report.toolHolders, [], title)
        }
    }

    // MARK: Tool holders

    func testNineToolHoldersOfAnH3C() throws {
        let report = try report("N10", "h3c")
        let holders = report.toolHolders
        XCTAssertEqual(holders.map(\.number), Array(1...9))
        XCTAssertEqual(holders.map(\.isPresent), Array(repeating: true, count: 9))
        XCTAssertEqual(holders.filter { $0.isTaken != false }.map(\.number), [2])
        XCTAssertEqual(holders[0].source, .ams(unit: 32, slot: 0))
        XCTAssertEqual(holders[1], ToolHolder(number: 2, isPresent: true, isTaken: true, temperature: Temperature(current: 221, target: 220), tip: NozzleTip(diameter: 0.4, material: .hardened),
                                              source: .external, spool: try XCTUnwrap(report.externalSpools.first { $0.side == .tool(2) }?.spool), hasFilament: true, isFaulty: false))
        XCTAssertEqual(holders[1].spool.colorHex, "E8743B", "its spool, not the one of tool holder 1")
        XCTAssertEqual(holders[2].temperature, Temperature(current: 150, target: 150), "put away, but kept warm")
        XCTAssertEqual(holders[2].source, .ams(unit: 32, slot: 2))
        XCTAssertEqual(holders[3].tip, NozzleTip(diameter: 0.6, material: .hardened, isHighFlow: true))
        XCTAssertEqual([holders[3].source, holders[8].source], [nil, nil])
        XCTAssertEqual(holders[7].spool.material, "TPU")
        XCTAssertEqual(holders.map(\.hasFilament), [true, true, true, false, false, false, false, true, false])
        XCTAssertEqual(report.rack, [], "same numbers as the rack of the H2C, but it is not one")
    }

    func testToolHoldersOfAP3C() throws {
        let five = try report("N11", "p3c-composed").toolHolders
        XCTAssertEqual(five.map(\.isPresent), [true, true, true, true, true, false, false])
        XCTAssertEqual(five.first { $0.isTaken == true }?.number, 4)
        XCTAssertEqual(five[3].spool.colorHex, "1F4E9E")
        XCTAssertEqual(five[3].temperature, Temperature(current: 220, target: 220))
        XCTAssertEqual(five[5], ToolHolder(number: 6, isPresent: false))

        let seven = try report("N11", "p3c-no-ams-composed").toolHolders
        XCTAssertEqual(seven.count, 7)
        XCTAssertEqual(seven.first { $0.isTaken == true }?.number, 3)
        XCTAssertEqual([seven[2].spool.material, seven[2].spool.colorHex], ["ABS", "C8102E"])
        XCTAssertEqual(seven[2].temperature, Temperature(current: 240, target: 240))
    }

    /// These machines may only send the tool holder that moved: the others stay.
    func testOnlyTheOneThatMovedIsSent() throws {
        let back: [String: Any] = ["info": [["id": 17, "addr_id": 1, "temp": 180]], "src_id": 255, "tar_id": 255]
        let stored = try report("N10", "h3c", then: back)
        XCTAssertEqual(stored.toolHolders.count, 9)
        XCTAssertEqual(stored.toolHolders.map(\.isTaken), Array(repeating: false, count: 9))
        XCTAssertEqual([stored.toolHolders[1].temperature.current, stored.toolHolders[1].temperature.target], [180, 0])
        XCTAssertEqual(stored.toolHolders[1].tip.diameter, 0.4, "what the message does not repeat stays true")
        XCTAssertEqual(stored.tip, NozzleTip(), "none is taken")

        let next = try report("N10", "h3c", then: back, ["info": [["id": 0, "addr_id": 3]], "src_id": 19, "tar_id": 19])
        XCTAssertEqual(next.toolHolders.filter { $0.isTaken != false }.map(\.number), [4])
        XCTAssertEqual(next.tip.diameter, 0.6, "the toolhead is the one of the taken tool holder")
    }

    /// Each one follows its temperature: taking another tool holder does not look like heating.
    func testEachOneHeatsOnItsOwn() throws {
        func trends(_ heads: [[String: Any]]...) throws -> [HeatTrend] {
            var state = try InventedReports.state("N10", "h3c")
            for head in heads { XCTAssertTrue(state.apply(try partial(["info": head]))) }
            return state.report.toolHolders.map(\.temperature.trend)
        }
        XCTAssertEqual(try trends(), Array(repeating: .stable, count: 9))
        let heating: [[String: Any]] = [["id": 18, "addr_id": 2, "temp": 220 << 16 | 150]], close: [[String: Any]] = [["id": 18, "addr_id": 2, "temp": 220 << 16 | 217]]
        XCTAssertEqual(try trends(heating), [.stable, .stable, .heating] + Array(repeating: .stable, count: 6))
        XCTAssertEqual(try trends(heating, close)[2], .heating, "not at its target yet")
        XCTAssertEqual(try trends(close)[2], .stable)
        XCTAssertEqual(try trends([["id": 16, "addr_id": 0, "temp": 120]])[0], .cooling)
    }

    /// The place of what feeds each one: the one where its spool is linked.
    func testWhereEachOneIsFed() throws {
        let holders = try report("N10", "h3c").toolHolders
        XCTAssertEqual(holders.map(\.place), [SpoolPlace(unit: 32, slot: 0), SpoolPlace(unit: 254, slot: 0), SpoolPlace(unit: 32, slot: 2), nil, nil, nil, nil, SpoolPlace(unit: 248, slot: 0), nil])
        XCTAssertEqual(holders[7].externalPlace, SpoolPlace(unit: 248, slot: 0))
    }

    /// The new one is announced before the old one is said to be put back.
    func testTwoSaidToBeTaken() throws {
        let both: [[String: Any]] = [["id": 0, "addr_id": 3]]
        let known = try report("N10", "h3c", then: ["info": both, "tar_id": 19])
        XCTAssertEqual(known.toolHolders.filter { $0.isTaken == true }.map(\.number), [4])
        XCTAssertEqual(known.toolHolders[1].isTaken, false)
        XCTAssertEqual(known.tip.diameter, 0.6)

        let unknown = try report("N10", "h3c", then: ["info": both, "tar_id": 255])
        XCTAssertEqual([unknown.toolHolders[1].isTaken, unknown.toolHolders[3].isTaken], [nil, nil])
        XCTAssertEqual(unknown.toolHolders[0].isTaken, false)
        XCTAssertEqual(unknown.tip, NozzleTip(), "two are possible: we do not choose")
    }

    func testAToolHolderIsRemoved() throws {
        let report = try report("N10", "h3c", then: ["hc": 0b1_1111_1011])
        XCTAssertEqual(report.toolHolders[2], ToolHolder(number: 3, isPresent: false), "removed: neither temperature nor spool")
        let working = try self.report("N10", "h3c", then: ["hc": 0b1_1111_1101])
        XCTAssertEqual([working.toolHolders[1].isPresent, working.toolHolders[1].isTaken], [true, true], "the working one is there")
    }

    func testWhatStatSays() throws {
        let heads: [[String: Any]] = [["id": 16, "addr_id": 0, "stat": 162], ["id": 18, "addr_id": 2, "stat": 1], ["id": 19, "addr_id": 3, "stat": 64], ["id": 20, "addr_id": 4, "stat": 6]]
        let holders = try report("N10", "h3c", then: ["info": heads]).toolHolders
        XCTAssertEqual([0, 2, 3, 4].map { holders[$0].hasFilament }, [true, false, nil, false])
        XCTAssertEqual([0, 2, 3, 4].map { holders[$0].isFaulty }, [true, false, false, nil])
    }

    /// Recognised by its external spools only, and without a word about its toolheads: we do not invent tool holders.
    func testNothingSaidAboutTheHeads() throws {
        for heads: [String: Any] in [[:], ["nozzle": ["exist": 1, "info": [["id": 0, "diameter": 0.4, "type": "HS01"]]]]] {
            let report = try InventedReports.state("N10", "h3c", changes: ["device": heads.merging(["holder": ["info2": 16355]]) { $1 }]).report
            XCTAssertEqual(report.toolHolders, [])
            XCTAssertEqual(report.rack, [])
            XCTAssertEqual(report.tip.diameter, 0.4, "the toolhead in place is read as before")
        }
    }
}
