import SwiftUI

/// Tous les cafés. Sans rien demander, un magazine : un quartier après l'autre, chacun sa couverture. Dès qu'un mot ou un filtre est là, des résultats :
/// leur nombre en très grand, puis une ligne par café. La recherche et les filtres viennent du routeur : la Carte a les mêmes.
struct CatalogueView: View {
    @ObservedObject var store: ExploreStore
    /// La ville consultée : dite en tête, et changée d'ici.
    @ObservedObject private var accueil = AppRouter.shared.accueil
    @Binding var filter: ExploreFilter
    /// Les rangées à l'écran, notées sans réévaluer la liste (RowTracker n'est pas observé).
    let rows: RowTracker
    /// Du routeur, seulement ce qui sert : un onglet touché ou un écran poussé ne refait pas la liste.
    let active: Bool
    let toTop: Int
    let anchor: String?
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var searching: Bool
    @State private var restored = false
    /// L'heure du dernier rangement : un café qui ferme change d'état, pas de place sous le doigt.
    @State private var sortedAt = Clock.now()
    /// Les filtres ont défilé : leur bouton passe dans la barre du haut.
    @State private var railGone = false

    private static let topID = "haut"

    var body: some View {
        TimelineView(.everyMinute) { tick in // un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure
            let now = Clock.now(tick.date), shown = filter.apply(to: store.cafes, now: now)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { // la tête reste mesurable, même loin : hors de la pile paresseuse
                        head(shown, now).id(Self.topID)
                        page(shown, now)
                    }
                    .padding(.bottom, T.s5)
                    .background(GrainProbe())
                }
                .modifier(GrainScroll(active: active))
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await store.refresh(); sort() }
                .onChange(of: store.cafes.count) { _ in restore(proxy) }
                .onAppear {
                    if !restored { sort() } // à l'ouverture seulement : au retour d'une fiche, rien ne bouge
                    DispatchQueue.main.async { restore(proxy); ask(AppRouter.shared.anchor, proxy) }
                } // après ShellView, qui rend l'état gardé
                .onChange(of: active) { _ in DispatchQueue.main.async { restore(proxy) } } // relancée sur une fiche ou un autre onglet : la position attend que la liste se montre
                .onChange(of: toTop) { _ in if active { set(Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } } }
                .onChange(of: filter) { _ in
                    sort() // les formats appris depuis servent maintenant, pas à la prochaine minute, sous le doigt
                    if restored || rows.restore == nil { proxy.scrollTo(Self.topID, anchor: .top) } // d'autres cafés : on les lit depuis le premier
                    else { DispatchQueue.main.async { restore(proxy) } } // le filtre rendu à la relance, avec sa position, une fois ses cafés en place
                }
                .onChange(of: accueil.city) { _ in rows.restore = nil; proxy.scrollTo(Self.topID, anchor: .top) } // une autre ville se lit depuis le haut
                .onChange(of: anchor) { step in ask(step, proxy) }
            }
        }
        .onPreferenceChange(RailGone.self) { gone in if gone != railGone { set { railGone = gone } } }
        .screenTop(title: plate) { actions }
        .background(T.crema.ignoresSafeArea())
        .task(id: accueil.city) { await QuartierArts.shared.load() } // la ville se change aussi depuis cette page
        .task { await store.refreshIfOld() }
        .onReceive(AppRouter.shared.dock.$online.dropFirst()) { _ in Task { await store.refreshIfOld(); await QuartierArts.shared.load() } }
        .onChange(of: phase) { now in
            guard now == .active else { return }
            sort()
            Task { await store.refreshIfOld() }
        }
        .onReceive(AppRouter.shared.$nav) { nav in // quittée pour de bon, même depuis une fiche : on la retrouvera où elle était
            if !nav[.home].contains(.catalogue) { rows.restore = rows.note() }
        }
    }

    private func sort() { PhotoShapes.rearrange(); sortedAt = Clock.now() }
    private func set(_ animation: Animation = Motion.change, _ change: () -> Void) { still ? change() : withAnimation(animation, change) }
    private var title: String { store.cafes.isEmpty ? "Les cafés" : HomeEdition.cafes(store.cafes.count) }
    /// La plaque du haut, une fois le titre passé : ce qu'on lit, pas tout le guide.
    private var plate: String {
        guard !store.cafes.isEmpty, !filter.isEmpty else { return store.cafes.isEmpty ? title : "\(accueil.name), \(title)" }
        let found = filter.apply(to: store.cafes, now: Clock.now()).count
        return found == 0 ? "Aucun café" : HomeEdition.cafes(found)
    }
    /// Ce qui arrive se découvre d'un bord net ; ce qui part est déjà parti. Jamais le fondu du système.
    private var arrives: AnyTransition { still ? .identity : .asymmetric(insertion: .unveil(.top), removal: .identity) }
    private var slides: AnyTransition { still ? .identity : .unveil(.leading) }

    // MARK: La place gardée

    private func restore(_ proxy: ScrollViewProxy) {
        // L'écran du moment, pas celui que cette vue a reçu : au lancement, la fiche gardée se pose juste après l'apparition de la liste.
        guard !restored, AppRouter.shared.path.last == .catalogue, !store.cafes.isEmpty else { return }
        if let kept = rows.restore, let row = row(of: kept), !searching { proxy.scrollTo(row, anchor: .top) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { restored = true; rows.restore = nil } // le temps que le filtre gardé arrive à son tour
    }
    /// La rangée où se trouve ce café, ou ce quartier. nil : la première (la tête reste alors visible), ou plus dans la liste.
    private func row(of id: String) -> String? {
        let now = Clock.now(), laid = CafeFeed.lay(items(filter.apply(to: store.cafes, now: now), now), results: flat)
        guard let n = laid.firstIndex(where: { $0.id == id || $0.cafes.contains { $0.id == id } }), n > 0 else { return nil }
        return laid[n].id
    }
    /// Une ligne par café : des résultats, ou un ordre demandé.
    private var flat: Bool { !filter.isEmpty || tri != nil }
    /// « Mes plus visités » sans passages connus (invité, compte quitté) : l'ordre habituel, et son nom.
    private var tri: Tri? { filter.tri == .mine && store.passages.isEmpty ? nil : filter.tri }
    private func items(_ shown: [Cafe], _ now: Date) -> [Feed.Item] {
        if let tri { return tri.sorted(shown, mine: store.passages, meters: store.meters(to:)).map { .row([$0]) } } // l'ordre demandé, tel quel
        return Feed.items(shown, grouped: filter.isEmpty, now: now, sortedAt: sortedAt, meters: store.meters(to:))
    }

    /// « recherche » : la loupe de l'Accueil, clavier prêt. Le pilote (`-WCScript`) dit aussi « scroll:filtres » et « scroll:<slug> ».
    private func ask(_ step: String?, _ proxy: ScrollViewProxy) {
        guard let step, AppRouter.shared.path.last == .catalogue else { return }
        AppRouter.shared.anchor = nil
        if step == "recherche" { // on vient chercher : la tête d'abord, pas la place d'avant
            restored = true; rows.restore = nil
            proxy.scrollTo(Self.topID, anchor: .top)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { searching = true } // pendant la poussée, le clavier ne viendrait pas
            return
        }
        #if DEBUG
        if step == "filtres" { AppRouter.shared.show(.filters) }
        else if let cafe = store.cafes.first(where: { $0.slug == step }) {
            let target = row(of: cafe.id) ?? cafe.id
            withAnimation(.easeInOut(duration: 1.2)) { proxy.scrollTo(target, anchor: .top) }
        }
        #endif
    }

    // MARK: La tête

    @ViewBuilder private var actions: some View {
        if railGone, !store.cafes.isEmpty { filtersButton.transition(still ? .identity : .unveil(.trailing)) }
        else { RootActions().transition(still ? .identity : .unveil(.trailing)) }
    }
    private var filtersButton: some View {
        Button { Haptic.choice(); AppRouter.shared.show(.filters) } label: {
            HStack(spacing: 6) { KitIcon(.sliders, size: 20, relativeTo: .subheadline); Text(filtersLabel).font(.subheadline.bold()).lineLimit(1) }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s3).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel(filtersSpoken)
    }
    private var filtersLabel: String { filter.active == 0 ? "Filtres" : "Filtres (\(filter.active))" }
    private var filtersSpoken: String { let n = filter.active; return n == 0 ? "Filtres" : n == 1 ? "Filtres, 1 actif" : "Filtres, \(n) actifs" }

    private func head(_ shown: [Cafe], _ now: Date) -> some View {
        let bare = !filter.isEmpty && shown.isEmpty && !store.cafes.isEmpty // le titre de la scène suffit : deux géants s'annulent
        return VStack(alignment: .leading, spacing: 0) {
            SideBySide(alignment: .center, gap: T.s3) {
                CityPick(model: accueil).foregroundStyle(T.cobalt)
                if let more = accueil.whereabouts(now) { Text(more).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.horizontal, T.s4)
            Group {
                if bare { Color.clear.frame(height: 0) }
                else if filter.isEmpty || store.cafes.isEmpty { PosterFit(title, cap: size.isAccessibilitySize ? 76 : 52, slams: false).transition(arrives) } // très grand texte : le titre reste plus gros que « Chercher » et « Filtres »
                else { headline(shown).transition(arrives) }
            }
            .topTitle().padding(.horizontal, T.s4).padding(.bottom, bare ? 0 : T.s4)
            commands(now)
        }
        .padding(.top, T.s2)
    }
    private func commands(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            // Toujours à la même place dans l'arbre : une lettre de plus ne ferme pas le clavier.
            SearchField(prompt: "Café, rue, quartier…", text: $filter.query, focused: $searching).padding(.horizontal, T.s4)
            if let since = store.staleSince, !store.refreshing { OfflineSlip(text: ExploreView.stale(since)).padding(.horizontal, T.s4).unveil(from: .top) }
            if !store.cafes.isEmpty {
                Group { if size.isAccessibilitySize { stack(now) } else { rail(now) } }
                    .background { GeometryReader { g in Color.clear.preference(key: RailGone.self, value: g.frame(in: .named("haut")).maxY < 52) }.accessibilityHidden(true) }
                SideBySide(alignment: .center, gap: T.s4) { order; RandomCafe(store: store, among: filter.apply(to: store.cafes, now: now)) }.padding(.horizontal, T.s4).padding(.top, -T.s2)
            }
        }
    }

    /// Le compte, en très grand. Avec un mot cherché il se fait plus petit : les cafés doivent se voir au-dessus du clavier. Le mot décide, pas le
    /// clavier : il se ferme dès qu'on défile, et la page sauterait sous le doigt.
    private func headline(_ shown: [Cafe]) -> some View {
        let one = shown.count == 1, says = (one ? "correspond" : "correspondent") + (!filter.openNow || store.staleSince != nil ? "" : one ? " et est ouvert" : " et sont ouverts")
        let typed = !filter.query.trimmingCharacters(in: .whitespaces).isEmpty, noun = one ? "café" : "cafés"
        let number: CGFloat = typed ? 60 : 112, words: CGFloat = typed ? 18 : 25
        return Group {
            if size.isAccessibilitySize { PosterFit("\(shown.count) \(noun) sur \(store.cafes.count)", cap: 48, slams: false) } // une seule taille : à côté du chiffre, les mots resteraient petits
            else {
                // Le compte change (un filtre, une lettre) : le nouveau chiffre monte derrière un bord net qui couvre l'ancien. Jamais deux géants entiers à la fois.
                // Une frappe de plus l'interrompt et le rejoue de là. La première lettre change aussi la taille : alors rien ne glisse, tout est posé.
                HStack(alignment: .bottom, spacing: T.s3) {
                    PosterFit("\(shown.count)", cap: number, slams: false)
                        .id(shown.count).transition(still ? .identity : .inkRise).layoutPriority(1) // un seul bord : l'ancien se couvre pendant que le nouveau se découvre, comme le compte de la Carte
                    PosterFit("\(noun)\nsur \(store.cafes.count)", cap: words, slams: false)
                }
                .animation(nil, value: typed)
                .animation(still ? nil : Motion.change, value: shown.count)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(HomeEdition.cafes(shown.count)), \(says), sur les \(store.cafes.count) du guide").accessibilityAddTraits(.isHeader)
    }

    // MARK: Les filtres

    /// Tous les filtres, ouverts maintenant, puis les envies en un geste. En tête, cochés, ceux qui agissent : on lit lesquels et on les retire d'un toucher.
    private func rail(_ now: Date) -> some View {
        let envies = Envies.available(in: store.cafes)
        let active = filter.tags.sorted { (envies.firstIndex(of: $0) ?? .max, $0) < (envies.firstIndex(of: $1) ?? .max, $1) }
        return HStack(spacing: 0) {
            filtersChip.padding(.leading, T.s4) // hors du défilement : toujours là, avec le nombre de filtres actifs
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: T.s2) {
                        if !active.isEmpty || filter.quartier != nil { HStack(spacing: T.s2) { chosen(active) }.id("actifs").transition(slides) } // vide, il décalait la rangée de 8 pt
                        openChip(now)
                        ForEach(envies.filter { !filter.tags.contains($0) }, id: \.self) { tag in
                            FilterChip(label: Envies.label(tag) ?? tag, on: false) { set { _ = filter.tags.insert(tag) } }.transition(slides)
                        }
                    }
                    .padding(.leading, T.s2).padding(.trailing, T.s4)
                    .accessibilityElement(children: .contain).accessibilityLabel("Filtres") // sur la rangée : posé sur le défilement, il cachait les pastilles à VoiceOver
                }
                .onChange(of: filter) { [filter] now in // le filtre qu'on ajoute se voit
                    if !now.tags.subtracting(filter.tags).isEmpty || now.quartier != filter.quartier { set { proxy.scrollTo("actifs", anchor: .trailing) } }
                }
            }
        }
    }
    /// Très grand texte : une seule commande, puis ce qui est actif. Le reste est dans « Filtres ».
    private func stack(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            filtersChip
            if filter.openNow { openChip(now) }
            chosen(filter.tags.sorted())
        }
        .padding(.horizontal, T.s4)
        .accessibilityElement(children: .contain).accessibilityLabel("Filtres")
    }
    @ViewBuilder private func chosen(_ tags: [String]) -> some View {
        if let q = filter.quartier { FilterChip(label: q, on: true) { set { filter.quartier = nil } }.accessibilityHint("Retire ce filtre").transition(slides) }
        ForEach(tags, id: \.self) { tag in
            FilterChip(label: Envies.label(tag) ?? tag, on: true) { set { filter.tags.remove(tag) } }.accessibilityHint("Retire ce filtre").transition(slides)
        }
    }
    /// Le compte est celui qu'on obtient en touchant : ouverts, avec la recherche et les filtres du moment.
    private func openChip(_ now: Date) -> some View {
        var f = filter; f.openNow = true
        let open = f.apply(to: store.cafes, now: now).count, saved = store.staleSince != nil
        return FilterChip(label: Opens.chip(open, saved: saved), on: filter.openNow) { set { filter.openNow.toggle() } }.accessibilityLabel(Opens.spoken(open, saved: saved))
            .contentTransition(.numericText()) // un autre filtre change son compte : les chiffres roulent, la pastille ne clignote pas
    }
    private var filtersChip: some View {
        FilterChip(label: filtersLabel, on: false, icon: "IconSliders") { AppRouter.shared.show(.filters) }.accessibilityLabel(filtersSpoken).contentTransition(.numericText())
    }

    /// L'ordre de la liste. « Les plus proches » demande la position au toucher ; sans elle, l'ordre ne change pas.
    private var order: some View {
        Menu {
            MenuPick(title: "Par quartier", on: tri == nil) { set { filter.tri = nil } }
            ForEach(Tri.allCases.filter { $0 != .mine || !store.passages.isEmpty }) { way in MenuPick(title: way.label, on: tri == way) { sort(by: way) } }
        } label: { MenuChip(label: tri?.label ?? "Trier", on: tri != nil).dynamicTypeSize(...DynamicTypeSize.accessibility1) }
            .accessibilityLabel("Trier").accessibilityValue(tri?.label ?? "Par quartier")
    }
    private func sort(by tri: Tri) {
        guard tri == .near else { return set { filter.tri = tri } }
        Task {
            guard await store.askPosition() != nil else { return AppRouter.shared.say("Ta position n’est pas disponible. Tu peux l’autoriser dans les réglages de l’iPhone.") }
            set { filter.tri = .near }
        }
    }

    // MARK: Les cafés

    @ViewBuilder private func page(_ shown: [Cafe], _ now: Date) -> some View {
        if store.cafes.isEmpty { starting.padding(.top, T.s5).transition(.identity) }
        else if shown.isEmpty, VisitsNeeded.stops(filter, store) { VisitsNeeded(visits: store.visits, filter: $filter).padding(.top, T.s4).transition(arrives) }
        else if shown.isEmpty { nothing(now).padding(.top, T.s4).transition(.identity) } // la scène a son propre claquement
        else {
            if !flat { closedNote(shown, now).transition(arrives) }
            LazyVStack(alignment: .leading, spacing: 0) {
                CafeFeed(items: items(shown, now), now: now, store: store, rows: rows, named: false, results: flat)
            }
            .overlay(alignment: .top) { if flat { PaperEdge().padding(.horizontal, T.s4) } }
            .padding(.top, !flat ? T.s1 : T.s4)
            .transition(.identity) // ses rangées ont leur propre entrée
            .onAppear { Perf.once("explore-ready") }
        }
    }
    /// Rien d'ouvert : on dit qui ouvre le premier. Sinon la pastille « Ouverts maintenant » porte déjà le compte, et les cafés commencent.
    @ViewBuilder private func closedNote(_ shown: [Cafe], _ now: Date) -> some View {
        if store.staleSince == nil, let text = Feed.closedNote(shown, now: now) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, T.s4).padding(.top, T.s4)
        }
    }

    @ViewBuilder private var starting: some View {
        if store.phase == .failed {
            SceneState(tone: .praline, title: "La liste n’a pas pu être chargée", text: Trouble.now.text, pose: Trouble.now.pose, top: T.s5) {
                Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle(main: true))
            }
        } else { FeedPlaceholder() }
    }
    private func nothing(_ now: Date) -> some View {
        var wide = filter; wide.openNow = false
        let rest = filter.openNow ? wide.apply(to: store.cafes, now: now) : [] // vide : l'heure n'y est pour rien
        let said: (title: String, text: String) = rest.isEmpty ? ("Aucun café ne correspond", filter.advice) : Feed.noneOpen(rest, now: now)
        return SceneState(tone: .praline, title: said.title, text: said.text, pose: .lookout, top: T.s5) {
            Button(filter.clearing) { Haptic.choice(); set { filter = ExploreFilter() } }.buttonStyle(ActStyle(main: true)) // un choix change, comme « Tout effacer » de la feuille
        }
    }
}

/// Rien ne correspond : le conseil et le bouton suivent ce qui agit, la recherche, les filtres ou les deux.
extension ExploreFilter {
    private var searches: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    var advice: String { !searches ? "Retire un filtre pour voir plus de cafés." : active == 0 ? "Essaie un autre nom, une rue ou un quartier." : "Essaie un autre mot ou retire un filtre." }
    var clearing: String { searches && active == 0 ? "Effacer la recherche" : "Tout effacer" }
}

private struct RailGone: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Hors ligne : un billet de papier, le grain qui attend assis sur sa valise, et de quand date la liste.
private struct OfflineSlip: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        HStack(spacing: T.s3) {
            if !size.isAccessibilitySize { GrainView(.waiting).frame(width: 58, height: 58) }
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(T.s3).background(T.paperHi).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
        .accessibilityElement(children: .combine)
    }
}
