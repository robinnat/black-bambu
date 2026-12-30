import BlackBambuCore
import SwiftUI

/// What the app sold on the website shows as long as it has no licence, in place of everything else. An app built from the repository never shows it.
struct LicenseScreen: View {
    enum Stage: Equatable { case key, unreadable, welcome(LicensePlaces?) }
    let stage: Stage
    var problem: LicenseProblem?
    /// A request is on its way.
    var isAsking = false
    let height: CGFloat
    /// The address people buy from, without the rest.
    var website = ""
    /// For captures: a field already filled, and the help already open.
    var example = ""
    var isHelpOpen = false
    var onActivate: (String) -> Void = { _ in }
    /// The key is being corrected.
    var onEdit: () -> Void = {}
    var onBuy: () -> Void = {}
    var onRetry: () -> Void = {}
    var onContinue: () -> Void = {}
    @State private var key = ""
    @State private var showsHelp = false
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(verbatim: "Black Bambu").style(.title).placed(y: 12, width: Theme.cardWidth, height: 24, alignment: .leading).accessibilityAddTraits(.isHeader)
            VStack(spacing: 8) {
                switch stage {
                case .key:
                    entry
                    links
                case .unreadable:
                    message("Licence illisible pour l'instant", "Le trousseau de ce Mac ne répond pas. Déverrouille-le, ou autorise Black Bambu à le lire. Rien n'est perdu.")
                    Button("Réessayer", action: onRetry).buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
                case .welcome(let places):
                    welcome(places)
                    Button("Continuer", action: onContinue).buttonStyle(GreenButtonStyle()).keyboardShortcut(.defaultAction)
                }
            }
            .placed(y: Theme.contentTop, width: Theme.cardWidth)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onAppear {
            key = example
            showsHelp = isHelpOpen
            isFocused = example.isEmpty
        }
        .onChange(of: problem) { if let problem { AccessibilityNotification.Announcement(problem.sentence).post() } }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Ta clé de licence").style(.value)
            Text("Colle la clé reçue après ton achat. Elle sert sur 3 Mac, et l'app marche ensuite sans Internet.")
                .style(.detail).foregroundStyle(Theme.detail).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            TextField("", text: $key, prompt: Text(verbatim: "BB-XXXX-XXXX-XXXX-XXXX-XXXX").foregroundStyle(Theme.disabled))
                .modifier(FieldStyle(isFocused: isFocused || !example.isEmpty, isWrong: problem != nil))
                .autocorrectionDisabled()
                .focused($isFocused)
                .accessibilityLabel(Text("Ta clé de licence"))
                .padding(.top, 12)
            Group {
                if let problem {
                    Text(verbatim: problem.sentence).foregroundStyle(Theme.red)
                } else {
                    Text("« Activer » envoie à notre site cette clé et une empreinte de ce Mac, rien sur ton imprimante.").foregroundStyle(Theme.detail)
                }
            }
            .style(.detail)
            .fixedSize(horizontal: false, vertical: true)
            // Three lines, so that the button does not move from one sentence to the next.
            .frame(minHeight: 51, alignment: .topLeading)
            .padding(.top, 8)
            Button(isAsking ? "Activation..." : "Activer") { onActivate(key) }
                .buttonStyle(GreenButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(isAsking || key.allSatisfy(\.isWhitespace))
                .padding(.top, 12)
        }
        .padding(.horizontal, 14)
        .padding(.top, 13)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
        .onChange(of: key) { if problem != nil { onEdit() } }
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBuy) { Line(title: String(localized: "Acheter"), detail: website) }.buttonStyle(LineButtonStyle())
            Divider()
            if showsHelp {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Retrouver ma clé").style(.body)
                    Text("Cherche l'e-mail reçu après ton achat : il contient ta clé, et le lien de ta page personnelle.")
                        .style(.detail).foregroundStyle(Theme.detail).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .accessibilityElement(children: .combine)
            } else {
                Button { showsHelp = true } label: { Line(title: String(localized: "Retrouver ma clé")) }.buttonStyle(LineButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
    }

    private func message(_ title: LocalizedStringKey, _ text: LocalizedStringKey, icon: Icon? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let icon { IconView(icon: icon, size: 16).foregroundStyle(Theme.green) }
                Text(title).style(.value)
            }
            Text(text).style(.detail).foregroundStyle(Theme.detail).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func welcome(_ places: LicensePlaces?) -> some View {
        message("Licence active sur ce Mac", "Black Bambu marche maintenant sans Internet. Pour changer de Mac, retire-la d'abord dans les réglages.", icon: .ok)
        if let places {
            ValueRow(label: String(localized: "Mac activés avec cette clé"), value: "\(places.taken) / \(places.total)")
                .padding(.horizontal, 14).padding(.vertical, 10).card()
        }
    }
}

/// The licence in the settings: it is there, or it is withdrawn to free its place.
struct LicensePage: View {
    var problem: LicenseProblem?
    var isAsking = false
    /// For captures.
    var isConfirming = false
    let height: CGFloat
    var onWithdraw: () -> Void = {}
    var onBack: () -> Void = {}
    @State private var confirms = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            PageHeader(title: String(localized: "Licence"), back: onBack)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 0) {
                    Line(title: String(localized: "Licence active sur ce Mac"), hasChevron: false)
                    IconView(icon: .ok, size: 16).foregroundStyle(Theme.green)
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .card()
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 8) {
                    Group {
                        if isAsking {
                            Line(title: String(localized: "Retrait en cours..."), color: Theme.secondary, hasChevron: false) { SyncIcon(size: 16) }.padding(.horizontal, 14).frame(height: 44)
                        } else if confirms || isConfirming {
                            RemovalChoice(title: "Retirer", onCancel: { confirms = false }, onRemove: { confirms = false; onWithdraw() })
                        } else {
                            Button { confirms = true } label: { Line(title: String(localized: "Retirer la licence de ce Mac"), color: Theme.red, hasChevron: false) }.buttonStyle(LineButtonStyle())
                        }
                    }
                    .card()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
                    Group {
                        if let problem, !isAsking {
                            Text("\(problem.sentence) La licence est toujours active ici.").foregroundStyle(Theme.red)
                        } else {
                            Text("Sa place se libère pour un autre Mac. Black Bambu ne suit plus ton imprimante ici, mais tes bobines et ton historique restent. Il faut Internet.").foregroundStyle(Theme.secondary)
                        }
                    }
                    .style(.smallRegular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                }
            }
            .placed(y: Theme.contentTop, width: Theme.cardWidth)
        }
        .frame(width: Theme.width, height: height, alignment: .topLeading)
        .onChange(of: problem) { if let problem { AccessibilityNotification.Announcement(problem.sentence).post() } }
    }
}

extension LicenseProblem {
    /// What happened, and what to do.
    var sentence: String {
        switch self {
        case .typo: String(localized: "Cette clé contient une faute de frappe. Copie-la en entier, puis colle-la ici.")
        case .unknown: String(localized: "Aucun achat ne correspond à cette clé. Si tu viens de payer, réessaie dans une minute.")
        case .refunded: String(localized: "Cet achat a été remboursé ou contesté : sa clé ne s'active plus. Il en faut une nouvelle.")
        case .full: String(localized: "Cette clé sert déjà sur 3 Mac. Retire-la de l'un d'eux, dans ses réglages ou sur ta page personnelle.")
        case .tooManyMacs: String(localized: "Cette clé a déjà servi sur 12 Mac différents. Écris-nous : l'adresse est dans ton e-mail d'achat.")
        case .tooManyTries(let minutes?): String(localized: "Trop d'essais. Réessaie dans \(minutes) min.")
        case .tooManyTries(nil): String(localized: "Trop d'essais. Réessaie dans quelques minutes.")
        case .format: String(localized: "Le site n'a pas compris la demande. Installe la dernière version de Black Bambu, puis réessaie.")
        case .outage: String(localized: "Le site ne répond pas. Vérifie ta connexion, ou réessaie dans quelques minutes.")
        case .offline: String(localized: "Ce Mac n'est pas connecté à Internet. Connecte-le, puis réessaie.")
        case .keychain: String(localized: "Le trousseau de ce Mac a refusé. Déverrouille-le, puis réessaie.")
        }
    }
}
