import Foundation

enum FileError: Error, Equatable {
    /// The printer answered something unexpected. Only the number of the answer is kept.
    case refused(Int)
    case invalidName
    case notFound
    /// The end is missing, or even the beginning: the printer may still be writing it.
    case incomplete
    /// Complete archive, but damaged or written in a way the app does not read.
    case damaged
    case tooBig
    /// No way to know which plate is printing: the app does not guess.
    case unknownPlate
    case noImage
    case tooLong
}

/// A read-only FTPS session. The only commands that exist here: login, size and reading a passage.
final class FileSession {
    typealias Opener = (_ port: UInt16) throws -> any ByteStream

    private let open: Opener
    private let control: any ByteStream
    private var pending = Data()
    private let deadline: Date
    /// Bytes of the file received since the start of the session.
    private(set) var received = 0

    init(port: UInt16, user: String, password: String, deadline: Date, open: @escaping Opener) throws {
        self.open = open
        self.deadline = deadline
        control = try open(port)
        do {
            try control.secure()
            try expect(220)
            if try send("USER", user) == 331 { try expect(230, after: send("PASS", password)) }
            try expect(200, after: send("PBSZ", "0"))
            try expect(200, after: send("PROT", "P"))
            try expect(200, after: send("TYPE", "I"))
        } catch {
            control.close()
            throw error
        }
    }

    /// Nil: this file does not exist.
    func size(_ path: String) throws -> Int? {
        try check(path)
        try write("SIZE", path)
        let (code, text) = try reply()
        if code == 550 { return nil }
        guard code == 213, let size = Int(text.trimmingCharacters(in: .whitespaces)), size >= 0 else { throw FileError.refused(code) }
        return size
    }

    /// Can this server start reading elsewhere than at the beginning? The A1 mini says no (502).
    /// The question changes nothing: zero is the beginning.
    func canSkip() throws -> Bool {
        let code = try send("REST", "0")
        if code == 350 { return true }
        guard (500...504).contains(code) else { throw FileError.refused(code) }
        return false
    }

    /// A passage of the file. The reading is cut as soon as the wanted bytes are there.
    func read(_ path: String, from offset: Int, count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        var body = Data()
        try stream(path, from: offset, max: count) { body.append($0); return true }
        return body
    }

    /// The file in order, piece by piece, up to `max` bytes or until `take` says no.
    func stream(_ path: String, from offset: Int = 0, max: Int, take: (Data) throws -> Bool) throws {
        try check(path)
        // The data socket opens before the request, its TLS exchange comes after: the usual order for clients.
        let data = try open(passivePort())
        var count = 0, isEnough = false
        do {
            if offset > 0 { try expect(350, after: send("REST", String(offset))) }
            let code = try send("RETR", path)
            guard code == 150 || code == 125 else { throw code == 550 ? FileError.notFound : FileError.refused(code) }
            try data.secure()
            while !isEnough {
                try checkTime()
                let part = try data.read(max: min(16 * 1024, max - count))
                if part.isEmpty { break }
                count += part.count
                received += part.count
                isEnough = try !take(part) || count >= max
            }
        } catch {
            data.close()
            throw error
        }
        data.close()
        // 226 if everything went through, 426 or 451 if we cut before the end: normal once we have what we wanted.
        let end = try? reply().code
        guard isEnough || end == 226 || end == 250 else { throw FileError.refused(end ?? 0) }
    }

    func close() {
        try? write("QUIT")
        control.close()
    }

    // MARK: Protocol

    /// The address given by the server is ignored: we stay on the machine whose certificate is checked.
    private func passivePort() throws -> UInt16 {
        try write("PASV")
        let (code, text) = try reply()
        let numbers = text.drop { $0 != "(" }.dropFirst().prefix { $0 != ")" }.split(separator: ",").compactMap { UInt8($0) }
        guard code == 227, numbers.count == 6 else { throw FileError.refused(code) }
        return UInt16(numbers[4]) << 8 | UInt16(numbers[5])
    }

    /// A file name must never be able to add a command.
    private func check(_ path: String) throws {
        guard !path.isEmpty, path.utf8.count < 1024, !path.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { throw FileError.invalidName }
    }

    private func checkTime() throws { if Date() > deadline { throw FileError.tooLong } }

    private func write(_ command: String, _ argument: String? = nil) throws {
        try checkTime()
        try control.write(Data((command + (argument.map { " " + $0 } ?? "") + "\r\n").utf8))
    }

    private func send(_ command: String, _ argument: String) throws -> Int {
        try write(command, argument)
        return try reply().code
    }

    private func expect(_ wanted: Int, after code: Int? = nil) throws {
        let code = try code ?? reply().code
        guard code == wanted else { throw FileError.refused(code) }
    }

    /// An answer can span several lines: "220-..." then "220 ...".
    private func reply() throws -> (code: Int, text: String) {
        var opening: String?
        while true {
            let line = try nextLine()
            let start = String(line.prefix(3))
            guard let code = Int(start), start.count == 3 else {
                if opening != nil { continue }
                throw FileError.refused(0)
            }
            if line.dropFirst(3).first == "-", opening == nil { opening = start; continue }
            if let opening, start != opening || line.dropFirst(3).first == "-" { continue }
            return (code, String(line.dropFirst(4)))
        }
    }

    private func nextLine() throws -> String {
        while true {
            if let end = pending.firstIndex(of: 10) {
                let line = pending[pending.startIndex..<end]
                pending = Data(pending[pending.index(after: end)...])
                return String(decoding: line, as: UTF8.self).trimmingCharacters(in: .newlines)
            }
            try checkTime()
            guard pending.count < 16 * 1024 else { throw FileError.refused(0) }
            let part = try control.read(max: 1024)
            guard !part.isEmpty else { throw StreamError.unreachable }
            pending.append(part)
        }
    }
}
