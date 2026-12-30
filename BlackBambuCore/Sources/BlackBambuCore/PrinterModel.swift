import Foundation

/// The shape of the machine. The drawing has one case per model: `Machine`.
public enum PrinterFamily: String, Codable, Sendable, CaseIterable {
    /// A1 mini: a single column, cantilevered arm.
    case a1mini
    /// A1 and A2L: gantry with two columns.
    case a1
    /// P1S, X1, P2, H2 and the others: enclosure. Also for an unknown code: it is the most common shape.
    case enclosed
    /// P1P: an enclosure without walls.
    case open
    /// Not a 3D printer, from what is known of it (N8): no machine is drawn.
    case other
}

public struct PrinterModel: Equatable, Hashable, Codable, Sendable {
    /// Commercial name, nil if unknown.
    public var name: String?
    public var family: PrinterFamily

    public init(name: String?, family: PrinterFamily) {
        self.name = name
        self.family = family
    }

    /// - Parameters:
    ///   - announced: what the printer announces on the network: a code ("N1") or a name ("A1 mini"). An unknown code is shown as it is.
    ///   - serial: serial number. Its first three characters are the fallback.
    public static func detect(announced: String?, serial: String) -> PrinterModel {
        if let announced = announced?.trimmingCharacters(in: .whitespacesAndNewlines), !announced.isEmpty {
            let name = name(for: announced)
            return PrinterModel(name: name, family: family(of: name))
        }
        if let name = serialPrefixes[String(serial.uppercased().prefix(3))] {
            return PrinterModel(name: name, family: family(of: name))
        }
        return PrinterModel(name: nil, family: .enclosed)
    }

    /// The A1, the A2L and the P1 send JPEG pictures on port 6000. The others use another protocol: never try this port on them.
    public var hasJPEGCamera: Bool {
        guard let name = name?.lowercased() else { return false }
        return name.hasPrefix("a1") || name.hasPrefix("a2l") || name.hasPrefix("p1")
    }

    /// Old firmware does not say which kind of AMS is plugged in: it is an AMS lite on these two, an AMS everywhere else.
    var isMadeForLiteAMS: Bool { family == .a1mini || (family == .a1 && name.map(Self.short)?.hasPrefix("a1") == true) }

    /// What its start program writes of the preparation. Nil: a model the app does not know.
    public var isPreparationMissing: Bool { startup == .part || startup == .nothing }

    var startup: PlateStartup.Written? {
        switch name.map(Self.short) {
        case "a1 mini", "a1", "p1p", "p1s", "x1", "x1 carbon", "x1e", "h2s", "h2d", "h2d pro", "h2c": .all
        case "h3c", "p3c": .part
        case "p2s", "x2d", "a2l": .nothing
        default: nil
        }
    }

    /// A known code becomes a name, the rest does not change. A second series of machines can add "-V2" to its code: it is the same.
    private static func name(for announced: String) -> String {
        let code = announced.uppercased()
        return codes[code.hasSuffix("-V2") ? String(code.dropLast(3)) : code] ?? announced
    }

    static func short(_ name: String) -> String { name.lowercased().replacingOccurrences(of: "bambu lab ", with: "") }

    static func family(of name: String) -> PrinterFamily {
        let n = short(name)
        if n.hasPrefix("a1 mini") || n.hasPrefix("a1mini") { return .a1mini }
        if n.hasPrefix("a1") || n.hasPrefix("a2") { return .a1 }
        if n == "p1p" { return .open }
        if n == "n8" || n == "n8-v2" { return .other }
        return .enclosed
    }

    /// The 16 models: their codes and the first three characters of their serial number (docs/printers/MODELS.md, section 1).
    static let codes: [String: String] = [
        "N1": "A1 mini", "N2S": "A1", "N9": "A2L",
        "C11": "P1P", "C12": "P1S", "N7": "P2S", "N11": "P3C",
        "BL-P001": "X1 Carbon", "BL-P002": "X1", "3DPRINTER-X1-CARBON": "X1 Carbon", "3DPRINTER-X1": "X1",
        "C13": "X1E", "N6": "X2D",
        "O1S": "H2S", "O1D": "H2D", "O1E": "H2D Pro", "O1C": "H2C", "O1C2": "H2C", "N10": "H3C",
    ]

    static let serialPrefixes: [String: String] = [
        "030": "A1 mini", "039": "A1", "26A": "A2L",
        "01S": "P1P", "01P": "P1S", "22E": "P2S", "331": "P3C",
        "00M": "X1 Carbon", "00W": "X1", "03W": "X1E", "20P": "X2D",
        "093": "H2S", "094": "H2D", "239": "H2D Pro", "31B": "H2C", "32X": "H3C",
    ]
}
