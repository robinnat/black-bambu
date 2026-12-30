import XCTest
@testable import BlackBambuCore

/// The invented reports of `docs/printers/reports.md`, read from the document: a single place to correct them.
enum InventedReports {
    private static let document = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../docs/printers/reports.md").standardizedFileURL

    /// The first JSON block under a title of the document.
    private static func block(_ title: String) throws -> [String: Any] {
        let text = try String(contentsOf: document, encoding: .utf8)
        let section = try XCTUnwrap(text.components(separatedBy: "\n## `\(title)`: ").dropFirst().first ?? text.components(separatedBy: "\n### \(title)\n").dropFirst().first, title)
        let json = try XCTUnwrap(section.components(separatedBy: "```json\n").dropFirst().first?.components(separatedBy: "\n```").first, title)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], title)
    }

    /// A full report receives the common fields; a partial message goes as it is.
    static func data(_ title: String, _ changes: [String: Any] = [:]) throws -> Data {
        var fields = try block(title)
        if fields["msg"] == nil { fields = try block("Common fields").merging(fields) { $1 } }
        return try JSONSerialization.data(withJSONObject: ["print": fields.merging(changes) { $1 }])
    }

    /// The state after these reports, sent one after the other by this machine.
    static func state(_ code: String, _ titles: String..., changes: [String: Any] = [:]) throws -> ReportState {
        var state = ReportState(model: .detect(announced: code, serial: ""))
        for title in titles { XCTAssertTrue(state.apply(try data(title, changes), now: Date(timeIntervalSince1970: 1_798_000_000)), title) }
        return state
    }
}

/// What the app takes from the reports of the other machines. Written from the documentation: only the A1 mini was tried for real.
final class InventedReportTests: XCTestCase {
    private func unit(_ report: PrinterReport, _ id: Int) -> AMSUnit? { report.amsUnits?.first { $0.id == id } }

    // MARK: Kind of AMS

    func testAnOldAMSIsNotALiteOne() throws {
        for code in ["C12", "C11", "BL-P001"] {
            let report = try InventedReports.state(code, "p1s-old-ams").report
            XCTAssertEqual(unit(report, 0)?.kind, .ams, code)
            XCTAssertEqual(unit(report, 0)?.humidity, Humidity(level: 3), "\(code): its level is true, even at 0.0 °C")
            XCTAssertEqual(report.filament, Filament(material: "PLA", colorHex: "1F4E9E", source: .ams(unit: 0, slot: 1)))
            XCTAssertNil(report.chamber)
        }
    }

    func testLiteAMSOfAnA1() throws {
        for code in ["N1", "N2S", "Bambu Lab A1"] {
            let report = try InventedReports.state(code, "a1-ams-lite").report
            XCTAssertEqual(unit(report, 0)?.kind, .lite, code)
            XCTAssertNil(unit(report, 0)?.humidity, code)
            XCTAssertEqual(unit(report, 0)?.slots.map(\.isEmpty), [false, false, false, true], code)
            XCTAssertEqual(report.filament, Filament(material: "PETG", colorHex: "C8102E", source: .ams(unit: 0, slot: 2)), code)
            XCTAssertEqual(report.nozzle, Temperature(current: 219.6, target: 220), code)
            XCTAssertEqual(report.fanPercent, 100, code)
            XCTAssertNil(report.chamber, code)
        }
    }

    func testThreeSortsOfAMS() throws {
        let report = try InventedReports.state("BL-P001", "x1c-three-ams").report
        XCTAssertEqual(report.amsUnits?.map(\.kind), [.ams, .pro2, .ht])
        XCTAssertEqual(report.amsUnits?.map(\.humidity), [Humidity(level: 4, percent: 22), Humidity(level: 4, percent: 15), Humidity(percent: 12)])
        XCTAssertEqual(report.filament, Filament(material: "PC", colorHex: "C0C0C0", source: .ams(unit: 128, slot: 0)))
        XCTAssertEqual(report.chamber?.current, 41)
    }

    // MARK: Tool holders

    /// Tool holder 2 works with its external spool: 254, not 255 which belongs to the first one.
    func testToolHolderUsesItsOwnSpool() throws {
        let report = try InventedReports.state("N10", "h3c").report
        XCTAssertEqual(report.externalSpools.map(\.side), (1...9).map { .tool($0) })
        XCTAssertEqual(report.externalSpools.filter { $0.isInUse == true }, [ExternalSpool(side: .tool(2), spool: Spool(material: "PLA", colorHex: "E8743B"), isInUse: true)])
        XCTAssertEqual(report.externalSpools.map(\.spool.material), ["PETG", "PLA", nil, nil, nil, nil, nil, "TPU", nil])
        XCTAssertEqual(report.filament, Filament(material: "PLA", colorHex: "E8743B", source: .external))
        XCTAssertEqual(report.nozzle, Temperature(current: 221, target: 220))
        XCTAssertEqual(report.nozzles, [])
        let rack = unit(report, 32)
        XCTAssertEqual(rack?.kind, .rack3H)
        XCTAssertEqual(rack?.slots.filter { $0.isEmpty == false }.map(\.id), [0, 2])
        XCTAssertEqual(rack?.zones.map(\.humidity), [Humidity(level: 5, percent: 12), Humidity(level: 3, percent: 35)])
    }

    func testToolHolderFedByItsAMS() throws {
        let report = try InventedReports.state("N11", "p3c-composed").report
        XCTAssertEqual(unit(report, 33)?.kind, .rack3P)
        XCTAssertEqual(unit(report, 33)?.slots.map(\.isEmpty), [false, false, false, false, true, true, true])
        XCTAssertEqual(report.filament, Filament(material: "PLA", colorHex: "1F4E9E", source: .ams(unit: 33, slot: 3)))
        XCTAssertEqual(report.externalSpools.filter { $0.isInUse == true }, [])
    }

    /// Without a module: the spool on screen is the one of tool holder 3, and the app counts none.
    func testNoGramsAreCountedOnAToolHolder() throws {
        let report = try InventedReports.state("N11", "p3c-no-ams-composed").report
        XCTAssertEqual(report.amsUnits, [])
        XCTAssertEqual(report.filament, Filament(material: "ABS", colorHex: "C8102E", source: .external))
        XCTAssertNil(SpoolSignature(report))
    }

    /// Even with a single spool announced, or without saying which tool holder is working.
    func testUnsureToolHolderHasNoSource() throws {
        let one = try InventedReports.state("N11", "p3c-no-ams-composed", changes: ["vir_slot": [["id": "255", "tray_type": "PETG", "tray_color": "2E7D32FF"]]]).report
        XCTAssertEqual(one.externalSpools.map(\.side), [.tool(1)])
        XCTAssertNil(one.filament)
        XCTAssertNil(SpoolSignature(one))
        let silent = try InventedReports.state("N11", "p3c-no-ams-composed", changes: ["device": ["holder": ["info2": 4069]], "hw_switch_state": 1]).report
        XCTAssertNil(silent.source)
        XCTAssertNil(silent.filament)
        XCTAssertEqual(silent.externalSpools.filter { $0.isInUse != nil }, [])
    }

    /// The rack of the H2C is not a tool holder: it keeps one spool on the left and one on the right.
    func testRackOfAnH2CKeepsItsTwoSides() throws {
        let report = try InventedReports.state("O1C", "h2c").report
        XCTAssertEqual(report.externalSpools.map(\.side), [.right, .left])
        XCTAssertEqual(report.nozzles.map(\.source), [.external, .ams(unit: 0, slot: 0)])
        XCTAssertEqual(report.nozzles.map(\.temperature), [Temperature(current: 40, target: 0), Temperature(current: 220, target: 220)])
        XCTAssertEqual(report.filament, Filament(material: "PLA", colorHex: "C8102E", source: .ams(unit: 0, slot: 0)))
    }

    // MARK: Two nozzles

    func testEachNozzleHasItsTemperature() throws {
        let x2d = try InventedReports.state("N6", "x2d").report
        XCTAssertEqual(x2d.nozzles.map(\.side), [.left, .right])
        XCTAssertEqual(x2d.nozzles.map(\.temperature), [Temperature(current: 220, target: 220), Temperature(current: 151, target: 170, .heating)])
        XCTAssertEqual(x2d.nozzles.map(\.isWorking), [true, false])
        XCTAssertEqual(x2d.nozzles.map(\.spool.material), ["PLA", "PVA"])
        XCTAssertEqual(x2d.nozzle, Temperature(current: 220, target: 220))
        XCTAssertEqual(x2d.chamber, Temperature(current: 44, target: 50, .heating))
    }

    /// Here `nozzle_temper` gives the other nozzle: do not read it, even during the change.
    func testChangingNozzleKeepsTheLastOne() throws {
        var state = try InventedReports.state("O1D", "h2d")
        let right = Temperature(current: 255, target: 255), left = Temperature(current: 180, target: 180)
        XCTAssertEqual(state.report.nozzle, right)
        XCTAssertEqual(state.report.nozzles.map(\.temperature), [left, right])
        let filament = state.report.filament
        XCTAssertEqual(filament, Filament(material: "PETG", colorHex: "000000", source: .ams(unit: 0, slot: 2)))

        XCTAssertTrue(state.apply(try InventedReports.data("h2d-nozzle-change")))
        XCTAssertEqual(state.report.nozzle, right)
        XCTAssertEqual(state.report.nozzles.map(\.temperature), [left, right])
        XCTAssertEqual(state.report.nozzles.map(\.isWorking), [false, true])
        XCTAssertEqual(state.report.filament, filament)
        // The app restarts at the same moment: it remembers.
        XCTAssertEqual(try JSONDecoder().decode(ReportState.self, from: JSONEncoder().encode(state)).report, state.report)

        // The left one takes over: 180 next to 255 is neither heating nor cooling.
        XCTAssertTrue(state.apply(try InventedReports.data("h2d-nozzle-change", ["device": ["extruder": ["state": 18]]])))
        XCTAssertEqual(state.report.nozzle, left)
        XCTAssertEqual(state.report.nozzles.map(\.isWorking), [true, false])
        XCTAssertEqual(state.report.filament?.source, .ams(unit: 128, slot: 0))
    }

    /// First report received in the middle of a change: we do not know yet which one is working.
    func testChangeAtTheFirstReport() throws {
        var state = ReportState(model: .detect(announced: "O1D", serial: ""))
        let full = try InventedReports.data("h2d")
        var fields = try XCTUnwrap((JSONSerialization.jsonObject(with: full) as? [String: Any])?["print"] as? [String: Any])
        var device = try XCTUnwrap(fields["device"] as? [String: Any]), extruder = try XCTUnwrap(device["extruder"] as? [String: Any])
        extruder["state"] = 498
        device["extruder"] = extruder
        fields["device"] = device
        XCTAssertTrue(state.apply(try JSONSerialization.data(withJSONObject: ["print": fields])))
        XCTAssertEqual(state.report.nozzle, Temperature(current: nil, target: nil))
        XCTAssertNil(state.report.filament)
        XCTAssertEqual(state.report.nozzles.map(\.temperature.current), [180, 255])
    }

    // MARK: What is screwed on the toolhead

    func testTipOfEachNozzle() throws {
        let x2d = try InventedReports.state("N6", "x2d").report
        XCTAssertEqual(x2d.nozzles.map(\.tip), [NozzleTip(diameter: 0.4, material: .hardened), NozzleTip(diameter: 0.6, material: .stainless)])
        XCTAssertEqual(x2d.tip, NozzleTip(), "`nozzle_diameter` only describes one, without saying which")
        XCTAssertEqual(try InventedReports.state("O1D", "h2d").report.nozzles.map(\.tip), [NozzleTip(diameter: 0.4, material: .hardened, isHighFlow: true), NozzleTip(diameter: 0.4, material: .hardened)])
        XCTAssertEqual(try InventedReports.state("O1C", "h2c").report.nozzles.map(\.tip.diameter), [0.4, 0.4], "not those of the rack")
        XCTAssertEqual(try InventedReports.state("BL-P001", "x1c-three-ams").report.tip, NozzleTip(diameter: 0.4, material: .hardened))
        XCTAssertEqual(try InventedReports.state("N10", "h3c").report.tip, NozzleTip(diameter: 0.4, material: .hardened), "the one of the taken tool holder")
    }

    func testCodesOfTheTip() throws {
        func tip(_ type: String) throws -> NozzleTip {
            try InventedReports.state("N7", "p2s", changes: ["device": ["nozzle": ["info": [["id": 0, "diameter": 0.4, "type": type]]]]]).report.tip
        }
        XCTAssertEqual(try tip("HX05"), NozzleTip(diameter: 0.4, material: .tungsten))
        XCTAssertEqual(try tip("HE00-0.4"), NozzleTip(diameter: 0.4, material: .stainless, isHighFlow: true))
        XCTAssertEqual(try tip("HH09"), NozzleTip(diameter: 0.4, isHighFlow: true), "unknown material")
        for unknown in ["HZ01", "XS01", "H", "", "N/A"] { XCTAssertEqual(try tip(unknown), NozzleTip(diameter: 0.4), unknown) }

        func old(_ diameter: Any, _ type: String) throws -> NozzleTip { try InventedReports.state("C12", "p1s-old-ams", changes: ["nozzle_diameter": diameter, "nozzle_type": type]).report.tip }
        XCTAssertEqual(try old("0.6", "hardened_steel"), NozzleTip(diameter: 0.6, material: .hardened))
        XCTAssertEqual(try old(0.2, "stainless_steel"), NozzleTip(diameter: 0.2, material: .stainless))
        XCTAssertEqual(try old("0", "?"), NozzleTip())
    }

    // MARK: The nozzle each module feeds

    func testEachUnitFeedsItsNozzle() throws {
        XCTAssertEqual(try InventedReports.state("N6", "x2d").report.amsUnits?.map(\.nozzles), [[.left]])
        XCTAssertEqual(try InventedReports.state("O1D", "h2d").report.amsUnits?.map(\.nozzles), [[.right], [.left]])
        XCTAssertEqual(try InventedReports.state("BL-P001", "x1c-three-ams").report.amsUnits?.map(\.nozzles), [[], [], []], "a single nozzle: nothing to say")
        func fed(_ info: String) throws -> Set<NozzleSide>? {
            var state = try InventedReports.state("O1D", "h2d")
            XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"ams\":{\"ams\":[{\"id\":\"0\",\"info\":\"\(info)\"}]}}}")))
            return unit(state.report, 0)?.nozzles
        }
        XCTAssertEqual(try fed("1e03"), [.left, .right])
        XCTAssertEqual(try fed("1f03"), [])
        XCTAssertEqual(try fed("?"), [])
    }

    // MARK: Air and drying

    func testDrying() throws {
        let x1c = try InventedReports.state("BL-P001", "x1c-three-ams").report
        XCTAssertEqual(x1c.amsUnits?.map(\.drying), [nil, Drying(.drying, remaining: 310), nil])
        XCTAssertNil(unit(x1c, 1)?.drying(of: 0), "the whole module is drying, not one place")

        let rack = try XCTUnwrap(unit(try InventedReports.state("N10", "h3c").report, 32))
        XCTAssertNil(rack.drying)
        XCTAssertEqual(rack.air, Humidity(level: 3, percent: 35), "the zone that is not drying")
        XCTAssertEqual((0...8).filter { rack.drying(of: $0) != nil }, [5, 7])
        XCTAssertEqual(rack.drying(of: 5), Drying(.drying, remaining: 95))
    }

    func testDryingSteps() throws {
        func drying(_ info: String, _ minutes: Int) throws -> Drying? {
            var state = try InventedReports.state("C12", "p1s-ht")
            XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"ams\":{\"ams\":[{\"id\":\"128\",\"info\":\"\(info)\",\"dry_time\":\(minutes)}]}}}")))
            return unit(state.report, 128)?.drying(of: 0)
        }
        XCTAssertNil(try drying("1004", 310), "stopped: the leftover time does not count")
        XCTAssertEqual(try drying("1014", 310), Drying(.drying, remaining: 310))
        XCTAssertEqual(try drying("1024", 0), Drying(.drying))
        XCTAssertEqual(try drying("1034", 12), Drying(.ending))
        XCTAssertEqual(try drying("1044", 0), Drying(.ending))
        XCTAssertEqual(try drying("1054", 0), Drying(.failed))
        XCTAssertNil(try drying("1064", 5))
    }

    // MARK: Preparation

    func testUnknownStageIsAPreparation() throws {
        XCTAssertEqual(try InventedReports.state("C12", "p1s-ht").report.phase, .preparing(.nozzleOffset))
        func phase(_ stage: Int, layer: Int = 0) throws -> PrintPhase { try InventedReports.state("C12", "p1s-ht", changes: ["stg_cur": stage, "layer_num": layer]).report.phase }
        let unnamed = [10, 12, 15, 18, 31, 36, 37, 38] + Array(41...46) + [52, 53, 55, 56, 57] + Array(59...62) + Array(65...68) + [70, 71, 72, 74, 75, 78, 120]
        for stage in unnamed { XCTAssertEqual(try phase(stage), .preparing(nil), "\(stage)") }
        for (stage, step) in [50: PreparationStep.settingBedTemperature, 51: .calibrationLines, 58: .heatingFirstLayer, 63: .waitingForChamber, 76: .preExtrusion, 77: .preparingAMS] {
            XCTAssertEqual(try phase(stage), .preparing(step), "\(stage)")
        }
        for stage in [0, 255, -1] { XCTAssertEqual(try phase(stage), .printing, "\(stage): no stage") }
        for stage in [5, 6, 16, 17, 20, 21, 23, 26, 27, 28, 30, 32, 33, 34, 35] { XCTAssertEqual(try phase(stage), .printing, "\(stage): a pause, not a preparation") }
        XCTAssertEqual(try phase(39, layer: 3), .printing)
    }

    // MARK: What goes away

    func testSpoolTakenOutOfAnAMSHT() throws {
        var state = try InventedReports.state("C12", "p1s-ht")
        XCTAssertEqual(unit(state.report, 128)?.slots, [AMSSlot(id: 0, isEmpty: false, spool: Spool(material: "PETG", colorHex: "000000"), isInUse: false)])
        XCTAssertEqual(state.report.amsUnits?.map(\.humidity), [Humidity(level: 4, percent: 24), Humidity(percent: 10)])
        XCTAssertTrue(state.apply(try InventedReports.data("p1s-ht-removed")))
        XCTAssertEqual(unit(state.report, 128)?.slots, [AMSSlot(id: 0, isEmpty: true, isInUse: false)])
        XCTAssertEqual(unit(state.report, 0)?.slots.first?.spool.material, "PLA")
        XCTAssertEqual(state.report.phase, .preparing(.settingBedTemperature))
    }

    func testUnpluggedLiteAMSOfAnA2L() throws {
        var state = try InventedReports.state("N9", "a2l")
        XCTAssertEqual(state.report.amsUnits?.map(\.kind), [.ams, .lite])
        XCTAssertEqual(state.report.amsUnits?.map(\.humidity), [Humidity(level: 4, percent: 24), nil])
        XCTAssertEqual(unit(state.report, 16)?.slots.map(\.isEmpty), [true, false, false, true])
        XCTAssertEqual(state.report.filament, Filament(material: "PLA", colorHex: "1F4E9E", source: .ams(unit: 16, slot: 2)))
        XCTAssertTrue(state.apply(try InventedReports.data("a2l-lite-unplugged")))
        XCTAssertEqual(state.report.amsUnits?.map(\.id), [0])
        XCTAssertEqual(unit(state.report, 0)?.slots.map(\.isEmpty), [false, false, true, true])
    }

    /// Each kind of module has its place in the bit fields. The places of the AMS 3P go beyond 32 bits.
    func testRemovedUnitsAndSpoolsByKind() throws {
        func after(_ code: String, _ report: String, _ ams: [String: Any]) throws -> [AMSUnit]? {
            var state = try InventedReports.state(code, report)
            let message = try JSONSerialization.data(withJSONObject: ["print": ["command": "push_status", "msg": 1, "ams": ams]])
            XCTAssertTrue(state.apply(message))
            return state.report.amsUnits
        }
        XCTAssertEqual(try after("N10", "h3c", ["tray_exist_bits": "40000000"])?.first?.slots.filter { $0.isEmpty == false }.map(\.id), [2])
        XCTAssertEqual(try after("N11", "p3c-composed", ["tray_exist_bits": "10000000000"])?.first?.slots.filter { $0.isEmpty == false }.map(\.id), [3])
        XCTAssertEqual(try after("N10", "h3c", ["ams_exist_bits": "1"]), [])
        XCTAssertEqual(try after("N11", "p3c-composed", ["ams_exist_bits": "2000"]), [])
        XCTAssertEqual(try after("BL-P001", "x1c-three-ams", ["ams_exist_bits": "3"])?.map(\.id), [0, 1])
    }

    /// A kind of module the app does not know: it concludes nothing from it and erases nothing.
    func testUnknownKindIsNeverErased() throws {
        var state = ReportState()
        let unit = "{\"id\":\"40\",\"info\":\"9\",\"tray\":[{\"id\":\"0\",\"state\":11,\"tray_type\":\"PLA\",\"tray_color\":\"FFFFFFFF\"}]}"
        for ams in ["{\"ams\":[\(unit)]}", "{\"ams_exist_bits\":\"1\",\"tray_exist_bits\":\"1\"}"] {
            XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"ams\":\(ams)}}")))
        }
        XCTAssertEqual(state.report.amsUnits, [AMSUnit(id: 40, slots: [AMSSlot(id: 0, isEmpty: false, spool: Spool(material: "PLA", colorHex: "FFFFFF"))])])
    }

    // MARK: Fan

    func testFanOfAnAirDuct() throws {
        var state = try InventedReports.state("N7", "p2s")
        XCTAssertEqual(state.report.fanPercent, 90, "the air duct, like Bambu Studio, not the 70% of the old field")
        XCTAssertEqual(state.report.filament, Filament(material: "PLA", colorHex: "C8102E", source: .ams(unit: 0, slot: 1)))
        XCTAssertEqual(state.report.chamber?.current, 38)
        // A partial message may only speak of another part of the duct.
        func send(_ parts: String) { XCTAssertTrue(state.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"msg\":1,\"device\":{\"airduct\":{\"parts\":[\(parts)]}}}}"))) }
        send("{\"id\":160,\"state\":10}")
        XCTAssertEqual(state.report.fanPercent, 90)
        send("{\"id\":16,\"state\":\(1 << 8 | 35)}")
        XCTAssertEqual(state.report.fanPercent, 35)
        send("{\"id\":16,\"state\":180}")
        XCTAssertEqual(state.report.fanPercent, 70, "off the scale: the old field")
    }
}

private extension Temperature {
    init(current: Double?, target: Double?, _ trend: HeatTrend) { self.init(current: current, target: target); self.trend = trend }
}
