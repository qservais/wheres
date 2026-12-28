import SwiftUI

/// Le bon et ce qu'on en fait : le présenter, ses conditions, le ranger une fois servi. Le code n'existe qu'ici et au comptoir, le temps que l'écran est affiché : il quitte la mémoire à la
/// fermeture, et l'écran le couvre dès que l'app n'est plus devant (sélecteur d'apps, appel, centre de contrôle).
struct BonView: View {
    let id: String
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @State private var asking = false
    @State private var counter = false
    @State private var note: String?

    var body: some View {
        PageFrame(title: "Mon bon", active: active, read: { await model.present(id) }) {
            if router.signedIn == false {
                StateMessage(title: "Ton passeport t’attend", text: "Connecte-toi pour présenter ton bon.") { Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
            } else if let open = model.bon, active {
                TimelineView(.everyMinute) { tick in ticket(open, now: Clock.now(tick.date)) }
            } else {
                switch model.bonState {
                case .missing: StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", drawing: "Vide") { Button("Voir mes bons") { router.nav.path = Stack.onTop(.shop(.bons), in: Array(router.nav.path.dropLast())) }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
                case .failed: StateMessage(title: "Pas de réponse du site", text: "Le code vient du site au moment de le présenter. Vérifie ta connexion, puis réessaie : ton bon est toujours à toi.", drawing: "Pluie") { Button("Réessayer") { model.retry() }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
                case .waiting, .read: Waiting(label: "Chargement de ton bon").frame(height: 240)
                }
            }
        }
        .onChange(of: active) { if !$0 { model.close(id) } }
        .onDisappear { model.close(id) }
        #if DEBUG
        .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("bon:"), Debug.mayWrite(step) else { return }; router.anchor = nil; if step == "bon:demander" { asking = true } else if step == "bon:presenter" { counter = true } else { use(); use() } }
        #endif
    }

    private func ticket(_ open: BonOuvert, now: Date) -> some View {
        let bon = open.bon, usable = bon.usable(on: Heure.key(now))
        return VStack(alignment: .leading, spacing: T.s5) {
            if model.bonState == .failed { OfflineBanner(text: "Le site ne répond pas : on n’a pas pu vérifier si ce bon a déjà servi.") }
            TicketCard {
                VStack(spacing: T.s3) {
                    if size.isAccessibilitySize, usable, let code = open.code { BonCode(code: code) } // très grand texte : le code passe avant tout ce qui le repousserait
                    Text(bon.cafe.name).font(.headline)
                    PosterText(text: bon.title, font: .lead).accessibilityLabel(bon.title).accessibilityAddTraits(.isHeader)
                    if !size.isAccessibilitySize, usable, let code = open.code { BonCode(code: code) }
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
            if usable {
                Button("Présenter") { Haptic.action(); counter = true }.buttonStyle(ActStyle(main: true)).accessibilityHint("Affiche le code en grand, pour le comptoir")
                    .fullScreenCover(isPresented: $counter) { CounterView(id: id, model: model).environmentObject(router) }
            }
            VStack(alignment: .leading, spacing: T.s2) {
                if let about = open.about { Text(about) }
                if usable { Text("Un bon sert une seule fois, uniquement chez \(bon.cafe.name).") }
                if let got = open.gotOn { Text("Obtenu le \(Shop.day(got, now: now)).") }
            }
            .font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            if usable, bon.counter { manage }
            if let cafe = router.store.cafe(bon.cafe.route) { Button { router.route(cafe.url, fromWeb: true) } label: { NavRow(title: "Voir \(bon.cafe.name)", icon: "cup.and.saucer") }.buttonStyle(PressStyle()) }
        }
    }

    /// Le ranger n'est pas le présenter : avec un code comptoir, personne d'autre que le membre ne dit au site qu'il a servi.
    private var manage: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text("Déjà utilisé ?").font(.headline).accessibilityAddTraits(.isHeader)
            Text("Le café ne nous prévient pas. Range ton bon une fois servi.").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button { asking = true } label: { HStack(spacing: T.s2) { if model.busy == id { ProgressView().tint(T.cobalt) }; Text("Je l’ai utilisé") } }
                .buttonStyle(SmallAct()).disabled(model.busy != nil).padding(.top, T.s1)
                .alert("Tu as utilisé ce bon ?", isPresented: $asking) {
                    Button("Je l’ai utilisé") { use() }
                    Button("Annuler", role: .cancel) {}
                } message: { Text("Il passera dans « Utilisés ou expirés » et son code ne s’affichera plus. C’est définitif.") }
        }
        .foregroundStyle(T.cobalt)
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

/// Le code, entier : sur une ligne tant qu'il y tient, sinon il se réduit, puis passe à la ligne. Couvert dès que l'app n'est plus devant.
struct BonCode: View {
    let code: String
    var side: CGFloat = 52
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let front = phase == .active
        VStack(spacing: T.s1) {
            Text("Ton code").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            Group {
                if front {
                    ViewThatFits(in: .horizontal) {
                        ForEach([side, side * 0.75, side * 0.55], id: \.self) { Text(code).font(face($0)).lineLimit(1).fixedSize() }
                        Text(code).font(face(side * 0.55)).multilineTextAlignment(.center)
                    }
                    .textSelection(.enabled)
                } else { Text("Code masqué").font(face(24)) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 72)
            .accessibilityLabel(front ? BonOuvert.spelled(code) : "Code masqué")
        }
        .transaction { $0.animation = nil } // la photo du sélecteur d'apps se prend tout de suite : rien ne s'efface en fondu
        .accessibilityElement(children: .combine)
    }
    private func face(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
}

/// Au comptoir : le code, le café, jusqu'à quand. Lisible à bout de bras, sans barre, et rien d'autre à toucher que la sortie.
struct CounterView: View {
    let id: String
    @ObservedObject var model: ShopModel
    /// Ouvert d'un ticket : le code part avec l'écran, et ses conditions restent à portée. Depuis le détail, c'est le détail qui le garde.
    var forgets = false
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    /// Le détail prend la suite : le code lui reste.
    @State private var handed = false

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: T.s5) {
                    if let open = model.bon, open.bon.id == id { TimelineView(.everyMinute) { tick in ticket(open, now: Clock.now(tick.date)) } }
                    else if model.bonState == .failed { StateMessage(title: "Pas de réponse du site", text: "Le code vient du site au moment de le présenter. Ton bon est toujours à toi.", drawing: "Pluie") { Button("Réessayer") { Task { await model.present(id) } }.buttonStyle(ActStyle(main: true)) } }
                    else if model.bonState == .missing { StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", drawing: "Vide") { EmptyView() } }
                    else { Waiting(label: "Chargement de ton bon").frame(height: 240) }
                }
                .padding(.horizontal, T.s4).padding(.vertical, T.s4).frame(maxWidth: .infinity, minHeight: g.size.height)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.body.bold()).dynamicTypeSize(.large).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).background(Circle().fill(T.paperHi)).overlay(Circle().strokeBorder(T.hairline, lineWidth: T.stroke)).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel("Fermer")
            }
            .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.crema)
        }
        .background(T.crema.ignoresSafeArea()).tint(T.cobalt)
        .task(id: router.rereads) { await model.present(id) } // de retour dans l'app : il a pu servir entre-temps
        .onChange(of: router.signedIn) { if $0 == false { dismiss() } } // la session est finie : le code aussi
        .onDisappear { if forgets, !handed { model.close(id) } }
        .accessibilityAction(.escape) { dismiss() }
    }

    @ViewBuilder private func ticket(_ open: BonOuvert, now: Date) -> some View {
        let bon = open.bon, usable = bon.usable(on: Heure.key(now))
        if model.bonState == .failed { OfflineBanner(text: "Le site ne répond pas : on n’a pas pu vérifier si ce bon a déjà servi.") }
        TicketCard {
            VStack(spacing: T.s4) {
                if usable, let code = open.code { BonCode(code: code, side: 72) } else { Text(bon.said(now: now)).font(.title2.bold()).padding(.vertical, T.s5) }
                if size.isAccessibilitySize { place(bon, now, usable) } else { gift(bon, usable) } // très grand texte : où et jusqu'à quand, avant le reste
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s4)
        } stub: {
            VStack(spacing: T.s2) { if size.isAccessibilitySize { gift(bon, usable) } else { place(bon, now, usable) } }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2)
        }
        .foregroundStyle(T.cobalt)
        if forgets { Button { handed = true; dismiss(); router.nav.push(.shop(.bon(id))) } label: { MoreText(text: "Détails du bon") }.buttonStyle(PressStyle()) }
    }
    @ViewBuilder private func gift(_ bon: Shop.Bon, _ usable: Bool) -> some View {
        PosterText(text: bon.title, font: .poster).accessibilityLabel(bon.title).accessibilityAddTraits(.isHeader)
        if usable { Text(bon.counter ? "Le café encode ce code à sa caisse." : "Le café valide le bon avec ce code.").font(.body) }
    }
    private func place(_ bon: Shop.Bon, _ now: Date, _ usable: Bool) -> some View {
        VStack(spacing: T.s1) {
            Text(bon.cafe.name).font(.title3.bold())
            Text(bon.cafe.address).font(.body)
            if usable { Text(bon.lastDay.map { "Valable jusqu’au \(Shop.day($0, now: now)) compris" } ?? "Sans date limite").font(.body.bold()).padding(.top, T.s2) }
        }
    }
}
