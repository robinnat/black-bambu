import Foundation

/// Why a key was not accepted, or a licence not withdrawn. Each one has its sentence in the app, which says what to do.
public enum LicenseProblem: Equatable, Sendable {
    /// Seen by the app itself: nothing was sent.
    case typo
    case unknown, refunded
    /// Already on as many Macs as it allows: the website knows how many. On 12 different ones since it was bought.
    case full, tooManyMacs
    case tooManyTries(minutes: Int?)
    /// The website did not understand the request: this version of the app is probably too old.
    case format
    case outage, offline
    /// The keychain did not take the licence, or did not give it back.
    case keychain
}

/// How many Macs use the key.
public struct LicensePlaces: Equatable, Sendable {
    public let taken: Int, total: Int
    public init(taken: Int, total: Int) { (self.taken, self.total) = (taken, total) }
}

/// The only two requests about the licence. They leave on a click, and say nothing of the printer, of the Mac or of its owner.
enum LicenseRequest {
    enum Action: String { case activate = "activer", withdraw = "retirer" }
    /// In seconds, from the click to the whole answer.
    static let patience: TimeInterval = 15
    /// A real answer takes less than 1 KB.
    static let longestAnswer = 8 * 1024

    private struct Body: Encodable { let v = 1, action: String, cle: String, appareil: String, systeme = "mac" }

    static func make(_ action: Action, key: LicenseKey, machine: String, to address: URL) throws -> URLRequest {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: patience)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Body(action: action.rawValue, cle: key.characters, appareil: key.device(machine)))
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // macOS would write its own version and the language of the person here: the same for everyone teaches the website nothing.
        request.setValue("Black Bambu", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }

    /// Sends without a cookie, without a cache, and without following a redirection.
    /// - Parameter patience: shorter in the tests.
    static func send(_ request: URLRequest, patience: TimeInterval = patience) async throws -> LicenseAnswer {
        let settings = URLSessionConfiguration.ephemeral
        (settings.httpCookieStorage, settings.urlCache, settings.urlCredentialStorage) = (nil, nil, nil)
        (settings.timeoutIntervalForRequest, settings.timeoutIntervalForResource) = (patience, patience)
        let session = URLSession(configuration: settings, delegate: NoRedirection(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { return .problem(.outage) }
        var body = Data()
        for try await byte in bytes {
            body.append(byte)
            if body.count > longestAnswer { return .problem(.outage) }
        }
        return LicenseAnswer(status: response.statusCode, body: body, retryAfter: response.value(forHTTPHeaderField: "Retry-After"))
    }

    private final class NoRedirection: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
}

/// What the website answered. Anything that is not exactly in the list is an outage.
enum LicenseAnswer: Equatable {
    case license(String, LicensePlaces?), withdrawn, problem(LicenseProblem)

    private struct Body: Decodable {
        struct Places: Decodable { let prises: Int, total: Int }
        let v: Int, licence: String?, places: Places?, retire: Bool?, erreur: String?
    }

    init(status: Int, body: Data, retryAfter: String? = nil) {
        self = .problem(.outage)
        guard let read = try? JSONDecoder().decode(Body.self, from: body), read.v == 1 else { return }
        switch (status, read.erreur) {
        case (200, nil):
            if let license = read.licence { self = .license(license, read.places.map { LicensePlaces(taken: $0.prises, total: $0.total) }) } else if read.retire == true { self = .withdrawn }
        case (400, "format"), (405, "format"): self = .problem(.format)
        case (404, "inconnue"): self = .problem(.unknown)
        case (403, "remboursee"): self = .problem(.refunded)
        case (409, "complet"): self = .problem(.full)
        case (409, "trop"): self = .problem(.tooManyMacs)
        case (429, "patience"): self = .problem(.tooManyTries(minutes: retryAfter.flatMap { Int($0) }.flatMap { (1...3600).contains($0) ? ($0 + 59) / 60 : nil }))
        default: break
        }
    }

    /// No answer at all.
    init(_ error: any Error) {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost: self = .problem(.offline)
        default: self = .problem(.outage)
        }
    }
}
