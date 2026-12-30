import BambuLAN
import Compression
import XCTest
@testable import BlackBambuCore

/// Makes a zip archive in memory.
struct ZipBuilder {
    var out = Data(), table = Data(), count = 0
    var usesBigValues = false

    mutating func add(_ name: String, _ data: Data, deflate: Bool = true, extra: Int = 0, crc: UInt32? = nil, claimedSize: Int? = nil) {
        let packed = deflate ? Self.deflate(data) : data, offset = out.count
        let crc = crc ?? PlateArchive.crc32(data), size = claimedSize ?? data.count, method = deflate ? 8 : 0
        out += le(0x0403_4B50, 4) + le(20, 2) + le(0, 2) + le(method, 2) + le(0, 4) + le(Int(crc), 4) + le(packed.count, 4) + le(size, 4)
        out += le(name.utf8.count, 2) + le(extra, 2) + Data(name.utf8) + Data(count: extra) + packed
        let big = usesBigValues ? le(1, 2) + le(24, 2) + le(size, 8) + le(packed.count, 8) + le(offset, 8) : Data()
        let hidden = 0xFFFF_FFFF
        table += le(0x0201_4B50, 4) + le(20, 2) + le(20, 2) + le(0, 2) + le(method, 2) + le(0, 4) + le(Int(crc), 4)
        table += le(usesBigValues ? hidden : packed.count, 4) + le(usesBigValues ? hidden : size, 4)
        table += le(name.utf8.count, 2) + le(big.count, 2) + le(0, 2) + le(0, 2) + le(0, 2) + le(0, 4) + le(usesBigValues ? hidden : offset, 4) + Data(name.utf8) + big
        count += 1
    }

    func finish(comment: String = "") -> Data {
        var end = Data()
        let start = out.count
        if usesBigValues {
            let record = start + table.count
            end += le(0x0606_4B50, 4) + le(44, 8) + le(45, 2) + le(45, 2) + le(0, 8) + le(count, 8) + le(count, 8) + le(table.count, 8) + le(start, 8)
            end += le(0x0706_4B50, 4) + le(0, 4) + le(record, 8) + le(1, 4)
        }
        let hidden = usesBigValues
        end += le(0x0605_4B50, 4) + le(0, 4) + le(hidden ? 0xFFFF : count, 2) + le(hidden ? 0xFFFF : count, 2)
        end += le(hidden ? 0xFFFF_FFFF : table.count, 4) + le(hidden ? 0xFFFF_FFFF : start, 4) + le(comment.utf8.count, 2) + Data(comment.utf8)
        return out + table + end
    }

    private func le(_ value: Int, _ size: Int) -> Data { Data((0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }

    static func deflate(_ data: Data) -> Data {
        var out = Data(count: data.count + 1024)
        let n = out.withUnsafeMutableBytes { t in data.withUnsafeBytes { s in
            compression_encode_buffer(t.bindMemory(to: UInt8.self).baseAddress!, t.count, s.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
        } }
        return out.prefix(n)
    }
}

enum Samples {
    static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + noise(30_000, seed: 7)
    static let settings = Data("""
    <?xml version="1.0" encoding="UTF-8"?><config><object id="2"><metadata key="name" value="Object"/></object>
    <plate><metadata key="plater_id" value="1"/><metadata key="plater_name" value="Frame"/><model_instance><metadata key="object_id" value="2"/></model_instance></plate>
    <plate><metadata key="plater_id" value="2"/><metadata key="plater_name" value=""/></plate></config>
    """.utf8)

    /// Each plate weighs ten grams more than the previous one: one can see which was read.
    static func sliced(_ plates: [Int]) -> Data {
        Data(("<config><header/>" + plates.map { n in
            "<plate><metadata key=\"index\" value=\"\(n)\"/><metadata key=\"prediction\" value=\"2280\"/><metadata key=\"weight\" value=\"\(n)2.34\"/><object name=\"a\"/>"
                + "<filament id=\"1\" tray_info_idx=\"GFA00\" type=\"PLA\" color=\"#000000\" used_m=\"3.1\" used_g=\"\(n)0.04\"/>"
                + "<filament id=\"3\" type=\"PETG\" color=\"#e8743bff\" used_g=\"2.30\"/><layer_filament_lists><layer_filament_list filament_list=\"0\"/></layer_filament_lists></plate>"
        }.joined() + "</config>").utf8)
    }

    static func usage(_ plate: Int) -> PlateUsage {
        PlateUsage(grams: Double("\(plate)2.34"), filaments: [.init(id: 1, type: "PLA", colorHex: "000000", grams: Double("\(plate)0.04")),
                                                             .init(id: 3, type: "PETG", colorHex: "E8743B", grams: 2.3)])
    }

    /// The order found in a file from the cloud: settings, images, gcode, then the objects.
    static func cloudFile(plates: [Int] = [1], info: Bool = true, first: Int = 0, last: Int = 0) -> Data {
        var zip = ZipBuilder()
        if first > 0 { zip.add("3D/Objects/object.model", noise(first, seed: 3), deflate: false) }
        zip.add("Metadata/model_settings.config", settings, extra: 12)
        if info { zip.add("Metadata/slice_info.config", sliced(plates)) }
        for n in plates { zip.add("Metadata/plate_\(n).png", png + Data([UInt8(n)]), deflate: false) }
        for n in plates { zip.add("Metadata/plate_\(n).gcode", Data("G28 ; plate \(n)".utf8)) }
        if last > 0 { zip.add("3D/Objects/object.model", noise(last, seed: 4), deflate: false) }
        return zip.finish()
    }

    static func noise(_ count: Int, seed: UInt64) -> Data {
        var x = seed
        return Data((0..<count).map { _ in x = x &* 6_364_136_223_846_793_005 &+ 1; return UInt8(truncatingIfNeeded: x >> 33) })
    }

    static func file(plates: [Int] = [1], filler: Int = 0, big: Bool = false) -> Data {
        var zip = ZipBuilder()
        zip.usesBigValues = big
        zip.add("3D/3dmodel.model", noise(max(filler, 100), seed: 3), deflate: false)
        for n in plates { zip.add("Metadata/plate_\(n).gcode", Data("G28 ; plate \(n)".utf8)) }
        for n in 1...3 { zip.add("Metadata/plate_\(n).png", png + Data([UInt8(n)]), deflate: false) }
        zip.add("Metadata/plate_1.gcode.md5", Data("x".utf8))
        zip.add("Metadata/model_settings.config", settings)
        return zip.finish()
    }
}

/// A printer in memory: it answers like an FTP server and notes everything it is asked.
final class FakeFiles {
    var files: [String: Data]
    private(set) var commands: [String] = []
    private(set) var served = 0
    var password = "code"
    var refusesPassages = false
    private var offset = 0
    private var waiting: DataStream?

    init(_ files: [String: Data]) { self.files = files }

    final class ControlStream: ByteStream {
        let owner: FakeFiles
        var replies = Data("220-Hello\r\n220 ready\r\n".utf8)
        init(_ owner: FakeFiles) { self.owner = owner }
        func secure() throws {}
        func cut() {}
        func close() {}
        func read(max: Int) throws -> Data {
            // Small pieces, like on a real network.
            defer { replies = Data(replies.dropFirst(min(max, 7))) }
            return Data(replies.prefix(min(max, 7)))
        }
        func write(_ data: Data) throws { for line in owner.answer(String(decoding: data, as: UTF8.self)) { replies += Data((line + "\r\n").utf8) } }
    }

    final class DataStream: ByteStream {
        let owner: FakeFiles
        var body = Data()
        init(_ owner: FakeFiles) { self.owner = owner }
        func secure() throws {}
        func write(_ data: Data) throws { XCTFail("nothing must be sent on the data channel") }
        func read(max: Int) throws -> Data {
            let part = Data(body.prefix(min(max, 5000)))
            body = Data(body.dropFirst(part.count))
            owner.served += part.count
            return part
        }
        func cut() {}
        func close() {}
    }

    func open(_ port: UInt16) -> any ByteStream {
        if port == 990 { return ControlStream(self) }
        XCTAssertEqual(port, 200 * 256 + 13)
        waiting = DataStream(self)
        return waiting!
    }

    func answer(_ text: String) -> [String] {
        XCTAssertTrue(text.hasSuffix("\r\n"))
        let line = String(text.dropLast(1).filter { $0 != "\r\n" && $0 != "\r" }), parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        commands.append(parts[0])
        let argument = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "USER": return ["331 code"]
        case "PASS": return [argument == password ? "230 ok" : "530 no"]
        case "PBSZ", "PROT", "TYPE": return ["200 ok"]
        case "SIZE": return [files[argument].map { "213 \($0.count)" } ?? "550 missing"]
        case "PASV": return ["227 Entering Passive Mode (10,9,8,7,200,13)."]
        case "REST":
            if refusesPassages { return ["502 no"] }
            offset = Int(argument)!
            return ["350 ok"]
        case "RETR":
            guard let file = files[argument] else { return ["550 missing"] }
            waiting?.body = Data(file.dropFirst(offset))
            offset = 0
            return ["150 here", "426 cut"].map { $0 }
        case "QUIT": return ["221 bye"]
        default:
            XCTFail("forbidden command: \(parts[0])")
            return ["502 no"]
        }
    }

    func session() throws -> FileSession {
        try FileSession(port: 990, user: "bblp", password: "code", deadline: Date().addingTimeInterval(20)) { self.open($0) }
    }
}

final class FileTests: XCTestCase {
    private func request(_ fields: [String: JSON]) -> PlateRequest? { PlateRequest(PrinterReport(print: .object(fields))) }

    func testReadsImageAndNameWithFewBytes() throws {
        let files = FakeFiles(["/cache/Support.3mf": Samples.file(filler: 6_000_000)])
        let plate = try PrinterFiles.plate(XCTUnwrap(request(["subtask_name": "Support", "gcode_file": "Support.3mf"])), in: files.session())
        XCTAssertEqual(plate.image, Samples.png + Data([1]))
        XCTAssertEqual(plate.name, "Frame")
        XCTAssertLessThan(files.served, 150_000)   // out of more than 6 MB
        XCTAssertTrue(Set(files.commands).isSubset(of: ["USER", "PASS", "PBSZ", "PROT", "TYPE", "SIZE", "PASV", "REST", "RETR"]))
        XCTAssertEqual(files.commands.filter { $0 == "RETR" }.count, 4)   // the table, the image, the settings, the start of the program
    }

    func testLooksInTheRightPlaces() throws {
        let r = try XCTUnwrap(request(["subtask_name": "Café box", "gcode_file": "/data/Metadata/plate_2.gcode"]))
        XCTAssertEqual(r.paths, ["/cache/Café box.3mf", "/Café box.3mf", "/cache/Café box.gcode.3mf", "/Café box.gcode.3mf"])
        XCTAssertEqual(r.plate, 2)
        let files = FakeFiles(["/Café box.gcode.3mf": Samples.file(plates: [2])])
        let plate = try PrinterFiles.plate(r, in: files.session())
        XCTAssertEqual(plate.image.last, 2)
        XCTAssertNil(plate.name)   // empty name in the file
        XCTAssertEqual(request(["subtask_name": "36mm", "gcode_file": "36mm.gcode.3mf"])?.paths.prefix(2), ["/cache/36mm.gcode.3mf", "/36mm.gcode.3mf"])
        XCTAssertThrowsError(try PrinterFiles.plate(r, in: FakeFiles([:]).session())) { XCTAssertEqual($0 as? FileError, .notFound) }
    }

    /// The printer writes a forbidden character differently in a file name. That name is only looked for if the first one does not exist.
    func testForbiddenCharactersInTheName() throws {
        XCTAssertEqual(PlateRequest.onDisk(#"a/b\c:d*e?f"g<h>i|j"#), "a2fb5cc3ad2ae3ff22g3ch3ei7cj")
        XCTAssertEqual(PlateRequest.onDisk("Café box (2)"), "Café box (2)")
        let r = try XCTUnwrap(request(["subtask_name": "Vase: small"]))
        XCTAssertEqual(r.paths, ["Vase: small", "Vase3a small"].flatMap { ["/cache/\($0).3mf", "/\($0).3mf", "/cache/\($0).gcode.3mf", "/\($0).gcode.3mf"] })
        // The first one exists: the second is not asked for.
        let plain = FakeFiles(["/cache/Vase: small.3mf": Samples.file(plates: [2]), "/cache/Vase3a small.3mf": Samples.file(plates: [3])])
        XCTAssertEqual(try PrinterFiles.plate(r, in: plain.session()).image.last, 2)
        XCTAssertEqual(plain.commands.filter { $0 == "SIZE" }.count, 1)
        let coded = FakeFiles(["/Vase3a small.gcode.3mf": Samples.file(plates: [3])])
        XCTAssertEqual(try PrinterFiles.plate(r, in: coded.session()).image.last, 3)
        XCTAssertTrue(Set(coded.commands).isSubset(of: ["USER", "PASS", "PBSZ", "PROT", "TYPE", "SIZE", "PASV", "REST", "RETR"]), "read only")
        // Neither: not found.
        XCTAssertThrowsError(try PrinterFiles.plate(r, in: FakeFiles([:]).session())) { XCTAssertEqual($0 as? FileError, .notFound) }
        // A slash makes a folder: only the name written differently can be a file.
        XCTAssertEqual(request(["subtask_name": "Vase / Pot"])?.paths, ["/cache/Vase 2f Pot.3mf", "/Vase 2f Pot.3mf", "/cache/Vase 2f Pot.gcode.3mf", "/Vase 2f Pot.gcode.3mf"])
        XCTAssertNil(request(["subtask_name": "../secret"]))
    }

    func testANameCannotAddACommand() throws {
        XCTAssertNil(request(["subtask_name": "a\r\nDELE /cache/b", "gcode_file": "a\r\nDELE b.3mf"]))
        XCTAssertNil(request(["subtask_name": "../secret"]))
        XCTAssertNil(request([:]))
        let files = FakeFiles([:]), session = try files.session()
        XCTAssertThrowsError(try session.size("/a\r\nDELE /b")) { XCTAssertEqual($0 as? FileError, .invalidName) }
        XCTAssertFalse(files.commands.contains("SIZE"))
    }

    func testNeverGuessesThePlate() throws {
        func plate(_ announced: Int?, _ sliced: [Int]) throws -> Int {
            let data = Samples.file(plates: sliced)
            return try PrinterFiles.plateNumber(announced, in: PlateArchive(size: data.count) { data.subdata(in: $0..<($0 + $1)) })
        }
        XCTAssertEqual(try plate(nil, [3]), 3)
        XCTAssertEqual(try plate(2, [1, 2, 3]), 2)
        XCTAssertEqual(try plate(2, []), 2)
        XCTAssertThrowsError(try plate(nil, [1, 2])) { XCTAssertEqual($0 as? FileError, .unknownPlate) }
        XCTAssertThrowsError(try plate(nil, [])) { XCTAssertEqual($0 as? FileError, .unknownPlate) }
        XCTAssertEqual(PrinterReport(print: .object(["plate_idx": 0])).plateNumber, nil)
        XCTAssertEqual(PrinterReport(print: .object(["plate_idx": 4, "gcode_file": "/data/Metadata/plate_2.gcode"])).plateNumber, 2)
    }

    func testRefusals() throws {
        let files = FakeFiles(["/cache/a.b.3mf": Samples.file()])
        files.password = "other"
        XCTAssertThrowsError(try files.session()) { XCTAssertEqual($0 as? FileError, .refused(530)) }
    }

    /// The A1 mini answers 502 to `REST`: the file is read in order and cut as soon as the image is there.
    func testReadsInOrderWhenThePrinterCannotSkip() throws {
        func read(_ file: Data, _ fields: [String: JSON] = [:]) throws -> (plate: PlateFile, served: Int, reads: Int) {
            let files = FakeFiles(["/cache/a.3mf": file])
            files.refusesPassages = true
            let plate = try PrinterFiles.plate(XCTUnwrap(request(fields.merging(["subtask_name": "a"]) { a, _ in a })), in: files.session())
            return (plate, files.served, files.commands.filter { $0 == "RETR" }.count)
        }
        let cloud = try read(Samples.cloudFile(last: 5_000_000))
        XCTAssertEqual(cloud.plate, PlateFile(image: Samples.png + Data([1]), name: "Frame", usage: Samples.usage(1)))
        XCTAssertLessThan(cloud.served, 40_000)
        XCTAssertEqual(cloud.reads, 1)
        // Even an archive far larger than the limit, since the image is at the start.
        XCTAssertEqual(try read(Samples.cloudFile(last: 7_000_000)).plate.name, "Frame")

        // Several sliced plates: only if the printer says which one.
        XCTAssertEqual(try read(Samples.cloudFile(plates: [1, 2]), ["plate_idx": 2]).plate.image.last, 2)
        XCTAssertEqual(try read(Samples.cloudFile(plates: [1, 2]), ["plate_idx": 2]).plate.usage, Samples.usage(2))
        XCTAssertThrowsError(try read(Samples.cloudFile(plates: [1, 2]))) { XCTAssertEqual($0 as? FileError, .unknownPlate) }

        // Without the list of plates, or with the image at the end: the whole file is read once, then its table is trusted.
        XCTAssertEqual(try read(Samples.cloudFile(info: false, last: 200_000)).plate.image.last, 1)
        XCTAssertNil(try read(Samples.cloudFile(info: false, last: 200_000)).plate.usage)   // the file does not say it
        XCTAssertEqual(try read(Samples.file(plates: [2], filler: 300_000)).plate.image.last, 2)
        XCTAssertThrowsError(try read(Samples.cloudFile(plates: [1, 2], info: false))) { XCTAssertEqual($0 as? FileError, .unknownPlate) }
    }

    func testStopsEarlyWhenTheImageIsTooFar() throws {
        let files = FakeFiles(["/cache/a.3mf": Samples.cloudFile(first: 7_000_000)])
        files.refusesPassages = true
        XCTAssertThrowsError(try PrinterFiles.plate(XCTUnwrap(request(["subtask_name": "a"])), in: files.session())) { XCTAssertEqual($0 as? FileError, .tooBig) }
        XCTAssertLessThan(files.served, 20_000)   // the header is enough to know it
    }

    func testDamagedFilesReadInOrder() throws {
        func read(_ file: Data) throws -> PlateFile {
            let files = FakeFiles(["/cache/a.3mf": file])
            files.refusesPassages = true
            return try PrinterFiles.plate(XCTUnwrap(request(["subtask_name": "a"])), in: files.session())
        }
        let good = Samples.cloudFile(last: 20_000)
        // Cut before the end of the image: the printer may still be writing it, a second try makes sense.
        for cut in stride(from: 0, to: 30_000, by: 1999) { XCTAssertThrowsError(try read(good.prefix(cut))) { XCTAssertEqual($0 as? FileError, .incomplete) } }
        // Complete but the image is damaged: no point in coming back to it.
        var broken = good
        broken[20_000] ^= 1
        XCTAssertThrowsError(try read(broken)) { XCTAssertEqual($0 as? FileError, .damaged) }
        // Not a zip: cut from the first piece.
        let files = FakeFiles(["/cache/a.3mf": Data(count: 3_000_000)])
        files.refusesPassages = true
        XCTAssertThrowsError(try PrinterFiles.plate(XCTUnwrap(request(["subtask_name": "a"])), in: files.session())) { XCTAssertEqual($0 as? FileError, .incomplete) }
        XCTAssertLessThan(files.served, 20_000)
        var x: UInt64 = 11
        func random(_ n: Int) -> Int { x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(x >> 33) % n }
        for _ in 0..<300 {
            var bad = good
            for _ in 0..<4 { bad[random(3) > 0 ? random(900) : random(good.count)] = UInt8(random(256)) }
            if let plate = try? read(bad) { XCTAssertEqual(plate.image, Samples.png + Data([1])) }
        }
    }

    func testScanFollowsBigValuesAndStopsOnUnknownSizes() {
        var scan = PlateScan()
        let file = Samples.cloudFile(last: 100)
        for at in stride(from: 0, to: file.count, by: 13) { _ = scan.add(file.subdata(in: at..<min(at + 13, file.count))) }
        XCTAssertEqual(scan.entries.map(\.name), ["Metadata/model_settings.config", "Metadata/slice_info.config", "Metadata/plate_1.png", "Metadata/plate_1.gcode", "3D/Objects/object.model"])
        XCTAssertTrue(scan.isLost)   // the table starts here
        var later = file
        later[6] = 8   // size written after the content
        var other = PlateScan()
        XCTAssertFalse(other.add(later))
        XCTAssertTrue(other.isLost)
    }

    func testArchiveVariants() throws {
        func open(_ data: Data) throws -> PlateArchive { try PlateArchive(size: data.count) { data.subdata(in: $0..<min(data.count, $0 + $1)) } }
        let big = try open(Samples.file(big: true))
        XCTAssertEqual(try big.contents(of: XCTUnwrap(big["Metadata/plate_2.png"]), max: PlateArchive.maxImage), Samples.png + Data([2]))

        var zip = ZipBuilder()
        zip.add("a", Data(repeating: 65, count: 5000), extra: 900)
        let data = zip.finish(comment: "PK\u{5}\u{6} a comment that is a trap")
        let archive = try open(data)
        XCTAssertEqual(try archive.contents(of: archive.entries[0], max: 6000), Data(repeating: 65, count: 5000))
        XCTAssertThrowsError(try archive.contents(of: archive.entries[0], max: 4000)) { XCTAssertEqual($0 as? FileError, .tooBig) }

        // The table is larger than the end read in one go.
        var wide = ZipBuilder()
        for i in 0..<1500 { wide.add("folder/a file name that is long enough to fill up the table \(i)", Data("x".utf8), deflate: false) }
        XCTAssertEqual(try open(wide.finish()).entries.count, 1500)
    }

    func testDamagedArchivesAreRefused() throws {
        func image(_ data: Data) throws -> Data {
            let archive = try PlateArchive(size: data.count) { offset, count in
                XCTAssertTrue(offset >= 0 && count >= 0 && offset + count <= data.count)
                return data.subdata(in: offset..<(offset + count))
            }
            guard let entry = archive["Metadata/plate_1.png"] else { throw FileError.noImage }
            return try archive.contents(of: entry, max: PlateArchive.maxImage)
        }
        var lying = ZipBuilder()
        lying.add("Metadata/plate_1.png", Data(repeating: 1, count: 9000), claimedSize: 500)
        XCTAssertThrowsError(try image(lying.finish()))
        var wrong = ZipBuilder()
        wrong.add("Metadata/plate_1.png", Data(repeating: 1, count: 9000), crc: 12)
        XCTAssertThrowsError(try image(wrong.finish())) { XCTAssertEqual($0 as? FileError, .damaged) }
        XCTAssertThrowsError(try image(Data()))
        XCTAssertThrowsError(try image(Samples.noise(200_000, seed: 5)))

        // An archive cut or damaged at random: an error or the right image, never anything else nor a crash.
        let good = Samples.file()
        for cut in stride(from: 0, to: good.count, by: 997) { XCTAssertThrowsError(try image(good.prefix(cut))) }
        var x: UInt64 = 42
        func random(_ n: Int) -> Int { x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(x >> 33) % n }
        for _ in 0..<600 {
            var bad = good
            for _ in 0..<4 { bad[Bool.random() ? random(good.count) : good.count - 1 - random(700)] = UInt8(random(256)) }
            if let read = try? image(bad) { XCTAssertEqual(read, Samples.png + Data([1])) }
        }
    }

    /// Huge numbers in a zip64 archive: refused, without a calculation that overflows.
    func testHugeNumbersAreRefused() throws {
        func number(_ value: Int) -> Data { Data((0..<8).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
        var small = ZipBuilder()
        small.usesBigValues = true
        small.add("3D/3dmodel.model", Samples.noise(100, seed: 3), deflate: false)
        // The small one is read in one go from the start, the large one from the end.
        for good in [small.finish(), Samples.file(big: true)] {
            XCTAssertNoThrow(try PlateArchive(good))
            // From the end: end (22), pointer (20) with the position at 8, record (56) with count, length and position at 32, 40 and 48.
            let places = [good.count - 42 + 8, good.count - 98 + 32, good.count - 98 + 40, good.count - 98 + 48]
            for place in places {
                for value in [Int.max, .max - 1, .max - 55, .max - 56, .max - good.count, 1 << 62, 1 << 40, -1, .min] {
                    var bad = good
                    bad.replaceSubrange(place..<(place + 8), with: number(value))
                    // The number of files is only a ceiling: too large, it does no harm.
                    if place == places[1], value > 0 { XCTAssertNoThrow(try PlateArchive(bad)); continue }
                    XCTAssertThrowsError(try PlateArchive(bad), "\(place - good.count) \(value)")
                }
            }
            // The sizes and the position of the first file, in the table.
            let table = try XCTUnwrap(good.range(of: Data([0x50, 0x4B, 1, 2]))).lowerBound
            let first = table + 46 + "3D/3dmodel.model".utf8.count + 4
            for place in [first, first + 8, first + 16] {
                for value in [Int.max, .max - 30, .max - 700, 1 << 40] {
                    var bad = good
                    bad.replaceSubrange(place..<(place + 8), with: number(value))
                    XCTAssertThrowsError(try {
                        let archive = try PlateArchive(bad)
                        _ = try archive.contents(of: archive.entries[0], max: PlateArchive.maxImage)
                    }(), "\(place - first) \(value)")
                }
            }
        }
    }

    func testPlateNames() {
        XCTAssertEqual(PlateNames(Samples.settings).names, [1: "Frame"])
        XCTAssertEqual(PlateNames(Data("<config><plate>".utf8)).names, [:])
        XCTAssertEqual(PlateNames(Samples.sliced([2, 5])).sliced, [2, 5])
        XCTAssertEqual(PlateNames(Data("<config><plate><metadata key=\"index\" value=\"1\"/></plate><pla".utf8)).sliced, [])
    }

    /// With a printer that can jump inside the file, the weight is read too.
    func testReadsTheWeightWhenThePrinterCanSkip() throws {
        let files = FakeFiles(["/cache/a.3mf": Samples.cloudFile(plates: [1, 2], first: 2_000_000)])
        let plate = try PrinterFiles.plate(XCTUnwrap(request(["subtask_name": "a", "plate_idx": 2])), in: files.session())
        XCTAssertEqual(plate.usage, Samples.usage(2))
        XCTAssertLessThan(files.served, 150_000)
    }

    func testUnreadableWeightsStayUnknown() {
        func usage(_ body: String) -> PlateUsage? { PlateNames(Data("<config><plate><metadata key=\"index\" value=\"1\"/>\(body)</plate></config>".utf8)).usage[1] }
        XCTAssertNil(usage(""))
        for bad in ["", "abc", "0", "0.00", "-3", "nan", "inf", "12,5", "1e9"] {
            XCTAssertNil(usage("<metadata key=\"weight\" value=\"\(bad)\"/>"), bad)
            XCTAssertEqual(usage("<filament id=\"1\" type=\"PLA\" used_g=\"\(bad)\"/>"), PlateUsage(grams: nil, filaments: [.init(id: 1, type: "PLA")]), bad)
        }
        XCTAssertEqual(usage("<metadata key=\"weight\" value=\"0.4\"/>"), PlateUsage(grams: 0.4, filaments: []))
        XCTAssertEqual(usage("<filament type=\" \" color=\"blue\" used_g=\"2\"/>"), PlateUsage(grams: nil, filaments: [.init(grams: 2)]))
        // File cut on the way: nothing, rather than a half.
        XCTAssertTrue(PlateNames(Data("<config><plate><metadata key=\"index\" value=\"1\"/><metadata key=\"weight\" value=\"3\"/></plate>".utf8)).usage.isEmpty)
    }

    func testTheCodeNeverShows() {
        let files = PrinterFiles(host: "192.168.0.2", serial: Fixtures.serial, accessCode: "SECRET42", pins: MemoryPinStore())
        var dumped = ""
        dump(files, to: &dumped)
        for text in ["\(files)", String(reflecting: files), dumped, "\(Optional(files) as Any)"] {
            XCTAssertFalse(text.contains("SECRET42") || text.contains("192.168") || text.contains(Fixtures.serial), text)
        }
    }
}

@MainActor
final class PlateImagesTests: XCTestCase {
    private var folder: URL!
    private let files = PrinterFiles(host: "192.168.0.2", serial: Fixtures.serial, accessCode: "x", pins: MemoryPinStore())
    private var history: JobHistory!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        history = JobHistory(directory: folder)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private actor Counter {
        var count = 0
        func next() -> Int { count += 1; return count }
    }

    private func report(_ state: String = "RUNNING", percent: Int = 10, task: String = "77", preparing: Int? = nil, plate: Int? = nil) -> PrinterReport {
        var p: [String: JSON] = ["gcode_state": .string(state), "mc_percent": .number(Double(percent)), "task_id": .string(task), "subtask_name": "Support", "gcode_file": "Support.3mf"]
        if let plate { p["plate_idx"] = .number(Double(plate)) }
        if let preparing { p["gcode_file_prepare_percent"] = .string("\(preparing)") }
        return PrinterReport(print: .object(p))
    }

    private func see(_ images: PlateImages, _ r: PrinterReport, at now: Date) async {
        history.update(serial: Fixtures.serial, report: r, observedEnd: nil, now: now)
        images.update(serial: Fixtures.serial, report: r, files: files, now: now)
        try? await Task.sleep(for: .milliseconds(40))
    }

    func testTwoTriesPerPrintThenStops() async throws {
        let calls = Counter(), start = Date()
        let images = PlateImages(directory: folder, history: history) { _, _ in _ = await calls.next(); throw FileError.notFound }
        for t in stride(from: 0.0, to: 1200, by: 30) { await see(images, report(), at: start.addingTimeInterval(t)) }
        var n = await calls.count
        XCTAssertEqual(n, 2)
        // The app restarts: the count is not set back to zero.
        history = JobHistory(directory: folder)
        let again = PlateImages(directory: folder, history: history) { _, _ in _ = await calls.next(); throw FileError.notFound }
        await see(again, report(), at: start.addingTimeInterval(1300))
        n = await calls.count
        XCTAssertEqual(n, 2)
        // Another print is entitled to its own tries.
        await see(again, report(percent: 0, task: "78"), at: start.addingTimeInterval(2000))
        await see(again, report(percent: 0, task: "78"), at: start.addingTimeInterval(2010))
        n = await calls.count
        XCTAssertEqual(n, 3)
    }

    /// Not found twice: it is said. Once, or for another reason: the app knows nothing about it.
    func testTheFileIsMissing() async throws {
        var start = Date()
        func see(_ errors: (any Error & Sendable)?..., task: String, last: Double = 800) async -> Bool? {
            let calls = Counter()
            start += 5000
            let images = PlateImages(directory: folder, history: history) { _, _ in
                if let error = errors[await calls.next() - 1] { throw error }
                return PlateFile(image: Samples.png, usage: Samples.usage(1))
            }
            for t in [0.0, 10, 400, 800] where t <= last { await self.see(images, report(task: task), at: start.addingTimeInterval(t)) }
            return history.records.last!.isFileMissing
        }
        let missing = FileError.notFound
        let first = await see(missing, missing, task: "a", last: 10)
        XCTAssertNil(first, "it may still arrive")
        let both = await see(missing, missing, task: "b")
        XCTAssertEqual(both, true)
        XCTAssertNil(history.records.last?.usage)
        let found = await see(missing, nil, task: "c")
        XCTAssertNil(found)
        XCTAssertNotNil(history.records.last?.usage)
        let cut = await see(missing, StreamError.timeout, task: "d")
        XCTAssertNil(cut)
        let refused = await see(StreamError.timeout, FileError.refused(530), task: "e")
        XCTAssertNil(refused)
        XCTAssertEqual(JobHistory(directory: folder).records.map(\.isFileMissing), [nil, true, nil, nil, nil])
    }

    func testKeepsTheImageAfterTheEnd() async throws {
        let calls = Counter(), start = Date()
        let images = PlateImages(directory: folder, history: history) { _, _ in _ = await calls.next(); return PlateFile(image: Samples.png, name: "Frame", usage: Samples.usage(1)) }
        await see(images, report(), at: start)
        await see(images, report(), at: start.addingTimeInterval(10))
        await see(images, report(), at: start.addingTimeInterval(400))
        let n = await calls.count
        XCTAssertEqual(n, 1)
        await see(images, report("FINISH", percent: 100), at: start.addingTimeInterval(500))
        let job = try XCTUnwrap(history.current(serial: Fixtures.serial, report: report("FINISH", percent: 100)))
        XCTAssertEqual(job.result, .finished)
        XCTAssertEqual(job.plateName, "Frame")
        XCTAssertEqual(images.data(for: job.id), Samples.png)
        XCTAssertNil(history.current(serial: Fixtures.serial, report: report("IDLE")))
        XCTAssertNil(history.current(serial: Fixtures.serial, report: report("FINISH", task: "99")))
        // An image without a print is deleted at launch, the others stay.
        try Samples.png.write(to: folder.appendingPathComponent("images/\(UUID().uuidString).png"))
        history = JobHistory(directory: folder)
        let again = PlateImages(directory: folder, history: history)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("images").path).count, 1)
        XCTAssertEqual(again.data(for: job.id), Samples.png)
        // The weight survives the restart, without reading the file again.
        XCTAssertEqual(history.records.first { $0.id == job.id }?.usage, Samples.usage(1))
    }

    func testWaitsForTheRightMoment() async {
        let calls = Counter(), start = Date()
        let images = PlateImages(directory: folder, history: history) { _, _ in _ = await calls.next(); return PlateFile(image: Samples.png, name: nil) }
        for t in [0.0, 10, 20] { await see(images, report("PREPARE", percent: 0, preparing: 40), at: start.addingTimeInterval(t)) }
        var n = await calls.count
        XCTAssertEqual(n, 0)   // the printer is still receiving the file
        images.update(serial: Fixtures.serial, report: report(), files: nil, now: start.addingTimeInterval(30))
        images.update(serial: Fixtures.serial, report: report("FINISH"), files: files, now: start.addingTimeInterval(30))
        n = await calls.count
        XCTAssertEqual(n, 0)
    }

    func testOnlyWhatCanChangeIsRepeated() async {
        var start = Date()
        func tries(_ error: any Error & Sendable, task: String) async -> Int {
            let calls = Counter()
            start += 5000
            let images = PlateImages(directory: folder, history: history) { _, _ in _ = await calls.next(); throw error }
            for t in [0.0, 10, 400, 800] { await see(images, report(task: task), at: start.addingTimeInterval(t)) }
            return await calls.count
        }
        let final: [any Error & Sendable] = [StreamError.certificate, FileError.refused(530), FileError.tooBig, FileError.noImage, FileError.damaged, FileError.tooLong]
        for (i, error) in final.enumerated() { let n = await tries(error, task: "a\(i)"); XCTAssertEqual(n, 1, "\(error)") }
        let passing: [any Error & Sendable] = [StreamError.timeout, StreamError.unreachable, FileError.refused(421), FileError.notFound, FileError.incomplete]
        for (i, error) in passing.enumerated() { let n = await tries(error, task: "b\(i)"); XCTAssertEqual(n, 2, "\(error)") }
    }

    /// Unknown plate: we only read again if the printer finally says which one.
    func testUnknownPlateWaitsForANumber() async {
        let calls = Counter(), start = Date()
        let images = PlateImages(directory: folder, history: history) { _, r in
            _ = await calls.next()
            guard r.plate == 2 else { throw FileError.unknownPlate }
            return PlateFile(image: Samples.png, name: nil)
        }
        for t in [0.0, 10, 400, 800] { await see(images, report(), at: start.addingTimeInterval(t)) }
        var n = await calls.count
        XCTAssertEqual(n, 1)
        for t in [900.0, 1300] { await see(images, report(plate: 2), at: start.addingTimeInterval(t)) }
        n = await calls.count
        XCTAssertEqual(n, 2)
        XCTAssertNotNil(images.data(for: history.records[0].id))
    }

    func testReadsAHistoryWrittenBefore() throws {
        let old = #"[{"id":"0E4C1E0C-0C5B-4B0B-9C0E-3B8E3D8C1A11","printer":"a","name":"x","result":"finished","materials":[],"firstSeen":0,"lastSeen":0,"lastPercent":3,"wasPaused":false}]"#
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(old.utf8).write(to: folder.appendingPathComponent("historique.json"))
        XCTAssertEqual(JobHistory(directory: folder).records.count, 1)
        XCTAssertNil(JobHistory(directory: folder).records[0].usage)
    }
}
