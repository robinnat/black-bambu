import Foundation
import Observation

/// Where the app looks for its new versions, and the key that recognizes them. Both are in its own settings, never elsewhere.
public struct UpdateFeed: Equatable, Sendable {
    public let address: URL
    public let key: Data

    /// Nil when the address or the key is missing: the updates do not exist in this version.
    public init?(info: [String: Any]) {
        // Without "https", only this Mac: it is the server of the trials.
        guard let address = (info["SUFeedURL"] as? String).flatMap(URL.init(string:)), let host = address.host(), address.scheme == "https" || host == "127.0.0.1",
              let key = (info["SUPublicEDKey"] as? String).flatMap({ Data(base64Encoded: $0) }), key.count == 32 else { return nil }
        (self.address, self.key) = (address, key)
    }
}

/// What really checks and installs: Sparkle, in the app given to other Macs.
@MainActor
public protocol UpdateEngine: AnyObject {
    /// The answer of the person, kept from one launch to the next. Nil: they did not answer, and nothing leaves.
    var isAutomatic: Bool? { get set }
    /// The version found and not installed yet.
    var onFound: ((String?) -> Void)? { get set }
    /// Asked by the person: the result is shown, even when there is nothing new.
    func check()
}

/// What the app shows of the updates. Nothing goes to the website before a yes, or a click on "Check for updates".
@MainActor
@Observable
public final class Updates {
    /// One request per day at most.
    public var isAutomatic: Bool { didSet { engine.isAutomatic = isAutomatic } }
    public private(set) var found: String?
    @ObservationIgnored private let engine: any UpdateEngine

    /// Nil without an address or without a key: the engine is not even created.
    public init?(info: [String: Any], engine make: () -> (any UpdateEngine)?) {
        guard UpdateFeed(info: info) != nil, let engine = make() else { return nil }
        self.engine = engine
        isAutomatic = engine.isAutomatic ?? false
        engine.onFound = { [weak self] in self?.found = $0 }
    }

    /// The question is asked once, to someone who has already linked their printer: never at the very first launch.
    public func shouldAsk(isSetUp: Bool) -> Bool { isSetUp && engine.isAutomatic == nil }

    public func check() { engine.check() }
}
