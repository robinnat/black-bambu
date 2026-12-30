import XCTest
@testable import BlackBambuCore

final class MonthSummaryTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }()

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    private func job(_ result: JobRecord.Result, _ end: Date, minutes: Int? = 60, percent: Int = 0, grams: Double? = nil, cost: Double? = nil) -> JobRecord {
        JobRecord(name: nil, start: minutes.map { end.addingTimeInterval(Double(-$0) * 60) }, end: end, result: result, materials: [], percent: percent, grams: grams, cost: cost)
    }
    private func summary(_ jobs: [JobRecord], _ year: Int, _ month: Int) -> MonthSummary { MonthSummary(jobs, month: at(year, month, 15), calendar: calendar) }

    func testCancelledAndUnknownEndsAreNotJudged() {
        let s = summary([
            job(.finished, at(2026, 12, 3)), job(.finished, at(2026, 12, 4)), job(.failed, at(2026, 12, 5)),
            job(.cancelled, at(2026, 12, 6)), job(.cancelled, at(2026, 12, 7)), job(.unknown, at(2026, 12, 8)), job(.running, at(2026, 12, 9)),
        ], 2026, 12)
        XCTAssertEqual([s.count, s.finished, s.failed, s.cancelled, s.unknown, s.judged], [6, 2, 1, 2, 1, 3])
        XCTAssertEqual(s.duration, 6 * 3600)
    }

    func testMissingWeightsAndPricesAreCountedNotFilled() {
        let s = summary([
            job(.finished, at(2027, 1, 3), grams: 46, cost: 0.92),
            job(.failed, at(2027, 1, 4), percent: 30, grams: 50, cost: 0.30),
            job(.cancelled, at(2027, 1, 5), percent: 10, grams: 20),
            job(.finished, at(2027, 1, 6)),
            job(.unknown, at(2027, 1, 7), grams: 100),
        ], 2027, 1)
        XCTAssertEqual(s.grams!, 46 + 15 + 2, accuracy: 0.0001)
        XCTAssertEqual(s.cost!, 1.22, accuracy: 0.0001)
        XCTAssertEqual(s.withoutWeight, 2, "the unknown end has no weight either")
        XCTAssertEqual(s.withoutPrice, 1, "those without a weight are not counted twice")
    }

    func testNothingKnownIsNotZero() {
        let s = summary([job(.finished, at(2027, 1, 3), minutes: nil), job(.finished, at(2027, 1, 4), minutes: nil)], 2027, 1)
        XCTAssertNil(s.duration)
        XCTAssertNil(s.grams)
        XCTAssertNil(s.cost)
        XCTAssertEqual(s.withoutWeight, 2)
        XCTAssertEqual(s.withoutPrice, 0)
    }

    func testFreeFilamentIsAKnownPrice() {
        let s = summary([job(.finished, at(2027, 1, 3), grams: 10, cost: 0)], 2027, 1)
        XCTAssertEqual(s.cost, 0)
        XCTAssertEqual(s.withoutPrice, 0)
    }

    /// A print counts in the month in which it ends, the one the history shows.
    func testMonthAndYearChange() {
        let jobs = [job(.finished, at(2027, 1, 1, 0, 30), minutes: 90, grams: 5), job(.finished, at(2026, 12, 31, 23, 59), grams: 7), job(.finished, at(2025, 12, 31), grams: 9)]
        XCTAssertEqual(summary(jobs, 2027, 1).grams, 5)
        XCTAssertEqual(summary(jobs, 2026, 12).grams, 7)
        XCTAssertEqual(summary(jobs, 2025, 12).grams, 9, "the same month of another year does not mix in")
        XCTAssertEqual(summary(jobs, 2026, 6), MonthSummary([], month: at(2026, 6, 1), calendar: calendar))
    }

    func testMonthsGoFromTheFirstPrintToNow() {
        let jobs = [job(.finished, at(2027, 1, 5)), job(.finished, at(2026, 11, 30, 23, 59))]
        XCTAssertEqual(MonthSummary.months(jobs, now: at(2027, 2, 14), calendar: calendar), [at(2026, 11, 1, 0), at(2026, 12, 1, 0), at(2027, 1, 1, 0), at(2027, 2, 1, 0)])
        XCTAssertEqual(MonthSummary.months([], now: at(2027, 2, 14), calendar: calendar), [at(2027, 2, 1, 0)])
        // The clock change in March does not shift the following months.
        XCTAssertEqual(MonthSummary.months([job(.finished, at(2027, 3, 1))], now: at(2027, 5, 1, 0), calendar: calendar).last, at(2027, 5, 1, 0))
    }

    func testWrongClocks() {
        XCTAssertEqual(MonthSummary.months([job(.finished, at(2031, 1, 1))], now: at(2027, 2, 14), calendar: calendar), [at(2027, 2, 1, 0)])
        XCTAssertEqual(MonthSummary.months([job(.finished, Date(timeIntervalSince1970: 0))], now: at(2027, 2, 14), calendar: calendar).count, 241)
    }

    /// The costs of the summary are those fixed in the history, not a new calculation.
    @MainActor func testSummaryOfARealHistory() {
        let history = JobHistory(directory: nil), store = SpoolStore(directory: nil, history: history), start = at(2027, 1, 10)
        func send(_ phase: PrintPhase, _ percent: Int, _ minutes: Double) {
            var r = PrinterReport()
            (r.phase, r.percent, r.jobName, r.jobKey, r.jobStart) = (phase, percent, "Vase", "1", start)
            let now = start.addingTimeInterval(minutes * 60)
            history.update(serial: "S", report: r, observedEnd: phase.isWorking ? nil : now, now: now)
            store.update(serial: "S", report: r, now: now)
        }
        store.kiloPrice = 20
        send(.printing, 1, 1)
        history.edit(history.records[0].id) { $0.usage = PlateUsage(grams: 50, filaments: []) }
        send(.failed(nil), 40, 30)
        store.kiloPrice = 40
        let s = summary(history.records, 2027, 1)
        XCTAssertEqual([s.count, s.failed, s.withoutWeight, s.withoutPrice], [1, 1, 0, 0])
        XCTAssertEqual(s.duration, 1800)
        XCTAssertEqual(s.grams, history.records[0].usedGrams)
        XCTAssertEqual(s.cost!, history.records[0].usedGrams! * 0.02, accuracy: 0.0001)
    }
}
