import BambuLAN
import Foundation
import os

/// What the app takes from the file being printed.
public struct PlateFile: Equatable, Sendable {
    /// `Metadata/plate_N.png`, as it is.
    public var image: Data
    /// The name given to the plate in the file, if there is one.
    public var name: String?
    /// What the plate should use, if the file says so.
    public var usage: PlateUsage?
    /// What the machine pushes on top, if the program can be read.
    public var startup: PlateStartup?

    public init(image: Data, name: String? = nil, usage: PlateUsage? = nil, startup: PlateStartup? = nil) {
        (self.image, self.name, self.usage, self.startup) = (image, name, usage, startup)
    }
}

/// The filament planned for a plate. It is the slicer's calculation, not a measure.
public struct PlateUsage: Codable, Equatable, Sendable {
    public struct Filament: Codable, Equatable, Sendable {
        /// Its number in the list of the file.
        public var id: Int?
        /// "PLA", "PETG"...
        public var type: String?
        /// "RRGGBB".
        public var colorHex: String?
        public var grams: Double?
    }

    /// Total weight of the plate, in grams.
    public var grams: Double?
    public var filaments: [Filament]

    public init(grams: Double?, filaments: [Filament]) { (self.grams, self.filaments) = (grams, filaments) }
}

/// Which file to look for, from the report.
public struct PlateRequest: Equatable, Sendable {
    /// The paths to try, in order.
    public let paths: [String]
    /// The plate announced by the printer. Often nil: the file itself then says it.
    public let plate: Int?
    /// The preparation stages the printer has planned.
    let stages: [Int]
    let model: PrinterModel?

    public init?(_ report: PrinterReport) {
        // The exact name first: it is the only one the printer really gives, the others are built.
        let exact = report.jobFile.flatMap { $0.lowercased().hasSuffix(".3mf") ? $0.split(separator: "/").last.map(String.init) : nil }
        // The name as it is, then as the printer writes it if it contains a forbidden character: looked for only if the first does not exist.
        let built = report.jobName.map { [$0, Self.onDisk($0)] }?.flatMap { [$0 + ".3mf", $0 + ".gcode.3mf"] } ?? []
        var names: [String] = []
        for name in [exact].compactMap({ $0 }) + built where Self.isSafe(name) && !names.contains(name) { names.append(name) }
        guard !names.isEmpty else { return nil }
        paths = names.flatMap { ["/cache/" + $0, "/" + $0] }
        (plate, stages, model) = (report.plateNumber, report.stages, report.model)
    }

    /// A file name cannot contain these characters: the printer writes their code instead. "Vase / Pot" becomes "Vase 2f Pot".
    /// The printer's rule, learned from ha-bambulab (MIT).
    static func onDisk(_ name: String) -> String {
        name.unicodeScalars.reduce(into: "") { $0 += #"/\:*?"<>|"#.unicodeScalars.contains($1) ? String($1.value, radix: 16) : String($1) }
    }

    private static func isSafe(_ name: String) -> Bool {
        name.count > 4 && !name.contains("/") && !name.contains("..") && name.utf8.count < 256 && !name.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
}

/// The right to read the files of a printer. It holds the access code, which never leaves it.
public struct PrinterFiles: Sendable, CustomStringConvertible, CustomReflectable {
    public static let port: UInt16 = 990
    static let user = BambuMQTT.username
    private static let log = Logger(subsystem: AppIdentity.identifier, category: "image")
    static let socketTimeout: TimeInterval = 10
    static let totalTime: TimeInterval = 45

    let host: String
    let serial: String
    private let accessCode: String
    private let pins: any CertificatePinStore
    private let port: UInt16

    public init(host: String, serial: String, accessCode: String, pins: any CertificatePinStore, port: UInt16 = PrinterFiles.port) {
        (self.host, self.serial, self.accessCode, self.pins, self.port) = (host, serial, accessCode, pins, port)
    }

    public var description: String { "PrinterFiles" }
    public var customMirror: Mirror { Mirror(self, children: []) }

    /// A single connection, a few small reads, then we hang up.
    public func plate(_ request: PlateRequest) async throws -> PlateFile {
        try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .utility).async { done.resume(with: Result { try fetch(request) }) }
        }
    }

    private func fetch(_ request: PlateRequest) throws -> PlateFile {
        let start = Date(), files = try session()
        defer {
            files.close()
            let time = Int(Date().timeIntervalSince(start) * 1000)
            Self.log.notice("\(files.received, privacy: .public) bytes read in \(time, privacy: .public) ms")
        }
        return try Self.plate(request, in: files)
    }

    private func session(time: TimeInterval = PrinterFiles.totalTime) throws -> FileSession {
        let opener: any SecureStreamOpening.Type = SecureStream.self
        let host = host, serial = serial, pins = pins
        // The same TLS session for both channels, a new one for each connection.
        let session = Data(UUID().uuidString.utf8)
        return try FileSession(port: port, user: Self.user, password: accessCode, deadline: Date().addingTimeInterval(time)) { port in
            try opener.open(host: host, port: port, session: session, timeout: Self.socketTimeout) { der in
                // The certificate must be the one the main connection already accepted.
                pins.has(serial) && CertificateCheck.judge(der, serial: serial, pins: pins) == .accepted
            }
        }
    }

    /// Without a possible jump, the image is searched in the order of the file. Beyond this, the drawing stays: an A1 mini gives
    /// less than 200 KB per second, and it is printing.
    static let maxScan = 6 * 1024 * 1024
    /// Once the image is found, the most we still read for the preparation: it is tiny, not worth a long read.
    static let maxExtra = 512 * 1024

    static func plate(_ request: PlateRequest, in files: FileSession) throws -> PlateFile {
        for path in request.paths {
            guard let size = try files.size(path) else { continue }
            guard size >= PlateArchive.minSize else { throw FileError.incomplete }
            guard try files.canSkip() else { return try scan(path, size: size, request, in: files) }
            let archive = try PlateArchive(size: size) { try files.read(path, from: $0, count: $1) }
            return try contents(plateNumber(request.plate, in: archive), request, in: archive)
        }
        throw FileError.notFound
    }

    /// Reads from the beginning and cuts as soon as the image and the first layer are there. Files from the cloud store them in the first 70 KB.
    private static func scan(_ path: String, size: Int, _ request: PlateRequest, in files: FileSession) throws -> PlateFile {
        var scan = PlateScan(), found: (number: Int, file: PlateFile, at: Int)?
        do {
            try files.stream(path, max: min(size, maxScan)) { part in
                // Not a zip from the first byte: no use reading on.
                if scan.data.count < 4 {
                    let opening = (scan.data + part).prefix(4)
                    guard opening.elementsEqual([0x50, 0x4B, 3, 4].prefix(opening.count)) else { throw FileError.incomplete }
                }
                if scan.add(part), found == nil { found = try partial(request, in: scan.archive).map { ($0, $1, scan.data.count) } }
                guard let image = found else {
                    if size > maxScan, scan.isLost || scan.reach > maxScan { throw FileError.tooBig }
                    return true
                }
                if image.file.startup != nil { return false }
                let gcode = scan.start(of: gcodeName(image.number))
                found?.file.startup = gcode.flatMap { PlateStartup($0.data, stages: request.stages, model: request.model) }
                return found?.file.startup == nil && gcode?.isWhole != true && !scan.isLost && scan.data.count - image.at < maxExtra
            }
        } catch {
            // The image is already there: a cut during the rest does not lose it.
            guard found != nil else { throw error }
        }
        if let found { return found.file }
        guard scan.data.count == size else { throw size > maxScan ? FileError.tooBig : FileError.incomplete }
        let archive = try PlateArchive(scan.data)
        return try contents(plateNumber(request.plate, in: archive), request, in: archive)
    }

    /// In the beginning of a file: nil until we have both the proof of the plate and its image.
    private static func partial(_ request: PlateRequest, in start: PlateArchive) throws -> (Int, PlateFile)? {
        guard let info = start[sliceInfo], let data = try? start.contents(of: info, max: PlateArchive.maxSettings) else { return nil }
        let sliced = PlateNames(data).sliced
        guard !sliced.isEmpty else { return nil }
        let number = try plateNumber(request.plate, sliced: sliced)
        return start[imageName(number)] == nil ? nil : (number, try contents(number, request, in: start))
    }

    private static let sliceInfo = "Metadata/slice_info.config"
    private static func imageName(_ number: Int) -> String { "Metadata/plate_\(number).png" }
    private static func gcodeName(_ number: Int) -> String { "Metadata/plate_\(number).gcode" }

    private static func contents(_ number: Int, _ request: PlateRequest, in archive: PlateArchive) throws -> PlateFile {
        guard let entry = archive[imageName(number)] else { throw FileError.noImage }
        let image = try archive.contents(of: entry, max: PlateArchive.maxImage)
        guard image.starts(with: [0x89, 0x50, 0x4E, 0x47]) else { throw FileError.damaged }
        // The name, the weight and the preparation are a bonus: if they are missing or read badly, the image is still good.
        let settings = archive["Metadata/model_settings.config"].flatMap { try? archive.contents(of: $0, max: PlateArchive.maxSettings) }
        let info = archive[sliceInfo].flatMap { try? archive.contents(of: $0, max: PlateArchive.maxSettings) }
        let startup = PlateStartup(unwrittenBy: request.model)
            ?? archive[gcodeName(number)].flatMap { try? archive.start(of: $0) }.flatMap { PlateStartup($0, stages: request.stages, model: request.model) }
        return PlateFile(image: image, name: settings.flatMap { PlateNames($0).names[number] }, usage: info.flatMap { PlateNames($0).usage[number] }, startup: startup)
    }

    /// A file ready to print contains the gcode of the printed plate. If there are several, the printer has to say which.
    static func plateNumber(_ announced: Int?, in archive: PlateArchive) throws -> Int {
        let sliced = archive.entries.compactMap { entry -> Int? in
            guard entry.name.hasPrefix("Metadata/plate_"), entry.name.hasSuffix(".gcode") else { return nil }
            return Int(entry.name.dropFirst("Metadata/plate_".count).dropLast(".gcode".count))
        }
        return try plateNumber(announced, sliced: sliced)
    }

    private static func plateNumber(_ announced: Int?, sliced: [Int]) throws -> Int {
        if let announced, sliced.isEmpty || sliced.contains(announced) { return announced }
        guard sliced.count == 1 else { throw FileError.unknownPlate }
        return sliced[0]
    }
}

/// What the settings files say about the plates.
/// `Metadata/model_settings.config`: `<plate><metadata key="plater_id" value="1"/><metadata key="plater_name" value="Frame"/></plate>`.
/// `Metadata/slice_info.config`, which only lists the sliced plates: `<plate><metadata key="index" value="1"/>
/// <metadata key="weight" value="12.34"/><filament id="1" type="PLA" color="#000000" used_g="12.34"/></plate>`.
final class PlateNames: NSObject, XMLParserDelegate {
    private(set) var names: [Int: String] = [:]
    private(set) var sliced: [Int] = []
    private(set) var usage: [Int: PlateUsage] = [:]
    private var plate: [String: String]?
    private var filaments: [PlateUsage.Filament] = []

    init(_ settings: Data) {
        super.init()
        let parser = XMLParser(data: settings)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        // Damaged: nothing rather than half a list.
        if !parser.parse() { (names, sliced, usage) = ([:], [], [:]) }
    }

    /// Grams, or nil: a zero or absurd weight says nothing about a real print.
    private static func grams(_ text: String?) -> Double? {
        text.flatMap(Double.init).flatMap { $0 > 0 && $0 < 100_000 ? $0 : nil }
    }

    /// "#000000" or "#000000FF".
    private static func color(_ text: String?) -> String? {
        guard let hex = text?.uppercased().drop(while: { $0 == "#" }), [6, 8].contains(hex.count), hex.allSatisfy(\.isHexDigit) else { return nil }
        return String(hex.prefix(6))
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if element == "plate" { (plate, filaments) = ([:], []) }
        if element == "filament", plate != nil, filaments.count < 64 {
            let type = attributes["type"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            filaments.append(.init(id: attributes["id"].flatMap { Int($0) }, type: type.isEmpty ? nil : String(type.prefix(40)),
                                   colorHex: Self.color(attributes["color"]), grams: Self.grams(attributes["used_g"])))
        }
        if element == "metadata", let key = attributes["key"], let value = attributes["value"] { plate?[key] = value }
    }

    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        guard element == "plate", let plate else { return }
        self.plate = nil
        if let index = plate["index"].flatMap({ Int($0) }) {
            sliced.append(index)
            let grams = Self.grams(plate["weight"])
            if grams != nil || !filaments.isEmpty { usage[index] = PlateUsage(grams: grams, filaments: filaments) }
        }
        let name = plate["plater_name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let id = plate["plater_id"].flatMap({ Int($0) }), !name.isEmpty { names[id] = String(name.prefix(200)) }
    }
}
