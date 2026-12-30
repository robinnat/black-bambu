import XCTest
@testable import BlackBambuCore

final class ReportTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_798_000_000)

    private func state(_ messages: [Data], step: TimeInterval = 1) -> ReportState {
        var s = ReportState()
        for (i, m) in messages.enumerated() { s.apply(m, now: t0.addingTimeInterval(Double(i) * step)) }
        return s
    }

    private func report(_ fields: String) -> PrinterReport {
        state([Fixtures.data("{\"print\":{\"command\":\"push_status\",\(fields)}}")]).report
    }

    // MARK: Full report

    func testFullReport() {
        let r = state([Fixtures.a1miniPrinting]).report
        XCTAssertEqual(r.phase, .printing)
        XCTAssertEqual(r.percent, 42)
        XCTAssertEqual(r.remainingMinutes, 72)
        XCTAssertEqual(r.layer, 120)
        XCTAssertEqual(r.totalLayers, 286)
        XCTAssertEqual(r.nozzle, Temperature(current: 219.4, target: 220))
        XCTAssertEqual(r.bed, Temperature(current: 60.1, target: 60))
        XCTAssertEqual(r.speed, .standard)
        XCTAssertEqual(r.filament, Filament(material: "PLA", colorHex: "F2754E", source: .external))
        XCTAssertEqual(r.jobName, "Headphone stand")
        XCTAssertNil(r.jobStart, "the printer does not give the start time, we do not invent it")
    }

    func testMissingFieldsStayNil() {
        let r = report("\"gcode_state\":\"RUNNING\"")
        XCTAssertNil(r.percent)
        XCTAssertNil(r.remainingMinutes)
        XCTAssertNil(r.layer)
        XCTAssertNil(r.totalLayers)
        XCTAssertNil(r.nozzle.current)
        XCTAssertNil(r.speed)
        XCTAssertNil(r.filament)
        XCTAssertNil(r.jobName)
    }

    func testNumbersSentAsText() {
        let r = report("\"gcode_state\":\"RUNNING\",\"mc_percent\":\"17\",\"layer_num\":\"3\",\"nozzle_temper\":\"218.9\"")
        XCTAssertEqual(r.percent, 17)
        XCTAssertEqual(r.layer, 3)
        XCTAssertEqual(r.nozzle.current, 218.9)
    }

    func testAbsurdValues() {
        let r = report("\"mc_percent\":140,\"mc_remaining_time\":-5,\"total_layer_num\":0,\"spd_lvl\":9,\"nozzle_temper\":\"hot\"")
        XCTAssertEqual(r.percent, 100)
        XCTAssertNil(r.remainingMinutes)
        XCTAssertNil(r.totalLayers)
        XCTAssertNil(r.speed)
        XCTAssertNil(r.nozzle.current)
        XCTAssertEqual(r.phase, .unknown)
    }

    // MARK: Part fan

    func testFanIsRoundedToTheTenAbove() {
        let shown = (0...15).map { report("\"cooling_fan_speed\":\"\($0)\"").fanPercent }
        XCTAssertEqual(shown, [0, 10, 20, 20, 30, 40, 40, 50, 60, 60, 70, 80, 80, 90, 100, 100])
        XCTAssertEqual(report("\"cooling_fan_speed\":9").fanPercent, 60)
    }

    func testStoppedFanIsNotAMissingFan() {
        XCTAssertEqual(report("\"cooling_fan_speed\":\"0\"").fanPercent, 0)
        XCTAssertNil(report("\"gcode_state\":\"RUNNING\",\"heatbreak_fan_speed\":\"15\",\"big_fan1_speed\":\"15\"").fanPercent)
    }

    func testUnreadableFanIsNotGuessed() {
        for value in ["\"\"", "\"fast\"", "null", "{}", "-1", "16", "\"255\""] {
            XCTAssertNil(report("\"cooling_fan_speed\":\(value)").fanPercent, value)
        }
    }

    func testPartialReportChangesOnlyTheFan() {
        func after(_ fields: String) -> PrinterReport {
            state([Fixtures.a1miniPrinting, Fixtures.data("{\"print\":{\"command\":\"push_status\",\"msg\":1,\(fields)}}")]).report
        }
        XCTAssertEqual(after("\"mc_percent\":43").fanPercent, 60)
        XCTAssertEqual(after("\"cooling_fan_speed\":\"15\"").fanPercent, 100)
        XCTAssertEqual(after("\"cooling_fan_speed\":\"15\"").percent, 42)
        XCTAssertEqual(after("\"cooling_fan_speed\":\"0\"").fanPercent, 0)
    }

    // MARK: Speed

    func testSpeedPercentOfEachLevel() {
        XCTAssertEqual(SpeedLevel.allCases.map(\.percent), [50, 100, 124, 166])
        // `spd_mag` missing, or absurd: the value of the table.
        XCTAssertEqual((1...4).map { report("\"spd_lvl\":\($0)").speedPercent }, [50, 100, 124, 166])
        for value in ["0", "-5", "1000", "\"fast\"", "null"] { XCTAssertEqual(report("\"spd_lvl\":3,\"spd_mag\":\(value)").speedPercent, 124, value) }
    }

    func testSpeedPercentAnnouncedByThePrinter() {
        XCTAssertEqual(state([Fixtures.a1miniPrinting]).report.speedPercent, 100)
        XCTAssertEqual(report("\"spd_lvl\":4,\"spd_mag\":170").speedPercent, 170, "the announced value comes before the table")
        XCTAssertEqual(report("\"spd_lvl\":\"3\",\"spd_mag\":\"125\"").speedPercent, 125, "sent as text")
        XCTAssertNil(report("\"spd_mag\":100").speedPercent, "without a level, nothing to show")
        XCTAssertNil(report("\"spd_lvl\":9,\"spd_mag\":100").speedPercent)
    }

    /// The A1 and P1 only send what changes: the percentage of a level does not stay on the next one.
    func testSpeedPercentFollowsTheLevel() {
        func after(_ fields: String) -> PrinterReport {
            state([Fixtures.a1miniPrinting, Fixtures.data("{\"print\":{\"command\":\"push_status\",\"msg\":1,\(fields)}}")]).report
        }
        XCTAssertEqual(after("\"spd_lvl\":3").speedPercent, 124, "not \"Sport, 100%\"")
        XCTAssertEqual(after("\"spd_lvl\":3,\"spd_mag\":125").speedPercent, 125)
        XCTAssertEqual(after("\"spd_mag\":98").speedPercent, 98)
        XCTAssertEqual(after("\"mc_percent\":43").speedPercent, 100)
        XCTAssertEqual(after("\"spd_lvl\":2").speedPercent, 100)
    }

    // MARK: Partial reports

    func testPartialReportKeepsTheRest() {
        let r = state([Fixtures.a1miniPrinting, Fixtures.data("""
        {"print":{"command":"push_status","msg":1,"mc_percent":43,"nozzle_temper":220.1}}
        """)]).report
        XCTAssertEqual(r.percent, 43)
        XCTAssertEqual(r.nozzle, Temperature(current: 220.1, target: 220))
        XCTAssertEqual(r.layer, 120)
        XCTAssertEqual(r.jobName, "Headphone stand")
        XCTAssertEqual(r.filament?.material, "PLA")
    }

    func testPartialAMSReportKeepsOtherSlots() {
        var s = state([Fixtures.idleWithAMS])
        s.apply(Fixtures.data("""
        {"print":{"command":"push_status","msg":1,"ams":{"ams":[{"id":"0","tray":[{"id":"1","tray_type":"PETG","tray_color":"00FF00FF"}]}]}}}
        """), now: t0)
        XCTAssertEqual(s.report.filament, Filament(material: "PETG", colorHex: "00FF00", source: .ams(unit: 0, slot: 1)))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"ams\":{\"tray_now\":\"0\"}}}"), now: t0)
        XCTAssertEqual(s.report.filament, Filament(material: "PLA", colorHex: "76D9F4", source: .ams(unit: 0, slot: 0)))
    }

    func testEmptiedSlotForgetsItsFilament() {
        var s = state([Fixtures.idleWithAMS])
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"1\"}]}]}}}"), now: t0)
        XCTAssertNil(s.report.filament)
    }

    func testRepliesToOtherAppsAreIgnored() {
        var s = state([Fixtures.a1miniPrinting])
        XCTAssertFalse(s.apply(Fixtures.data("{\"print\":{\"command\":\"project_file\",\"subtask_name\":\"Autre\",\"result\":\"success\"}}"), now: t0))
        XCTAssertFalse(s.apply(Fixtures.data("{\"info\":{\"command\":\"get_version\"}}"), now: t0))
        XCTAssertFalse(s.apply(Fixtures.data("not json"), now: t0))
        XCTAssertEqual(s.report.jobName, "Headphone stand")
    }

    // MARK: Filament

    func testActiveFilament() {
        let ams = state([Fixtures.idleWithAMS])
        XCTAssertEqual(ams.report.filament, Filament(material: "PETG", colorHex: "FFF144", source: .ams(unit: 0, slot: 1)))

        func with(_ tray: String) -> Filament? {
            var s = ams
            s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"ams\":{\"tray_now\":\"\(tray)\"}}}"), now: t0)
            return s.report.filament
        }
        XCTAssertEqual(with("254"), Filament(material: "ABS", colorHex: "000000", source: .external))
        XCTAssertNil(with("255"), "with an AMS, 255 means that no spool is loaded")
        XCTAssertNil(with("2"), "empty slot")
        XCTAssertEqual(with("3")?.isTransparent, true)
    }

    func testAMSHTAndVirtualSlot() {
        XCTAssertEqual(
            report("\"ams\":{\"tray_now\":\"128\",\"ams\":[{\"id\":\"128\",\"tray\":[{\"id\":\"0\",\"tray_type\":\"PA\",\"tray_color\":\"101010FF\"}]}]}").filament,
            Filament(material: "PA", colorHex: "101010", source: .ams(unit: 128, slot: 0)))
        XCTAssertEqual(
            report("\"ams\":{\"tray_now\":\"254\",\"ams\":[]},\"vir_slot\":[{\"id\":\"254\",\"tray_type\":\"TPU\",\"tray_color\":\"ABCDEFFF\"}]").filament?.material,
            "TPU")
    }

    // MARK: Temperatures of recent machines

    func testPackedTemperatures() {
        let nozzle = 220 << 16 | 219, bed = 100 << 16 | 98
        let r = report("\"device\":{\"bed\":{\"info\":{\"temp\":\(bed)}},\"extruder\":{\"state\":18,\"info\":[{\"id\":0,\"temp\":25},{\"id\":1,\"temp\":\(nozzle)}]}}")
        XCTAssertEqual(r.nozzle, Temperature(current: 219, target: 220))
        XCTAssertEqual(r.bed, Temperature(current: 98, target: 100))
    }

    func testChamberOnlyWhenMeasured() {
        XCTAssertNil(report("\"chamber_temper\":5").chamber, "fixed value of the machines without a sensor")
        XCTAssertNil(report("\"mc_percent\":1").chamber)
        XCTAssertEqual(report("\"chamber_temper\":36.0").chamber, Temperature(current: 36, target: nil))
        XCTAssertEqual(report("\"device\":{\"ctc\":{\"info\":{\"temp\":3932220}}}").chamber, Temperature(current: 60, target: 60))
    }

    // MARK: File name

    func testJobNameFallsBackToFile() {
        XCTAssertEqual(report("\"subtask_name\":\"\",\"gcode_file\":\"/cache/Screw box.gcode.3mf\"").jobName, "Screw box")
        XCTAssertNil(report("\"subtask_name\":\"\",\"gcode_file\":\"\"").jobName)
    }
}
