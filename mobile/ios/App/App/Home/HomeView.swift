import SwiftUI

/// L'enveloppe de l'Accueil : ce qui défile, se rafraîchit et remonte. La page est dans HomePage ; la recherche, les filtres et la place gardée de la liste,
/// dans le catalogue. `rows` et `filter` ne font que passer : ils disent ce qui attend là-bas.
struct HomeView: View {
    @ObservedObject var store: ExploreStore
    @ObservedObject var model: AccueilModel
    @Binding var filter: ExploreFilter
    /// Les rangées du catalogue, notées par la coquille. L'Accueil n'en a pas.
    let rows: RowTracker
    /// Du routeur, seulement ce qui sert : un onglet touché ou un écran poussé ne refait pas la page.
    let active: Bool
    let toTop: Int
    let anchor: String?
    /// Le dernier état connu du téléphone, pour ouvrir sur la bonne couverture avant que le site réponde. Un oui ou un non, rien du membre.
    @AppStorage("wc.accueil.membre") private var member = Self.seen
    /// Jamais noté (première ouverture après une mise à jour) : une planche gardée pour les widgets dit qu'un membre est là.
    static let seen = StickerBook.load() != nil
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still

    /// La une affichée, la même pour la page et pour le haut de l'écran.
    @State private var last = Montree()
    @ObservedObject private var intro = IntroMarks.shared

    static let topID = "haut"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                HomePage(store: store, model: model, member: member, active: active, last: last) { move(still ? nil : Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } }.firstScreenPage()
            }
                .firstScreen()
                .modifier(GrainScroll(active: active))
                .refreshable { await renew() }
                .onChange(of: toTop) { _ in if active { move(still ? nil : Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } } }
                // Un tampon posé d'ici change la une sous la feuille : on revient dessus, pas au bas d'une page devenue plus courte.
                .onChange(of: model.mine?.stamp?.visit) { visit in if visit != nil { proxy.scrollTo(Self.topID, anchor: .top) } }
                #if DEBUG
                .onChange(of: anchor) { step in pilot(step, proxy) }
                #endif
        }
        .screenTop(back: nil, title: AppTab.home.title, tone: last.une(Une.pick(model, store, now: Clock.now()), held: intro.opening).tone, plate: .never, room: false)
        .background(T.crema.ignoresSafeArea())
        .background { SessionWatch(member: $member, known: passport) }
        .background { JournalAhead(active: active) }
        .task { await store.refreshIfOld() }
        .task(id: active) { while active, !Task.isCancelled { await model.refreshIfOld(); try? await Task.sleep(nanoseconds: 60_000_000_000) } } // un écran resté ouvert passe minuit et la fin d’une sélection
        .onReceive(AppRouter.shared.passport.$round.dropFirst()) { _ in Task { await model.readMine() } }
        .onReceive(AppRouter.shared.dock.$online.dropFirst()) { _ in again() }
        .onChange(of: phase) { now in if now == .active { again() } }
    }

    private func renew() async { async let list: Void = store.refresh(); await model.renew(); await list; passport() }
    private func again() { passport(); Task { await store.refreshIfOld(); await model.refreshIfOld() } }
    /// Une relecture d'avance, qui n'attribue rien.
    private func passport() { if AppRouter.shared.signedIn == true { AppRouter.shared.passport.glance() } }
    private func move(_ animation: Animation?, _ change: () -> Void) { if let animation { withAnimation(animation, change) } else { change() } }

    #if DEBUG
    /// Pilote (`-WCScript`) : « scroll:selection », « scroll:quartiers »… vont à une section. « scroll:<slug> », « scroll:filtres » et « scroll:recherche » visent
    /// le catalogue : il s'ouvre, et lit l'ancre à son arrivée.
    private func pilot(_ step: String?, _ proxy: ScrollViewProxy) {
        guard let step, active else { return }
        if let part = HomePage.Part(rawValue: step) {
            withAnimation(.easeInOut(duration: 1.2)) { proxy.scrollTo(part, anchor: .top) }
            AppRouter.shared.anchor = nil
        } else if step.hasPrefix("ville:") { model.choose(String(step.dropFirst(6))); AppRouter.shared.anchor = nil
        } else if step.hasPrefix("idee:") { move(still ? nil : Motion.change) { model.change(step == "idee:usual" ? .usual : step == "idee:different" ? .different : .surprise) }; AppRouter.shared.anchor = nil
        } else if step == "masquer" { move(still ? nil : Motion.change) { model.hide() }; AppRouter.shared.anchor = nil
        } else if step == "annuler" { move(still ? nil : Motion.change) { model.unhide() }; AppRouter.shared.anchor = nil
        } else if step == "autour" { Task { await model.around() }; AppRouter.shared.anchor = nil
        } else if step == "retour" { move(still ? nil : Motion.change) { model.back() }; AppRouter.shared.anchor = nil
        } else if step == "villes" { AppRouter.shared.show(.cities); AppRouter.shared.anchor = nil
        } else if step == "filtres" || step == "recherche" || store.cafes.contains(where: { $0.slug == step }) {
            HomeDoor.catalogue()
            if step == "filtres" { AppRouter.shared.show(.filters); AppRouter.shared.anchor = nil }
        } else { AppRouter.shared.anchor = nil }
    }
    #endif
}

/// Suit la session sans refaire la page à chaque écran poussé : elle seule observe le routeur.
private struct SessionWatch: View {
    @Binding var member: Bool
    /// Un membre vient d'être reconnu, ou un autre : son compte se lit tout de suite.
    let known: @MainActor () -> Void
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Color.clear.accessibilityHidden(true)
            .onAppear { learn(router.signedIn) }
            .onChange(of: router.signedIn) { learn($0) }
    }
    /// nil : la session n'est pas encore connue, la dernière vaut.
    private func learn(_ signedIn: Bool?) {
        guard let signedIn else { return }
        if signedIn != member { member = signedIn }
        if signedIn { DispatchQueue.main.async { known(); Task { await AppRouter.shared.accueil.readMine() } } } // après l'oubli du membre d'avant
    }
}

/// Le journal du membre, lu d'avance : « À découvrir » sait alors où il est déjà passé, sans attendre qu'il demande « Pas encore visités ».
/// Rien n'attend cette lecture : la page est déjà là, et la sélection se range quand elle arrive. Une panne se tait, la sélection reste celle de tous.
/// Quand le filtre est demandé, AppRouter.readVisits lit lui-même, avec ses messages (VisitsNeeded) : on lui laisse la main.
private struct JournalAhead: View {
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    /// Une visite, un autre membre : le journal a changé.
    @State private var round = 0
    @State private var life = 0

    var body: some View {
        Color.clear.accessibilityHidden(true)
            .task(id: [active, router.signedIn == true, round, life] as [AnyHashable]) { if active { await read() } }
            .onReceive(router.passport.$round.dropFirst()) { round = $0 }
            .onReceive(router.passport.$life.dropFirst()) { life = $0 }
    }
    private var asked: Bool { router.filter.tags.contains(Envies.unvisited) }
    private func read() async {
        guard router.signedIn == true, !asked else { return }
        let life = router.passport.life, round = router.passport.round
        var visits = Heard<Set<String>>()
        let answer = await router.relay("/api/me/journal/")
        visits.hearVisits(answer, signedIn: true)
        // Un départ, une visite ou le filtre demandé entre-temps : cette réponse date d'avant, une autre lecture est en route.
        guard !Task.isCancelled, router.signedIn == true, !asked, life == router.passport.life, round == router.passport.round else { return }
        guard let ids = visits.value else { return }
        if ids != router.store.visits.value { router.store.learn(visits) }
        let passages = Dictionary((answer?.body["cafes"] as? [[String: Any]] ?? []).compactMap { c in (c["id"] as? String).map { ($0, c["passages"] as? Int ?? 1) } }, uniquingKeysWith: max)
        if passages != router.store.passages { router.store.passages = passages }
    }
}

/// Une envie ou un quartier, ouverts depuis Accueil ou une fiche : mêmes cartes, un titre, et le retour rend l'écran d'où l'on vient.
struct ListScreen: View {
    let list: ListFilter
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @State private var sortedAt = Clock.now()
    @State private var rows = RowTracker()
    @ObservedObject private var stickers = QuartierArts.shared
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let now = Clock.now(tick.date), shown = list.filter.apply(to: store.cafes, now: now)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { // le titre reste mesurable, même loin : hors de la pile paresseuse
                    head(shown, now).topTitle().padding(.bottom, T.s6).zIndex(1) // le dessin de la couture passe devant la première photo
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if shown.isEmpty {
                            StateMessage(title: "Rien ici pour le moment", text: store.cafes.isEmpty ? "La liste n’est pas encore chargée." : "Aucun café ne correspond.", pose: .empty) { EmptyView() }
                        } else {
                            CafeFeed(items: Feed.items(shown, grouped: false, now: now, sortedAt: sortedAt, meters: store.meters(to:)), now: now, store: store, rows: rows, named: list.quartier == nil)
                        }
                    }
                }
                .padding(.bottom, T.s5)
                .background(GrainProbe())
            }
            .modifier(GrainScroll(active: router.path.last == .list(list)))
        }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: list.title.isEmpty ? "Les cafés" : list.title, tone: tone) { RootActions() }
        .task { if list.quartier != nil { await QuartierArts.shared.load() } }
    }

    /// Le titre d'une marge à l'autre, le nombre juste dessous, et ce qui passe la couture : le grain pour une envie, son sticker pour un quartier.
    private func head(_ shown: [Cafe], _ now: Date) -> some View {
        let art = size.isAccessibilitySize ? nil : list.quartier.flatMap { stickers.art[$0] }
        return Affiche(tone: tone, title: poster(shown.count), pose: list.quartier == nil ? .lookout : art == nil ? .nearby : nil, top: 72, side: 112, cap: 84) {
            tally(shown, now).frame(minHeight: art == nil ? 0 : 84, alignment: .topLeading).padding(.trailing, art == nil ? 0 : Self.sticker)
        }
        .overlay(alignment: .bottomTrailing) {
            if let art, let name = list.quartier { StickerView(art: art, id: name, side: Self.sticker).offset(y: Self.sticker * 0.25).padding(.trailing, T.s3).allowsHitTesting(false).accessibilityHidden(true) } // décalé, pas aligné : calé sur la couture, il touchait le nom du quartier
        }
    }
    private static let sticker: CGFloat = 148

    /// Combien, et ce qu'on peut en faire maintenant.
    @ViewBuilder private func tally(_ shown: [Cafe], _ now: Date) -> some View {
        if !shown.isEmpty {
            let saved = store.staleSince != nil, open = saved ? 0 : shown.filter { $0.status(at: now).isOpen }.count
            let says = open > 0 ? "\(open) \(open == 1 ? "ouvert" : "ouverts") maintenant" : saved ? nil : Feed.closedNote(shown, now: now)
            VStack(alignment: .leading, spacing: T.s2) {
                if !list.title.isEmpty { PosterFit(HomeEdition.cafes(shown.count), tone: tone, cap: size.isAccessibilitySize ? 44 : 34, lines: 1...1, ink: tone == .miel ? T.espresso : T.miel, slams: false) }
                if let says { Text(Self.cut(says)).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel([HomeEdition.cafes(shown.count), says].compactMap { $0 }.joined(separator: ". "))
        }
    }
    /// À côté du sticker, la place est étroite : « Tout est fermé. », puis qui ouvre, l'heure tenue à son verbe.
    private static func cut(_ says: String) -> String {
        says.replacingOccurrences(of: "Tout est fermé. ", with: "Tout est fermé.\n").replacingOccurrences(of: " ouvre en premier, ", with: " ouvre\u{00A0}")
    }
    /// Un quartier est en Miel, une envie en Cobalt, comme sa plaque et son tableau à l'Accueil.
    private var tone: Tone { list.quartier == nil ? .cobalt : .miel }
    private func poster(_ count: Int) -> String { list.title.isEmpty ? HomeEdition.cafes(count) : list.title.replacingOccurrences(of: " / ", with: "\n") }
}
