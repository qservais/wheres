import SwiftUI

/// Accueil : la découverte. Où l'on est, une recherche, combien sont ouverts, puis les cafés par quartier, en grand.
struct HomeView: View {
    @ObservedObject var store: ExploreStore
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

    private static let topID = "haut"
    /// Une rangée ramenée en haut se pose sous les filtres, qui restent épinglés.
    private static let underRail = UnitPoint(x: 0, y: 0.09)

    var body: some View {
        TimelineView(.everyMinute) { tick in // un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure
            let now = Clock.now(tick.date), shown = filter.apply(to: store.cafes, now: now)
            let grouped = filter.query.trimmingCharacters(in: .whitespaces).isEmpty && filter.tags.isEmpty && filter.quartier == nil
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: size.isAccessibilitySize ? [] : .sectionHeaders) {
                        SearchField(prompt: "Café, rue, quartier…", text: $filter.query, focused: $searching)
                            .padding(.horizontal, T.s4).padding(.top, T.s2).id(Self.topID)
                        if let since = store.staleSince, !store.refreshing { OfflineBanner(text: ExploreView.stale(since)).padding(.horizontal, T.s4).padding(.top, T.s3) }
                        if store.cafes.isEmpty { starting } else {
                            Section {
                                if shown.isEmpty, VisitsNeeded.stops(filter, store) { VisitsNeeded(visits: store.visits, filter: $filter) } else if shown.isEmpty { nothing(now) } else {
                                    if grouped { closedNote(shown, now: now) } else { headline(shown) }
                                    CafeFeed(items: Feed.items(shown, grouped: grouped, lead: filter.isEmpty, now: now, sortedAt: sortedAt, meters: store.meters(to:)), now: now, store: store, rows: rows, named: !grouped)
                                        .onAppear { Perf.once("explore-ready") }
                                }
                            } header: { if size.isAccessibilitySize { stack(now) } else { rail(now) } }
                        }
                    }
                    .padding(.bottom, T.s5)
                    .background(GrainProbe())
                }
                .modifier(GrainScroll(active: active))
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await store.refresh(); sortedAt = Clock.now() }
                .onChange(of: store.cafes.count) { _ in restore(proxy) }
                .onAppear { DispatchQueue.main.async { restore(proxy) } } // après ShellView, qui rend l'état gardé
                .onChange(of: active) { _ in DispatchQueue.main.async { restore(proxy) } } // relancée sur une fiche ou un autre onglet : la position attend qu'Accueil se montre
                .onChange(of: toTop) { _ in guard active else { return }; if still { proxy.scrollTo(Self.topID, anchor: .top) } else { withAnimation(Motion.morph) { proxy.scrollTo(Self.topID, anchor: .top) } } }
                .onChange(of: filter) { _ in
                    if restored || rows.restore == nil { proxy.scrollTo(Self.topID, anchor: .top) } // d'autres cafés : on les lit depuis le premier
                    else { DispatchQueue.main.async { restore(proxy) } } // le filtre rendu à la relance, avec sa position, une fois ses cafés en place
                }
                #if DEBUG
                .onChange(of: anchor) { step in pilot(step, proxy) }
                #endif
            }
        }
        .background(T.crema.ignoresSafeArea())
        .task { await store.refreshIfOld() }
        .onChange(of: phase) { now in
            guard now == .active else { return }
            sortedAt = Clock.now()
            Task { await store.refreshIfOld() }
        }
    }

    private func restore(_ proxy: ScrollViewProxy) {
        // L'écran du moment, pas celui que cette vue a reçu : au lancement, la fiche gardée se pose juste après l'apparition d'Accueil.
        guard !restored, AppRouter.shared.nav.tab == .home, AppRouter.shared.path.isEmpty, !store.cafes.isEmpty else { return }
        if let top = rows.restore { proxy.scrollTo(top, anchor: Self.underRail) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { restored = true; rows.restore = nil } // le temps que le filtre gardé arrive à son tour
    }

    private func set(_ change: () -> Void) { still ? change() : withAnimation(Motion.change, change) }

    /// Ce qui compte tout de suite reste épinglé sous la barre : tous les filtres, ouverts maintenant, puis les envies en un geste.
    private func rail(_ now: Date) -> some View {
        // En tête, cochés, ceux qui agissent : on lit lesquels et on les retire d'un toucher.
        let envies = Envies.available(in: store.cafes), active = filter.tags.sorted { (envies.firstIndex(of: $0) ?? .max, $0) < (envies.firstIndex(of: $1) ?? .max, $1) }
        return HStack(spacing: 0) {
        filtersChip.padding(.leading, T.s4).padding(.vertical, T.s2) // hors du défilement : toujours là, avec le nombre de filtres actifs
        ScrollViewReader { proxy in ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: T.s2) {
                if !active.isEmpty || filter.quartier != nil { HStack(spacing: T.s2) { // vide, il décalait la rangée de 8 pt
                    if let q = filter.quartier { FilterChip(label: q, on: true) { set { filter.quartier = nil } }.accessibilityHint("Retire ce filtre") }
                    ForEach(active, id: \.self) { tag in FilterChip(label: Envies.label(tag) ?? tag, on: true) { set { filter.tags.remove(tag) } }.accessibilityHint("Retire ce filtre") }
                }
                .id("actifs") }
                openChip(now)
                ForEach(envies.filter { !filter.tags.contains($0) }, id: \.self) { tag in
                    FilterChip(label: Envies.label(tag) ?? tag, on: false) { set { _ = filter.tags.insert(tag) } }
                }
            }
            .padding(.leading, T.s2).padding(.trailing, T.s4).padding(.vertical, T.s2)
            .accessibilityElement(children: .contain).accessibilityLabel("Filtres") // sur la rangée : posé sur le défilement, il cachait les pastilles à VoiceOver
        }
        .onChange(of: filter) { [filter] now in if !now.tags.subtracting(filter.tags).isEmpty || now.quartier != filter.quartier { set { proxy.scrollTo("actifs", anchor: .trailing) } } } // le filtre qu'on ajoute se voit
        }
        }
        .background(T.crema)
    }

    /// Très grand texte : les deux commandes l'une sous l'autre, entières, puis ce qui est actif. Les envies sont dans « Filtres ».
    private func stack(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            filtersChip; openChip(now)
            if let q = filter.quartier { FilterChip(label: q, on: true) { set { filter.quartier = nil } }.accessibilityHint("Retire ce filtre") }
            ForEach(filter.tags.sorted(), id: \.self) { tag in FilterChip(label: Envies.label(tag) ?? tag, on: true) { set { filter.tags.remove(tag) } }.accessibilityHint("Retire ce filtre") }
        }
        .padding(.horizontal, T.s4).padding(.vertical, T.s2)
        .accessibilityElement(children: .contain).accessibilityLabel("Filtres")
    }

    /// Le compte est celui qu'on obtient en touchant : ouverts, avec la recherche et les filtres du moment.
    private func openChip(_ now: Date) -> some View {
        var f = filter; f.openNow = true
        let open = f.apply(to: store.cafes, now: now).count
        return FilterChip(label: open == 0 ? "Ouverts maintenant" : "Ouverts maintenant · \(open)", on: filter.openNow) { set { filter.openNow.toggle() } }
            .accessibilityLabel("Ouverts maintenant, \(open) \(open < 2 ? "café" : "cafés")")
    }
    private var filtersChip: some View {
        let n = filter.active
        return FilterChip(label: n == 0 ? "Filtres" : "Filtres (\(n))", on: false, icon: "IconSliders") { AppRouter.shared.sheet = .filters }
            .accessibilityLabel(n == 0 ? "Filtres" : n == 1 ? "Filtres, 1 actif" : "Filtres, \(n) actifs")
    }

    /// Rien d'ouvert : on dit qui ouvre le premier. Sinon la pastille « Ouverts maintenant » porte déjà le compte, et les cafés commencent.
    @ViewBuilder private func closedNote(_ shown: [Cafe], now: Date) -> some View {
        if let text = Feed.closedNote(shown, now: now) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, T.s4).padding(.top, T.s2)
        }
    }

    private func headline(_ shown: [Cafe]) -> some View {
        let one = shown.count == 1, open = one ? "ouvert en ce moment" : "ouverts en ce moment", fits = one ? "correspond" : "correspondent"
        let alone = filter.active == 1 && filter.query.trimmingCharacters(in: .whitespaces).isEmpty
        let says = !filter.openNow ? fits : alone ? open : one ? "correspond et est ouvert" : "correspondent et sont ouverts"
        return VStack(alignment: .leading, spacing: 2) {
            Text((shown.count == 1 ? "1 café" : "\(shown.count) cafés").poster).font(.poster).minimumScaleFactor(0.6)
            Text("\(says), sur les \(store.cafes.count) du guide").font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var starting: some View {
        if store.phase == .failed {
            StateMessage(title: "La liste n’a pas pu être chargée", text: "Vérifie ta connexion, puis réessaie.", drawing: "Pluie") {
                Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle())
            }
            .padding(.top, T.s6)
        } else { FeedPlaceholder() }
    }

    private func nothing(_ now: Date) -> some View {
        var wide = filter; wide.openNow = false
        let said = filter.openNow ? Feed.noneOpen(wide.apply(to: store.cafes, now: now), now: now) : ("Aucun café ne correspond", "Essaie un autre mot ou retire un filtre.")
        return StateMessage(title: said.0, text: said.1, drawing: "Vide") {
            Button("Tout effacer") { set { filter = ExploreFilter() } }.buttonStyle(ActStyle())
        }
        .padding(.top, T.s6)
    }

    #if DEBUG
    /// Pilote (`-WCScript`) : « scroll:<slug> », « scroll:filtres », « scroll:recherche ».
    private func pilot(_ step: String?, _ proxy: ScrollViewProxy) {
        guard let step, active else { return }
        if step == "filtres" { AppRouter.shared.sheet = .filters } else if step == "recherche" { searching = true }
        else if let cafe = store.cafes.first(where: { $0.slug == step }) {
            let items = Feed.items(filter.apply(to: store.cafes, now: Clock.now()), grouped: filter.query.isEmpty && filter.tags.isEmpty && filter.quartier == nil, lead: filter.isEmpty, now: Clock.now(), sortedAt: sortedAt, meters: store.meters(to:))
            let row = items.first { if case .row(let r) = $0 { return r.contains { $0.id == cafe.id } } else { return $0.id == cafe.id } }
            if let row { withAnimation(.easeInOut(duration: 1.2)) { proxy.scrollTo(row.id, anchor: Self.underRail) } }
        }
        AppRouter.shared.anchor = nil
    }
    #endif
}

/// Une envie ou un quartier, ouverts depuis Accueil ou une fiche : mêmes cartes, un titre, et le retour rend l'écran d'où l'on vient.
struct ListScreen: View {
    let list: ListFilter
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @State private var sortedAt = Clock.now()
    @State private var rows = RowTracker()

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let now = Clock.now(tick.date), shown = list.filter.apply(to: store.cafes, now: now), open = shown.filter { $0.status(at: now).isOpen }.count
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { // le titre reste mesurable, même loin : hors de la pile paresseuse
                    VStack(alignment: .leading, spacing: 2) {
                        PageTitle(text: list.title)
                        Text((shown.count == 1 ? "1 café" : "\(shown.count) cafés") + (open == 0 ? "" : open == 1 ? ", 1 ouvert" : ", \(open) ouverts")).font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s4)
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    LazyVStack(alignment: .leading, spacing: 0) {
                    if shown.isEmpty {
                        StateMessage(title: "Rien ici pour le moment", text: store.cafes.isEmpty ? "La liste n’est pas encore chargée." : "Aucun café ne correspond.", drawing: "Vide") { EmptyView() }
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
        .modifier(PageBar(title: list.title))
    }
}
