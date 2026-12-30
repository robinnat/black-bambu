import Foundation

/// The machines the app can draw, under their name in `parts.json`.
public enum Machine: String, CaseIterable, Sendable {
    case a1mini = "A1 mini", a1 = "A1", a2l = "A2L"
    case p1p = "P1P", p1s = "P1S", p2s = "P2S", p3c = "P3C"
    case x1 = "X1", x1Carbon = "X1 Carbon", x1e = "X1E", x2d = "X2D"
    case h2s = "H2S", h2d = "H2D", h2dPro = "H2D Pro", h2c = "H2C", h3c = "H3C"
}

extension PrinterModel {
    /// An unknown model takes the drawing of the P1S, the most neutral. Nil: not a 3D printer, nothing is drawn.
    public var machine: Machine? {
        guard family != .other else { return nil }
        if let machine = name.flatMap({ name in Machine.allCases.first { $0.rawValue.lowercased() == Self.short(name) } }) { return machine }
        return switch family { case .a1mini: .a1mini; case .a1: .a1; case .open: .p1p; case .enclosed, .other: .p1s }
    }
}

/// A part of a drawing, in centimetres: y up, z towards the person.
/// Every shape and every material is here: a part this version cannot read is skipped, never guessed.
public struct MachinePart: Equatable, Sendable {
    /// A corner of an outline seen from the side.
    public struct Corner: Equatable, Sendable { public var z, y, radius: Double }

    public enum Shape: Equatable, Sendable {
        case box(SIMD3<Double>, radius: Double)
        case cylinder(radius: Double, height: Double)
        /// A cylinder without its two ends.
        case sleeve(radius: Double, height: Double)
        case cone(top: Double, bottom: Double, height: Double)
        case ring(radius: Double, tube: Double)
        case plane(width: Double, height: Double)
        /// A rectangle with round corners seen from above, solid or hollow (`edge`: the width of the rim).
        case slab(SIMD3<Double>, radius: Double, edge: Double?, chamfer: Double)
        /// The same, seen from the front.
        case panel(SIMD3<Double>, radius: Double, edge: Double?, chamfer: Double)
        /// The wall of an enclosure, open at the front, with a post on each side.
        case shell(SIMD3<Double>, radius: Double, wall: Double, post: Double)
        /// An outline seen from the side, stretched in width.
        case profile(width: Double, outline: [Corner], hole: [Corner]?, chamfer: Double)
        case tube(radius: Double, curve: [SIMD3<Double>])
        case group([MachinePart])
    }

    public enum Paint: Hashable, Sendable {
        /// The plastic of the shell, in a precise grey.
        case shell(white: Double, roughness: Double)
        /// The colour of the spool in this slot.
        case spool
        case named(Name)

        public enum Name: String, CaseIterable, Sendable {
            case white, grey, dark, headBlock, aluminium, groove, brass, plate, glass
            case spoolSide, inside, topGlass, window, smoked
            case doorGlass, lidGlass, clear
            case sheen, lidSheen, glint, strongGlint
            case screenText, screenDetail
        }
    }

    /// What the part is attached to. The toolhead follows the gantry.
    public enum Frame: String, Sendable { case machine, gantry, head, bed }

    public var shape: Shape
    public var paint: Paint
    public var position: SIMD3<Double>
    /// In radians.
    public var rotation: SIMD3<Double>
    public var frame: Frame
    /// The AMS slot this spool belongs to, from 0: without a spool, the part is not there.
    public var place: Int?
    /// The number of the tool in the rack, from 1: the part goes away when the tool is taken.
    public var tool: Int?
    /// Only during a print: the tool the toolhead took.
    public var isTakenTool: Bool
}

extension MachinePart: Decodable {
    private enum Keys: String, CodingKey {
        case shape, size, position, rotation, axis, radius, edge, post, chamfer
        case paint, frame, condition, tool, place, parts, points, hole
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func unreadable(_ key: Keys) -> DecodingError { .dataCorruptedError(forKey: key, in: c, debugDescription: "unreadable part") }
        func number(_ key: Keys) throws -> Double { try c.decode(Double.self, forKey: key) }
        func option(_ key: Keys) throws -> Double? { try c.decodeIfPresent(Double.self, forKey: key) }
        func vector(_ key: Keys) throws -> SIMD3<Double> {
            guard let v = try SIMD3(c.decode([Double].self, forKey: key)) else { throw unreadable(key) }
            return v
        }
        func size(_ count: Int) throws -> [Double] {
            let d = try c.decode([Double].self, forKey: .size)
            guard d.count == count, d.allSatisfy({ $0 > 0 }) else { throw unreadable(.size) }
            return d
        }
        func size() throws -> SIMD3<Double> { let d = try size(3); return [d[0], d[1], d[2]] }
        func corners(_ key: Keys) throws -> [Corner]? {
            guard let points = try c.decodeIfPresent([[Double]].self, forKey: key) else { return nil }
            guard points.count > 2, points.allSatisfy({ $0.count == 3 }) else { throw unreadable(key) }
            let corners = points.map { Corner(z: $0[0], y: $0[1], radius: $0[2]) }
            // Two corners in the same place have no edge between them.
            for (a, b) in zip(corners, corners.dropFirst() + corners.prefix(1)) where a.z == b.z && a.y == b.y { throw unreadable(key) }
            return corners
        }

        switch try c.decode(String.self, forKey: .shape) {
        case "box": shape = .box(try size(), radius: try option(.radius) ?? 0.4)
        case "cylinder": let d = try size(2); shape = .cylinder(radius: d[0], height: d[1])
        case "sleeve": let d = try size(2); shape = .sleeve(radius: d[0], height: d[1])
        case "cone": let d = try size(3); shape = .cone(top: d[0], bottom: d[1], height: d[2])
        case "ring": let d = try size(2); shape = .ring(radius: d[0], tube: d[1])
        case "plane": let d = try size(2); shape = .plane(width: d[0], height: d[1])
        case "slab": shape = .slab(try size(), radius: try number(.radius), edge: nil, chamfer: try option(.chamfer) ?? 0.3)
        case "rim": shape = .slab(try size(), radius: try number(.radius), edge: try number(.edge), chamfer: try option(.chamfer) ?? 0.3)
        case "panel": shape = .panel(try size(), radius: try number(.radius), edge: try option(.edge), chamfer: try option(.chamfer) ?? 0.15)
        case "shell": shape = .shell(try size(), radius: try number(.radius), wall: try number(.edge), post: try number(.post))
        case "profile":
            guard let outline = try corners(.points) else { throw unreadable(.points) }
            shape = .profile(width: try size(1)[0], outline: outline, hole: try corners(.hole), chamfer: try option(.chamfer) ?? 0.3)
        case "tube":
            let curve = try c.decode([[Double]].self, forKey: .points).compactMap(SIMD3.init)
            guard curve.count == 4 else { throw unreadable(.points) }
            shape = .tube(radius: try size(1)[0], curve: curve)
        case "group": shape = .group(try c.decode(ReadableParts.self, forKey: .parts).parts)
        default: throw unreadable(.shape)
        }

        if case .group = shape {
            paint = .named(.white)   // a group has no material of its own
        } else {
            guard let paint = Paint(try c.decode(String.self, forKey: .paint)) else { throw unreadable(.paint) }
            self.paint = paint
        }
        position = try c.contains(.position) ? vector(.position) : .zero
        if c.contains(.rotation) {
            rotation = try vector(.rotation) * (.pi / 180)
        } else {
            switch try c.decodeIfPresent(String.self, forKey: .axis) {
            case nil, "y": rotation = .zero
            case "x": rotation = [0, 0, .pi / 2]
            case "z": rotation = [.pi / 2, 0, 0]
            default: throw unreadable(.axis)
            }
        }
        guard let frame = Frame(rawValue: try c.decodeIfPresent(String.self, forKey: .frame) ?? "machine") else { throw unreadable(.frame) }
        self.frame = frame
        place = try c.decodeIfPresent(Int.self, forKey: .place)
        tool = try c.decodeIfPresent(Int.self, forKey: .tool)
        switch try c.decodeIfPresent(String.self, forKey: .condition) {
        case nil: isTakenTool = false
        case "printing": isTakenTool = true
        default: throw unreadable(.condition)
        }
        guard paint != .spool || place != nil else { throw unreadable(.place) }
    }
}

extension MachinePart.Paint {
    /// "shell:0.42": white 0.42. "shell:0.42:0.6": and roughness 0.6.
    init?(_ text: String) {
        if text == "spool" { self = .spool; return }
        if let name = Name(rawValue: text) { self = .named(name); return }
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        let values = fields.dropFirst().compactMap { Double($0) }
        guard fields.first == "shell", (1...2).contains(values.count), values.count == fields.count - 1, values.allSatisfy({ (0...1).contains($0) }) else { return nil }
        self = .shell(white: values[0], roughness: values.count > 1 ? values[1] : 0.46)
    }
}

/// A list of parts, without those this version cannot read.
struct ReadableParts: Decodable {
    let parts: [MachinePart]
    let skipped: Int

    init(from decoder: any Decoder) throws {
        let all = try [Readable<MachinePart>](from: decoder)
        parts = all.compactMap(\.value)
        skipped = all.count - parts.count
    }
}

/// Nil instead of an error: an unreadable element does not lose the others.
struct Readable<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

private extension SIMD3<Double> {
    init?(_ values: [Double]) {
        guard values.count == 3 else { return nil }
        self.init(values[0], values[1], values[2])
    }
}

/// The filament tube: half an ellipse from the toolhead to the gantry, then a cable that goes down to the base.
public struct FilamentCord: Equatable, Sendable {
    /// The start, from the toolhead: x and z add to its place, y counts from the gantry.
    public var start: SIMD3<Double>
    /// The end on the gantry, in x and z.
    public var end: SIMD2<Double>
    /// The height of the arc: `top` minus `slope` times half the distance, never less than `low`. The tube keeps its length this way.
    public var top, slope, low: Double
    /// Four Bézier points. The height of the first two counts from the gantry.
    public var drop: [SIMD3<Double>]

    public func height(half: Double) -> Double { max(low, top - half * slope) }
}

/// How a machine stands, and what moves in it.
public struct MachinePose: Equatable, Sendable {
    public enum Gantry: Equatable, Sendable {
        /// The gantry goes up with the part, the bed moves back and forth. `rest`: the height of the nozzle at rest.
        case rising(rest: Double)
        /// The gantry stays at the top, the bed goes down. `gap`: from the nozzle to the bed, at rest.
        case fixed(height: Double, gap: Double)
    }

    /// A light of its own, on top of those of the scene.
    public struct Light: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case point, directional }
        public var kind: Kind
        public var position: SIMD3<Double>
        public var intensity: Double
    }

    /// A rectangle that touches the floor, or above it (`height`).
    public struct Foot: Equatable, Sendable { public var x, z, width, depth, height: Double }

    public var gantry: Gantry
    public var bed: SIMD3<Double>
    /// The top of the bed, in its own frame.
    public var bedTop: Double
    /// The toolhead at rest, in x and z.
    public var head: SIMD2<Double>
    /// From the nozzle to the origin of the gantry.
    public var nozzle: Double
    public var pieceHeight, pieceRadius: Double
    public var cord: FilamentCord?
    public var lights: [Light]
    public var feet: [Foot]
}

extension MachinePose: Decodable {
    private enum Keys: String, CodingKey {
        case type, bed, bedTop, head, nozzle, piece, feet
        case rest, gantry, gap, innerLight, sideLight, rightLight
        case cord, cable, cableTop, arc
    }
    private struct Cord: Decodable { var head, motor: [Double], top, slope: Double, drop: [[Double]] }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func list(_ key: Keys, _ count: Int) throws -> [Double] {
            let values = try c.decode([Double].self, forKey: key)
            guard values.count >= count else { throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "unreadable pose") }
            return values
        }
        func number(_ key: Keys) throws -> Double { try c.decode(Double.self, forKey: key) }

        switch try c.decode(String.self, forKey: .type) {
        case "open": gantry = .rising(rest: try number(.rest))
        case "enclosed": gantry = .fixed(height: try number(.gantry), gap: try number(.gap))
        default: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "unknown pose")
        }
        let bed = try list(.bed, 3), head = try list(.head, 2), piece = try list(.piece, 2)
        (self.bed, self.head) = ([bed[0], bed[1], bed[2]], [head[0], head[1]])
        (bedTop, nozzle, pieceHeight, pieceRadius) = (try number(.bedTop), try number(.nozzle), piece[0], piece[1])
        feet = Foot.list((try? c.decode([[Double]].self, forKey: .feet)) ?? [])

        // The fourth number of the first two is for another renderer. The one of the third is its intensity.
        lights = []
        for (key, kind, intensity) in [(Keys.innerLight, Light.Kind.point, 230.0), (.sideLight, .point, 4600), (.rightLight, .directional, nil)] as [(Keys, Light.Kind, Double?)] where c.contains(key) {
            let v = try list(key, 4)
            lights.append(Light(kind: kind, position: [v[0], v[1], v[2]], intensity: intensity ?? v[3]))
        }

        if let written = try c.decodeIfPresent(Cord.self, forKey: .cord) {
            let drop = written.drop.compactMap(SIMD3.init)
            guard let start = SIMD3(written.head), written.motor.count == 2, drop.count == 4 else { return }
            cord = FilamentCord(start: start, end: [written.motor[0], written.motor[1]], top: written.top, slope: written.slope, low: 5.5, drop: drop)
        } else if c.contains(.cable) {
            // A2L: the arc keeps its height, and the cable comes out on the right of the motor.
            let end = try list(.cable, 3), x = end[0], z = end[2], arc = try number(.arc)
            cord = FilamentCord(start: [0, try number(.cableTop), 0], end: [x, z], top: arc, slope: 0, low: arc,
                                drop: [[x + 3, 0.3, z], [x + 13, -4, z - 3], [x + 13, 5, z - 12], [x - 1, 3, z - 15]])
        }
    }
}

extension MachinePose.Foot {
    static func list(_ values: [[Double]]) -> [MachinePose.Foot] {
        values.compactMap { $0.count < 4 ? nil : .init(x: $0[0], z: $0[1], width: $0[2], depth: $0[3], height: $0.count > 4 ? $0[4] : 0) }
    }
}

/// Where we look from.
public struct MachineView: Equatable, Sendable {
    public var target: SIMD3<Double>
    /// In degrees, to the right then up.
    public var azimuth, elevation: Double
    /// The visible height of the scene, in centimetres.
    public var height: Double
    /// The width of the view on the home screen, in points. Wider when an AMS stands next to it.
    public var width: Double
    public static let width: Double = 246
}

public struct MachineDrawing: Equatable, Sendable {
    public var parts: [MachinePart]
    public var pose: MachinePose
    public var view: MachineView
}

/// An AMS on top of the machine, or next to it.
public enum ModuleShape: String, CaseIterable, Sendable { case ams = "AMS and AMS 2 Pro", ht = "AMS HT", lite = "AMS lite" }

public struct ModuleDrawing: Equatable, Sendable {
    public var parts: [MachinePart]
    public var feet: [MachinePose.Foot]
}

public struct ModulePlace: Equatable, Sendable {
    /// The middle of the underside of the unit.
    public var position: SIMD3<Double>
    /// Its place in x when an AMS and an AMS HT are both there. Nil: the machine shows only one.
    public var sharedX: Double?
    public var view: MachineView
}

/// Every drawing, read from `parts.json`. The file is made from `machines.js`.
public struct MachineCatalog: Sendable {
    public private(set) var machines: [Machine: MachineDrawing] = [:]
    public private(set) var modules: [ModuleShape: ModuleDrawing] = [:]
    public private(set) var places: [Machine: [ModuleShape: ModulePlace]] = [:]
    /// The parts this version cannot read. Zero, checked by a test.
    public private(set) var skipped = 0

    /// Empty if the file cannot be read: the app works without a drawing.
    public init(_ data: Data) {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return }
        for (name, drawing) in file.machines {
            guard let machine = Machine(rawValue: name), let drawing = drawing.value, let view = drawing.view.read() else { skipped += 1; continue }
            machines[machine] = MachineDrawing(parts: drawing.parts.parts, pose: drawing.pose, view: view)
            skipped += drawing.parts.skipped
        }
        for (name, module) in file.modules {
            guard let shape = ModuleShape(rawValue: name), let module = module.value else { skipped += 1; continue }
            modules[shape] = ModuleDrawing(parts: module.parts.parts, feet: MachinePose.Foot.list(module.feet ?? []))
            skipped += module.parts.skipped
        }
        for (name, places) in file.places {
            guard let machine = Machine(rawValue: name), let own = machines[machine]?.view else { skipped += 1; continue }
            for (name, place) in places {
                guard let shape = ModuleShape(rawValue: name), let place = place.value, let view = place.view.read(like: own) else { skipped += 1; continue }
                self.places[machine, default: [:]][shape] = ModulePlace(position: [place.x, place.y, place.z], sharedX: place.sharedX, view: view)
            }
        }
    }

    /// A missing drawing is replaced by the one of the P1S, the most neutral.
    public func drawing(of machine: Machine) -> MachineDrawing? { machines[machine] ?? machines[.p1s] }

    // MARK: The file

    private struct File: Decodable {
        var machines: [String: Readable<MachineEntry>], modules: [String: Readable<ModuleEntry>], places: [String: [String: Readable<PlaceEntry>]]
    }
    private struct MachineEntry: Decodable { var parts: ReadableParts, pose: MachinePose, view: ViewEntry }
    private struct ModuleEntry: Decodable { var parts: ReadableParts, feet: [[Double]]? }
    private struct PlaceEntry: Decodable { var x, y, z: Double, sharedX: Double?, view: ViewEntry }
    private struct ViewEntry: Decodable {
        var target: [Double], height: Double, azimuth, elevation, width: Double?

        func read(like own: MachineView? = nil) -> MachineView? {
            guard let target = SIMD3(target), height > 0 else { return nil }
            return MachineView(target: target, azimuth: azimuth ?? own?.azimuth ?? 24, elevation: elevation ?? own?.elevation ?? 11, height: height, width: width ?? MachineView.width)
        }
    }
}

// MARK: The AMS units to draw

public enum DrawnSpool: Hashable, Sendable {
    /// "RRGGBB".
    case color(String)
    /// A spool is there, the printer does not give its colour.
    case unknown
}

/// What stands on the machine or next to it, and the spools of a built-in AMS.
public struct DrawnModules: Hashable, Sendable {
    public struct Module: Hashable, Sendable {
        public var shape: ModuleShape
        /// By slot, from 0. A missing slot is empty.
        public var spools: [Int: DrawnSpool]

        public init(shape: ModuleShape, spools: [Int: DrawnSpool]) { (self.shape, self.spools) = (shape, spools) }
    }

    public var modules: [Module] = []
    /// The spools of the AMS 3H or 3P, which is part of the machine.
    public var builtIn: [Int: DrawnSpool] = [:]

    public init() {}

    /// A single unit: the one the home screen sums up. An H2 shows an AMS and an AMS HT together.
    /// - Parameter shown: the unit in use, otherwise the first.
    public init(units: [AMSUnit], shown: AMSUnit?, on machine: Machine, in catalog: MachineCatalog) {
        builtIn = units.first { $0.kind == .rack3H || $0.kind == .rack3P }.map(Self.spools) ?? [:]
        guard let places = catalog.places[machine], let shown, let shape = ModuleShape(shown.kind), places[shape] != nil else { return }
        modules = [Module(shape: shape, spools: Self.spools(shown))]
        guard let other: ModuleShape = shape == .ams ? .ht : shape == .ht ? .ams : nil, places[other]?.sharedX != nil,
              let beside = units.first(where: { ModuleShape($0.kind) == other }) else { return }
        modules.append(Module(shape: other, spools: Self.spools(beside)))
    }

    private static func spools(_ unit: AMSUnit) -> [Int: DrawnSpool] {
        var spools: [Int: DrawnSpool] = [:]
        for slot in unit.slots where slot.isEmpty != true { spools[slot.id] = slot.spool.colorHex.map(DrawnSpool.color) ?? .unknown }
        return spools
    }

    /// Where to put each unit.
    public func positions(on machine: Machine, in catalog: MachineCatalog) -> [SIMD3<Double>] {
        modules.compactMap { module in
            guard let place = catalog.places[machine]?[module.shape] else { return nil }
            return SIMD3(modules.count > 1 ? place.sharedX ?? place.position.x : place.position.x, place.position.y, place.position.z)
        }
    }

    /// What casts a shadow on the floor: the machine, and the units standing next to it.
    public func feet(on machine: Machine, in catalog: MachineCatalog) -> [MachinePose.Foot] {
        var feet = catalog.drawing(of: machine)?.pose.feet ?? []
        for (module, position) in zip(modules, positions(on: machine, in: catalog)) where position.y <= 0 {
            feet += (catalog.modules[module.shape]?.feet ?? []).map {
                var foot = $0
                (foot.x, foot.z) = (foot.x + position.x, foot.z + position.z)
                return foot
            }
        }
        return feet
    }

    /// Nil: the machine alone, from its usual angle.
    public func view(of machine: Machine, in catalog: MachineCatalog) -> MachineView? {
        modules.first.flatMap { catalog.places[machine]?[$0.shape]?.view }
    }
}

private extension ModuleShape {
    /// Nil: built into the machine. An unknown kind is drawn as an AMS.
    init?(_ kind: AMSUnit.Kind?) {
        switch kind {
        case .ams, .pro2, nil: self = .ams
        case .ht: self = .ht
        case .lite: self = .lite
        case .rack3H, .rack3P: return nil
        }
    }
}
