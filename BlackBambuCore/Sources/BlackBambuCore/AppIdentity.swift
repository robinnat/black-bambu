import Foundation

/// Everything the app keeps on this Mac hangs on its identifier: its sandbox folder, its settings, its keychain entries and its permissions.
/// It is read from the running app and written nowhere in the code, so a copy built by someone else never opens the data of the app sold on the website.
public enum AppIdentity {
    public static let identifier = Bundle.main.bundleIdentifier ?? "black-bambu.no-identifier"
    public static let keychainService = keychainService(for: identifier)
    static let licenseService = identifier + SavedNames.license

    static func keychainService(for identifier: String) -> String { identifier + SavedNames.accessCode }
}
