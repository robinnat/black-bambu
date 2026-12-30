import Foundation
import Security

/// The access code, in the Mac's keychain and nowhere else.
public enum AccessCodeStore {
    public enum Failure: Error, Equatable { case keychain(OSStatus) }
    private static var service: String { AppIdentity.keychainService }

    static func query(_ serial: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: serial]
    }

    public static func save(_ code: String, serial: String) throws {
        let data = Data(code.utf8)
        var status = SecItemUpdate(query(serial) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(serial)
            item[kSecValueData] = data
            // The name shown by Keychain Access, the same in every language. Nothing searches by this name: an older entry keeps its own.
            item[kSecAttrLabel] = "Black Bambu"
            item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }

    public static func read(serial: String) -> String? { try? load(serial: serial) }

    /// Nil: no code kept for this printer. Throws if the keychain does not answer (locked, access refused).
    public static func load(serial: String) throws -> String? {
        var q = query(serial)
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else { throw Failure.keychain(status) }
        return String(data: data, encoding: .utf8)
    }

    public static func delete(serial: String) { SecItemDelete(query(serial) as CFDictionary) }
}
