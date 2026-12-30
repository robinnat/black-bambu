import XCTest
@testable import BlackBambuCore

/// The drawings of the machines: the file must be read in full.
final class MachinePartsTests: XCTestCase {
    private static let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../docs/design/printers/parts.json").standardizedFileURL
    private var catalog: MachineCatalog!

    override func setUpWithError() throws { catalog = MachineCatalog(try Data(contentsOf: Self.file)) }

    private func all(_ parts: [MachinePart]) -> [MachinePart] {
        parts.flatMap { part -> [MachinePart] in if case .group(let inner) = part.shape { [part] + all(inner) } else { [part] } }
    }

    // MARK: The file

    /// Each shape and each material is known: no part is missing, nor in the file, give or take a hundred.
    func testEveryPartIsRead() throws {
        XCTAssertEqual(catalog.skipped, 0)
        XCTAssertEqual(Set(catalog.machines.keys), Set(Machine.allCases))
        XCTAssertEqual(Set(catalog.modules.keys), Set(ModuleShape.allCases))

        func count(_ value: Any) -> Int { ((value as? [[String: Any]]) ?? []).reduce(0) { $0 + 1 + count($1["parts"] ?? []) } }
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.file)) as? [String: Any])
        for (machine, drawing) in catalog.machines {
            let entry = try XCTUnwrap((raw["machines"] as? [String: [String: Any]])?[machine.rawValue])
            XCTAssertEqual(all(drawing.parts).count, count(try XCTUnwrap(entry["parts"])), machine.rawValue)
        }
        for (shape, drawing) in catalog.modules {
            let entry = try XCTUnwrap((raw["modules"] as? [String: [String: Any]])?[shape.rawValue])
            XCTAssertEqual(all(drawing.parts).count, count(try XCTUnwrap(entry["parts"])), shape.rawValue)
        }
    }

    /// Each machine has what it needs: a toolhead, a bed, a shadow, a view.
    func testEveryMachineCanBeBuilt() {
        for (machine, drawing) in catalog.machines {
            for frame in [MachinePart.Frame.machine, .gantry, .bed] { XCTAssertTrue(drawing.parts.contains { $0.frame == frame }, "\(machine) \(frame)") }
            XCTAssertTrue(drawing.parts.contains { $0.frame == .head }, "\(machine)")
            XCTAssertFalse(drawing.pose.feet.isEmpty, "\(machine)")
            XCTAssertGreaterThan(drawing.pose.pieceHeight, 5, "\(machine)")
            let isPortal = [.a1mini, .a1, .a2l].contains(machine)
            if case .rising = drawing.pose.gantry { XCTAssertTrue(isPortal, "\(machine)") } else { XCTAssertFalse(isPortal, "\(machine)") }
            XCTAssertEqual(drawing.pose.cord != nil, isPortal, "\(machine)")
            XCTAssertEqual(drawing.view.width, 246, "\(machine)")
        }
        XCTAssertEqual(catalog.machines[.p1s]?.pose.lights.map(\.intensity), [230, 4600])
        XCTAssertEqual(catalog.machines[.p1p]?.pose.lights.map(\.intensity), [4600])
        XCTAssertEqual(catalog.machines[.a1]?.pose.lights.map(\.kind), [.directional])
        // The tools in the rack, and the one the toolhead takes.
        for (machine, tools, places) in [(Machine.p3c, 5, 7), (.h3c, 9, 9)] {
            let parts = catalog.machines[machine]?.parts ?? []
            XCTAssertEqual(Set(parts.compactMap(\.tool)), Set(1...tools))
            XCTAssertEqual(Set(parts.compactMap(\.place)), Set(0..<places))
            XCTAssertTrue(parts.contains(where: \.isTakenTool))
        }
    }

    /// A shape or a material from a newer version: its part is skipped, the others stay.
    func testUnknownPartsAreSkipped() throws {
        func parts(_ list: String) throws -> ReadableParts { try JSONDecoder().decode(ReadableParts.self, from: Data("[\(list)]".utf8)) }
        let good = "{\"name\":\"a\",\"shape\":\"box\",\"size\":[1,2,3],\"position\":[0,1,0],\"paint\":\"shell:0.42:0.6\"}"
        XCTAssertEqual(try parts(good).parts.first?.paint, .shell(white: 0.42, roughness: 0.6))
        for bad in [
            "{\"shape\":\"spiral\",\"size\":[1,2,3],\"paint\":\"dark\"}", "{\"shape\":\"box\",\"size\":[1,2],\"paint\":\"dark\"}", "{\"shape\":\"box\",\"size\":[1,2,3],\"paint\":\"velvet\"}",
            "{\"shape\":\"box\",\"size\":[1,2,3],\"paint\":\"shell:\"}", "{\"shape\":\"box\",\"size\":[1,2,3],\"paint\":\"shell:2\"}", "{\"shape\":\"box\",\"size\":[1,2,3]}", "{\"shape\":\"slab\",\"size\":[1,2,3],\"paint\":\"dark\"}",
            "{\"shape\":\"box\",\"size\":[1,2,3],\"paint\":\"dark\",\"frame\":\"roof\"}", "{\"shape\":\"cylinder\",\"size\":[1,2],\"paint\":\"spool\"}", "{\"shape\":\"tube\",\"size\":[1],\"points\":[[0,0,0]],\"paint\":\"dark\"}", "3", "{}",
        ] {
            let read = try parts("\(good),\(bad),\(good)")
            XCTAssertEqual([read.parts.count, read.skipped], [2, 1], bad)
        }
    }

    func testBrokenFileDrawsNothing() {
        for text in ["", "{}", "[]", "{\"machines\":{},\"modules\":{},\"places\":{}}"] {
            let empty = MachineCatalog(Data(text.utf8))
            XCTAssertNil(empty.drawing(of: .a1mini), text)
            XCTAssertEqual(DrawnModules(units: [unit(0, .ams)], shown: unit(0, .ams), on: .p1s, in: empty), DrawnModules(), text)
        }
    }

    // MARK: Which drawing

    func testMachineOfEachModel() {
        for (code, machine) in ["N1": Machine.a1mini, "N2S": .a1, "N9": .a2l, "C11": .p1p, "C12": .p1s, "N7": .p2s, "N11": .p3c, "BL-P001": .x1Carbon, "BL-P002": .x1,
                                "C13": .x1e, "N6-V2": .x2d, "O1S": .h2s, "O1D": .h2d, "O1E": .h2dPro, "O1C2": .h2c, "N10": .h3c, "Bambu Lab A1 mini": .a1mini, "P1S": .p1s] {
            XCTAssertEqual(PrinterModel.detect(announced: code, serial: "").machine, machine, code)
        }
        for name in [nil, "N12", "?"] { XCTAssertEqual(PrinterModel(name: name, family: .enclosed).machine, .p1s, "unknown: the neutral drawing") }
        XCTAssertNil(PrinterModel.detect(announced: "N8", serial: "").machine)
        XCTAssertEqual(Set(PrinterModel.codes.values.compactMap { PrinterModel(name: $0, family: PrinterModel.family(of: $0)).machine }), Set(Machine.allCases))
    }

    // MARK: AMS

    private func unit(_ id: Int, _ kind: AMSUnit.Kind?, _ colors: [String?] = ["FF0000"]) -> AMSUnit {
        AMSUnit(id: id, kind: kind, slots: colors.enumerated().map { AMSSlot(id: $0, isEmpty: false, spool: Spool(material: "PLA", colorHex: $1)) })
    }

    private func drawn(_ units: [AMSUnit], shown: Int = 0, on machine: Machine) -> DrawnModules {
        DrawnModules(units: units, shown: units.isEmpty ? nil : units[shown], on: machine, in: catalog)
    }

    func testDrawnSpools() {
        var ams = unit(0, .pro2, ["FF0000", nil, "00FF00"])
        ams.slots.append(AMSSlot(id: 3, isEmpty: true))
        XCTAssertEqual(drawn([ams], on: .p1s).modules, [.init(shape: .ams, spools: [0: .color("FF0000"), 1: .unknown, 2: .color("00FF00")])])
        XCTAssertEqual(drawn([], on: .p1s), DrawnModules())
        XCTAssertEqual(drawn([unit(0, nil)], on: .x1).modules.map(\.shape), [.ams])
        XCTAssertEqual(drawn([unit(0, .lite)], on: .p1s).modules, [], "no place for it on this machine")
        XCTAssertEqual(drawn([unit(0, .ams)], on: .a1mini).modules, [])
    }

    func testOneModuleExceptOnAnH2() {
        let units = [unit(0, .ams), unit(1, .pro2, ["0000FF"]), unit(128, .ht)]
        XCTAssertEqual(drawn(units, shown: 1, on: .p1s).modules, [.init(shape: .ams, spools: [0: .color("0000FF")])], "the one in use")
        XCTAssertEqual(drawn(units, shown: 2, on: .x2d).modules.map(\.shape), [.ht])
        for machine in [Machine.h2s, .h2d, .h2dPro, .h2c] {
            let both = drawn(units, shown: 1, on: machine)
            XCTAssertEqual(both.modules.map(\.shape), [.ams, .ht], "\(machine)")
            XCTAssertEqual(both.positions(on: machine, in: catalog).map(\.x), [5.4, -19], "\(machine)")
            XCTAssertEqual(drawn(units, shown: 2, on: machine).modules.map(\.shape), [.ht, .ams], "\(machine)")
            XCTAssertEqual(drawn([units[0]], on: machine).positions(on: machine, in: catalog).map(\.x), [0], "\(machine)")
        }
    }

    func testBuiltInModule() {
        let h3c = drawn([unit(0, .ams), unit(32, .rack3H, ["FF0000", "00FF00"])], on: .h3c)
        XCTAssertEqual(h3c.modules, [], "only the built-in module is drawn")
        XCTAssertEqual(h3c.builtIn, [0: .color("FF0000"), 1: .color("00FF00")])
        XCTAssertNil(h3c.view(of: .h3c, in: catalog))
    }

    /// Standing next to the machine, a module has its shadow. Standing on the machine, it does not touch the floor.
    func testFeet() {
        let own = catalog.machines[.a1mini]?.pose.feet ?? [], lite = catalog.modules[.lite]?.feet ?? []
        let beside = drawn([unit(0, .lite)], on: .a1mini).feet(on: .a1mini, in: catalog)
        XCTAssertFalse(lite.isEmpty)
        XCTAssertEqual(Array(beside.prefix(own.count)), own)
        XCTAssertEqual(beside.dropFirst(own.count).map(\.x), lite.map { $0.x + 40 })
        XCTAssertEqual(beside.dropFirst(own.count).map(\.z), lite.map { $0.z + 4 })
        XCTAssertEqual(drawn([unit(0, .ams)], on: .p1s).feet(on: .p1s, in: catalog), catalog.machines[.p1s]?.pose.feet)
    }

    func testViewWithAModule() {
        let lite = drawn([unit(0, .lite)], on: .a1mini).view(of: .a1mini, in: catalog)
        XCTAssertEqual(lite, MachineView(target: [20.6, 22.3, 0], azimuth: 26, elevation: 11, height: 63, width: 347))
        XCTAssertEqual(drawn([unit(0, .ams)], on: .p1s).view(of: .p1s, in: catalog)?.width, 246)
        XCTAssertNil(drawn([], on: .a1mini).view(of: .a1mini, in: catalog))
    }
}
