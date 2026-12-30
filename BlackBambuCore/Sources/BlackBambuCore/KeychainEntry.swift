import Foundation
import Security

/// One entry of the Mac's keychain. Its service and its account are frozen names: see `SavedNames`.
struct KeychainEntry {
    enum Failure: Error, Equatable { case keychain(OSStatus) }
    let service: String, account: String

    var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] }

    func save(_ data: Data) throws {
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData] = data
            // The name shown by Keychain Access, the same in every language. Nothing searches by this name: an older entry keeps its own.
            item[kSecAttrLabel] = "Black Bambu"
            item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }

    /// Nil: there is no such entry. Throws if the keychain does not answer (locked, access refused).
    func load() throws -> Data? {
        var q = query
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else { throw Failure.keychain(status) }
        return data
    }

    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
    }
}
