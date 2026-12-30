import BambuLAN
import Foundation

/// Every name the app writes on this Mac. They are frozen: the app already sold wrote its files, its settings and its keychain entries under them,
/// and another name would make a person lose their printer, their access code, their spools or their history. That is why many are in French.
/// The names of the fields in the files, and the raw values of the enumerations written there, are frozen for the same reason.
/// `SavedDataTests` reads data written by version 1.0.1 again.
public enum SavedNames {
    /// In the Application Support folder of the app's sandbox. The first name of the app.
    public static let folder = "Bobine"
    static let history = "historique.json", spools = "bobines.json", images = "images", lock = "ouverte.verrou"
    /// The last state of a printer. Its serial number is not in the name.
    static func state(_ serial: String) -> String { "etat-\(fingerprint(serial)).json" }
    /// What replaces "json" in the copies: a file the app cannot read, and those from before each new format.
    static let unreadable = "illisible.json", beforeTheCount = "avant-2.1.json", beforePlaces = "avant-2.2.json", beforeNotes = "avant-0.5.2.json"

    /// The keychain service is the identifier of the app followed by this. The account is the serial number.
    static let accessCode = ".code-acces"
    /// The same, for the licence of the app sold on the website: the key and the signed licence, in one entry.
    static let license = ".licence", licenseAccount = "licence"

    // The settings.
    public static let printers = "imprimantes", selected = "choisie", kiloPrice = "prixAuKilo", certificates = "certificats", notifications = "notifications"
    /// The alerts that macOS may still be showing, to be withdrawn by a newer version.
    public static let pauseAlert = "pause", shortageAlert = "manque"
    /// The time of the last "pushall" of a printer.
    static func lastRequest(_ serial: String) -> String { "pushall." + fingerprint(serial) }
}

/// An added printer. The access code is not here: it is in the keychain.
public struct SavedPrinter: Codable, Identifiable, Equatable, Sendable {
    public var serial: String
    public var host: String
    public var name: String
    public var model: PrinterModel
    public var id: String { serial }

    public init(serial: String, host: String, name: String, model: PrinterModel) { (self.serial, self.host, self.name, self.model) = (serial, host, name, model) }
}

/// The settings of the app. The switches of macOS and of Sparkle keep their own.
public struct SavedSettings {
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }

    /// Empty if nothing was saved, or if it cannot be read.
    public var printers: [SavedPrinter] {
        guard let data = defaults.data(forKey: SavedNames.printers), let saved = try? JSONDecoder().decode([SavedPrinter].self, from: data) else { return [] }
        // A model the previous version did not know kept its code as a name: it is read again with today's table.
        return saved.map {
            var p = $0
            p.model = .detect(announced: p.model.name, serial: p.serial)
            if let old = $0.model.name, p.name == old, let new = p.model.name { p.name = new }
            return p
        }
    }

    /// The serial number of the printer to show. Nil: never chosen.
    public var selected: String? { defaults.string(forKey: SavedNames.selected) }

    public func save(_ printers: [SavedPrinter], selected: String?) {
        defaults.set(try? JSONEncoder().encode(printers), forKey: SavedNames.printers)
        defaults.set(selected, forKey: SavedNames.selected)
    }

    /// For a spool without a price. Nil: nothing typed.
    public var kiloPrice: Double? {
        get { defaults.object(forKey: SavedNames.kiloPrice) as? Double }
        nonmutating set { defaults.set(newValue, forKey: SavedNames.kiloPrice) }
    }

    /// The certificates the person accepted.
    public var pins: UserDefaultsPinStore { UserDefaultsPinStore(defaults: defaults, key: SavedNames.certificates) }
}
