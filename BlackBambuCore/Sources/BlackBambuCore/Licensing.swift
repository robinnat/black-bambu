import Foundation
import Observation

/// The key and the signed licence, always together. The names of the fields are written in the keychain: they are frozen.
struct StoredLicense: Codable, Equatable {
    var key: String, license: String
    private enum CodingKeys: String, CodingKey { case key = "cle", license = "licence" }
}

/// Where the licence is kept: the keychain, never a file.
protocol LicenseStore {
    /// Nil: nothing kept, or nothing that can be read as a licence. Throws if the keychain does not answer.
    func load() throws -> StoredLicense?
    func save(_ license: StoredLicense) throws
    func delete() throws
}

struct KeychainLicenseStore: LicenseStore {
    static let entry = KeychainEntry(service: AppIdentity.licenseService, account: SavedNames.licenseAccount)
    func load() throws -> StoredLicense? { try Self.entry.load().flatMap { try? JSONDecoder().decode(StoredLicense.self, from: $0) } }
    func save(_ license: StoredLicense) throws { try Self.entry.save(JSONEncoder().encode(license)) }
    func delete() throws { try Self.entry.delete() }
}

/// The licence of this Mac, in the app sold on the website. Once accepted, it is checked without a network and never asked for again.
@MainActor
@Observable
public final class Licensing {
    public enum State: Equatable, Sendable {
        case missing, active
        /// The keychain does not answer. The licence may well be there: nothing is erased, and no key is asked for.
        case unreadable
    }

    public private(set) var state = State.missing
    /// A request is on its way.
    public private(set) var isAsking = false
    /// What went wrong the last time, until the person changes something.
    public private(set) var problem: LicenseProblem?
    /// The key has just been accepted, and the person has not read it yet.
    public private(set) var isWelcoming = false
    public private(set) var places: LicensePlaces?
    /// The licence appeared or went away.
    @ObservationIgnored public var onChange: () -> Void = {}

    /// The page where a key is bought, and the name of the website.
    public func shop(language: String) -> URL { service.shop(language: language) }
    public var website: String { service.address.host() ?? "" }
    private let service: LicenseService
    @ObservationIgnored private let store: any LicenseStore
    @ObservationIgnored private let machine: () -> String?
    @ObservationIgnored private let send: (URLRequest) async throws -> LicenseAnswer

    /// Nil without an address or without a public key: this version asks for no licence, reads nothing in the keychain and sends nothing.
    /// - Parameter allowsThisMac: for the trials only, see `LicenseService`.
    public convenience init?(info: [String: Any], allowsThisMac: Bool = false) {
        self.init(info: info, allowsThisMac: allowsThisMac, store: KeychainLicenseStore(), machine: ThisMac.identifier) { try await LicenseRequest.send($0) }
    }

    init?(info: [String: Any], allowsThisMac: Bool = false, store: @autoclosure () -> any LicenseStore, machine: @escaping () -> String?,
          send: @escaping (URLRequest) async throws -> LicenseAnswer) {
        guard let service = LicenseService(info: info, allowsThisMac: allowsThisMac) else { return nil }
        (self.service, self.store, self.machine, self.send) = (service, store(), machine, send)
        state = read()
    }

    private func read() -> State {
        do {
            guard let kept = try store.load(), let key = LicenseKey(kept.key) else { return .missing }
            guard let machine = machine() else { return .unreadable }
            return SignedLicense.isValid(kept.license, key: key, machine: machine, publicKey: service.publicKey) ? .active : .missing
        } catch { return .unreadable }
    }

    /// Asks the keychain once more.
    public func readAgain() { change(to: read()) }

    private func change(to new: State) {
        guard new != state else { return }
        state = new
        onChange()
    }

    /// A key with a typing mistake is not sent.
    public func activate(_ text: String) async {
        guard !isAsking, state == .missing else { return }
        guard let key = LicenseKey(text) else { return problem = .typo }
        guard let machine = machine() else { return change(to: .unreadable) }
        switch await ask(.activate, key, machine) {
        case .license(let license, let places):
            guard SignedLicense.isValid(license, key: key, machine: machine, publicKey: service.publicKey) else { return problem = .outage }
            // Not kept, the place is not lost: asking again for the same Mac gives the same licence.
            do { try store.save(StoredLicense(key: key.characters, license: license)) } catch { return problem = .keychain }
            (self.places, isWelcoming) = (places, true)
            change(to: .active)
        case .withdrawn: problem = .outage
        case .problem(let problem): self.problem = problem
        }
    }

    /// The website first, the keychain after: as long as the website has not freed the place, the licence stays.
    public func withdraw() async {
        guard !isAsking, state == .active else { return }
        guard let kept = try? store.load(), let key = LicenseKey(kept.key), let machine = machine() else { return problem = .keychain }
        switch await ask(.withdraw, key, machine) {
        case .withdrawn:
            do { try store.delete() } catch { return problem = .keychain }
            welcomed()
            change(to: .missing)
        case .license: problem = .outage
        case .problem(let problem): self.problem = problem
        }
    }

    private func ask(_ action: LicenseRequest.Action, _ key: LicenseKey, _ machine: String) async -> LicenseAnswer {
        (isAsking, problem) = (true, nil)
        defer { isAsking = false }
        do { return try await send(LicenseRequest.make(action, key: key, machine: machine, to: service.address)) } catch { return LicenseAnswer(error) }
    }

    /// The person corrects the key, or leaves the page.
    public func forgetProblem() { problem = nil }
    /// The person has read that the app is activated.
    public func welcomed() { (isWelcoming, places) = (false, nil) }
}
