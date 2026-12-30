import Foundation

/// The preparation: the filament the machine pushes while the toolhead stands still, before the first layer and after the last.
/// The slicer does not put it in its weight: it only counts the moving toolhead, and the purges.
public struct PlateStartup: Codable, Equatable, Sendable {
    /// In grams.
    public var grams: Double
    /// With an AMS, the machine loads the filament first. Without one, it skips this passage.
    public var gramsWithAMS: Double
    /// The number of the filament that gives it: the first one loaded. Nil: the program does not say, or read before version 0.8.0.
    var filament: Int?
    /// What the program writes of everything the machine pushes. Nil: unknown model, or read before version 0.8.0.
    var written: Written?

    enum Written: String, Codable, Sendable {
        case all
        /// A few millimetres, the machine does the rest (H3C, P3C).
        case part
        /// No quantity: the machine loads and purges by itself (P2S, X2D, A2L).
        case nothing
    }

    public init(grams: Double, gramsWithAMS: Double) { (self.grams, self.gramsWithAMS) = (grams, gramsWithAMS) }

    /// - Parameters:
    ///   - gcode: the beginning of the program, header included.
    ///   - stages: the stages the printer announces for this print.
    ///   - model: the machine.
    /// - Returns: nil if the first layer is not in it, or if the program does not say everything that is needed.
    init?(_ gcode: Data, stages: [Int], model: PrinterModel? = nil) {
        guard let program = StartupProgram(gcode, stages: stages), let gram = program.gramsPerMillimeter else { return nil }
        self.init(grams: program.pushed(usesAMS: false) * gram, gramsWithAMS: program.pushed(usesAMS: true) * gram)
        guard grams < 100, gramsWithAMS < 100 else { return nil }
        (filament, written) = (program.first.map { $0 + 1 }, model?.startup)
    }
}

extension PlateStartup {
    /// A machine that writes no quantity: no use reading its program.
    init?(unwrittenBy model: PrinterModel?) {
        guard model?.startup == .nothing else { return nil }
        self.init(grams: 0, gramsWithAMS: 0)
        written = .nothing
    }
}

/// The start and end programs of a Bambu Lab machine, as they are written at the top of the gcode.
struct StartupProgram {
    private var lines: [Substring] = []
    private var flags: [String: Bool] = [:]
    let gramsPerMillimeter: Double?
    /// The rank of the filament loaded at the start, from 0. 255 means "remove", not a filament.
    let first: Int?

    init?(_ gcode: Data, stages: [Int]) {
        guard let end = gcode.range(of: Data("\n; CHANGE_LAYER".utf8)) else { return nil }
        let all = String(decoding: gcode[..<end.lowerBound], as: UTF8.self).split(whereSeparator: \.isNewline)

        func numbers(_ name: String) -> [Double] {
            guard let line = all.first(where: { $0.hasPrefix(name) }) else { return [] }
            return line.dropFirst(name.count).drop { ":= ".contains($0) }.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        }
        // One number per filament of the project. The start program says which one it loads.
        let first = all.first { $0.hasPrefix("M620 S") }.flatMap { Int($0.dropFirst(6).prefix { $0.isNumber }) }
        self.first = first.flatMap { $0 < 64 ? $0 : nil }
        func value(_ name: String) -> Double? {
            let list = numbers(name)
            return Set(list).count == 1 ? list[0] : first.flatMap { list.indices.contains($0) ? list[$0] : nil }
        }
        if let density = value("; filament_density"), let diameter = value("; filament_diameter"), density > 0, diameter > 0 {
            gramsPerMillimeter = .pi * diameter * diameter / 4 * density / 1000
        } else {
            gramsPerMillimeter = nil
        }

        lines = all.filter { !$0.hasPrefix("; machine_") }
        // The end program is at the very bottom of the file, but the header keeps its template. What depends on a calculation of the slicer is not guessed.
        if let line = all.first(where: { $0.hasPrefix("; machine_end_gcode") }) {
            var depth = 0
            for line in line.drop(while: { $0 != "=" }).dropFirst().split(separator: "\\n") {
                let opened = line.components(separatedBy: "{if").count - 1
                depth += opened
                if depth == 0 { lines.append(line) }
                depth = max(0, depth - (line.components(separatedBy: "{endif").count - 1))
            }
        }
        flags = Self.flags(lines, stages)
    }

    /// A conditional block often announces its stage on the screen. If the printer planned this stage, and no other place in the
    /// program announces it, the condition is true. Otherwise, we do not know.
    private static func flags(_ lines: [Substring], _ stages: [Int]) -> [String: Bool] {
        struct Place: Hashable { var flag: String?, isTrue: Bool? }
        var claims: [Int: Set<Place>] = [:], blocks: [Place] = [], judge: String?
        for line in lines {
            let words = words(line)
            switch words.first {
            case "M1002" where words.count > 1:
                let text = words.dropFirst().joined(separator: " ")
                if text.hasPrefix("judge_") { judge = text }
                if text.hasPrefix("gcode_claim_action"), let stage = text.split(separator: ":").last.flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }) {
                    claims[stage, default: []].insert(blocks.last ?? Place())
                }
            case "M622": blocks.append(Place(flag: judge, isTrue: condition(words)))
            case "M623": _ = blocks.popLast()
            default: break
            }
        }
        var flags: [String: Bool] = [:]
        for (stage, places) in claims where stage != 0 && stages.contains(stage) && places.count == 1 {
            if let place = places.first, let flag = place.flag, let isTrue = place.isTrue { flags[flag] = isTrue }
        }
        return flags
    }

    private static func condition(_ words: [Substring]) -> Bool? { words.count > 1 ? ["J1": true, "J0": false][words[1]] : nil }
    private static func words(_ line: Substring) -> [Substring] { line.prefix { $0 != ";" }.split(whereSeparator: \.isWhitespace) }

    /// What is pushed while the toolhead stands still, in millimetres, minus the retractions. The purges are not in it: the weight of the file already counts them.
    /// - Parameter isAll: true to also count the blocks under an unknown condition. For trials.
    func pushed(usesAMS: Bool, isAll: Bool = false) -> Double {
        var total = 0.0, retracted = 0.0, position: [Character: Double] = [:]
        var isRelative = false, isExtruderRelative = false, isLoading = false, isFlushing = false, blocks: [Bool] = [], judge = ""
        for line in lines {
            if line.first == ";" {
                if line.hasPrefix("; FLUSH_START") { isFlushing = true } else if line.hasPrefix("; FLUSH_END") { isFlushing = false }
                continue
            }
            let words = Self.words(line)
            switch words.first {
            // Between M620 S and M621 S: only with an AMS.
            case "M620": if words.count > 1, words[1].first == "S" { isLoading = true }; continue
            case "M621": isLoading = false; continue
            case "M1002": if words.count > 1, words[1].hasPrefix("judge_") { judge = words.dropFirst().joined(separator: " ") }; continue
            case "M622":
                let wanted = Self.condition(words)
                blocks.append(isAll || (wanted != nil && flags[judge] == wanted))
                continue
            case "M623": _ = blocks.popLast(); continue
            default: break
            }
            guard !blocks.contains(false), usesAMS || !isLoading else { continue }
            switch words.first {
            case "G90": (isRelative, isExtruderRelative) = (false, false)
            case "G91": (isRelative, isExtruderRelative) = (true, true)
            case "M82": isExtruderRelative = false
            case "M83": isExtruderRelative = true
            case "G28": position["X"] = nil; position["Y"] = nil
            case "G0", "G1", "G2", "G3", "G92":
                var values: [Character: Double] = [:]
                for word in words.dropFirst() { values[word.first!] = Double(word.dropFirst()) }
                if words.first == "G92" { position.merge(values) { $1 }; continue }
                var hasMoved = words.first == "G2" || words.first == "G3"
                for axis in "XY" {
                    guard let value = values[axis] else { continue }
                    let new = isRelative ? (position[axis] ?? 0) + value : value
                    if position[axis] == nil || abs(new - position[axis]!) > 0.0001 { hasMoved = true }
                    position[axis] = new
                }
                guard let value = values["E"] else { continue }
                let push = isExtruderRelative ? value : value - (position["E"] ?? 0)
                position["E"] = (position["E"] ?? 0) + push
                let back = min(retracted, max(0, push))
                retracted += max(0, -push) - back
                if !hasMoved, !isFlushing { total += max(0, push) - back }
            default: break
            }
        }
        return total
    }
}
