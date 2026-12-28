import SwiftUI

/// Le bon, tendu au comptoir : le code d'abord, en très grand. Il n'existe qu'ici, le temps que l'écran est affiché : il quitte la mémoire à la
/// fermeture, et l'écran le couvre dès que l'app n'est plus devant (sélecteur d'apps, appel, centre de contrôle).
struct BonView: View {
    let id: String
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @State private var asking = false
    @State private var note: String?

    var body: some View {
        ShopPage(title: "Mon bon", active: active, read: { await model.present(id) }) {
            if router.signedIn == false {
                StateMessage(title: "Ton passeport t’attend", text: "Connecte-toi pour présenter ton bon.") { Button("Me connecter") { Haptic.action(); router.signIn(next: ShopScreen.bon(id).site) }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
            } else if let open = model.bon, active {
                TimelineView(.everyMinute) { tick in ticket(open, now: Clock.now(tick.date)) }
            } else {
                switch model.bonState {
                case .missing: StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", drawing: "Vide") { Button("Voir mes bons") { router.nav.push(.shop(.bons)) }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
                case .failed: StateMessage(title: "Pas de réponse du site", text: "Le code vient du site au moment de le présenter. Vérifie ta connexion, puis réessaie : ton bon est toujours à toi.", drawing: "Pluie") { Button("Réessayer") { model.retry() }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
                case .waiting, .read: Waiting(label: "Chargement de ton bon").frame(height: 240)
                }
            }
        }
        .onChange(of: active) { if !$0 { model.close() } }
        .onDisappear { model.close() }
        #if DEBUG
        .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("bon:"), Debug.mayWrite(step) else { return }; router.anchor = nil; if step == "bon:demander" { asking = true } else { use(); use() } }
        #endif
    }

    private func ticket(_ open: BonOuvert, now: Date) -> some View {
        let bon = open.bon, usable = bon.usable(on: Heure.key(now))
        return VStack(alignment: .leading, spacing: T.s5) {
            if model.bonState == .failed { OfflineBanner(text: "Le site ne répond pas : on n’a pas pu vérifier si ce bon a déjà servi.") }
            TicketCard {
                VStack(spacing: T.s3) {
                    Text(bon.cafe.name).font(.headline)
                    PosterText(text: bon.title, font: .poster).accessibilityLabel(bon.title).accessibilityAddTraits(.isHeader)
                    if usable, let code = open.code { self.code(code) }
                    if usable { Text(bon.counter ? "Le café encode ce code à sa caisse." : "Le café valide le bon avec ce code.").font(.subheadline) }
                    else { Text(bon.said(now: now)).font(.title3.bold()).padding(.vertical, T.s3) }
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2)
            } stub: {
                VStack(spacing: 2) {
                    if usable { Text(bon.lastDay.map { "Valable jusqu’au \(Shop.day($0, now: now)) compris" } ?? "Sans date limite").font(.subheadline.bold()) }
                    Text(bon.cafe.address).font(.subheadline)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(T.cobalt)
            if let note { Text(note).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            if usable, bon.counter {
                Button { asking = true } label: { HStack(spacing: T.s2) { if model.busy == id { ProgressView().tint(T.cobalt) }; Text("Je l’ai utilisé") } }
                    .buttonStyle(ActStyle()).disabled(model.busy != nil)
                    .alert("Tu as utilisé ce bon ?", isPresented: $asking) {
                        Button("Je l’ai utilisé") { use() }
                        Button("Annuler", role: .cancel) {}
                    } message: { Text("Ce bon passera dans « Utilisés ou expirés » et son code ne s’affichera plus.") }
            }
            VStack(alignment: .leading, spacing: T.s2) {
                if let about = open.about { Text(about) }
                if usable { Text("Un bon sert une seule fois, uniquement chez \(bon.cafe.name).") }
                if let got = open.gotOn { Text("Obtenu le \(Shop.day(got, now: now)).") }
            }
            .font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            if router.store.cafe(bon.cafe.route) != nil { Button { router.follow(bon.cafe.route) } label: { NavRow(title: "Voir \(bon.cafe.name)", icon: "cup.and.saucer") }.buttonStyle(PressStyle()) }
        }
    }

    /// Le code, sur une ligne tant qu'il y tient. Couvert dès que l'app n'est plus devant.
    private func code(_ code: String) -> some View {
        let front = phase == .active
        return VStack(spacing: T.s1) {
            Text("Ton code").font(.subheadline.bold())
            Text(front ? code : "Code masqué").font(.system(size: front ? 52 : 24, weight: .heavy, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: .infinity, minHeight: 72)
                .accessibilityLabel(front ? BonOuvert.spelled(code) : "Code masqué")
        }
        .transaction { $0.animation = nil } // la photo du sélecteur d'apps se prend tout de suite : rien ne s'efface en fondu
        .accessibilityElement(children: .combine)
    }

    private func use() {
        note = nil
        Task {
            guard let out = await model.use(id) else { return }
            if out == .guest { return router.learned(signedIn: false) }
            note = out == .done ? "C’est noté. Ton bon est rangé dans « Utilisés ou expirés »." : out.saidOfUse
            if let note { UIAccessibility.post(notification: .announcement, argument: note) }
        }
    }
}

private extension AppRouter {
    /// La fiche native si le café en a une, sinon sa page.
    func follow(_ cafe: CafeRoute) { route(self.cafe(cafe)?.url ?? Site.base.appendingPathComponent("fr/belgique/\(cafe.city)/\(cafe.slug)/"), fromWeb: true) }
}
