import Foundation

/// The access code, in the Mac's keychain and nowhere else.
public enum AccessCodeStore {
    private static func entry(_ serial: String) -> KeychainEntry { KeychainEntry(service: AppIdentity.keychainService, account: serial) }
    static func query(_ serial: String) -> [CFString: Any] { entry(serial).query }

    public static func save(_ code: String, serial: String) throws { try entry(serial).save(Data(code.utf8)) }

    public static func read(serial: String) -> String? { try? load(serial: serial) }

    /// Nil: no code kept for this printer. Throws if the keychain does not answer (locked, access refused).
    public static func load(serial: String) throws -> String? { try entry(serial).load().flatMap { String(data: $0, encoding: .utf8) } }

    public static func delete(serial: String) { try? entry(serial).delete() }
}
