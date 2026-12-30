import CryptoKit
import Foundation

/// "pushall", the only request the app sends by itself, never leaves twice in less than 5 minutes,
/// even after a cut or a restart of the app.
public struct PushAllGate {
    public static let minimumInterval: TimeInterval = 5 * 60
    private let defaults: UserDefaults
    private let key: String

    public init(serial: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = SavedNames.lastRequest(serial)
    }

    public var lastSent: Date? { defaults.object(forKey: key) as? Date }

    /// How long to wait before being allowed to send. 0: right now.
    public func wait(now: Date = Date()) -> TimeInterval {
        guard let last = lastSent else { return 0 }
        let elapsed = now.timeIntervalSince(last)
        // A date in the future comes from a changed clock: we wait one full interval, no more.
        if elapsed < 0 { return Self.minimumInterval }
        return max(0, Self.minimumInterval - elapsed)
    }

    /// To call just before sending: better count a lost request than send two.
    public func markSent(now: Date = Date()) { defaults.set(now, forKey: key) }
}

/// The serial number is never used as the name of a key or a file.
func fingerprint(_ s: String) -> String {
    SHA256.hash(data: Data(s.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
}

/// The last full state, kept a few minutes so that a restart does not force another "pushall".
struct ReportCache {
    let url: URL?

    init(serial: String, directory: URL?) {
        url = directory?.appendingPathComponent(SavedNames.state(serial))
    }

    func load(now: Date = Date()) -> ReportState? {
        guard let url, let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(ReportState.self, from: data),
              let last = state.lastMessage, now.timeIntervalSince(last) >= 0
        else { return nil }
        return now.timeIntervalSince(last) < PushAllGate.minimumInterval ? state : state.memory
    }

    func save(_ state: ReportState) {
        guard let url, let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    func delete() { if let url { try? FileManager.default.removeItem(at: url) } }
}
