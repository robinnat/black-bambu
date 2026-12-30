import CryptoKit
import Foundation
import IOKit

// The licence of the app sold on the website. An app built from this repository has neither an address nor a public key for it:
// `LicenseService` is nil, so it asks for no key and sends no request.
// The words "activer", "cle", "appareil", "licence" are those of the website and of the signed licences: they cannot change.

/// Where the app has its key accepted, and the public key that recognizes the licences. Both are in its own settings, never elsewhere.
public struct LicenseService: Equatable, Sendable {
    public let address: URL
    let publicKey: Data

    /// Nil when the address or the key is missing: no licence exists in this version.
    /// - Parameter allowsThisMac: for the trials only, a server of this Mac without "https".
    public init?(info: [String: Any], allowsThisMac: Bool = false) {
        guard let address = (info["LicenseURL"] as? String).flatMap(URL.init(string:)), let host = address.host(), !host.isEmpty,
              address.scheme == "https" || allowsThisMac && address.scheme == "http" && ["localhost", "127.0.0.1"].contains(host),
              let key = (info["LicensePublicKey"] as? String).flatMap({ Data(base64Encoded: $0) }), key.count == 32 else { return nil }
        (self.address, publicKey) = (address, key)
    }

    /// The page where a key is bought. The website speaks French and English.
    func shop(language: String) -> URL { URL(string: language.hasPrefix("fr") ? "/fr/acheter" : "/buy", relativeTo: address)?.absoluteURL ?? address }
}

/// The key a person receives after buying: "BB-0123-4567-89AB-CDEF-T65Q".
public struct LicenseKey: Equatable, Sendable {
    /// Crockford's: neither I, nor L, nor O, nor U.
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    /// 16 characters drawn at random, then 4 that reveal a typing mistake.
    let characters: String

    /// Nil: there is a typing mistake. Small letters, spaces, dashes, "O" for 0, "I" or "L" for 1 are all read.
    public init?(_ text: String) {
        var read = text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if read.count == 22, read.hasPrefix("BB") { read.removeFirst(2) }
        read = String(read.map { $0 == "O" ? "0" : $0 == "I" || $0 == "L" ? "1" : $0 })
        guard read.count == 20, read.allSatisfy(Self.alphabet.contains), Self.check(read.prefix(16)) == read.suffix(4) else { return nil }
        characters = read
    }

    /// The first 20 bits of a SHA-256, 5 per character.
    private static func check(_ drawn: Substring) -> String {
        let bits = SHA256.hash(data: Data("black-bambu-cle:v1:\(drawn)".utf8)).prefix(3).reduce(0) { $0 << 8 | Int($1) }
        return String([19, 14, 9, 4].map { alphabet[bits >> $0 & 31] })
    }

    /// What a signed licence says of the key: enough to recognize it, not to read it.
    var fingerprint: String { hex("black-bambu-licence-cle:v1:\(characters)") }
    /// What the website knows of this Mac. It never receives the identifier itself, and two keys on the same Mac give two unrelated fingerprints.
    func device(_ machine: String) -> String { hex("black-bambu-appareil:v1:\(characters):\(machine.uppercased())") }

    private func hex(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined() }
}

/// The identifier macOS gives to this Mac. It never leaves it: see `LicenseKey.device`.
public enum ThisMac {
    public static func identifier() -> String? {
        let expert = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard expert != 0 else { return nil }
        defer { IOObjectRelease(expert) }
        let read = IORegistryEntryCreateCFProperty(expert, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
        return read.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// What the website signs, once: this key, on this Mac. The app checks it alone, without a network, when it receives it and at each launch.
enum SignedLicense {
    private struct Content: Decodable { let v: Int, cle: String, appareil: String }

    static func isValid(_ text: String, key: LicenseKey, machine: String, publicKey: Data) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let signature = data(parts[1]), let content = data(parts[0]),
              let signer = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
              signer.isValidSignature(signature, for: Data("black-bambu-licence:v1.\(parts[0])".utf8)),
              let read = try? JSONDecoder().decode(Content.self, from: content) else { return false }
        return read.v == 1 && read.cle == key.fingerprint && read.appareil == key.device(machine)
    }

    /// Base64 for addresses, without "=".
    private static func data(_ text: Substring) -> Data? {
        guard text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        let usual = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: usual + String(repeating: "=", count: (4 - usual.count % 4) % 4))
    }
}
