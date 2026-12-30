import XCTest
@testable import BlackBambuCore

/// AMS, external spools and Wi-Fi. The shape of the reports follows those published by the community, with invented values.
final class FilamentTests: XCTestCase {
    private func state(_ messages: String...) -> ReportState {
        var s = ReportState()
        for m in messages { push(m, to: &s) }
        return s
    }

    private func push(_ fields: String, to s: inout ReportState) {
        XCTAssertTrue(s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\(fields)}}"), now: Date(timeIntervalSince1970: 1_798_000_000)), fields)
    }

    private func slot(_ s: ReportState, _ unit: Int, _ slot: Int) -> AMSSlot? {
        s.report.amsUnits?.first { $0.id == unit }?.slots.first { $0.id == slot }
    }

    private func tray(_ id: Int, _ material: String, _ color: String, state: Int? = nil) -> String {
        "{\"id\":\"\(id)\",\(state.map { "\"state\":\($0)," } ?? "")\"tray_type\":\"\(material)\",\"tray_color\":\"\(color)\"}"
    }

    /// An AMS with 4 slots, slot 2 empty, slot 1 in use.
    private var fourSlots: String {
        """
        "ams":{"ams_exist_bits":"1","tray_exist_bits":"b","tray_now":"1","ams":[{"id":"0","humidity":"4","humidity_raw":"27","temp":"24.5","tray":[
        \(tray(0, "PLA", "76D9F4FF", state: 11)),\(tray(1, "PETG", "FFF144FF", state: 11)),{"id":"2","state":10},\(tray(3, "PLA", "FF80FF00", state: 11))]}]}
        """
    }

    // MARK: Slots

    func testSlots() {
        let units = state(fourSlots).report.amsUnits
        XCTAssertEqual(units, [AMSUnit(id: 0, kind: .ams, slots: [
            AMSSlot(id: 0, isEmpty: false, spool: Spool(material: "PLA", colorHex: "76D9F4"), isInUse: false),
            AMSSlot(id: 1, isEmpty: false, spool: Spool(material: "PETG", colorHex: "FFF144"), isInUse: true),
            AMSSlot(id: 2, isEmpty: true, isInUse: false),
            AMSSlot(id: 3, isEmpty: false, spool: Spool(material: "PLA", colorHex: "FF80FF", isTransparent: true), isInUse: false),
        ], humidity: Humidity(level: 4, percent: 27))])
    }

    func testNoAMSIsNotTheSameAsUnknown() {
        XCTAssertNil(state("\"mc_percent\":1").report.amsUnits)
        XCTAssertEqual(state("\"ams\":{\"ams\":[],\"ams_exist_bits\":\"0\"}").report.amsUnits, [])
        XCTAssertEqual(state("\"ams\":{\"ams_exist_bits\":\"0\"}").report.amsUnits, [])
    }

    func testCountsTheAnnouncedSlots() {
        func count(_ id: Int, _ slots: Int) -> Int? {
            let trays = (0..<slots).map { "{\"id\":\"\($0)\",\"state\":160}" }.joined(separator: ",")
            return state("\"ams\":{\"ams\":[{\"id\":\"\(id)\",\"tray\":[\(trays)]}]}").report.amsUnits?.first?.slots.count
        }
        XCTAssertEqual(count(0, 4), 4)
        XCTAssertEqual(count(128, 1), 1)
        XCTAssertEqual(count(36, 7), 7)
        XCTAssertEqual(count(32, 9), 9)
        XCTAssertEqual(state("\"ams\":{\"ams\":[{\"id\":\"0\"}]}").report.amsUnits?.first?.slots, [], "no slot announced, none invented")
    }

    func testEmptyOrNot() {
        func isEmpty(_ tray: String, bits: String? = nil, unit: Int = 0) -> Bool?? {
            let extra = bits.map { "\"tray_exist_bits\":\"\($0)\"," } ?? ""
            return state("\"ams\":{\(extra)\"ams\":[{\"id\":\"\(unit)\",\"tray\":[\(tray)]}]}").report.amsUnits?.first?.slots.first?.isEmpty
        }
        XCTAssertEqual(isEmpty("{\"id\":\"0\"}"), true)
        for state in [0, 8, 10, 160] { XCTAssertEqual(isEmpty("{\"id\":\"0\",\"state\":\(state)}"), true, "\(state)") }
        for state in [3, 11, 27, 283] { XCTAssertEqual(isEmpty(tray(0, "PLA", "000000FF", state: state)), false, "\(state)") }
        XCTAssertEqual(isEmpty(tray(0, "PLA", "000000FF")), false, "without \"state\", the material is enough")
        XCTAssertEqual(isEmpty("{\"id\":\"0\",\"tray_type\":\"\",\"remain\":0}"), .some(nil), "we do not know")
        XCTAssertEqual(isEmpty("{\"id\":\"0\"}", bits: "1"), false, "spool without a chip, just placed")
        XCTAssertEqual(isEmpty(tray(1, "PETG", "0ACC38FF", state: 3), bits: "2000000", unit: 16), false, "bit order unknown for this module")
    }

    func testSpoolWithoutDetailsStaysUnknown() {
        let s = state("\"ams\":{\"tray_exist_bits\":\"1\",\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"0\"}]}]}")
        XCTAssertEqual(slot(s, 0, 0), AMSSlot(id: 0, isEmpty: false, spool: Spool(), isInUse: nil))
    }

    /// `remain` only makes sense on a spool with a chip: otherwise -1, 100 or 0 all mean "unknown".
    func testRemaining() {
        func remaining(_ remain: Int, chip: String?) -> Int? {
            let tag = chip.map { ",\"tag_uid\":\"\($0)\"" } ?? ""
            return slot(state("\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"0\",\"tray_type\":\"PLA\",\"tray_color\":\"000000FF\",\"remain\":\(remain)\(tag)}]}]}"), 0, 0)?.spool.remaining
        }
        XCTAssertEqual(remaining(34, chip: "8D1F3A0000000100"), 34)
        XCTAssertEqual(remaining(100, chip: "8D1F3A0000000100"), 100)
        for value in [-1, 0, 101] { XCTAssertNil(remaining(value, chip: "8D1F3A0000000100"), "\(value)") }
        for value in [-1, 0, 34, 100] {
            XCTAssertNil(remaining(value, chip: "0000000000000000"), "\(value)")
            XCTAssertNil(remaining(value, chip: nil), "\(value)")
        }
    }

    func testRemainingNotUpdatedByThePrinter() {
        let spool = "\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"0\",\"tray_type\":\"PLA\",\"remain\":34,\"tag_uid\":\"8D1F3A0000000100\"}]}]}"
        XCTAssertEqual(slot(state(spool + ",\"home_flag\":\(0x80)"), 0, 0)?.spool.remaining, 34)
        XCTAssertNil(slot(state(spool + ",\"home_flag\":0"), 0, 0)?.spool.remaining)
    }

    func testKind() {
        func kind(_ fields: String, on code: String = "N1") -> AMSUnit.Kind? {
            var s = ReportState(model: .detect(announced: code, serial: ""))
            push("\"ams\":{\"ams\":[{\"id\":\"0\",\(fields)}]}", to: &s)
            return s.report.amsUnits?.first?.kind
        }
        XCTAssertEqual(kind("\"info\":\"1001\""), .ams)
        XCTAssertEqual(kind("\"info\":\"11002103\""), .pro2)
        XCTAssertEqual(kind("\"info\":\"2004\""), .ht)
        XCTAssertEqual(kind("\"info\":\"30001005\""), .lite)
        XCTAssertEqual(kind("\"info\":\"1002\""), .lite)
        XCTAssertEqual(kind("\"info\":\"240002006\""), .rack3H)
        XCTAssertNil(kind("\"info\":\"100F\""))
        XCTAssertEqual(kind("\"humidity\":\"5\",\"temp\":\"0.0\""), .lite, "no sensor")
        XCTAssertNil(kind("\"humidity\":\"4\",\"temp\":\"25.5\""))
        XCTAssertNil(kind("\"humidity\":\"4\""))
        for code in ["C12", "BL-P002", "N9", "?"] { XCTAssertEqual(kind("\"humidity\":\"5\",\"temp\":\"0.0\"", on: code), .ams, code) }
    }

    // MARK: Slot in use

    func testSlotInUse() {
        var s = state(fourSlots)
        func inUse() -> [Int] { s.report.amsUnits?.first?.slots.filter { $0.isInUse == true }.map(\.id) ?? [] }
        XCTAssertEqual(inUse(), [1])
        push("\"ams\":{\"tray_now\":\"3\"}", to: &s)
        XCTAssertEqual(inUse(), [3])
        for none in ["255", "254"] {
            push("\"ams\":{\"tray_now\":\"\(none)\"}", to: &s)
            XCTAssertEqual(inUse(), [], none)
            XCTAssertEqual(slot(s, 0, 1)?.isInUse, false)
        }
        XCTAssertNil(slot(state("\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"0\"}]}]}"), 0, 0)?.isInUse, "\"tray_now\" never received")
    }

    func testAMSHTInUse() {
        let s = state("\"ams\":{\"tray_now\":\"129\",\"ams\":[{\"id\":\"128\",\"tray\":[\(tray(0, "PA", "101010FF"))]},{\"id\":\"129\",\"tray\":[\(tray(0, "ASA", "202020FF"))]}]}")
        XCTAssertEqual(slot(s, 128, 0)?.isInUse, false)
        XCTAssertEqual(slot(s, 129, 0)?.isInUse, true)
        XCTAssertEqual(s.report.filament?.material, "ASA")
    }

    /// With two nozzles, `tray_now` is 3 although it is slot 3 of module 1 that is used.
    func testTwoNozzlesUseSnow() {
        var s = state("""
        "ams":{"tray_now":"3","ams":[{"id":"0","tray":[\(tray(3, "PLA", "FFFFFFFF"))]},{"id":"1","tray":[\(tray(3, "PETG", "ADB1B2FF"))]}]},
        "device":{"extruder":{"state":2,"info":[{"id":0,"snow":259},{"id":1,"snow":65279}]}}
        """)
        XCTAssertEqual(slot(s, 0, 3)?.isInUse, false)
        XCTAssertEqual(slot(s, 1, 3)?.isInUse, true)
        XCTAssertEqual(s.report.filament?.material, "PETG")
        // The left nozzle takes over, with slot 3 of module 0: a single nozzle in the partial report.
        push("\"device\":{\"extruder\":{\"state\":18,\"info\":[{\"id\":1,\"snow\":3}]}}", to: &s)
        XCTAssertEqual(slot(s, 0, 3)?.isInUse, true)
        push("\"device\":{\"extruder\":{\"state\":2}}", to: &s)
        XCTAssertEqual(slot(s, 1, 3)?.isInUse, true, "the right nozzle was not forgotten")
    }

    // MARK: Humidity

    func testHumidity() {
        func humidity(_ fields: String) -> Humidity? {
            var s = ReportState(model: .detect(announced: "N1", serial: ""))
            push("\"ams\":{\"ams\":[{\"id\":\"0\",\(fields),\"tray\":[]}]}", to: &s)
            return s.report.amsUnits?.first?.humidity
        }
        XCTAssertEqual(humidity("\"humidity\":\"4\",\"temp\":\"25.5\""), Humidity(level: 4), "old firmware: no percentage")
        XCTAssertEqual(humidity("\"humidity\":\"0\",\"humidity_raw\":\"31\",\"temp\":\"28.5\""), Humidity(percent: 31), "AMS HT: no index")
        XCTAssertNil(humidity("\"humidity\":\"5\",\"temp\":\"0.0\""), "AMS lite: no sensor")
        XCTAssertNil(humidity("\"humidity\":\"5\",\"humidity_raw\":\"0\",\"temp\":\"0.0\""))
        XCTAssertNil(humidity("\"temp\":\"25.5\""))
    }

    func testHumidityByZone() {
        var s = state("""
        "ams":{"ams":[{"id":"32","tray":[],"zone_info":[
        {"zone_id":0,"zone_slots":[7,5],"humidity":"4","humidity_raw":"27","temp":"16.7"},
        {"zone_id":1,"zone_slots":[0,1],"humidity":"2","humidity_raw":"41","temp":"16.2"}]}]}
        """)
        XCTAssertNil(s.report.amsUnits?.first?.humidity, "two measures do not make an average")
        XCTAssertEqual(s.report.amsUnits?.first?.zones, [
            .init(slots: [5, 7], humidity: Humidity(level: 4, percent: 27)), .init(slots: [0, 1], humidity: Humidity(level: 2, percent: 41)),
        ])
        push("\"ams\":{\"ams\":[{\"id\":\"32\",\"zone_info\":[{\"zone_id\":1,\"humidity_raw\":\"38\"}]}]}", to: &s)
        XCTAssertEqual(s.report.amsUnits?.first?.zones.map(\.humidity?.percent), [27, 38])
        XCTAssertEqual(s.report.amsUnits?.first?.zones.last?.slots, [0, 1])
    }

    // MARK: External spool

    func testExternalSpool() {
        var s = state("\"ams\":{\"ams\":[],\"tray_now\":\"254\"},\"vt_tray\":{\"id\":\"254\",\"tray_type\":\"PLA\",\"tray_color\":\"F2754EFF\"}")
        XCTAssertEqual(s.report.externalSpools, [ExternalSpool(spool: Spool(material: "PLA", colorHex: "F2754E"), isInUse: true)])
        push("\"vt_tray\":{\"tray_color\":\"101010FF\"}", to: &s)
        XCTAssertEqual(s.report.externalSpools.first?.spool, Spool(material: "PLA", colorHex: "101010"))
        push("\"vt_tray\":{\"tray_type\":\"\",\"tray_color\":\"00000000\"}", to: &s)
        XCTAssertEqual(s.report.externalSpools.first?.spool, Spool(), "not set: neither material nor colour, above all not black")
        XCTAssertEqual(state("\"mc_percent\":1").report.externalSpools, [])
    }

    /// Without an AMS, an A1 mini may answer 255: the sensor of the toolhead says whether the spool is used.
    func testExternalSpoolWithoutAMS() {
        func inUse(_ sensor: String) -> Bool? {
            state("\"ams\":{\"ams\":[],\"tray_now\":\"255\"},\(sensor)\"vt_tray\":{\"id\":\"254\",\"tray_type\":\"PLA\",\"tray_color\":\"F2754EFF\"}")
                .report.externalSpools.first?.isInUse
        }
        XCTAssertEqual(inUse("\"hw_switch_state\":1,"), true)
        XCTAssertEqual(inUse("\"hw_switch_state\":0,"), false)
        XCTAssertNil(inUse(""), "nothing allows us to say it")
        let r = state("\"ams\":{\"ams\":[],\"tray_now\":\"255\"},\"hw_switch_state\":0,\"vt_tray\":{\"id\":\"254\",\"tray_type\":\"\"}").report
        XCTAssertEqual(r.source, .external, "no filament left: we still know where it came from")
        XCTAssertNil(r.filament)
        XCTAssertEqual(r.nozzles, [])
    }

    func testExternalSpoolBesideAMS() {
        var s = state(fourSlots + ",\"hw_switch_state\":1,\"vt_tray\":{\"id\":\"254\",\"tray_type\":\"TPU\",\"tray_color\":\"000000FF\"}")
        XCTAssertEqual(s.report.externalSpools.first?.isInUse, false)
        push("\"ams\":{\"tray_now\":\"254\"}", to: &s)
        XCTAssertEqual(s.report.externalSpools.first?.isInUse, true)
        XCTAssertEqual(s.report.filament, Filament(material: "TPU", colorHex: "000000", source: .external))
    }

    func testTwoExternalSpools() {
        var s = state("""
        "ams":{"ams":[],"tray_now":"0"},"vt_tray":{"id":"255","tray_type":"TPU","tray_color":"9B9EA0FF"},
        "vir_slot":[\(tray(254, "PLA", "76D9F4FF")),\(tray(255, "TPU", "9B9EA0FF"))],
        "device":{"extruder":{"state":2,"info":[{"id":0,"snow":65280},{"id":1,"snow":65279}]}}
        """)
        XCTAssertEqual(s.report.externalSpools, [
            ExternalSpool(side: .right, spool: Spool(material: "TPU", colorHex: "9B9EA0"), isInUse: true),
            ExternalSpool(side: .left, spool: Spool(material: "PLA", colorHex: "76D9F4"), isInUse: false),
        ])
        XCTAssertEqual(s.report.filament?.material, "TPU")
        push("\"vir_slot\":[{\"id\":\"254\",\"tray_color\":\"112233FF\"}],\"device\":{\"extruder\":{\"state\":18,\"info\":[{\"id\":1,\"snow\":65024}]}}", to: &s)
        XCTAssertEqual(s.report.externalSpools.map(\.spool.colorHex), ["9B9EA0", "112233"])
        XCTAssertEqual(s.report.externalSpools.map(\.isInUse), [false, true])
        XCTAssertEqual(s.report.nozzles.map(\.side), [.left, .right])
        XCTAssertEqual(s.report.nozzles.map(\.spool.material), ["PLA", "TPU"])
        XCTAssertEqual(s.report.filament?.material, "PLA")
    }

    func testSingleNozzleHasOneExternalSpool() {
        let spools = state("""
        "vir_slot":[\(tray(254, "PLA", "222222FF")),\(tray(255, "PETG", "333333FF"))],
        "device":{"extruder":{"state":1,"info":[{"id":0,"snow":65535}]}}
        """).report.externalSpools
        XCTAssertEqual(spools, [ExternalSpool(spool: Spool(material: "PETG", colorHex: "333333"), isInUse: false)])
    }

    // MARK: Merging

    func testPartialReportsKeepTheOtherSlots() {
        var s = state(fourSlots)
        push("\"ams\":{\"ams\":[{\"id\":\"0\",\"humidity_raw\":\"31\",\"tray\":[{\"id\":\"3\",\"tray_color\":\"00FF00FF\"}]}]}", to: &s)
        XCTAssertEqual(slot(s, 0, 3)?.spool, Spool(material: "PLA", colorHex: "00FF00"))
        XCTAssertEqual(slot(s, 0, 0)?.spool.material, "PLA")
        XCTAssertEqual(s.report.amsUnits?.first?.slots.count, 4)
        XCTAssertEqual(s.report.amsUnits?.first?.humidity, Humidity(level: 4, percent: 31))
    }

    func testRemovedSpoolIsForgotten() {
        for change in ["{\"id\":\"1\"}", "{\"id\":\"1\",\"state\":10}", "{\"id\":\"1\",\"state\":160,\"autre\":0}"] {
            var s = state("\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[\(tray(1, "PETG", "FFF144FF", state: 11))]}]}")
            push("\"ams\":{\"ams\":[{\"id\":\"0\",\"tray\":[\(change)]}]}", to: &s)
            XCTAssertEqual(slot(s, 0, 1)?.isEmpty, true, change)
            XCTAssertEqual(slot(s, 0, 1)?.spool, Spool(), change)
        }
    }

    /// Spool removed then another one placed, only said by the bit field: the old material does not come back.
    func testRemovedSpoolDoesNotComeBack() {
        var s = state(fourSlots)
        push("\"ams\":{\"tray_exist_bits\":\"9\"}", to: &s)
        XCTAssertEqual(slot(s, 0, 1)?.isEmpty, true)
        push("\"ams\":{\"tray_exist_bits\":\"b\"}", to: &s)
        XCTAssertEqual(slot(s, 0, 1)?.isEmpty, false)
        XCTAssertEqual(slot(s, 0, 1)?.spool, Spool())
        XCTAssertEqual(slot(s, 0, 0)?.spool.material, "PLA")
    }

    func testUnpluggedUnitIsRemoved() {
        let two = "\"ams\":{\"ams_exist_bits\":\"11\",\"ams\":[{\"id\":\"0\",\"tray\":[{\"id\":\"0\"}]},{\"id\":\"128\",\"tray\":[{\"id\":\"0\"}]}]}"
        var s = state(two)
        push("\"ams\":{\"ams_exist_bits\":\"1\"}", to: &s)
        XCTAssertEqual(s.report.amsUnits?.map(\.id), [0])
        push("\"ams\":{\"ams_exist_bits\":\"0\"}", to: &s)
        XCTAssertEqual(s.report.amsUnits, [])
        s = state(two)
        push("\"ams\":{\"ams\":[]}", to: &s)
        XCTAssertEqual(s.report.amsUnits, [])
    }

    /// Lists without a number (network, errors) replace each other: they must not grow with each report.
    func testOtherListsAreReplaced() {
        var s = state("\"hms\":[{\"attr\":1}],\"net\":{\"info\":[{\"ip\":1}]}")
        push("\"hms\":[{\"attr\":2}],\"net\":{\"info\":[{\"ip\":2}]}", to: &s)
        XCTAssertEqual(s.print["hms"]?.arrayValue?.count, 1)
        XCTAssertEqual(s.print["net"]?["info"]?.arrayValue?.count, 1)
    }

    func testStateSurvivesARestart() throws {
        let s = state(fourSlots, "\"wifi_signal\":\"-48dBm\"")
        let again = try JSONDecoder().decode(ReportState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(again.report, s.report)
    }

    // MARK: Pause

    func testRunoutArrivingAfterThePause() {
        var s = state("\"gcode_state\":\"RUNNING\",\"layer_num\":12,\"print_error\":0")
        push("\"gcode_state\":\"PAUSE\"", to: &s)
        XCTAssertEqual(s.report.phase, .paused(nil))
        push("\"print_error\":\(0x0300_8015)", to: &s)
        XCTAssertEqual(s.report.phase, .paused(.filamentRunout))
        push("\"gcode_state\":\"RUNNING\",\"print_error\":0", to: &s)
        XCTAssertEqual(s.report.phase, .printing)
    }

    // MARK: Wi-Fi

    func testWiFi() {
        func wifi(_ value: String) -> PrinterReport { state("\"wifi_signal\":\(value)").report }
        XCTAssertEqual(wifi("\"-48dBm\"").wifiDBm, -48)
        XCTAssertEqual(wifi("\"-48dBm\"").wifiLevel, .strong)
        XCTAssertEqual(wifi("\"-60dBm\"").wifiLevel, .strong)
        XCTAssertEqual(wifi("\"-61dBm\"").wifiLevel, .medium)
        XCTAssertEqual(wifi("\"-70dBm\"").wifiLevel, .medium)
        XCTAssertEqual(wifi("\"-71dBm\"").wifiLevel, .weak)
        XCTAssertEqual(wifi("-55").wifiDBm, -55)
        for absent in ["\"\"", "\"0dBm\"", "\"unknown\"", "\"-300dBm\""] { XCTAssertNil(wifi(absent).wifiLevel, absent) }
        var s = state("\"wifi_signal\":\"-48dBm\"")
        push("\"mc_percent\":3", to: &s)
        XCTAssertEqual(s.report.wifiDBm, -48, "missing from a partial report, kept")
        push("\"wifi_signal\":\"-75dBm\"", to: &s)
        XCTAssertEqual(s.report.wifiLevel, .weak)
    }
}
