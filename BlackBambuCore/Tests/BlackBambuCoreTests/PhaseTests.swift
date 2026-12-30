import XCTest
@testable import BlackBambuCore

final class PhaseTests: XCTestCase {
    private func phase(_ fields: String) -> PrintPhase {
        var s = ReportState()
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\(fields)}}"))
        return s.report.phase
    }

    func testSimpleStates() {
        XCTAssertEqual(phase("\"gcode_state\":\"IDLE\""), .idle)
        XCTAssertEqual(phase("\"gcode_state\":\"FINISH\""), .finished)
        XCTAssertEqual(phase("\"gcode_state\":\"RUNNING\",\"stg_cur\":0,\"layer_num\":4"), .printing)
        XCTAssertEqual(phase("\"gcode_state\":\"WHATEVER\""), .unknown)
        XCTAssertEqual(PrinterReport().phase, .unknown)
    }

    func testPreparation() {
        XCTAssertEqual(phase("\"gcode_state\":\"PREPARE\",\"gcode_file_prepare_percent\":\"45\""), .preparing(.downloading(percent: 45)))
        XCTAssertEqual(phase("\"gcode_state\":\"PREPARE\",\"gcode_file_prepare_percent\":\"100\""), .preparing(nil))
        XCTAssertEqual(phase("\"gcode_state\":\"RUNNING\",\"stg_cur\":1,\"layer_num\":0"), .preparing(.levelling))
        XCTAssertEqual(phase("\"gcode_state\":\"RUNNING\",\"stg_cur\":4,\"layer_num\":57"), .printing,
                       "a colour change during the print is not a preparation")
    }

    func testPauseReasons() {
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"stg_cur\":16"), .paused(.user))
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"stg_cur\":6"), .paused(.filamentRunout))
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"stg_cur\":16,\"print_error\":\(0x0300_8004)"), .paused(.filamentRunout),
                       "the error code is more precise than the stage")
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"print_error\":\(0x0701_8011)"), .paused(.filamentRunout))
        // External spool (toolhead, then spool holder), AMS lite, AMS HT, module to reload by hand.
        for code in [0x0300_8015, 0x07FF_8011, 0x1200_8011, 0x1800_8011, 0x0700_801A] {
            XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"print_error\":\(code)"), .paused(.filamentRunout), String(code, radix: 16))
        }
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"print_error\":\(0x0300_8001)"), .paused(.user))
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"print_error\":\(0x0300_8013)"), .paused(.pauseInFile))
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"print_error\":\(0x0300_9999)"), .paused(.code("0300-9999")))
        XCTAssertEqual(phase("\"gcode_state\":\"PAUSE\",\"stg_cur\":0"), .paused(nil))
    }

    func testFailureAndCancel() {
        XCTAssertEqual(phase("\"gcode_state\":\"FAILED\",\"print_error\":\(0x0300_4006)"), .failed(.nozzleClogged))
        XCTAssertEqual(phase("\"gcode_state\":\"FAILED\",\"print_error\":0"), .failed(nil))
        XCTAssertEqual(phase("\"gcode_state\":\"FAILED\",\"print_error\":50348044"), .cancelled)
    }

    /// The printer sets the error back to zero right after the cancellation, but stays on "FAILED".
    func testCancelIsRemembered() {
        var s = ReportState()
        s.apply(Fixtures.a1miniPrinting)
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FAILED\",\"print_error\":50348044}}"))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"print_error\":0}}"))
        XCTAssertEqual(s.report.phase, .cancelled)
    }

    /// A filament runout that was fixed must not explain a failure later on.
    func testSolvedErrorIsForgotten() {
        var s = ReportState()
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"PAUSE\",\"print_error\":\(0x0300_8004)}}"))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"RUNNING\",\"print_error\":0}}"))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FAILED\"}}"))
        XCTAssertEqual(s.report.phase, .failed(nil))
    }
}

final class EstimateTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_798_000_000)

    func testEndFromLastChange() {
        XCTAssertEqual(Estimate.end(remainingMinutes: 72, changedAt: t0, phase: .printing, now: t0.addingTimeInterval(30)),
                       t0.addingTimeInterval(72 * 60))
    }

    /// The value stays at 72 although ten minutes have passed: the end has moved back by as much.
    func testEndFollowsAStuckValue() {
        let now = t0.addingTimeInterval(600)
        XCTAssertEqual(Estimate.end(remainingMinutes: 72, changedAt: t0, phase: .printing, now: now), now.addingTimeInterval(71 * 60))
    }

    func testNoEndWithoutData() {
        XCTAssertNil(Estimate.end(remainingMinutes: nil, changedAt: t0, phase: .printing, now: t0))
        XCTAssertNil(Estimate.end(remainingMinutes: 0, changedAt: t0, phase: .printing, now: t0))
        XCTAssertNil(Estimate.end(remainingMinutes: 72, changedAt: nil, phase: .printing, now: t0))
        XCTAssertNil(Estimate.end(remainingMinutes: 72, changedAt: t0, phase: .paused(nil), now: t0))
        XCTAssertNil(Estimate.end(remainingMinutes: 72, changedAt: t0, phase: .finished, now: t0))
    }

    /// A full report that repeats the same value must not make the end time jump.
    func testRepeatedValueKeepsItsAnchor() {
        var s = ReportState()
        s.apply(Fixtures.a1miniPrinting, now: t0)
        s.apply(Fixtures.a1miniPrinting, now: t0.addingTimeInterval(20))
        XCTAssertEqual(s.remainingChangedAt, t0)
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"mc_remaining_time\":71}}"), now: t0.addingTimeInterval(50))
        XCTAssertEqual(s.remainingChangedAt, t0.addingTimeInterval(50))
    }

    func testRemaining() {
        var r = PrinterReport()
        r.phase = .printing
        r.remainingMinutes = 72
        XCTAssertEqual(Estimate.remaining(r), .duration(hours: 1, minutes: 12))
        r.remainingMinutes = 0
        r.percent = 99
        XCTAssertEqual(Estimate.remaining(r), .lessThanAMinute)
        r.percent = 0
        XCTAssertNil(Estimate.remaining(r), "zero at the start means not worked out yet")
        r.phase = .idle
        r.remainingMinutes = 72
        XCTAssertNil(Estimate.remaining(r))
    }

    // MARK: Start time

    func testStartGivenByPrinter() {
        var s = ReportState()
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"RUNNING\",\"gcode_start_time\":\"\(Int(t0.timeIntervalSince1970) - 3600)\"}}"), now: t0)
        XCTAssertEqual(s.report.jobStart, t0.addingTimeInterval(-3600))
        XCTAssertEqual(s.report.jobStartOrigin, .printer)
    }

    func testStartAndEndSeenByTheApp() {
        var s = ReportState()
        s.apply(Fixtures.idleWithAMS, now: t0)
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"PREPARE\"}}"), now: t0.addingTimeInterval(10))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"subtask_name\":\"Vase\"}}"), now: t0.addingTimeInterval(12))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"RUNNING\"}}"), now: t0.addingTimeInterval(3600))
        XCTAssertEqual(s.report.jobStart, t0.addingTimeInterval(10))
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FINISH\"}}"), now: t0.addingTimeInterval(3660))
        XCTAssertEqual(s.observedEnd, t0.addingTimeInterval(3660))
        XCTAssertEqual(s.report.jobStart, t0.addingTimeInterval(10))
        XCTAssertEqual(s.report.jobStartOrigin, .observed)
        XCTAssertEqual(s.jobDuration, 3650)
    }

    // MARK: Total duration

    func testDurationFromPrinterStart() {
        let start = Int(t0.timeIntervalSince1970) - 3600
        var s = ReportState()
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"RUNNING\",\"gcode_start_time\":\"\(start)\"}}"), now: t0)
        XCTAssertNil(s.jobDuration, "no total duration before the end")
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"PAUSE\"}}"), now: t0.addingTimeInterval(30))
        XCTAssertNil(s.jobDuration)
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FINISH\"}}"), now: t0.addingTimeInterval(60))
        XCTAssertEqual(s.jobDuration, 3660, "pauses included")
        s.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"PREPARE\"}}"), now: t0.addingTimeInterval(90))
        XCTAssertNil(s.jobDuration, "a new job erases the duration of the previous one")
    }

    func testDurationNotInvented() {
        // End not seen: the app was no longer listening.
        var away = ReportState()
        away.apply(Fixtures.idleWithAMS, now: t0)
        away.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"RUNNING\"}}"), now: t0.addingTimeInterval(10))
        away.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FINISH\"}}"), now: t0.addingTimeInterval(9000))
        XCTAssertNil(away.jobDuration)
        // Start not seen: the app was opened while printing.
        var late = ReportState()
        late.apply(Fixtures.a1miniPrinting, now: t0)
        late.apply(Fixtures.data("{\"print\":{\"command\":\"push_status\",\"gcode_state\":\"FINISH\"}}"), now: t0.addingTimeInterval(60))
        XCTAssertNotNil(late.observedEnd)
        XCTAssertNil(late.report.jobStartOrigin)
        XCTAssertNil(late.jobDuration)
    }

    func testStartNotInventedWhenAppWasAway() {
        var s = ReportState()
        s.apply(Fixtures.idleWithAMS, now: t0)
        s.apply(Fixtures.a1miniPrinting, now: t0.addingTimeInterval(4000))
        XCTAssertNil(s.report.jobStart)
        var fresh = ReportState()
        fresh.apply(Fixtures.a1miniPrinting, now: t0)
        XCTAssertNil(fresh.report.jobStart)
    }
}

final class ModelTests: XCTestCase {
    func testFromAnnouncedCodeOrName() {
        XCTAssertEqual(PrinterModel.detect(announced: "N1", serial: "x"), PrinterModel(name: "A1 mini", family: .a1mini))
        XCTAssertEqual(PrinterModel.detect(announced: "A1 mini", serial: "x").family, .a1mini)
        XCTAssertEqual(PrinterModel.detect(announced: "N2S", serial: "x"), PrinterModel(name: "A1", family: .a1))
        XCTAssertEqual(PrinterModel.detect(announced: "Bambu Lab A1 mini", serial: "x").family, .a1mini)
    }

    /// The 16 models: codes, start of the serial number, shape.
    private let models: [(name: String, codes: [String], serial: String, family: PrinterFamily)] = [
        ("A1 mini", ["N1"], "030", .a1mini), ("A1", ["N2S"], "039", .a1), ("A2L", ["N9"], "26A", .a1),
        ("P1P", ["C11"], "01S", .open), ("P1S", ["C12"], "01P", .enclosed), ("P2S", ["N7"], "22E", .enclosed), ("P3C", ["N11"], "331", .enclosed),
        ("X1", ["BL-P002", "3DPrinter-X1"], "00W", .enclosed), ("X1 Carbon", ["BL-P001", "3DPrinter-X1-Carbon"], "00M", .enclosed),
        ("X1E", ["C13"], "03W", .enclosed), ("X2D", ["N6"], "20P", .enclosed),
        ("H2S", ["O1S"], "093", .enclosed), ("H2D", ["O1D"], "094", .enclosed), ("H2D Pro", ["O1E"], "239", .enclosed),
        ("H2C", ["O1C", "O1C2"], "31B", .enclosed), ("H3C", ["N10"], "32X", .enclosed),
    ]

    func testEveryCodeAndSerial() {
        for model in models {
            let expected = PrinterModel(name: model.name, family: model.family)
            for code in model.codes {
                XCTAssertEqual(PrinterModel.detect(announced: code, serial: "x"), expected, code)
                XCTAssertEqual(PrinterModel.detect(announced: code.lowercased() + "-V2 ", serial: "x"), expected, code + "-V2")
            }
            XCTAssertEqual(PrinterModel.detect(announced: nil, serial: model.serial + "00A000000000"), expected, model.serial)
            XCTAssertEqual(PrinterModel.detect(announced: model.name, serial: "x"), expected, "already a name")
        }
        XCTAssertEqual(PrinterModel.codes.count, models.map(\.codes.count).reduce(0, +))
        XCTAssertEqual(PrinterModel.serialPrefixes.count, 16)
    }

    /// An unknown code keeps its name: no model is guessed. The N8 is not drawn as a 3D printer.
    func testUnknownCodes() {
        for code in ["N12", "N12-V2", "O1X", "Q-9"] { XCTAssertEqual(PrinterModel.detect(announced: code, serial: "03000A000000000"), PrinterModel(name: code, family: .enclosed)) }
        for code in ["N8", "N8-V2"] { XCTAssertEqual(PrinterModel.detect(announced: code, serial: "35F00A000000000"), PrinterModel(name: code, family: .other)) }
    }

    func testFromSerial() {
        XCTAssertEqual(PrinterModel.detect(announced: nil, serial: Fixtures.serial).name, "A1 mini")
        XCTAssertEqual(PrinterModel.detect(announced: "", serial: "03900A000000000").family, .a1)
        XCTAssertEqual(PrinterModel.detect(announced: nil, serial: "01P00A000000000").name, "P1S")
        XCTAssertEqual(PrinterModel.detect(announced: nil, serial: "ZZZ"), PrinterModel(name: nil, family: .enclosed))
    }

    func testCamera() {
        XCTAssertTrue(PrinterModel.detect(announced: "N1", serial: "").hasJPEGCamera)
        XCTAssertTrue(PrinterModel.detect(announced: "C12", serial: "").hasJPEGCamera)
        XCTAssertFalse(PrinterModel.detect(announced: "N7", serial: "").hasJPEGCamera)
        XCTAssertFalse(PrinterModel(name: nil, family: .enclosed).hasJPEGCamera)
        // Port 6000 is only tried on the A1 and P1.
        XCTAssertEqual(models.filter { PrinterModel(name: $0.name, family: $0.family).hasJPEGCamera }.map(\.name), ["A1 mini", "A1", "A2L", "P1P", "P1S"])
    }

    /// A Japanese, Chinese or Korean keyboard leaves wide digits.
    func testWideDigits() {
        XCTAssertEqual(ManualEntry.host("１９２．１６８．１．４０"), "192.168.1.40")
        XCTAssertEqual(ManualEntry.host("192。168。1。40"), "192.168.1.40")
        XCTAssertEqual(ManualEntry.serial("０３０00A０00000000"), "03000A000000000")
        XCTAssertEqual(ManualEntry.accessCode("１２３４５６７８　"), "12345678")
        XCTAssertNil(ManualEntry.accessCode("暗証番号12"))
        XCTAssertEqual(Amount.weight("１，０００"), 1000)
        XCTAssertEqual(Amount.sum("２８＋２０＋10"), 58)
        XCTAssertEqual(Amount.price("２４。９９"), 24.99)
        XCTAssertEqual(Amount.price("25,000"), 25_000, "a spool in won")
        XCTAssertNil(Amount.price("1234567"))
    }

    func testManualEntry() {
        XCTAssertEqual(ManualEntry.host(" 192.168.1.40 "), "192.168.1.40")
        XCTAssertEqual(ManualEntry.host("imprimante.local"), "imprimante.local")
        XCTAssertNil(ManualEntry.host("8.8.8.8"), "the access code never leaves the local network")
        XCTAssertNil(ManualEntry.host("exemple.com"))
        XCTAssertNil(ManualEntry.host(""))
        XCTAssertEqual(ManualEntry.serial("0300 aa00-0000000"), "0300AA000000000")
        XCTAssertNil(ManualEntry.serial("abc"))
        XCTAssertNil(ManualEntry.accessCode("a b"))
        XCTAssertEqual(ManualEntry.accessCode(" abcd1234 "), "abcd1234")
    }
}
