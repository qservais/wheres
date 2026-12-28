import CoreLocation
import SwiftUI
import UserNotifications

/// Réglages : chaque interrupteur part au site dès qu'on le touche, le reste ouvre son écran (App/Account/). Les autorisations de l'iPhone disent leur
/// état réel ; elles se changent dans Réglages d'iOS.
struct SettingsView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @State private var place = ""
    @State private var notices = ""
    @State private var leavingNow = false
    @State private var goodbye = false

    var body: some View {
        MePage(screen: .settings, title: "Réglages", parts: [.settings]) {
            phone
            MeData(part: .settings, value: model.reglages, guest: "Connecte-toi pour régler ton profil, tes messages et ta confidentialité.", model: model) { account($0) }
            if router.signedIn != false { leaving }
        }
        .alert("Te déconnecter\u{00A0}?", isPresented: $goodbye) {
            Button("Me déconnecter") { leavingNow = true; Task { await router.signOut(); leavingNow = false } }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Ton passeport reste en sécurité. Tu le retrouves en te reconnectant.") }
        .task(id: phase) { if phase == .active { await readPhone() } } // au retour de Réglages d'iOS aussi
    }

    @ViewBuilder private var phone: some View {
        MeGroup(title: "Rappels de l’app") { MeLink(title: "Rappels et alertes", icon: "alarm", detail: "Week-end, pause café, bons, café tout près", to: .screen(.reminders)) }
        MeGroup(title: "Autorisations d’iOS", note: "Elles se changent dans les réglages de l’iPhone.") {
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
        notices = await Self.notices()
    }
    /// Ce qu'iOS autorise en ce moment : c'est lui qui le dit, pas les interrupteurs de l'app.
    static func notices() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: "Pas demandées"
        case .denied: "Refusées"
        default: "Autorisées"
        }
    }

    @ViewBuilder private func account(_ r: Reglages) -> some View {
        MeGroup(title: "Profil") {
            MeLink(title: "Pseudo", value: r.handle ?? "À choisir", to: .screen(.identity))
            MeLink(title: "Nom public", value: r.publicName.flatMap { $0.isEmpty ? nil : $0 } ?? "Aucun", to: .screen(.identity))
        }
        MeGroup(title: "Confidentialité") {
            rows([.profilePublic, .rankingOptIn, .friendsHideVisits], r)
            if !r.blocked.isEmpty { MeLink(title: "Membres bloqués", value: "\(r.blocked.count)", to: .screen(.blocked)) }
        }
        MeGroup(title: "E-mails et questions") {
            rows([.emailRecap, .visitQuestions], r)
            language(r)
        }
        MeGroup(title: "Suggestions") {
            rows([.dhab], r)
            if r.device.dhab { habits(r.device.dhabSince) }
            rows([.manies, .pres], r)
        }
    }
    private func rows(_ list: [Reglage], _ r: Reglages) -> some View { ForEach(list) { ReglageRow(setting: $0, settings: r, model: model) } }

    private static let languages = [("fr", "Français"), ("nl", "Nederlands"), ("en", "English"), ("es", "Español")]
    private func language(_ r: Reglages) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Menu {
                Picker("Langue préférée", selection: Binding(get: { r.lang }, set: { new in Haptic.choice(); Task { await model.change("lang", ["lang": new]) { $0.lang == new } } })) { ForEach(Self.languages, id: \.0) { Text($0.1).tag($0.0) } }
            } label: { NavRow(title: "Langue préférée", detail: "Le guide est publié en français.", value: Self.languages.first { $0.0 == r.lang }?.1 ?? r.lang, busy: model.busy.contains("lang")) }
                .disabled(model.busy.contains("lang"))
            if let problem = model.refused["lang"] { Problem(text: problem) }
        }
    }

    /// Les suggestions peuvent oublier les passages d'avant ; le passeport, lui, ne bouge pas.
    private func habits(_ since: String?) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(since.flatMap { Heure.date(String($0.prefix(10))) }.map { "Seuls tes passages après le \(Heure.day($0, now: Clock.now())) comptent pour tes suggestions." } ?? "Tes habitudes ont changé\u{00A0}? Les suggestions peuvent oublier tes passages d’avant. Ton passeport ne bouge pas.")
                .font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            Button(since == nil ? "Repartir de zéro" : "Annuler la remise à zéro") { Haptic.action(); Task { await model.change("since", ["since": since == nil ? "zero" : "tout"]) { ($0.device.dhabSince == nil) != (since == nil) } } }
                .buttonStyle(SmallAct()).disabled(model.busy.contains("since"))
            if let problem = model.refused["since"] { Problem(text: problem) }
        }
        .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }

    /// Toujours là pour un membre, même quand le site tarde : partir ne doit pas dépendre d'une lecture.
    private var leaving: some View {
        MeGroup(title: "Compte") {
            Button { router.exportData() } label: { NavRow(title: "Exporter mes données", icon: "square.and.arrow.down", detail: "Un fichier avec tes visites, avis, favoris et woffees") }.buttonStyle(PressStyle())
            Button { goodbye = true } label: { NavRow(title: "Se déconnecter", icon: "rectangle.portrait.and.arrow.right", busy: leavingNow) }.buttonStyle(PressStyle()).disabled(leavingNow)
            MeLink(title: "Supprimer mon compte", icon: "trash", detail: "Efface ton passeport, tes visites, tes photos et tes woffees.", to: .screen(.erase))
        }
    }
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
