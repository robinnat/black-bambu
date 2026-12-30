import AppKit

/// "Check for updates?", asked only once. Sparkle's own question speaks of a menu the app does not have.
@MainActor
enum UpdateQuestion {
    static func alert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(localized: "Chercher les mises à jour ?")
        alert.informativeText = String(localized: "Une fois par jour, Black Bambu peut demander à son site s'il existe une nouvelle version. Elle n'envoie que son nom et son numéro de version, rien de ton imprimante ni de tes impressions. Tu peux changer d'avis dans les réglages.")
        alert.addButton(withTitle: String(localized: "Chercher"))
        alert.addButton(withTitle: String(localized: "Non merci")).keyEquivalent = "\u{1b}"
        return alert
    }

    /// Waits for the answer. To call from a timer: called from the main queue, the question would stop following the printer.
    static func ask() -> Bool {
        NSApp.activate()
        return alert().runModal() == .alertFirstButtonReturn
    }
}
