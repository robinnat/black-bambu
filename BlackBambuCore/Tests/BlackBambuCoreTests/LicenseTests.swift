import CryptoKit
import Network
import XCTest
@testable import BlackBambuCore

/// The example the website tests too. Its public key is the one of the trials: no app that is sold accepts it.
enum Example {
    static let publicKey = "vlUntkrnXzYiGooN4XQ0etYSFKOliWReP9dqCnNziW0="
    static let shown = "BB-0123-4567-89AB-CDEF-T65Q", characters = "0123456789ABCDEFT65Q"
    static let machine = "00000000-1111-2222-3333-444444444444"
    static let device = "bd9fddd1e5dbbfd45cbbf16c9f082b31325150ecf2a1863cad25f748428574fd"
    static let content = "eyJ2IjoxLCJjbGUiOiIzMzMxMjY2NWIwNTgxNGYzYTBmNDU3Nzg3NDZkOTdhNjc4N2I5NmZkODM1NTkwMjgwZmUxN2QzZDA2ZDZkYzg5IiwiYXBwYXJlaWwiOiJiZDlmZGRkMWU1ZGJiZmQ0NWNiYmYx"
        + "NmM5ZjA4MmIzMTMyNTE1MGVjZjJhMTg2M2NhZDI1Zjc0ODQyODU3NGZkIiwibGUiOiIyMDI2LTEyLTMxIn0"
    static let signature = "0-Lmw_qq4wmEH4sBwBvObDJ12eWOSDNIFWi9HNwYyjwB49haf8HBKr3AAs8EkiEdtSaCcFlbPCBTaHlOijQgBQ"
    static var license: String { content + "." + signature }
    static let settings: [String: Any] = ["LicenseURL": "https://example.com/api/licence", "LicensePublicKey": publicKey]
}

final class LicenseTests: XCTestCase {
    private func isValid(_ license: String, key: String = Example.shown, machine: String = Example.machine, publicKey: String = Example.publicKey) throws -> Bool {
        SignedLicense.isValid(license, key: try XCTUnwrap(LicenseKey(key)), machine: machine, publicKey: try XCTUnwrap(Data(base64Encoded: publicKey)))
    }

    // MARK: The key

    func testTheKeyIsReadHoweverItIsTyped() {
        for text in [Example.shown, Example.characters, "bb-0123-4567-89ab-cdef-t65q", "  BB 0123 4567 89AB CDEF T65Q\n", "BB0123456789ABCDEFT65Q", "BB-O123-4567-89AB-CDEF-T65Q",
                     "BB-0I23-4567-89AB-CDEF-T65Q", "bb-ol23-4567-89ab-cdef-t65q", "« BB–0123–4567–89AB–CDEF–T65Q »", "\u{FEFF}BB-0123-4567-89AB-CDEF-T65Q\u{200B}"] {
            XCTAssertEqual(LicenseKey(text)?.characters, Example.characters, text)
        }
    }

    func testATypingMistakeIsSeen() {
        for text in ["", " ", "BB", "BB-0123-4567-89AB-CDEF", "BB-0123-4567-89AB-CDEF-T65", "BB-0123-4567-89AB-CDEF-T65QQ", "BB-0123-4567-89AB-CDEF-T65R", "BB-1023-4567-89AB-CDEF-T65Q",
                     "BB-U123-4567-89AB-CDEF-T65Q", "BC-0123-4567-89AB-CDEF-T65Q", "BB-BB-0123-4567-89AB-CDEF-T65Q", Example.shown + Example.shown] {
            XCTAssertNil(LicenseKey(text), text)
        }
        // One wrong character, or two neighbours the wrong way round, never goes unnoticed in this key.
        let right = Array(Example.characters)
        for i in right.indices {
            for other in "0123456789ABCDEFGHJKMNPQRSTVWXYZ" where other != right[i] {
                var wrong = right
                wrong[i] = other
                XCTAssertNil(LicenseKey(String(wrong)), String(wrong))
            }
            if i > 0 {
                var wrong = right
                wrong.swapAt(i, i - 1)
                XCTAssertNil(LicenseKey(String(wrong)), String(wrong))
            }
        }
    }

    // MARK: This Mac

    func testTheFingerprintOfThisMac() throws {
        let key = try XCTUnwrap(LicenseKey(Example.shown))
        XCTAssertEqual(key.device(Example.machine), Example.device)
        XCTAssertEqual(key.device("abcdef00-1111-2222-3333-444444444444"), key.device("ABCDEF00-1111-2222-3333-444444444444"))
        let other = try XCTUnwrap(LicenseKey("0000000000000000" + check("0000000000000000")))
        XCTAssertNotEqual(other.device(Example.machine), Example.device, "two purchases for the same Mac cannot be linked")
    }

    /// Not written anywhere: a failure of this test must not show it.
    func testMacOSGivesAnIdentifier() {
        XCTAssertTrue(ThisMac.identifier().flatMap(UUID.init(uuidString:)) != nil)
        XCTAssertTrue(ThisMac.identifier() == ThisMac.identifier())
    }

    private func check(_ drawn: String) -> String {
        let bits = Array(SHA256.hash(data: Data("black-bambu-cle:v1:\(drawn)".utf8))).prefix(3).map { byte in String(repeating: "0", count: byte.leadingZeroBitCount) + (byte == 0 ? "" : String(byte, radix: 2)) }.joined()
        return String((0..<4).map { i in Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")[Int(bits.dropFirst(i * 5).prefix(5), radix: 2)!] })
    }

    // MARK: The signed licence

    func testTheExampleIsValid() throws { XCTAssertTrue(try isValid(Example.license)) }

    func testAnotherMacOrAnotherKeyIsRefused() throws {
        XCTAssertFalse(try isValid(Example.license, machine: "00000000-1111-2222-3333-444444444445"))
        XCTAssertFalse(try isValid(Example.license, key: "0000000000000000" + check("0000000000000000")))
    }

    func testAWrongSignatureIsRefused() throws {
        XCTAssertFalse(try isValid(Example.license, publicKey: "ErdIh++8LtJCKhVbNYGHRX6W/VDzdDN6p27hjC+LMuY="), "the key of the app sold on the website")
        for license in [Example.content + "." + "A" + Example.signature.dropFirst(), "f" + Example.license.dropFirst(), Example.content, Example.content + ".", "." + Example.signature, "", ".", Example.license + ".",
                        Example.license + "=", Example.license + "\n", Example.signature + "." + Example.content] {
            XCTAssertFalse(try isValid(license), license)
        }
    }

    /// Signed by the right key, and still not a licence for this key on this Mac.
    func testWhatIsSignedIsReadToo() throws {
        let signer = Curve25519.Signing.PrivateKey(), publicKey = signer.publicKey.rawRepresentation.base64EncodedString()
        let key = try XCTUnwrap(LicenseKey(Example.shown)).fingerprint
        func signed(_ content: String, prefix: String = "black-bambu-licence:v1.") throws -> String {
            func text(_ data: Data) -> String { data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
            let first = text(Data(content.utf8))
            return first + "." + text(try signer.signature(for: Data((prefix + first).utf8)))
        }
        func content(v: Int = 1, key: String, device: String = Example.device) -> String { #"{"v":\#(v),"cle":"\#(key)","appareil":"\#(device)","le":"2027-01-02"}"# }
        XCTAssertTrue(try isValid(signed(content(key: key)), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed(content(v: 2, key: key)), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed(content(key: String(key.reversed()))), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed(content(key: key, device: String(Example.device.reversed()))), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed("{}"), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed("not json"), publicKey: publicKey))
        XCTAssertFalse(try isValid(signed(content(key: key), prefix: ""), publicKey: publicKey))
    }

    // MARK: The answers

    private func answer(_ status: Int, _ body: String, retryAfter: String? = nil) -> LicenseAnswer { LicenseAnswer(status: status, body: Data(body.utf8), retryAfter: retryAfter) }

    func testEveryAnswerOfTheContract() {
        XCTAssertEqual(answer(200, #"{"v":1,"licence":"a.b","places":{"prises":1,"total":2}}"#), .license("a.b", LicensePlaces(taken: 1, total: 2)))
        XCTAssertEqual(answer(200, #"{"v":1,"licence":"a.b"}"#), .license("a.b", nil))
        XCTAssertEqual(answer(200, #"{"v":1,"retire":true}"#), .withdrawn)
        let problems: [(Int, String, LicenseProblem)] = [
            (400, "format", .format), (405, "format", .format), (404, "inconnue", .unknown), (403, "remboursee", .refunded), (409, "complet", .full), (409, "trop", .tooManyMacs),
            (429, "patience", .tooManyTries(minutes: nil)), (503, "panne", .outage),
        ]
        for (status, word, problem) in problems { XCTAssertEqual(answer(status, #"{"v":1,"erreur":"\#(word)"}"#), .problem(problem), word) }
    }

    func testTheWaitIsInMinutes() {
        for (header, minutes) in [("1", 1), ("60", 1), ("61", 2), ("600", 10), ("0", nil), ("-5", nil), ("90000", nil), ("Thu, 31 Dec 2026 12:00:00 GMT", nil), ("", nil)] as [(String, Int?)] {
            XCTAssertEqual(answer(429, #"{"v":1,"erreur":"patience"}"#, retryAfter: header), .problem(.tooManyTries(minutes: minutes)), header)
        }
    }

    /// A page of the host, a word nobody knows, or a word with the wrong code.
    func testAnythingElseIsAnOutage() {
        for (status, body) in [(200, ""), (200, "{}"), (200, "<html></html>"), (200, #"{"v":2,"retire":true}"#), (200, #"{"v":1}"#), (200, #"{"v":1,"retire":false}"#), (200, #"{"v":1,"licence":3}"#), (200, #"{"licence":"a.b"}"#),
                               (200, #"{"v":1,"licence":"a.b","erreur":"panne"}"#), (201, #"{"v":1,"licence":"a.b"}"#), (302, ""), (400, "Bad Request"), (403, "<html>Forbidden</html>"), (403, #"{"v":1,"erreur":"inconnue"}"#),
                               (404, "Not Found"), (409, #"{"v":1,"erreur":"autre"}"#), (429, "slow down"), (500, #"{"v":1,"erreur":"panne"}"#), (502, ""), (503, "")] {
            XCTAssertEqual(answer(status, body), .problem(.outage), "\(status) \(body)")
        }
    }

    func testWithoutAnAnswer() {
        XCTAssertEqual(LicenseAnswer(URLError(.notConnectedToInternet)), .problem(.offline))
        for code in [URLError.timedOut, .cannotFindHost, .cannotConnectToHost, .secureConnectionFailed, .serverCertificateUntrusted, .appTransportSecurityRequiresSecureConnection] {
            XCTAssertEqual(LicenseAnswer(URLError(code)), .problem(.outage))
        }
        XCTAssertEqual(LicenseAnswer(CancellationError()), .problem(.outage))
    }

    // MARK: The settings

    func testNoLicenceWithoutAnAddressAndAKey() {
        let address = "https://example.com/api/licence", key = Example.publicKey
        for (url, publicKey) in [(nil, nil), ("", ""), (address, nil), (address, ""), (nil, key), ("", key), ("$(LICENSE_URL)", "$(LICENSE_PUBLIC_KEY)"), (address, "not a key"),
                                 (address, Data(repeating: 7, count: 31).base64EncodedString()), ("https:", key), ("ftp://example.com/", key)] as [(String?, String?)] {
            for allowsThisMac in [false, true] {
                XCTAssertNil(LicenseService(info: ["LicenseURL": url as Any, "LicensePublicKey": publicKey as Any].compactMapValues { $0 as? String }, allowsThisMac: allowsThisMac), "\(url ?? "-") \(publicKey ?? "-")")
            }
        }
    }

    func testThePageToBuyFrom() throws {
        let service = try XCTUnwrap(LicenseService(info: Example.settings))
        for (language, page) in [("fr", "fr/acheter"), ("fr-CA", "fr/acheter"), ("en", "buy"), ("de", "buy"), ("ja", "buy"), ("zh-Hans", "buy"), ("", "buy")] {
            XCTAssertEqual(service.shop(language: language).absoluteString, "https://example.com/" + page)
        }
    }

    func testTheAppThatIsSoldRefusesAnythingButHttps() {
        for (address, isTrial) in [("http://example.com/api/licence", false), ("http://localhost:8791/api/licence", true), ("http://127.0.0.1:8791/api/licence", true), ("http://localhost.example.com/", false), ("http://192.168.1.5/", false)] {
            let info = ["LicenseURL": address, "LicensePublicKey": Example.publicKey]
            XCTAssertNil(LicenseService(info: info), address)
            XCTAssertEqual(LicenseService(info: info, allowsThisMac: true) != nil, isTrial, address)
        }
    }
}

/// The real request, against a small server of this Mac.
final class LicenseRequestTests: XCTestCase {
    /// Answers every connection with the same bytes, and keeps what it received.
    private final class Server: @unchecked Sendable {
        private let listener: NWListener, queue = DispatchQueue(label: "license-server"), answer: Data?
        private var received: [String] = [], open: [NWConnection] = []
        private(set) var address = URL(string: "http://127.0.0.1/")!
        var requests: [String] { queue.sync { received } }

        /// - Parameter answer: nil, and the server stays silent.
        init(_ answer: String?) async throws {
            self.answer = answer.map { Data($0.utf8) }
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [unowned self] in open.append($0); $0.start(queue: queue); receive($0, Data()) }
            await withCheckedContinuation { ready in
                listener.stateUpdateHandler = { if case .ready = $0 { ready.resume() } }
                listener.start(queue: queue)
            }
            address = URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/api/licence")!
        }

        private func receive(_ connection: NWConnection, _ before: Data) {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isOver, _ in
                guard let self, let data else { return }
                let text = String(decoding: before + data, as: UTF8.self), parts = text.components(separatedBy: "\r\n\r\n")
                let length = text.components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix("content-length:") }.flatMap { Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) } ?? 0
                guard parts.count > 1, parts[1].utf8.count >= length else { return isOver ? () : receive(connection, before + data) }
                received.append(text)
                if let answer { connection.send(content: answer, completion: .contentProcessed { _ in connection.cancel() }) }
            }
        }

        func stop() { queue.sync { open.forEach { $0.cancel() } }; listener.cancel() }
    }

    private func http(_ status: String, _ body: String, _ headers: String = "") -> String { "HTTP/1.1 \(status)\r\n\(headers)Content-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)" }

    private func request(_ action: LicenseRequest.Action, to address: URL) throws -> URLRequest {
        try LicenseRequest.make(action, key: XCTUnwrap(LicenseKey(Example.shown)), machine: Example.machine, to: address)
    }

    /// Everything that leaves this Mac, header by header.
    func testWhatIsSent() async throws {
        for (action, word) in [(LicenseRequest.Action.activate, "activer"), (.withdraw, "retirer")] {
            let server = try await Server(http("200 OK", #"{"v":1,"retire":true}"#))
            defer { server.stop() }
            let answer = try await LicenseRequest.send(request(action, to: server.address))
            XCTAssertEqual(answer, .withdrawn)
            XCTAssertEqual(server.requests.count, 1)
            let parts = try XCTUnwrap(server.requests.first).components(separatedBy: "\r\n\r\n")
            var lines = parts[0].components(separatedBy: "\r\n")
            XCTAssertEqual(lines.removeFirst(), "POST /api/licence HTTP/1.1")
            let headers = Dictionary(uniqueKeysWithValues: lines.map { line in (String(line.prefix { $0 != ":" }).lowercased(), String(line.drop { $0 != ":" }.dropFirst(2))) })
            XCTAssertEqual(Set(headers.keys).subtracting(["host", "content-type", "content-length", "accept", "accept-encoding", "accept-language", "user-agent", "cache-control", "pragma", "connection"]), [], "nothing else leaves")
            XCTAssertEqual([headers["content-type"], headers["user-agent"], headers["accept-language"], headers["cookie"]], ["application/json", "Black Bambu", "en", nil])
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as? [String: Any])
            XCTAssertEqual(body as NSDictionary, ["v": 1, "action": word, "cle": Example.characters, "appareil": Example.device, "systeme": "mac"])
            XCTAssertLessThan(parts[1].utf8.count, 1024)
            XCTAssertFalse(server.requests[0].contains(Example.machine), "the identifier of the Mac stays on the Mac")
        }
    }

    func testARedirectionIsNotFollowed() async throws {
        let elsewhere = try await Server(http("200 OK", #"{"v":1,"retire":true}"#))
        for status in ["301 Moved Permanently", "307 Temporary Redirect", "308 Permanent Redirect"] {
            let server = try await Server(http(status, "", "Location: \(elsewhere.address)\r\n"))
            let answer = try await LicenseRequest.send(request(.withdraw, to: server.address))
            XCTAssertEqual(answer, .problem(.outage))
            XCTAssertEqual(server.requests.count, 1)
            server.stop()
        }
        XCTAssertEqual(elsewhere.requests, [])
        elsewhere.stop()
    }

    func testTheWaitComesFromTheHeader() async throws {
        let server = try await Server(http("429 Too Many Requests", #"{"v":1,"erreur":"patience"}"#, "Retry-After: 540\r\n"))
        defer { server.stop() }
        let answer = try await LicenseRequest.send(request(.activate, to: server.address))
        XCTAssertEqual(answer, .problem(.tooManyTries(minutes: 9)))
    }

    func testALongAnswerIsNotRead() async throws {
        let server = try await Server(http("200 OK", #"{"v":1,"retire":true,"plus":""# + String(repeating: "x", count: 20_000) + #""}"#))
        defer { server.stop() }
        let answer = try await LicenseRequest.send(request(.withdraw, to: server.address))
        XCTAssertEqual(answer, .problem(.outage))
    }

    func testASilentWebsiteIsNotWaitedForLong() async throws {
        XCTAssertEqual(LicenseRequest.patience, 15)
        XCTAssertEqual(try request(.activate, to: XCTUnwrap(URL(string: "https://example.com/"))).timeoutInterval, 15)
        let server = try await Server(nil), start = Date()
        defer { server.stop() }
        do {
            let answer = try await LicenseRequest.send(request(.activate, to: server.address), patience: 1)
            XCTFail("\(answer)")
        } catch { XCTAssertEqual(LicenseAnswer(error), .problem(.outage)) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testNobodyAnswers() async throws {
        let server = try await Server(nil), address = server.address
        server.stop()
        try await Task.sleep(for: .milliseconds(100))
        do {
            let answer = try await LicenseRequest.send(request(.activate, to: address))
            XCTFail("\(answer)")
        } catch { XCTAssertEqual(LicenseAnswer(error), .problem(.outage)) }
    }
}

/// What the app keeps and shows, with a keychain and a website made up for the test.
@MainActor
final class LicensingTests: XCTestCase {
    private final class Store: LicenseStore {
        struct Refusal: Error {}
        var kept: StoredLicense?, isLocked = false, isFull = false
        private(set) var reads = 0, erasures = 0
        init(_ kept: StoredLicense? = nil) { self.kept = kept }
        func load() throws -> StoredLicense? { reads += 1; if isLocked { throw Refusal() }; return kept }
        func save(_ license: StoredLicense) throws { if isLocked || isFull { throw Refusal() }; kept = license }
        func delete() throws { erasures += 1; if isLocked || isFull { throw Refusal() }; kept = nil }
    }

    private let good = StoredLicense(key: Example.characters, license: Example.license)
    private var sent: [String] = []

    private func make(_ store: Store, machine: String? = Example.machine, answer: @escaping () async throws -> LicenseAnswer = { XCTFail("a request left"); return .problem(.outage) }) throws -> Licensing {
        try XCTUnwrap(Licensing(info: Example.settings, store: store, machine: { machine }) { [self] request in
            sent.append(try JSONDecoder().decode([String: Mixed].self, from: XCTUnwrap(request.httpBody))["action"]?.text ?? "-")
            return try await answer()
        })
    }
    /// A word or a number.
    private struct Mixed: Decodable {
        let text: String
        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            text = try (try? value.decode(String.self)) ?? String(value.decode(Int.self))
        }
    }

    /// An app built from this repository: no licence, so nothing is read in the keychain, nothing is asked and nothing leaves.
    func testWithoutSettingsNothingExists() {
        for info: [String: Any] in [[:], ["LicenseURL": "", "LicensePublicKey": ""], ["LicenseURL": "https://example.com/api/licence", "LicensePublicKey": ""], ["LicenseURL": "", "LicensePublicKey": Example.publicKey]] {
            XCTAssertNil(Licensing(info: info, store: { XCTFail("the keychain was opened"); return Store() }(), machine: { XCTFail("the Mac was asked for its identifier"); return nil }) { _ in XCTFail("a request left"); return .withdrawn })
            XCTAssertNil(Licensing(info: info))
        }
    }

    func testAtLaunchTheLicenceIsCheckedWithoutANetwork() throws {
        XCTAssertEqual(try make(Store(good)).state, .active)
        XCTAssertEqual(try make(Store()).state, .missing)
        XCTAssertEqual(try make(Store(good), machine: "00000000-1111-2222-3333-444444444445").state, .missing, "the keychain came with a copy of another Mac")
        XCTAssertEqual(try make(Store(StoredLicense(key: Example.characters, license: "a.b"))).state, .missing)
        XCTAssertEqual(try make(Store(StoredLicense(key: "x", license: Example.license))).state, .missing)
        XCTAssertEqual(sent, [])
    }

    /// The keychain is locked: the licence may well be there. No key is asked for, and it works again as soon as it opens.
    func testALockedKeychainIsNotAMissingLicence() async throws {
        let store = Store(good)
        store.isLocked = true
        let licensing = try make(store)
        var changes = 0
        licensing.onChange = { changes += 1 }
        XCTAssertEqual(licensing.state, .unreadable)
        await licensing.activate(Example.shown)
        licensing.readAgain()
        XCTAssertEqual(licensing.state, .unreadable)
        XCTAssertEqual(changes, 0)
        store.isLocked = false
        licensing.readAgain()
        XCTAssertEqual(licensing.state, .active)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(store.erasures, 0)
        XCTAssertEqual(try make(Store(good), machine: nil).state, .unreadable)
    }

    func testActivating() async throws {
        let store = Store(), licensing = try make(store) { .license(Example.license, LicensePlaces(taken: 1, total: 2)) }
        var changes = 0
        licensing.onChange = { changes += 1 }
        await licensing.activate("bb-0123 4567 89ab cdef t65q")
        XCTAssertEqual(licensing.state, .active)
        XCTAssertEqual(store.kept, good)
        XCTAssertEqual(licensing.places, LicensePlaces(taken: 1, total: 2))
        XCTAssertTrue(licensing.isWelcoming)
        XCTAssertNil(licensing.problem)
        XCTAssertFalse(licensing.isAsking)
        licensing.welcomed()
        XCTAssertFalse(licensing.isWelcoming)
        // Active: nothing more is asked, now or at the next launch.
        await licensing.activate(Example.shown)
        XCTAssertEqual(try make(store).state, .active)
        XCTAssertEqual(sent, ["activer"])
        XCTAssertEqual(changes, 1)
    }

    func testATypingMistakeSendsNothing() async throws {
        let licensing = try make(Store())
        await licensing.activate("BB-0123-4567-89AB-CDEF-T65R")
        XCTAssertEqual(licensing.problem, .typo)
        XCTAssertEqual(sent, [])
        licensing.forgetProblem()
        XCTAssertNil(licensing.problem)
    }

    func testEveryRefusalIsShownAndKeepsNothing() async throws {
        for problem in [LicenseProblem.unknown, .refunded, .full, .tooManyMacs, .tooManyTries(minutes: 3), .format, .outage] {
            let store = Store(), licensing = try make(store) { .problem(problem) }
            await licensing.activate(Example.shown)
            XCTAssertEqual(licensing.problem, problem)
            XCTAssertEqual(licensing.state, .missing)
            XCTAssertFalse(licensing.isAsking || licensing.isWelcoming)
            XCTAssertNil(store.kept)
        }
        let offline = try make(Store()) { throw URLError(.notConnectedToInternet) }
        await offline.activate(Example.shown)
        XCTAssertEqual(offline.problem, .offline)
    }

    /// A licence for another Mac, a wrong signature, or the answer to the other question.
    func testAnAnswerThatIsNotALicenceForThisMacIsAnOutage() async throws {
        let answers: [LicenseAnswer] = [.license("a.b", nil), .license(Example.license + "A", nil), .withdrawn]
        for (machine, answer) in answers.map({ (Example.machine, $0) }) + [("00000000-1111-2222-3333-444444444445", .license(Example.license, nil))] {
            let store = Store(), licensing = try make(store, machine: machine) { answer }
            await licensing.activate(Example.shown)
            XCTAssertEqual(licensing.problem, .outage)
            XCTAssertEqual(licensing.state, .missing)
            XCTAssertNil(store.kept)
        }
    }

    func testTheKeychainRefusesTheLicence() async throws {
        let store = Store(), licensing = try make(store) { .license(Example.license, nil) }
        store.isFull = true
        await licensing.activate(Example.shown)
        XCTAssertEqual(licensing.problem, .keychain)
        XCTAssertEqual(licensing.state, .missing)
        store.isFull = false
        await licensing.activate(Example.shown)
        XCTAssertEqual(licensing.state, .active)
        XCTAssertNil(licensing.places)
    }

    func testWithdrawing() async throws {
        let store = Store(good), licensing = try make(store) { .withdrawn }
        var changes = 0
        licensing.onChange = { changes += 1 }
        await licensing.withdraw()
        XCTAssertEqual(licensing.state, .missing)
        XCTAssertNil(store.kept)
        XCTAssertEqual(sent, ["retirer"])
        XCTAssertEqual(changes, 1)
        await licensing.withdraw()
        XCTAssertEqual(sent, ["retirer"], "nothing left to withdraw")
    }

    /// Whatever the website says, a licence that could not be withdrawn stays, and the app goes on working.
    func testAFailedWithdrawalErasesNothing() async throws {
        let answers: [() throws -> LicenseAnswer] = [LicenseProblem.unknown, .refunded, .full, .tooManyMacs, .tooManyTries(minutes: nil), .format, .outage].map { problem in { .problem(problem) } }
            + [{ .license(Example.license, nil) }, { throw URLError(.notConnectedToInternet) }, { throw URLError(.timedOut) }]
        for answer in answers {
            let store = Store(good), licensing = try make(store, answer: answer)
            await licensing.withdraw()
            XCTAssertNotNil(licensing.problem)
            XCTAssertEqual(licensing.state, .active)
            XCTAssertEqual(store.kept, good)
            XCTAssertEqual(store.erasures, 0)
        }
        // The website freed the place, the keychain kept the licence: said, and the next click finishes it.
        let store = Store(good), licensing = try make(store) { .withdrawn }
        store.isFull = true
        await licensing.withdraw()
        XCTAssertEqual(licensing.problem, .keychain)
        XCTAssertEqual(licensing.state, .active)
        store.isFull = false
        await licensing.withdraw()
        XCTAssertEqual(licensing.state, .missing)
        XCTAssertNil(licensing.problem)
    }

    func testTwoClicksSendOneRequest() async throws {
        let licensing = try make(Store()) { try await Task.sleep(for: .milliseconds(200)); return .license(Example.license, nil) }
        async let first: Void = licensing.activate(Example.shown)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(licensing.isAsking)
        await licensing.activate(Example.shown)
        await first
        XCTAssertEqual(licensing.state, .active)
        XCTAssertEqual(sent, ["activer"])
    }
}
