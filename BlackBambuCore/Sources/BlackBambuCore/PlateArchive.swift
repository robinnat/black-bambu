import Compression
import Foundation

/// Reads two small files in a 3mf (a zip archive) without downloading all of it: first the table, at the end, then
/// only the wanted bytes. Everything that comes from the archive is checked and bounded.
struct PlateArchive {
    typealias Reader = (_ offset: Int, _ count: Int) throws -> Data

    struct Entry: Equatable {
        var name: String
        var method: Int
        var crc: UInt32
        var packedSize: Int
        var size: Int
        var offset: Int
    }

    /// An empty archive: only its end record.
    static let minSize = 22
    static let tailSize = 64 * 1024
    static let maxTable = 2 * 1024 * 1024
    static let maxImage = 4 * 1024 * 1024
    static let maxSettings = 1024 * 1024

    let entries: [Entry]
    private let size: Int
    private let read: Reader

    init(size: Int, read: @escaping Reader) throws {
        guard size >= Self.minSize else { throw FileError.incomplete }
        (self.size, self.read) = (size, read)
        let start = max(0, size - Self.tailSize)
        let tail = Bytes(try read(start, size - start))
        guard tail.count == size - start, let end = Self.endRecord(tail) else { throw FileError.incomplete }

        var count = tail.u16(end + 10), length = tail.u32(end + 12), offset = tail.u32(end + 16)
        if count == 0xFFFF || length == 0xFFFF_FFFF || offset == 0xFFFF_FFFF {
            // Large archive (zip64): the real position is in a second record, just before.
            let locator = end - 20
            // The 64-bit numbers come from the file: we compare them by subtraction, an addition could overflow.
            guard locator >= 0, tail.u32(locator) == 0x0706_4B50, let record = tail.u64(locator + 8), record >= start,
                  record - start <= tail.count - 56, tail.u32(record - start) == 0x0606_4B50,
                  let bigCount = tail.u64(record - start + 32), let bigLength = tail.u64(record - start + 40), let bigOffset = tail.u64(record - start + 48)
            else { throw FileError.damaged }
            (count, length, offset) = (bigCount, bigLength, bigOffset)
        }
        guard length <= Self.maxTable else { throw FileError.tooBig }
        guard length > 0, offset <= size - length else { throw FileError.damaged }
        let table = offset >= start ? Bytes(tail.slice(offset - start, length)) : Bytes(try read(offset, length))
        guard table.count == length else { throw FileError.damaged }
        entries = try Self.parse(table, count: count, size: size)
    }

    /// An archive that is entirely in memory.
    init(_ data: Data) throws { try self.init(size: data.count) { data.subdata(in: $0..<($0 + $1)) } }

    /// The beginning of an archive, with what was already found in it.
    fileprivate init(start data: Data, entries: [Entry]) {
        (self.size, self.entries) = (data.count, entries)
        read = { data.subdata(in: $0..<($0 + $1)) }
    }

    subscript(name: String) -> Entry? { entries.first { $0.name == name } }

    func contents(of entry: Entry, max: Int) throws -> Data {
        guard entry.size <= max, entry.packedSize <= max else { throw FileError.tooBig }
        guard entry.size > 0, entry.packedSize > 0 else { throw FileError.damaged }
        // The local header has its own length. We take a bit more, to read everything in one go.
        let wanted = min(30 + entry.name.utf8.count + 512 + entry.packedSize, size - entry.offset)
        var bytes = Bytes(try read(entry.offset, wanted))
        guard bytes.count >= 30, bytes.u32(0) == 0x0403_4B50 else { throw FileError.damaged }
        let body = 30 + bytes.u16(26) + bytes.u16(28)
        if body + entry.packedSize > bytes.count {
            guard entry.offset + body + entry.packedSize <= size else { throw FileError.damaged }
            bytes = Bytes(try read(entry.offset, body + entry.packedSize))
            guard bytes.count == body + entry.packedSize else { throw FileError.damaged }
        }
        let packed = bytes.slice(body, entry.packedSize)
        let data: Data
        switch entry.method {
        case 0: data = packed
        case 8: data = try Self.inflate(packed, size: entry.size)
        default: throw FileError.damaged
        }
        guard data.count == entry.size, Self.crc32(data) == entry.crc else { throw FileError.damaged }
        return data
    }

    /// The most we read of a program to find its first layer, and what we keep of it once decompressed.
    static let maxStart = 192 * 1024, maxStartText = 2 * 1024 * 1024

    /// The first bytes of a file, even if it is large or not entirely there yet. Without a checksum: that would mean reading it to the end.
    func start(of entry: Entry) throws -> Data {
        let wanted = min(30 + entry.name.utf8.count + 512 + min(entry.packedSize, Self.maxStart), size - entry.offset)
        let bytes = Bytes(try read(entry.offset, wanted))
        guard bytes.count >= 30, bytes.u32(0) == 0x0403_4B50 else { throw FileError.damaged }
        let body = 30 + bytes.u16(26) + bytes.u16(28), packed = bytes.slice(body, min(entry.packedSize, max(0, bytes.count - body)))
        switch entry.method {
        case 0: return packed
        case 8: return try Self.inflateStart(packed)
        default: throw FileError.damaged
        }
    }

    // MARK: Reading the zip

    /// The end record is followed by a comment of any length: we look for it going back.
    private static func endRecord(_ tail: Bytes) -> Int? {
        var i = tail.count - 22
        while i >= 0 {
            if tail.u32(i) == 0x0605_4B50, i + 22 + tail.u16(i + 20) <= tail.count { return i }
            i -= 1
        }
        return nil
    }

    private static func parse(_ table: Bytes, count: Int, size: Int) throws -> [Entry] {
        var entries: [Entry] = [], at = 0
        while at + 46 <= table.count, table.u32(at) == 0x0201_4B50, entries.count < count {
            let nameLength = table.u16(at + 28), extraLength = table.u16(at + 30), next = at + 46 + nameLength + extraLength + table.u16(at + 32)
            guard next <= table.count else { throw FileError.damaged }
            var entry = Entry(
                name: String(decoding: table.slice(at + 46, nameLength), as: UTF8.self), method: table.u16(at + 10), crc: UInt32(table.u32(at + 16)),
                packedSize: table.u32(at + 20), size: table.u32(at + 24), offset: table.u32(at + 42))
            readBigValues(table, at: at + 46 + nameLength, length: extraLength, into: &entry)
            guard entry.offset < size else { throw FileError.damaged }
            // Encrypted: unreadable, but that does not prevent reading the others.
            if table.u16(at + 8) & 1 == 0 { entries.append(entry) }
            at = next
        }
        guard !entries.isEmpty else { throw FileError.damaged }
        return entries
    }

    /// The values too large for 32 bits are stored separately, in this order, and only those that overflow.
    fileprivate static func readBigValues(_ table: Bytes, at start: Int, length: Int, into entry: inout Entry) {
        var at = start
        while at + 4 <= start + length {
            let id = table.u16(at), end = min(at + 4 + table.u16(at + 2), start + length)
            if id == 1 {
                var value = at + 4
                func next(_ current: Int) -> Int {
                    guard current == 0xFFFF_FFFF, value + 8 <= end, let big = table.u64(value) else { return current }
                    value += 8
                    return big
                }
                entry.size = next(entry.size)
                entry.packedSize = next(entry.packedSize)
                entry.offset = next(entry.offset)
            }
            at = end
        }
    }

    private static func inflate(_ packed: Data, size: Int) throws -> Data {
        // One byte more than expected: if the contents are longer than announced, they are refused.
        var out = Data(count: size + 1)
        let written = out.withUnsafeMutableBytes { target in
            packed.withUnsafeBytes { source in
                compression_decode_buffer(target.bindMemory(to: UInt8.self).baseAddress!, size + 1,
                                          source.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else { throw FileError.damaged }
        return out.prefix(size)
    }

    /// What can be decompressed from contents that were cut.
    private static func inflateStart(_ packed: Data) throws -> Data {
        var out = Data(), part = [UInt8](repeating: 0, count: 64 * 1024)
        let state = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { state.deallocate() }
        guard compression_stream_init(state, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else { throw FileError.damaged }
        defer { compression_stream_destroy(state) }
        try packed.withUnsafeBytes { source in
            guard let start = source.bindMemory(to: UInt8.self).baseAddress else { return }
            (state.pointee.src_ptr, state.pointee.src_size) = (start, packed.count)
            while out.count < maxStartText {
                let (status, count) = part.withUnsafeMutableBufferPointer { target in
                    (state.pointee.dst_ptr, state.pointee.dst_size) = (target.baseAddress!, target.count)
                    return (compression_stream_process(state, 0), target.count - state.pointee.dst_size)
                }
                guard status != COMPRESSION_STATUS_ERROR else { throw FileError.damaged }
                out += part[..<count]
                if status == COMPRESSION_STATUS_END || count == 0 { break }
            }
        }
        return out
    }

    private static let crcTable: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { crcTable[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
    }
}

/// Follows an archive that arrives in order, without its table: each file is announced by its header, just before it.
struct PlateScan {
    private(set) var data = Data()
    /// The files that arrived in full.
    private(set) var entries: [PlateArchive.Entry] = []
    /// Where the file being received ends, as soon as its header is read.
    private(set) var reach = 0
    /// The next header cannot be read (size announced further on, or table reached): only the table, at the end, will tell the rest.
    private(set) var isLost = false
    private var current: PlateArchive.Entry?

    var archive: PlateArchive { PlateArchive(start: data, entries: entries) }

    /// True if at least one more file is complete.
    mutating func add(_ part: Data) -> Bool {
        data.append(part)
        let before = entries.count
        while !isLost {
            if current == nil, !readHeader() { break }
            guard let entry = current, data.count >= reach else { break }
            entries.append(entry)
            current = nil
        }
        return entries.count > before
    }

    /// The first bytes of a file, even if it is still arriving. Nil if it has not started, or is unreadable.
    /// - Parameter name: its name, or the end of its name.
    func start(of name: String) -> (data: Data, isWhole: Bool)? {
        if let current, current.name.hasSuffix(name) { return (try? archive.start(of: current)).map { ($0, false) } }
        return entries.first { $0.name.hasSuffix(name) }.flatMap { try? archive.start(of: $0) }.map { ($0, true) }
    }

    private mutating func readHeader() -> Bool {
        let at = reach
        guard data.count >= at + 30 else { return false }
        let fixed = Bytes(data.subdata(in: at..<(at + 30))), nameLength = fixed.u16(26), extraLength = fixed.u16(28), body = at + 30 + nameLength + extraLength
        guard fixed.u32(0) == 0x0403_4B50 else { isLost = true; return false }
        guard data.count >= body else { return false }
        let names = Bytes(data.subdata(in: (at + 30)..<body))
        var entry = PlateArchive.Entry(
            name: String(decoding: names.slice(0, nameLength), as: UTF8.self), method: fixed.u16(8), crc: UInt32(fixed.u32(14)),
            packedSize: fixed.u32(18), size: fixed.u32(22), offset: at)
        PlateArchive.readBigValues(names, at: nameLength, length: extraLength, into: &entry)
        // Encrypted, or size written only after the contents.
        guard fixed.u16(6) & 9 == 0, entry.packedSize < 1 << 40 else { isLost = true; return false }
        (current, reach) = (entry, body + entry.packedSize)
        return true
    }
}

/// Little-endian numbers. Out of bounds: zero, which the checks then refuse.
fileprivate struct Bytes {
    private let data: [UInt8]
    init(_ data: Data) { self.data = [UInt8](data) }
    var count: Int { data.count }

    private func value(_ at: Int, _ size: Int) -> UInt64 {
        guard at >= 0, at <= data.count - size else { return 0 }
        return (0..<size).reduce(0) { $0 | UInt64(data[at + $1]) << (8 * UInt64($1)) }
    }

    func u16(_ at: Int) -> Int { Int(value(at, 2)) }
    func u32(_ at: Int) -> Int { Int(value(at, 4)) }
    func u64(_ at: Int) -> Int? { Int(exactly: value(at, 8)) }
    func slice(_ at: Int, _ count: Int) -> Data { at >= 0 && count >= 0 && at <= data.count - count ? Data(data[at..<(at + count)]) : Data() }
}
