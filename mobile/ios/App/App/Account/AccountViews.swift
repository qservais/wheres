import SwiftUI

// Les écrans du compte, sous Réglages. Un réglage part seul, et sa vraie valeur revient si le site le refuse (MeModel.change).

/// Un réglage à deux états du site : son nom, ce qu'il change, son champ dans POST /api/me/settings/.
enum Reglage: String, CaseIterable, Identifiable {
    case profilePublic, rankingOptIn, friendsHideVisits, emailRecap, visitQuestions, dhab, manies, pres
    var id: String { rawValue }
    var value: KeyPath<Reglages, Bool> {
        switch self {
        case .profilePublic: \.profilePublic
        case .rankingOptIn: \.rankingOptIn
        case .friendsHideVisits: \.friendsHideVisits
        case .emailRecap: \.emailRecap
        case .visitQuestions: \.visitQuestions
        case .dhab: \.device.dhab
        case .manies: \.device.manies
        case .pres: \.device.pres
        }
    }
    var title: String {
        switch self {
        case .profilePublic: "Profil public"
        case .rankingOptIn: "Apparaître au classement"
        case .friendsHideVisits: "Cacher mes passages à mes amis"
        case .emailRecap: "Récap du mois par e-mail"
        case .visitQuestions: "Question après une visite"
        case .dhab: "Comme d’hab\u{00A0}?"
        case .manies: "Mes petites manies"
        case .pres: "À deux pas"
        }
    }
    var detail: String {
        switch self {
        case .profilePublic: "Ta page membre\u{00A0}: pseudo, cafés confirmés, stickers et avis visibles de tous. Tes notes et photos de visite restent pour toi."
        case .rankingOptIn: "On y voit ton pseudo, ton rang, ton nombre de cafés confirmés et tes woffees\u{00A0}; chez les habitués d’un café, tes visites confirmées là-bas. Même avec un profil privé."
        case .friendsHideVisits: "Ils ne voient plus les cafés où tu as un tampon, ni ta place au classement du mois entre amis. C’est réciproque. L’amitié reste."
        case .emailRecap: "Le 1er du mois\u{00A0}: tes cafés, tes stickers gagnés, ton prochain objectif. Un lien dans chaque mail l’arrête."
        case .visitQuestions: "De temps en temps, une question facultative sur le ticket aide à garder les fiches justes."
        case .dhab: "Une adresse d’après tes passages des trois derniers mois. Vue trois jours sans que tu y touches, elle se tait une semaine. Réglé sur cet appareil."
        case .manies: "Ton mois en cafés, d’après ton passeport. Visible de toi seulement. Réglé sur cet appareil."
        case .pres: "Une adresse à visiter ou un bon à utiliser à moins de 300 m, si le café est ouvert. Ta position reste sur ton appareil."
        }
    }
}

/// L'interrupteur d'un réglage. Pendant l'envoi, il montre ce qu'on vient de demander.
struct ReglageRow: View {
    let setting: Reglage
    let settings: Reglages
    @ObservedObject var model: MeModel
    @State private var asked: Bool?
    var body: some View {
        SwitchRow(title: setting.title, detail: setting.detail, on: asked ?? settings[keyPath: setting.value], enabled: asked == nil, problem: model.refused[setting.rawValue]) { on in
            Haptic.choice()
            asked = on
            Task {
                await model.change(setting.rawValue, [setting.rawValue: on ? "on" : "off"]) { $0[keyPath: setting.value] == on }
                asked = nil
            }
        }
        .wholeAboveDock() // l'interrupteur et sa phrase : entiers au-dessus de la barre, ou sous le premier écran
    }
}

/// Pseudo et nom public : deux champs, un bouton. Ce qu'on a tapé reste si le site refuse.
struct IdentityView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        if router.signedIn != false, let settings = model.reglages { IdentityForm(settings: settings, model: model) } else { MePage(screen: .identity, title: IdentityForm.title, parts: [.settings]) { MeData(part: .settings, value: nil as Reglages?, guest: "Connecte-toi pour choisir ton pseudo.", model: model) { _ in EmptyView() } } }
    }
}

private struct IdentityForm: View {
    let settings: Reglages
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @State private var handle: String
    @State private var name: String
    @FocusState private var typing: Line?
    @Environment(\.dynamicTypeSize) private var size
    private enum Line { case handle, name }
    private static let key = "identite"
    static let title = "Pseudo et nom"

    init(settings: Reglages, model: MeModel) {
        self.settings = settings; self.model = model
        _handle = State(initialValue: settings.handle ?? ""); _name = State(initialValue: settings.publicName ?? "")
    }
    private var typed: (handle: String, name: String) { (handle.trimmingCharacters(in: .whitespaces).lowercased(), name.trimmingCharacters(in: .whitespaces)) }
    /// Seuls les champs changés partent.
    private var fields: [String: String] {
        var f: [String: String] = [:]
        if typed.handle != settings.handle ?? "" { f["handle"] = typed.handle }
        if typed.name != settings.publicName ?? "" { f["publicName"] = typed.name }
        return f
    }

    var body: some View {
        MePage(screen: .identity, title: Self.title, parts: [.settings]) { MeData(part: .settings, value: settings, guest: "", model: model) { _ in lines } }
            .onChange(of: [handle, name]) { _ in model.rewrote(Self.key) }
            .actionFooter([DockAction(title: "Enregistrer", main: true, busy: model.busy.contains(Self.key), enabled: !fields.isEmpty, act: save)])
    }
    private var lines: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            signature
            VStack(alignment: .leading, spacing: T.s2) {
                Field(label: "Pseudo", focused: typing == .handle, wrong: wrong(.handle)) {
                    TextField("", text: $handle, prompt: Text("ex. lea-cafe").foregroundColor(T.muted))
                        .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                        .focused($typing, equals: .handle).submitLabel(.next).onSubmit { typing = .name }
                }
                problem(.handle)
                hint("3 à 24 caractères\u{00A0}: minuscules, chiffres, tirets. Il apparaît sur ta page membre et tes avis si ton profil est public, et au classement si tu y participes. Un pseudo peut suffire à te reconnaître.")
            }
            VStack(alignment: .leading, spacing: T.s2) {
                Field(label: "Nom public", focused: typing == .name, wrong: wrong(.name)) {
                    TextField("", text: $name, prompt: Text("Ta signature").foregroundColor(T.muted))
                        .textContentType(.nickname).focused($typing, equals: .name).submitLabel(.done)
                        .onChange(of: name) { if $0.count > 40 { name = String($0.prefix(40)) } }
                }
                problem(.name)
                hint("Affiché sur ton passeport. Le classement et tes avis utilisent ton pseudo.")
            }
            problem(nil)
        }
    }
    /// Ce qu'on tape, déjà imprimé : l'étiquette du passeport, et le pseudo dessous. Un aperçu, donc muet : VoiceOver lit les champs.
    @ViewBuilder private var signature: some View {
        let shown = typed.name.isEmpty ? typed.handle : typed.name
        if !shown.isEmpty, !size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: T.s2) {
                NameTag(shown, size: 28).rotationEffect(.degrees(-2), anchor: .leading)
                if !typed.name.isEmpty, !typed.handle.isEmpty { Text(typed.handle).font(.subheadline.bold()).foregroundStyle(T.muted).padding(.leading, T.s4) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
        }
    }
    /// Le champ que le site a refusé, quand sa phrase le dit.
    private func wrong(_ field: IdentityField) -> Bool { model.refused[Self.key].flatMap(IdentityField.init(refusal:)) == field }
    @ViewBuilder private func problem(_ field: IdentityField?) -> some View { if let said = model.refused[Self.key], IdentityField(refusal: said) == field { Problem(text: said) } }
    private func hint(_ text: String) -> some View { Text(text).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
    private func save() {
        typing = nil
        let wanted = typed
        Task {
            guard await model.change(Self.key, fields, done: { $0.handle ?? "" == wanted.handle && $0.publicName ?? "" == wanted.name }) else { return }
            Haptic.success()
            router.passport.outdated() // la page d'identité porte ce nom, bande de lecture comprise : elle se relit
            handle = wanted.handle; name = wanted.name
            router.say("C’est enregistré.")
        }
    }
}

struct BlockedView: View {
    @ObservedObject var model: MeModel
    var body: some View {
        MePage(screen: .blocked, title: "Membres bloqués", parts: [.settings]) {
            MeData(part: .settings, value: model.reglages, guest: "Connecte-toi pour retrouver les membres que tu as bloqués.", model: model) { r in
                if r.blocked.isEmpty { StateMessage(title: "Personne n’est bloqué", text: "Un membre se bloque depuis un de ses avis ou une demande d’ami.", pose: .approved) { EmptyView() }.padding(.horizontal, -T.s4).padding(.vertical, T.s4) } else {
                    MeGroup(note: "Tu ne vois plus leurs avis. Ils ne sont pas prévenus.") { ForEach(r.blocked) { row($0) } }
                }
            }
        }
    }
    private func row(_ who: Reglages.Blocked) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Flow(spacing: T.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(who.name).font(.body.bold()).foregroundStyle(T.cobalt)
                    if let day = Heure.date(String(who.since.prefix(10))) { Text("Bloqué le \(Heure.day(day, now: Clock.now()))").font(.subheadline).foregroundStyle(T.muted) }
                }
                .frame(minHeight: T.tap, alignment: .leading).padding(.trailing, T.s3)
                Button("Débloquer") { Haptic.action(); Task { await model.change(who.id, ["unblock": who.id]) { !$0.blocked.contains { $0.id == who.id } } } }
                    .buttonStyle(SmallAct()).disabled(model.busy.contains(who.id)).accessibilityLabel("Débloquer \(who.name)")
            }
            if let problem = model.refused[who.id] { Problem(text: problem) }
        }
        .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
}

/// Les notifications que cet iPhone programme lui-même. Sans compte aussi, sauf les bons.
struct RemindersView: View {
    @ObservedObject var reminders: Reminders
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @State private var notices = ""
    var body: some View {
        MePage(screen: .reminders, title: "Rappels et alertes", pose: .message) {
            if reminders.on == nil { Text("Le service ne répond pas encore. Les interrupteurs s’allument dès qu’il est là.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            MeGroup(title: "Le café, à l’heure") {
                row(.weekend, "Rappel du week-end", "Le samedi à 10h, pour te donner envie d’un nouveau café. Rien d’autre.")
                row(.daily, "La pause café du jour", "Chaque jour à 10h, une petite phrase drôle pour ne pas oublier ton café. Si tu n’ouvres plus l’app pendant deux semaines, elle se tait.")
                if router.signedIn == true { row(.bons, "Fin de mes bons", "Trois jours avant la fin d’un bon à utiliser. Une seule fois par bon.") }
            }
            MeGroup(title: "Tout près") {
                row(.nearby, "Arrête-toi pour un café", "Près d’un café du guide à découvrir, ou qui complète un sticker. Jamais un café déjà visité, jamais deux fois le même dans la semaine. La sélection se refait quand tu ouvres l’app, avec les cafés ouverts à ce moment-là. Ta position ne nous est pas envoyée.")
                if let watch = reminders.watch {
                    VStack(alignment: .leading, spacing: T.s2) {
                        Text(watch).font(.subheadline.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                        Button("Actualiser") { reminders.set(.nearby, true) }.buttonStyle(SmallAct()).disabled(reminders.asked[.nearby] != nil)
                    }
                    .padding(.vertical, T.s3)
                }
            }
            MeGroup(title: "Autorisation d’iOS", note: "Refusée, elle l’emporte sur les interrupteurs de l’app.") {
                Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) } } label: { NavRow(title: "Notifications", kit: .bell, value: notices) }.buttonStyle(PressStyle()).accessibilityHint("Ouvre Réglages d’iOS")
                Button { Haptic.action(); Task { router.say(await reminders.test()) } } label: { NavRow(title: "Tester mes notifications", kit: .bell, detail: "Une vraie notification, dans dix secondes") }.buttonStyle(PressStyle())
            }
        }
        .task(id: phase) { if phase == .active { notices = await SettingsView.notices() } } // au retour de Réglages d'iOS aussi
        .task(id: router.rereads) { await reminders.read() }
    }
    private func row(_ r: Rappel, _ title: String, _ detail: String) -> some View {
        SwitchRow(title: title, detail: detail, on: reminders.asked[r] ?? reminders.on?.contains(r) ?? false, enabled: reminders.on != nil && reminders.asked[r] == nil, problem: reminders.problems[r]) { reminders.set(r, $0) }
    }
}

/// Supprimer son compte : ce que ça efface, une case à cocher, un bouton, puis la question d'iOS. Rien ne part si le site ne dit pas d'abord qui il reconnaît.
struct EraseView: View {
    @EnvironmentObject private var router: AppRouter
    @State private var understood = false
    @State private var working = false
    @State private var problem: String?
    /// Le compte que cet écran a vu en s'ouvrant : le seul qu'il puisse supprimer.
    @State private var mine: String?
    @State private var asking = false
    /// Le compte est supprimé, et l'accès Apple reste à retirer à la main.
    @State private var farewell: String?
    @State private var reading = false

    var body: some View {
        MePage(screen: .erase, title: farewell == nil ? "Supprimer mon compte" : "Compte supprimé") {
            if let farewell { appleSteps(farewell) } else { page }
        }
        .task(id: router.signedIn) { if mine == nil { mine = await router.whoIs(tries: 5).id } }
        .alert("Supprimer définitivement\u{00A0}?", isPresented: $asking) {
            Button("Supprimer mon compte", role: .destructive, action: erase)
            Button("Garder mon compte", role: .cancel) {}
        } message: { Text("Ton passeport, tes visites, tes photos et tes woffees disparaissent. Personne ne pourra les rendre.") }
        .sheet(isPresented: $reading) { LegalPage(url: URL(string: "https://support.apple.com/fr-fr/102571")!).ignoresSafeArea().covering() }
    }

    /// Les étapes et leurs noms : support.apple.com/fr-fr/102571, relu le 28/12/2026.
    @ViewBuilder private func appleSteps(_ text: String) -> some View {
        Text("Ton compte est supprimé. " + text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        MeGroup(title: "Dans l’app Réglages") {
            ForEach(Array(["Touche ton nom, en haut.", "Touche «\u{00A0}Se connecter avec Apple\u{00A0}».", "Choisis Where’s Coffee, touche «\u{00A0}Supprimer\u{00A0}», puis suis les étapes à l’écran."].enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: T.s3) {
                    Text("\(i + 1)").font(.custom("BowlbyOne-Regular", size: 24, relativeTo: .title2)).frame(minWidth: 28, alignment: .leading)
                    Text(step).font(.body).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(T.cobalt).padding(.vertical, T.s2).overlay(alignment: .bottom) { Hairline() }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(i + 1). \(step)")
            }
        }
        Button { reading = true } label: { NavRow(title: "L’explication d’Apple", kit: .info, detail: "support.apple.com") }.buttonStyle(PressStyle())
        Button("Terminé") { router.nav.path = [] }.buttonStyle(ActStyle(main: true))
    }

    @ViewBuilder private var page: some View {
            if router.signedIn == false, let problem { Problem(text: problem) } // la session a fini pendant le geste : ce qu'on en sait reste à l'écran
            if router.signedIn == false { StateMessage(title: "Aucun compte ouvert", text: "Connecte-toi au compte que tu veux supprimer.", pose: .locked) { Button("Me connecter") { Haptic.action(); router.signIn(from: .erase) }.buttonStyle(ActStyle(main: true)) }.padding(.horizontal, -T.s4).padding(.vertical, T.s4) } else { content }
    }

    @ViewBuilder private var content: some View {
        MeGroup(title: "Ce qui disparaît") {
            ForEach(["Ton passeport, tes tampons et tes stickers", "Tes visites, avec leurs notes et leurs photos", "Tes woffees et ton pseudo"], id: \.self) { line in
                Label { Text(line).fixedSize(horizontal: false, vertical: true) } icon: { KitIcon(.close, size: 18).foregroundStyle(T.tomateText) }.font(.body).foregroundStyle(T.cobalt).padding(.vertical, T.s2)
            }
            Text("Pas de retour en arrière, même en nous écrivant.").font(.body.bold()).foregroundStyle(T.cobalt).padding(.top, T.s2).fixedSize(horizontal: false, vertical: true)
        }
        Button { router.exportData() } label: { NavRow(title: "Exporter mes données d’abord", kit: .package, detail: "Un fichier avec tes visites, avis, favoris et woffees") }.buttonStyle(PressStyle())
        Toggle(isOn: $understood) { Text("Je comprends que mon passeport, mes visites et mes photos seront effacés définitivement.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            .tint(T.cobalt).disabled(working).frame(minHeight: T.tap)
        if let problem { Problem(text: problem) }
        Button("Supprimer définitivement", action: check).buttonStyle(DangerStyle(busy: working)).disabled(!understood || working)
    }

    /// La connexion d'abord, si elle a plus d'un jour : la question d'iOS vient en dernier, et vaut pour de bon.
    private func check() {
        run {
            let who = await router.whoIs(tries: 3)
            guard let id = who.id else { return fail(who == .guest ? "Ta session est fermée. Rien n’a été supprimé." : "Le service ne répond pas. Rien n’a été supprimé.") }
            if mine == nil { mine = id }
            guard id == mine else { return other() }
            if who.recent(at: Date()) { asking = true } else { router.confirmLogin(of: id) }
        }
    }
    private func erase() {
        guard understood, let mine else { return }
        run {
            let apple = await router.appleLink() // avant : ensuite, le site ne sait plus
            switch await router.deleteAccount(mine) {
            case .done:
                farewell = apple.farewell
                if farewell == nil { router.nav.path = [] }
                router.say("Ton compte est supprimé.")
            case .confirm: router.confirmLogin(of: mine)
            case .other: other()
            case .failed(let text): fail(text)
            }
        }
    }
    private func other() { router.nav.path = []; router.say("Un autre compte est ouvert. Rien n’a été supprimé.") }
    private func run(_ work: @escaping () async -> Void) { working = true; problem = nil; Task { await work(); working = false } }
    private func fail(_ text: String) { problem = text; UIAccessibility.post(notification: .announcement, argument: text) }
}
