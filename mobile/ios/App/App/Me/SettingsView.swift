import CoreLocation
import SwiftUI
import UserNotifications

/// Réglages : où j'en suis, d'un coup d'œil. Il n'y a pas de route d'écriture : une ligne ouvre la page du site au bon endroit, et l'écran se relit
/// au retour. Les autorisations de l'iPhone disent leur état réel ; elles se changent dans Réglages d'iOS.
struct SettingsView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @State private var place = ""
    @State private var notices = ""

    var body: some View {
        MePage(screen: .settings, title: "Réglages", parts: [.settings]) {
            phone
            MeData(part: .settings, value: model.reglages, guest: "Connecte-toi pour régler ton profil, tes messages et ta confidentialité.", model: model) { account($0) }
            if router.signedIn != false { leaving }
        }
        .task(id: phase) { if phase == .active { await readPhone() } } // au retour de Réglages d'iOS aussi
    }

    private var phone: some View {
        MeGroup(title: "Cet iPhone", note: "Se change dans Réglages d’iOS.") {
            system("Position", place, icon: "location", UIApplication.openSettingsURLString)
            system("Notifications", notices, icon: "bell", UIApplication.openNotificationSettingsURLString)
        }
    }
    private func system(_ title: String, _ value: String, icon: String, _ url: String) -> some View {
        Button { if let url = URL(string: url) { UIApplication.shared.open(url) } } label: { NavRow(title: title, icon: icon, value: value) }
            .buttonStyle(PressStyle()).accessibilityHint("Ouvre Réglages d’iOS")
    }
    private func readPhone() async {
        let manager = CLLocationManager()
        place = switch manager.authorizationStatus {
        case .notDetermined: "Pas demandée"
        case .denied, .restricted: "Refusée"
        default: manager.accuracyAuthorization == .fullAccuracy ? "Exacte" : "Approximative"
        }
        notices = switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: "Pas demandées"
        case .denied: "Refusées"
        default: "Autorisées"
        }
    }

    private static func said(_ on: Bool) -> String { on ? "Activé" : "Désactivé" }
    private func row(_ title: String, _ value: String?, _ anchor: String, detail: String? = nil) -> some View { MeLink(title: title, detail: detail, value: value, to: .site("/fr/profil/parametres/#" + anchor)) }

    @ViewBuilder private func account(_ r: Reglages) -> some View {
        MeGroup(title: "Profil") {
            row("Pseudo", r.handle ?? "À choisir", "identite")
            row("Nom public", r.publicName.flatMap { $0.isEmpty ? nil : $0 } ?? "Aucun", "identite")
        }
        MeGroup(title: "Confidentialité") {
            row("Profil public", Self.said(r.profilePublic), "public")
            row("Apparaître au classement", Self.said(r.rankingOptIn), "classement")
            row("Cacher mes passages à mes amis", Self.said(r.friendsHideVisits), "amis")
            if !r.blocked.isEmpty { row("Membres bloqués", "\(r.blocked.count)", "bloques") }
        }
        MeGroup(title: "Messages et suggestions") {
            row("Rappels et alertes", nil, "prefs", detail: "Week-end, pause café, bons, café à deux pas")
            row("Récap du mois par e-mail", Self.said(r.emailRecap), "recap")
            row("Question après une visite", Self.said(r.visitQuestions), "questions")
            row("Comme d’hab ?", Self.said(r.device.dhab), "comme-dhab")
            row("Mes petites manies", Self.said(r.device.manies), "manies")
            row("À deux pas", Self.said(r.device.pres), "a-deux-pas")
        }
    }

    /// Toujours là pour un membre, même quand le site tarde : partir ne doit pas dépendre d'une lecture.
    private var leaving: some View {
        MeGroup(title: "Compte") {
            Button { router.exportData() } label: { NavRow(title: "Exporter mes données", icon: "square.and.arrow.down", detail: "Un fichier avec tes visites, avis, favoris et woffees") }.buttonStyle(PressStyle())
            MeLink(title: "Se déconnecter", icon: "rectangle.portrait.and.arrow.right", to: .site(Self.data))
            MeLink(title: "Supprimer mon compte", icon: "trash", detail: "Efface ton passeport, tes visites, tes photos et tes woffees.", to: .site(Self.data))
        }
    }
    private static let data = "/fr/profil/parametres/#donnees"
}

/// Aide et infos : sans compte, et sans rien lire du membre.
struct HelpView: View {
    @State private var licences = false
    private static let version = ["CFBundleShortVersionString", "CFBundleVersion"].compactMap { Bundle.main.object(forInfoDictionaryKey: $0) as? String }

    var body: some View {
        MePage(screen: .help, title: "Aide et infos") {
            MeGroup(title: "Aide") {
                MeLink(title: "Notre méthode", icon: "checkmark.seal", detail: "Comment on choisit et vérifie les cafés", to: .site("/fr/methode/"))
                MeLink(title: "Proposer un café ou une correction", icon: "lightbulb", to: .site("/fr/contribuer/"))
                Link(destination: URL(string: "mailto:contact@wheres.coffee")!) { NavRow(title: "Nous écrire", icon: "envelope", detail: "contact@wheres.coffee") }.buttonStyle(PressStyle())
            }
            MeGroup(title: "Infos légales") {
                MeLink(title: "Confidentialité", icon: "hand.raised", to: .site("/fr/confidentialite/"))
                MeLink(title: "Conditions", icon: "doc.text", to: .site("/fr/conditions/"))
                MeLink(title: "Mentions légales", icon: "building.columns", to: .site("/fr/mentions-legales/"))
                Button { licences = true } label: { NavRow(title: "Licences", icon: "chevron.left.forwardslash.chevron.right") }.buttonStyle(PressStyle())
            }
            Text("Where’s Coffee? \(Self.version.first ?? "") (\(Self.version.last ?? ""))").font(.footnote).foregroundStyle(T.muted).frame(maxWidth: .infinity).textSelection(.enabled)
        }
        .sheet(isPresented: $licences) { MapLicences(files: ["Licences", "MapLibre-LICENSE"]) }
    }
}
