import SwiftUI

/// La Carte : le plan cobalt du site en plein écran, la recherche et les filtres d'Accueil par-dessus, et un panneau qui dit ce qu'on a sous les yeux.
struct CarteView: View {
    @ObservedObject var store: ExploreStore
    @Binding var filter: ExploreFilter
    @ObservedObject var map: MapModel
    /// Pour `life` : un autre membre, d'autres ronds. Ceux d'avant s'effacent au départ (forgetMember).
    @ObservedObject var passport: PassportModel
    /// La Carte est l'écran affiché.
    let active: Bool
    let toTop: Int
    let signedIn: Bool
    /// La feuille des filtres est ouverte.
    let filtering: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var searching: Bool
    @State private var chrome = 110.0
    @State private var head = 64.0
    @State private var locating = false
    @State private var refused = false

    var body: some View {
        GeometryReader { g in
            let safe = g.safeAreaInsets, size = CGSize(width: g.size.width, height: g.size.height + safe.top + safe.bottom), top = safe.top + chrome
            let lost = map.backdrop.lost // sans fond, des points isolés ne font pas une carte : la liste prend l'écran, le cadrage attend
            let heights = lost ? Array(repeating: size.height - top, count: 3) : PanelStep.heights(screen: size.height, head: head, low: safe.bottom, top: top + Self.creditsRoom)
            let zone = { (step: PanelStep) in MapZone(width: size.width, height: size.height, top: top, bottom: heights[min(step, .half).rawValue] + Self.creditsRoom) } // déplié, on lit la liste : la vue de référence reste celle de mi-hauteur
            TimelineView(.everyMinute) { tick in
                let now = Clock.now(tick.date), found = filter.apply(to: store.cafes, now: now)
                let list = MapList(found, camera: map.context.camera, zone: zone(map.context.step), chosen: map.context.chosen, me: store.here, plain: lost, now: now)
                ZStack(alignment: .bottom) {
                    MapCanvas(cafes: found, visited: map.visited, chosen: list.chosen, here: store.here?.coordinate, model: map) { pick($0, zone) } opened: { at, zoom in
                        Haptic.choice(); searching = false
                        map.go(zone(map.context.step).centering(at.latitude, at.longitude, zoom: min(zoom + 0.5, MapZone.maxZoom)))
                    }
                    .id(map.reloads)
                    // Un seul élément pour VoiceOver : la liste dit chaque café, un regroupement ne les répète pas.
                    .accessibilityElement(children: .ignore).accessibilityLabel("Carte des cafés").accessibilityValue(list.title).accessibilityHint("Tous les cafés sont aussi dans la liste, plus bas")
                    .accessibilitySortPriority(1).accessibilityHidden(lost)
                    LinearGradient(colors: [T.crema.opacity(0.94), T.crema.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: safe.top + T.s5).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false) // l'heure se lit sur le plan
                    T.crema.opacity(lost || map.context.step == .full ? 1 : 0).allowsHitTesting(lost).accessibilityHidden(true) // déplié, on lit une liste : pas de lambeau de carte
                    above(now, zone: zone).padding(.top, safe.top).frame(maxHeight: .infinity, alignment: .top).accessibilitySortPriority(2)
                    MapPanel(step: lost ? .constant(.full) : $map.context.step, heights: heights, fixed: lost, active: active, title: store.cafes.isEmpty ? "Les cafés" : list.title, detail: store.staleSince.map { $0 == .distantPast ? "Horaires enregistrés" : "Horaires enregistrés le \(ExploreView.stamp($0))" } ?? list.detail, awayDetail: list.awayDetail, top: AnyHashable([AnyHashable(map.context.chosen), AnyHashable(filter.query), AnyHashable(filter.tags), AnyHashable(toTop)]), head: $head, low: safe.bottom) {
                        if !lost { floating(found, zone) }
                    } rows: { rows(list, found: found, now: now, zone: zone) } away: { if !found.isEmpty { away(list, now) } }
                }
                .onAppear { map.frame(MapModel.Setting(found: found.map(\.route), zone: zone(.half), refit: map.refit), cafes: store.cafes) }
                .onChange(of: MapModel.Setting(found: found.map(\.route), zone: zone(.half), refit: map.refit)) { now in // la valeur reçue, jamais celles capturées : avant iOS 17, elles datent d'avant le changement
                    if let c = map.context.chosen, !store.cafes.isEmpty, !now.found.contains(c) { map.context.chosen = nil } // filtré : il n'est plus choisi
                    map.frame(now, cafes: store.cafes)
                }
                .onChange(of: filtering) { on in if active, !on { reveal(zone) } }
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea(.keyboard)
        .background(T.crema.ignoresSafeArea())
        .onChange(of: searching) { on in if on { set { map.context.step = .full } } }
        .onChange(of: toTop) { _ in if active { searching = false; set { map.context.step = .half } } }
        .onChange(of: map.context.step) { _ in AppRouter.shared.dock.open() } // le grain ne suit que la liste dépliée, jamais la carte
        .task { await store.refreshIfOld() }
        .onReceive(AppRouter.shared.dock.$online.dropFirst()) { _ in Task { await store.refreshIfOld() } }
        .task(id: [active && signedIn ? 1 : 0, passport.life]) { if active, signedIn, let seen = await AppRouter.shared.visitedCafes(), !Task.isCancelled { map.visited = seen } else if !signedIn { map.visited = [] } }
        .onChange(of: phase) { now in if now == .active { if map.backdrop.lost { map.reload() }; Task { await store.refreshIfOld() } } }
        .onChange(of: active) { on in if on, map.backdrop.lost { map.reload() } } // revenir sur la Carte vaut un nouvel essai
        .alert("Localisation refusée", isPresented: $refused) {
            Button("Ouvrir les réglages") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
            Button("Pas maintenant", role: .cancel) {}
        } message: { Text("Autorise-la dans les réglages de l’iPhone pour voir les cafés autour de toi. Ta position reste sur l’appareil.") }
    }

    private static let creditsRoom = 48.0
    private func set(_ change: () -> Void) { still ? change() : withAnimation(Motion.morph, change) }

    // MARK: Cadrer

    private func pick(_ cafe: Cafe, _ zone: (PanelStep) -> MapZone) {
        Haptic.choice(); searching = false
        set { map.choose(cafe); map.context.step = .half }
        map.go(zone(.half).centering(cafe.lat, cafe.lon, zoom: map.street))
    }

    /// Recherche validée, ou filtres refermés : si rien de trouvé n'est sous les yeux, la carte y va. Sinon elle ne bouge pas.
    private func reveal(_ zone: (PanelStep) -> MapZone) {
        let found = filter.apply(to: store.cafes, now: Clock.now(Date())) // relu ici : une fermeture de SwiftUI peut garder la liste d'avant la dernière frappe
        if let c = map.context.camera, !found.isEmpty, zone(.half).visible(found, c).isEmpty { showAll(found, zone) }
    }

    private func showAll(_ found: [Cafe], _ zone: (PanelStep) -> MapZone) {
        set { map.context.step = .half }
        if let camera = zone(.half).fitting(found.map(\.coordinate)) { map.go(camera) }
    }

    /// La question du système ne vient qu'ici, au toucher. La position reste sur l'appareil : elle sert à cadrer et à mesurer, rien d'autre.
    private func around(_ found: [Cafe], _ zone: @escaping (PanelStep) -> MapZone) {
        Haptic.action(); locating = true
        Task {
            defer { locating = false }
            guard let here = await store.askPosition() else {
                if AppRouter.locationAllowed { AppRouter.shared.say("Impossible de te trouver pour l’instant. Réessaie dans un instant.") } else { refused = true }
                return
            }
            guard let near = MapList.nearest(found, to: here) else { return AppRouter.shared.say("Aucun café avec ces filtres.") }
            AppRouter.shared.say(near.said)
            guard near.frame else { return }
            set { map.choose(near.cafe, fromHere: true); map.context.step = .half }
            if let camera = zone(.half).fitting([here.coordinate, near.cafe.coordinate], air: 56, maxZoom: 16) { map.go(camera, fromHere: true) }
        }
    }

    // MARK: Au-dessus de la carte

    private func above(_ now: Date, zone: @escaping (PanelStep) -> MapZone) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(spacing: T.s2) {
                SearchField(prompt: "Café, rue, quartier…", text: $filter.query, focused: $searching)
                    .onSubmit { set { map.context.step = .half }; reveal(zone) }
                RootActions().padding(.horizontal, T.s1).commandSurface(Capsule())
            }
            .padding(.horizontal, T.s3)
            rail(now)
            if map.backdrop.lost {
                HStack(spacing: T.s3) {
                    Text("Fond de carte indisponible").font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Réessayer") { Haptic.action(); map.reload() }.font(.footnote.bold()).frame(minHeight: T.tap).contentShape(Rectangle())
                }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).background(Capsule().fill(T.miel)).padding(.horizontal, T.s3)
                .transition(.opacity)
            }
        }
        .padding(.top, T.s1).padding(.bottom, T.s1)
        .animation(Motion.change, value: map.backdrop.lost)
        .background(GeometryReader { g in Color.clear.onAppear { chrome = g.size.height }.onChange(of: g.size.height) { chrome = $0 } })
    }

    /// Les mêmes filtres qu'Accueil, dans le même ordre. Les envies, elles, sont dans « Filtres » : la carte garde sa place.
    private func rail(_ now: Date) -> some View {
        let envies = Envies.available(in: store.cafes), on = (Envies.asked.map(\.tag) + envies).filter(filter.tags.contains), n = filter.active
        var opened = filter; opened.openNow = true
        let open = opened.apply(to: store.cafes, now: now).count
        let opens = FilterChip(label: Opens.chip(open, saved: store.staleSince != nil), on: filter.openNow) { set { filter.openNow.toggle() } }
                .accessibilityLabel(Opens.spoken(open, saved: store.staleSince != nil))
        let filters = FilterChip(label: n == 0 ? "Filtres" : "Filtres (\(n))", on: false, icon: "IconSliders") { AppRouter.shared.sheet = .filters }
                .accessibilityLabel(n == 0 ? "Filtres" : n == 1 ? "Filtres, 1 actif" : "Filtres, \(n) actifs")
        let big = size.isAccessibilitySize // très grand texte : une seule commande, le reste est dedans
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: T.s2) {
                filters; if !big { opens }
                if let q = filter.quartier { FilterChip(label: q, on: true) { set { filter.quartier = nil } }.accessibilityHint("Retire ce filtre") }
                ForEach(on, id: \.self) { tag in FilterChip(label: Envies.label(tag) ?? tag, on: true) { set { filter.tags.remove(tag) } }.accessibilityHint("Retire ce filtre") }
            }
            .padding(.horizontal, T.s3)
            .accessibilityElement(children: .contain).accessibilityLabel("Filtres")
        }
    }

    // MARK: Juste au-dessus du panneau

    private func floating(_ found: [Cafe], _ zone: @escaping (PanelStep) -> MapZone) -> some View {
        HStack(alignment: .bottom, spacing: T.s2) {
            MapCredits()
            Spacer(minLength: 0)
            if map.context.step != .full {
                Button { around(found, zone) } label: {
                    Group { if locating { ProgressView().tint(T.cobalt) } else { Image(systemName: "location.fill").font(.system(size: 18, weight: .bold)) } }
                        .foregroundStyle(T.cobalt).frame(width: 48, height: 48).contentShape(Circle())
                }
                .buttonStyle(PressStyle()).commandSurface(Circle()).disabled(locating)
                .accessibilityLabel("Autour de moi").accessibilityHint("Montre le café le plus proche. Ta position reste sur l’appareil.")
                .padding(.bottom, T.s2)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, T.s3)
    }

    // MARK: Les lignes

    @ViewBuilder private func rows(_ list: MapList, found: [Cafe], now: Date, zone: @escaping (PanelStep) -> MapZone) -> some View {
        if let since = store.staleSince, !store.refreshing, !map.backdrop.lost { OfflineBanner(text: ExploreView.stale(since)).padding(.horizontal, T.s4).padding(.bottom, T.s3) }
        if store.cafes.isEmpty {
            if store.phase == .failed {
                StateMessage(title: "La liste n’a pas pu être chargée", text: "Vérifie ta connexion, puis réessaie.") { Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle()) }
            } else { Waiting(label: "Chargement des cafés").frame(height: 160) }
        } else if found.isEmpty, VisitsNeeded.stops(filter, store) { VisitsNeeded(visits: store.visits, filter: $filter)
        } else if found.isEmpty {
            StateMessage(title: "Aucun café avec ces filtres", text: "Essaie un autre mot ou retire un filtre.") { Button("Tout effacer") { set { filter = ExploreFilter() } }.buttonStyle(ActStyle()) }
        } else {
            if let c = list.chosen, list.chosenHere { row(c, now, far: true, chosen: true) }
            ForEach(list.here, id: \.id) { row($0, now, far: list.fromMe) }
            if list.away > 0 {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(text: "Ailleurs")
                    Spacer()
                    Button("Tout voir") { Haptic.choice(); showAll(found, zone) }.font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.tap)
                        .accessibilityLabel(found.count == 1 ? "Voir le café sur la carte" : "Voir les \(found.count) cafés sur la carte")
                }
                .padding(.horizontal, T.s4).padding(.top, T.s3)
            }
        }
    }
    @ViewBuilder private func away(_ list: MapList, _ now: Date) -> some View {
        if let c = list.chosen, !list.chosenHere { row(c, now, far: true, chosen: true) }
        ForEach(list.elsewhere, id: \.id) { row($0, now, far: list.fromMe) }
    }
    /// `far` : la distance depuis toi. Le café choisi, hors de l'ordre, dit toujours la sienne.
    private func row(_ cafe: Cafe, _ now: Date, far: Bool, chosen: Bool = false) -> some View {
        NavigationLink(value: Screen.cafe(cafe.route)) {
            CafeRow(cafe: cafe, status: cafe.status(at: now), distance: [far ? store.distance(to: cafe) : nil, map.visited.contains(cafe.id) ? "déjà visité" : nil].compactMap { $0 }.joined(separator: " · "), zoom: true, street: map.backdrop.lost)
                .background(chosen ? T.paperHi : T.crema)
                .overlay(alignment: .leading) { if chosen { Rectangle().fill(T.cobalt).frame(width: 5) } }
                .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(PressStyle()).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Les crédits du fond de carte, exigés par leurs licences. Toujours lisibles : ils se tiennent au-dessus du panneau, à toutes ses hauteurs.
private struct MapCredits: View {
    @State private var licences = false
    var body: some View {
        Menu {
            Link("OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
            Link("OpenMapTiles", destination: URL(string: "https://openmaptiles.org/")!)
            Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org/")!)
            Button("MapLibre Native, licences") { licences = true }
        } label: {
            Text("© OpenStreetMap · OpenMapTiles · OpenFreeMap").font(.caption2.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).foregroundStyle(T.cobalt)
                .padding(.horizontal, T.s2).padding(.vertical, T.s1).background(RoundedRectangle(cornerRadius: 14).fill(T.crema.opacity(0.92)))
                .frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // deux lignes au plus (creditsRoom) ; l'appui ouvre la liste en grand
        .accessibilityLabel("Crédits de la carte : OpenStreetMap, OpenMapTiles, OpenFreeMap")
        .sheet(isPresented: $licences) { MapLicences() }
    }
}

/// Le texte joint à MapLibre Native et à ce qu'il embarque, tel que publié avec la version liée (platform/ios/LICENSE.md). En anglais, comme l'original.
/// `files` : ceux du lot, dans l'ordre (Moi, Aide et infos : toute l'app).
struct MapLicences: View {
    var files = ["MapLibre-LICENSE"]
    @Environment(\.dismiss) private var dismiss
    private var parts: [String] { files.compactMap { Bundle.main.url(forResource: $0, withExtension: "txt") }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap { $0.components(separatedBy: "\n\n") } }
    var body: some View {
        let parts = parts
        return NavigationStack {
            ScrollView { LazyVStack(alignment: .leading, spacing: T.s3) { ForEach(parts.indices, id: \.self) { Text(parts[$0]).font(.footnote).foregroundStyle(T.cobalt) } }.padding(T.s4) }
                .background(T.crema.ignoresSafeArea())
                .navigationTitle("Licences").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
        .tint(T.cobalt)
    }
}
