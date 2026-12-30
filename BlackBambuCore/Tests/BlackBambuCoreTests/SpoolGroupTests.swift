import XCTest
@testable import BlackBambuCore

/// The names of the slots and the groups of the Filament page.
final class SpoolGroupTests: XCTestCase {
    private func unit(_ id: Int, _ kind: AMSUnit.Kind? = .pro2, slots: Int = 4, inUse: Int? = nil, nozzles: Set<NozzleSide> = []) -> AMSUnit {
        AMSUnit(id: id, kind: kind, slots: (0..<slots).map { AMSSlot(id: $0, isEmpty: false, isInUse: $0 == inUse) }, nozzles: nozzles)
    }
    private func ht(_ rank: Int, _ side: NozzleSide = .left) -> AMSUnit { unit(128 + rank, .ht, slots: 1, nozzles: [side]) }
    private func names(_ units: [AMSUnit], external: Bool = false) -> [String?] { SpoolGroup.all(units, hasExternal: external).map(\.name) }

    func testNameOfASlot() {
        XCTAssertEqual(SlotNames.slot(1, of: 0, in: [unit(0)]), "2")
        XCTAssertEqual(SlotNames.slot(2, of: 0, in: [unit(0), ht(0)]), "A3")
        XCTAssertEqual(SlotNames.slot(0, of: 128, in: [ht(0)]), "HT-A")
        XCTAssertEqual(SlotNames.slot(0, of: 133, in: [unit(0), ht(5)]), "HT-F", "its number, not its rank")
        // Two modules numbered 1 and 16: A and B, not B twice.
        let a2l = [unit(1, .ams), unit(16, .lite)]
        XCTAssertEqual(a2l.map { SlotNames.slot(0, of: $0.id, in: a2l) }, ["A1", "B1"])
        let h3c = [unit(0), unit(32, .rack3H, slots: 9)]
        XCTAssertEqual([SlotNames.slot(6, of: 32, in: h3c), SlotNames.slot(0, of: 0, in: h3c)], ["7", "A1"])
    }

    func testGroups() {
        XCTAssertEqual(names([unit(0)]), ["AMS"])
        XCTAssertEqual(names([unit(0)], external: true), ["AMS", nil])
        XCTAssertEqual(names([], external: true), [nil])
        XCTAssertEqual(names([unit(0), unit(1), ht(0)]), ["A", "B", "HT"])
        XCTAssertEqual(names([ht(2)], external: true), ["HT", nil])
        XCTAssertEqual(names([unit(32, .rack3H, slots: 9)]), ["1-4", "5-8", "9"])
        XCTAssertEqual(names([unit(33, .rack3P, slots: 7)]), ["1-4", "5-7"])
        XCTAssertEqual(names((0..<4).map { unit($0) } + (0..<8).map { ht($0) }, external: true), ["A", "B", "C", "D", "HT A-D", "HT E-H", nil])
        XCTAssertEqual(names([0, 1, 4, 5, 7].map { ht($0) }), ["HT A-F", "HT H"])
        XCTAssertEqual(names([unit(0, slots: 0)]), [], "no place announced, none invented")
    }

    func testNozzleOfAGroup() {
        let groups = SpoolGroup.all([unit(0, nozzles: [.right]), ht(0, .left), ht(1, .right)], hasExternal: true)
        XCTAssertEqual(groups.map(\.nozzles), [[.right], [], []])
        XCTAssertEqual(groups.map { $0.contains(.ams(unit: 129, slot: 0)) }, [false, true, false])
        XCTAssertEqual(groups.map { $0.contains(.external) }, [false, false, true])
        XCTAssertEqual(SpoolGroup.all([ht(0, .left), ht(1, .left)], hasExternal: false).first?.nozzles, [.left])
    }

    /// The home screen has room for four: slot 7 of an AMS 3H shows when it is working.
    func testShownSlots() {
        XCTAssertEqual(unit(32, .rack3H, slots: 9, inUse: 6).shownSlots.map(\.id), [4, 5, 6, 7])
        XCTAssertEqual(unit(32, .rack3H, slots: 9, inUse: 8).shownSlots.map(\.id), [8])
        XCTAssertEqual(unit(32, .rack3H, slots: 9).shownSlots.map(\.id), [0, 1, 2, 3])
        XCTAssertEqual(unit(0, inUse: 3).shownSlots.map(\.id), [0, 1, 2, 3])
        XCTAssertEqual(unit(0, slots: 0).shownSlots.map(\.id), [])
    }

    func testMachinesWithTwoNozzles() {
        XCTAssertEqual(Machine.allCases.filter(\.hasTwoNozzles), [.x2d, .h2d, .h2dPro, .h2c])
    }
}
