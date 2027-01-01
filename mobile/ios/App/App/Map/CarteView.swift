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
    @Environment(\.dynamicTypeSize) private var type
    @FocusState private var searching: Bool
    @State private var chrome = 110.0
    @State private var head = 64.0
    @State private var locating = false
    @State private var refused = false

    var body: some View {
        GeometryReader { g in
            let safe = g.safeAreaInsets, size = CGSize(width: g.size.width, height: g.size.height + safe.top + safe.bottom), top = safe.top + chrome
            let lost = map.backdrop.lost // sans fond, des points isolés ne font pas une carte : la liste prend l'écran, le cadrage attend
            let room = MapRoom(width: size.width, height: size.height, head: head, low: safe.bottom, top: top, lost: lost), zone = room.zone
            let open = room.panel[PanelStep.half.rawValue] - safe.bottom // ce qu'on lit du panneau à mi-hauteur, au-dessus de la barre
            let leads = !lost && size.width >= 350 && type <= (open < ChosenPage.snug ? .large : .xLarge) // sinon le café choisi ouvre la liste : sa page n'y tiendrait pas
            TimelineView(.everyMinute) { tick in
                let now = Clock.now(tick.date), found = filter.apply(to: store.cafes, now: now)
                let list = MapList(found, camera: map.context.camera, zone: zone(map.context.step), chosen: map.context.chosen, me: store.here, plain: lost, now: now)
                let leading = leads && map.context.step == .half && list.chosenHere, folded = map.context.step == .peek && list.chosenHere ? list.chosen : nil
                // Très grand texte, un café choisi en tête de liste : l'en-tête porte son nom au lieu du compte, qui repoussait le lieu et l'état sous la barre.
                let carded = !leads && !lost && type.isAccessibilitySize && map.context.step == .half && list.chosenHere && !found.isEmpty
                let named = folded ?? (carded ? list.chosen : nil)
                let title = store.cafes.isEmpty ? "Les cafés" : named?.shortName ?? list.title, detail: String? = carded ? nil : folded.map { place($0) } ?? (store.staleSince == nil ? list.detail : "Horaires enregistrés")
                let number = named == nil && !store.cafes.isEmpty && list.count > 0 ? list.count : nil
                ZStack(alignment: .bottom) {
                    MapCanvas(cafes: found, visited: map.visited, chosen: list.chosen, here: store.here?.coordinate, model: map) { pick($0, zone) } opened: { at, zoom in
                        Haptic.choice(); searching = false
                        map.go(zone(map.context.step).centering(at.latitude, at.longitude, zoom: min(zoom + 0.5, MapZone.maxZoom)))
                    }
                    .id(map.reloads)
                    // Un seul élément pour VoiceOver : la liste dit chaque café, un regroupement ne les répète pas.
                    .accessibilityElement(children: .ignore).accessibilityLabel("Carte des cafés").accessibilityValue(list.title).accessibilityHint("Tous les cafés sont aussi dans la liste, plus bas")
                    .accessibilitySortPriority(1).accessibilityHidden(lost)
                    if lost || map.context.step == .full { T.crema.allowsHitTesting(lost).accessibilityHidden(true).transition(still ? .identity : .unveil(.bottom)) } // déplié, on lit une liste : pas de lambeau de carte
                    T.crema.frame(height: safe.top).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false).accessibilityHidden(true) // la bande de l'heure, à plat
                    above(now, zone: zone).padding(.top, safe.top).frame(maxHeight: .infinity, alignment: .top).accessibilitySortPriority(2)
                    MapPanel(step: lost ? .constant(.full) : $map.context.step, heights: room.panel, fixed: lost, active: active, number: number, title: title, detail: detail, leading: leading, awayDetail: list.awayDetail, top: AnyHashable([AnyHashable(map.context.chosen), AnyHashable(filter.query), AnyHashable(filter.tags), AnyHashable(toTop)]), head: $head, low: safe.bottom) {
                        if !lost { floating(found, zone) }
                    } rows: { rows(list, found: found, now: now, zone: zone, card: !leads && !lost, titled: carded) } away: { if !found.isEmpty { away(list, now) } } lead: { page(list, now: now, open: open, low: safe.bottom, panel: $0, zone: zone) }
                }
                .onAppear { if Self.laid(zone(.half)) { map.frame(MapModel.Setting(found: found.map(\.route), zone: zone(.half), refit: map.refit), cafes: store.cafes) } }
                .onChange(of: MapModel.Setting(found: found.map(\.route), zone: zone(.half), refit: map.refit)) { now in // la valeur reçue, jamais celles capturées : avant iOS 17, elles datent d'avant le changement
                    if let c = map.context.chosen, !store.cafes.isEmpty, !now.found.contains(c) { map.context.chosen = nil } // filtré : il n'est plus choisi
                    if Self.laid(now.zone) { map.frame(now, cafes: store.cafes) }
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

    /// La première mise en page peut n'avoir encore aucune hauteur : y cadrer poserait le café demandé (« Voir sur la carte ») sous le panneau.
    private static func laid(_ zone: MapZone) -> Bool { zone.width > 0 && zone.height > zone.top + 100 }

    private func set(_ change: () -> Void) { still ? change() : withAnimation(Motion.morph, change) }

    // MARK: Cadrer

    private func pick(_ cafe: Cafe, _ zone: (PanelStep) -> MapZone) {
        Haptic.choice(); searching = false
        set { map.choose(cafe); map.context.step = .half }
        map.go(zone(.half).centering(cafe.lat, cafe.lon, zoom: map.street))
    }

    /// La croix : plus de café choisi, la liste d'ici revient.
    private func leave() { Haptic.choice(); set { map.context.chosen = nil } }

    /// « Outremeuse · 180 m · déjà visité » : où il est, puis à quelle distance.
    private func place(_ cafe: Cafe) -> String { [spot(cafe), reach(cafe)].filter { !$0.isEmpty }.joined(separator: Self.dot) }
    /// L'adresse d'une enseigne et le quartier.
    private func spot(_ cafe: Cafe) -> String { Self.line([cafe.branch, cafe.quartier]) }
    /// La distance depuis toi, et la visite.
    private func reach(_ cafe: Cafe) -> String { Self.line([store.distance(to: cafe), map.visited.contains(cafe.id) ? "déjà visité" : nil]) }
    private static let dot = "\u{00A0}· "
    private static func line(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: dot) }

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

    /// La taille de texte la plus grande de ce qui flotte sur le plan : au-delà, la loupe et « Filtres » le recouvraient.
    private static let over = DynamicTypeSize.accessibility2

    private func above(_ now: Date, zone: @escaping (PanelStep) -> MapZone) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(spacing: T.s2) {
                SearchField(prompt: "Café, rue, quartier…", text: $filter.query, focused: $searching)
                    .dynamicTypeSize(...Self.over)
                    .onSubmit { set { map.context.step = .half }; reveal(zone) }
                TopActions { RootActions() }
            }
            .padding(.horizontal, T.s3)
            rail(now).dynamicTypeSize(...Self.over)
            if map.backdrop.lost {
                HStack(spacing: T.s3) {
                    Text("Fond de carte indisponible").font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Réessayer") { Haptic.action(); map.reload() }.font(.footnote.bold()).frame(minHeight: T.tap).contentShape(Rectangle())
                        .disabled(map.backdrop.trying).opacity(map.backdrop.trying ? 0 : 1).overlay { if map.backdrop.trying { GrainTurn().accessibilityElement(children: .ignore).accessibilityLabel("Nouvel essai") } }
                }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).background(Capsule().fill(T.miel)).padding(.horizontal, T.s3)
                .transition(still ? .identity : .unveil(.top))
            }
        }
        .padding(.top, T.s1).padding(.bottom, T.s1)
        .animation(still ? nil : Motion.change, value: map.backdrop.lost)
        .background(GeometryReader { g in Color.clear.onAppear { chrome = g.size.height }.onChange(of: g.size.height) { chrome = $0 } })
    }

    /// Les mêmes filtres qu'Accueil, dans le même ordre. Les envies, elles, sont dans « Filtres » : la carte garde sa place.
    private func rail(_ now: Date) -> some View {
        let envies = Envies.available(in: store.cafes), on = (Envies.asked.map(\.tag) + envies).filter(filter.tags.contains), n = filter.active
        var opened = filter; opened.openNow = true
        let open = opened.apply(to: store.cafes, now: now).count
        let opens = FilterChip(label: Opens.chip(open, saved: store.staleSince != nil), on: filter.openNow) { set { filter.openNow.toggle() } }
                .accessibilityLabel(Opens.spoken(open, saved: store.staleSince != nil))
        let filters = FilterChip(label: n == 0 ? "Filtres" : "Filtres (\(n))", on: false, icon: "IconSliders") { AppRouter.shared.show(.filters) }
                .accessibilityLabel(n == 0 ? "Filtres" : n == 1 ? "Filtres, 1 actif" : "Filtres, \(n) actifs")
        let big = type.isAccessibilitySize // très grand texte : une seule commande, le reste est dedans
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
        HStack(alignment: .bottom, spacing: 0) {
            MapCredits(active: active, touched: map.touched)
            Spacer(minLength: T.s1)
            if map.context.step != .full {
                Button { around(found, zone) } label: {
                    Group { if locating { GrainTurn(side: 22) } else { KitIcon(.locate, size: 22) } }
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // le rond garde ses 48 : le dessin y tient
                        .foregroundStyle(T.cobalt).frame(width: 48, height: 48).commandSurface(Circle()).contentShape(Circle())
                }
                .buttonStyle(CutPress()).disabled(locating)
                .accessibilityLabel("Autour de moi").accessibilityHint("Montre le café le plus proche. Ta position reste sur l’appareil.")
                .padding(.bottom, T.s2)
                .transition(still ? .identity : .unveil(.bottom))
            }
        }
        .padding(.horizontal, T.s3)
    }

    // MARK: Le café choisi

    @ViewBuilder private func page(_ list: MapList, now: Date, open: Double, low: Double, panel: MapPanelTop, zone: @escaping (PanelStep) -> MapZone) -> some View {
        if let cafe = list.chosen {
            ChosenPage(cafe: cafe, status: cafe.status(at: now), place: place(cafe), spot: spot(cafe), reach: reach(cafe), others: Others(list), open: open, low: low, panel: panel, pick: { pick($0, zone) }, leave: leave)
                .id(cafe.id).transition(still ? .identity : .asymmetric(insertion: .unveil(.bottom), removal: .identity)) // un autre café : sa page monte à la place
        }
    }

    // MARK: Les lignes

    @ViewBuilder private func rows(_ list: MapList, found: [Cafe], now: Date, zone: @escaping (PanelStep) -> MapZone, card: Bool, titled: Bool) -> some View {
        if let since = store.staleSince, !store.refreshing, !map.backdrop.lost { OfflineBanner(text: ExploreView.stale(since)).padding(.horizontal, T.s4).padding(.bottom, T.s3) }
        if store.cafes.isEmpty {
            if store.phase == .failed {
                StateMessage(title: "La liste n’a pas pu être chargée", text: "Vérifie ta connexion, puis réessaie.") { Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle()) }
            } else { RowsWaiting() }
        } else if found.isEmpty, VisitsNeeded.stops(filter, store) { VisitsNeeded(visits: store.visits, filter: $filter)
        } else if found.isEmpty {
            StateMessage(title: filter.active == 0 ? "Aucun café ne correspond" : "Aucun café avec ces filtres", text: filter.advice, pose: .orient) { Button(filter.clearing) { set { filter = ExploreFilter() } }.buttonStyle(ActStyle()) }
        } else {
            if let c = list.chosen, list.chosenHere { if card { ChosenCard(cafe: c, status: c.status(at: now), place: place(c), titled: titled, leave: leave) } else { row(c, now, far: true, chosen: true) } }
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
            CafeRow(cafe: cafe, status: cafe.status(at: now), distance: [far ? store.distance(to: cafe) : nil, map.visited.contains(cafe.id) ? "déjà visité" : nil].compactMap { $0 }.joined(separator: "\u{00A0}· "), zoom: true, chevron: false, street: map.backdrop.lost)
                .background(chosen ? T.paperHi : T.crema)
                .overlay(alignment: .leading) { if chosen { Rectangle().fill(T.cobalt).frame(width: 5) } }
                .overlay(alignment: .bottom) { Hairline().padding(.horizontal, T.s4) }
        }
        .buttonStyle(PressStyle()).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: Le café choisi

/// Les autres cafés d'une page : ceux que la carte montre, sinon ceux d'ailleurs.
private struct Others {
    let title: String, cafes: [Cafe]
    init(_ list: MapList) { title = list.here.isEmpty ? "Ailleurs" : "Aussi ici"; cafes = list.here.isEmpty ? list.elsewhere : list.here }
    var count: String { cafes.count == 1 ? "1 café" : "\(cafes.count) cafés" }
}

/// Le café choisi, à mi-hauteur : sa photo scotchée qui dépasse sur le plan, son nom en affiche, et dessous, déchiré, le bandeau des autres.
private struct ChosenPage: View {
    /// En dessous, petit écran : tout se resserre d'un cran.
    static let snug = 250.0
    let cafe: Cafe, status: OpenStatus, place: String
    /// Le lieu en deux temps, quand une ligne ne suffit pas : le quartier (deux lignes au plus), puis la distance sur la sienne.
    let spot: String, reach: String
    let others: Others
    /// La hauteur lisible à mi-hauteur, au-dessus de la barre.
    let open: Double
    /// Ce que la barre couvre.
    let low: Double
    let panel: MapPanelTop
    let pick: (Cafe) -> Void
    let leave: () -> Void
    private var name: String { cafe.shortName }
    private var tight: Bool { open < Self.snug }
    /// Ce qui reste au nom une fois comptés la poignée, le lieu, l'horaire et le bouton : « Voir le café » ne passe jamais sous la barre.
    private var budget: CGFloat { CGFloat(max(56, min(100, open - (tight ? 162 : 190)))) }

    var body: some View {
        VStack(spacing: tight ? T.s2 : T.s3) {
            HStack(alignment: .top, spacing: tight ? T.s3 : T.s4) {
                photo.padding(.top, MapPanelTop.over - MapPanelTop.photo)
                words.padding(.top, MapPanelTop.over)
            }
            .padding(.leading, 14).padding(.trailing, T.s4)
            .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            .highPriorityGesture(panel.drag) // la photo et « Voir le café » se tirent aussi : un doigt qui glisse n'ouvre pas la fiche
            if !others.cafes.isEmpty { band }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { T.crema.padding(.top, MapPanelTop.over + 4) } // sous la déchirure, ses creux restent ouverts
    }

    private var photo: some View {
        NavigationLink(value: Screen.cafe(cafe.route)) {
            PrintedPhoto(cafe.photo, key: cafe.slug, width: 480, ratio: PhotoFrame.portrait).taped(-3).source(of: cafe.route).frame(width: tight ? 140 : 168)
        }
        .buttonStyle(PressStyle()).accessibilityHidden(true) // « Voir le café » dit la même chose
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHandle().frame(maxWidth: .infinity).padding(.top, T.s2).padding(.bottom, T.s3).contentShape(Rectangle()).onTapGesture(perform: panel.up).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: T.s2) {
                PosterFit(name, cap: cap, budget: budget, slams: false).padding(.trailing, T.tap - T.s2)
                facts
            }
            .frame(maxWidth: .infinity, alignment: .leading) // la croix tient à la marge, quel que soit le nom
            .accessibilityElement(children: .ignore).accessibilityAddTraits([.isHeader, .isSelected])
            .accessibilityLabel([name, place.replacingOccurrences(of: "\u{00A0}· ", with: ", "), status.spoken].filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityValue("Panneau \(panel.step.spoken)").accessibilityHint("Balaie vers le haut ou le bas pour changer sa hauteur")
            .accessibilityAdjustableAction { if $0 == .increment { panel.up() } else { panel.down() } }
            .overlay(alignment: .topTrailing) { LeaveButton(act: leave).offset(x: T.s3, y: -T.s2) }
            NavigationLink(value: Screen.cafe(cafe.route)) { Text("Voir le café") }.buttonStyle(ActStyle(main: true)).padding(.top, tight ? T.s2 : T.s3)
        }
    }
    /// Trop long pour une ligne, à 375 pt surtout : le quartier s'écrit en entier, sur deux lignes s'il le faut, et la distance a la sienne.
    /// Rien ne finit en points de suspension.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !spot.isEmpty { Text(spot).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            if !reach.isEmpty { Text(reach).lineLimit(1) }
        }
    }
    /// 34, ou 24 au-delà de 16 signes.
    private var cap: CGFloat { name.count > 16 ? 24 : tight ? 28 : 34 }

    private var facts: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            if !place.isEmpty {
                ViewThatFits(in: .horizontal) { Text(place).lineLimit(1); stacked }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt)
            }
            OpenLine(status: status, stacked: true) // des horaires gardés sur le téléphone s'y disent « enregistrés »
        }
    }

    /// Au-dessus du tampon de la barre, entre la dernière ligne du bandeau et lui.
    private static let clear: CGFloat = 6

    /// Le bandeau des autres cafés ne passe jamais sous la barre, et chaque photo y garde son nom : la planche entière quand on tire la feuille, sinon
    /// une bande de photos nommées. S'il n'y a pas la place d'une photo de 72 pt et de son nom au-dessus du tampon, il n'y a pas de bandeau du tout,
    /// aplat compris : le papier Crema descend, et les autres cafés restent dans la liste, un geste plus haut. Jamais un Cobalt vide derrière la barre.
    private var band: some View {
        ViewThatFits(in: .vertical) {
            on(sheet)
            on(strip(88)); on(strip(72))
            Color.clear.frame(height: 0).accessibilityHidden(true)
        }
    }
    private func on<Form: View>(_ form: Form) -> some View {
        form.padding(.top, 18).padding(.bottom, low + Self.clear)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { T.cobalt.torn(.top, depth: 10, seed: TornEdge.seed(cafe.slug)) }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: T.s2) {
            PosterText(text: others.title, font: .section).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text(others.count).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(T.crema).padding(.horizontal, T.s4)
    }

    /// La planche : le titre, puis les photos et leurs noms.
    private var sheet: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            heading
            row(tall: OtherCafe.full, named: true)
        }
    }

    /// La bande : le titre et le compte à gauche, les photos et leur nom à droite, sur le reste de la largeur.
    private func strip(_ tall: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                PosterText(text: others.title, font: .section).accessibilityAddTraits(.isHeader)
                Text(others.count).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(T.crema).fixedSize().padding(.leading, T.s4)
            row(tall: tall, named: true, lines: 1)
        }
    }

    /// Une rangée qui glisse. Pas de pile paresseuse : sa hauteur doit se connaître d'avance, c'est elle qui dit si la forme tient (`band`).
    private func row(tall: CGFloat, named: Bool, lines: Int = 2) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: T.s3) { ForEach(others.cafes.prefix(12), id: \.id) { other in OtherCafe(cafe: other, tall: tall, named: named, lines: lines) { pick(other) } } }.padding(.horizontal, T.s4)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Un autre café : sa photo, et son nom dessous quand on tire la feuille. Le toucher le choisit, la carte y va.
private struct OtherCafe: View {
    static let full: CGFloat = 120, height: CGFloat = 164
    let cafe: Cafe
    var tall = OtherCafe.full
    /// Faux : la photo seule. Le nom reste dit.
    var named = true
    /// Dans la bande, le nom tient sur une ligne : la colonne s'élargit pour lui, la photo garde son 4:5.
    var lines = 2
    let act: () -> Void
    private var shot: CGFloat { (tall * PhotoFrame.portrait).rounded() }
    private var wide: CGFloat { lines == 1 ? max(shot, 104) : shot }
    var body: some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: T.s1) {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: 320, ratio: PhotoFrame.portrait).frame(width: shot, height: tall)
                if named { Text(cafe.shortName).font(.footnote.weight(.semibold)).foregroundStyle(T.crema).lineLimit(lines).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(width: wide, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel([cafe.shortName, cafe.branch, cafe.quartier].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint("Le choisit sur la carte")
    }
}

/// La même chose en grand texte, en tête de la liste : une colonne, rien d'incliné.
private struct ChosenCard: View {
    let cafe: Cafe, status: OpenStatus, place: String
    /// L'en-tête du panneau dit déjà le nom : l'action vient tout de suite, puis le lieu et l'état.
    var titled = false
    let leave: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) { if size.isAccessibilitySize { huge } else { grown } }
            .padding(.horizontal, T.s4).padding(.bottom, T.s4).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline().padding(.horizontal, T.s4) }
    }
    /// Très grand texte : le nom et « Voir le café » tiennent dès la mi-hauteur ; le lieu, l'état, puis la photo sur toute la largeur viennent dessous.
    @ViewBuilder private var huge: some View {
        if titled {
            see
            HStack(alignment: .top, spacing: T.s2) { facts.frame(maxWidth: .infinity, alignment: .leading); LeaveButton(act: leave) }
        } else {
            HStack(alignment: .top, spacing: T.s2) { name(48).frame(maxWidth: .infinity, alignment: .leading); LeaveButton(act: leave) }
            see
            facts
        }
        PrintedPhoto(cafe.photo, key: cafe.slug, width: 1080, ratio: PhotoFrame.portrait).source(of: cafe.route).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
    @ViewBuilder private var grown: some View {
        HStack(alignment: .top) {
            PrintedPhoto(cafe.photo, key: cafe.slug, width: 480, ratio: PhotoFrame.portrait).source(of: cafe.route).frame(width: 120).accessibilityHidden(true)
            Spacer(minLength: 0)
            LeaveButton(act: leave)
        }
        VStack(alignment: .leading, spacing: T.s2) {
            name(34)
            facts
        }
        see
    }
    private func name(_ cap: CGFloat) -> some View { PosterFit(cafe.shortName, cap: cap, slams: false).accessibilityAddTraits(.isSelected) }
    private var facts: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if !place.isEmpty { Text(place).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
            OpenLine(status: status, stacked: true)
        }
        .foregroundStyle(T.cobalt)
    }
    private var see: some View { NavigationLink(value: Screen.cafe(cafe.route)) { Text("Voir le café") }.buttonStyle(ActStyle(main: true)) }
}

private struct LeaveButton: View {
    let act: () -> Void
    var body: some View {
        Button(action: act) { KitIcon(.close, size: 20).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
            .buttonStyle(PressStyle()).accessibilityLabel("Fermer").accessibilityHint("Revient à la liste des cafés")
    }
}

/// Les cafés arrivent : deux lignes à leur vraie place, en pointillés, et le grain qui marche si l'attente dure.
private struct RowsWaiting: View {
    private static let widths: [(CGFloat, CGFloat)] = [(150, 210), (190, 170)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Self.widths.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: T.s3) {
                    EmptySlot(.rect).frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: Self.widths[i].0, height: 18); EmptyLine(width: Self.widths[i].1); EmptyLine(width: 110) }.padding(.top, T.s1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, T.s4).padding(.vertical, T.s3)
            }
            .accessibilityHidden(true)
            Waiting(label: "Chargement des cafés").frame(height: 88)
        }
    }
}

/// Les crédits du fond de carte, exigés par leurs licences. Entiers cinq secondes, ou jusqu'au premier geste sur la carte, puis repliés derrière un « i »
/// qui reste là et ouvre les mêmes liens (règle de la Fondation OpenStreetMap, Attribution Guidelines). Au-dessus du panneau, à toutes ses hauteurs.
private struct MapCredits: View {
    /// La Carte est à l'écran : les cinq secondes ne courent pas derrière un autre onglet.
    let active: Bool, touched: Bool
    @State private var folded = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var licences = false
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Menu {
            Link("OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
            Link("OpenMapTiles", destination: URL(string: "https://openmaptiles.org/")!)
            Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org/")!)
            Button("MapLibre Native, licences") { licences = true }
        } label: {
            if folded || touched {
                KitIcon(.info, size: 20).foregroundStyle(T.cobalt).background(Circle().fill(T.crema)).padding(.bottom, T.s1)
                    .frame(width: T.tap, height: T.tap, alignment: .bottomLeading).contentShape(Rectangle())
            } else { whole }
        }
        .dynamicTypeSize(...(size.isAccessibilitySize ? DynamicTypeSize.large : .xLarge)) // en très grand texte, une ligne : elle cachait des épingles. Sinon deux lignes au plus (MapRoom.credits) ; l'appui ouvre la liste en grand
        .accessibilityLabel("Crédits de la carte\u{00A0}: OpenStreetMap, OpenMapTiles, OpenFreeMap")
        .animation(still ? nil : Motion.change, value: folded || touched)
        .task(id: active) { guard active, !folded else { return }; try? await Task.sleep(nanoseconds: 5_000_000_000); if !Task.isCancelled { folded = true } }
        .sheet(isPresented: $licences) { MapLicences() }
    }
    private var whole: some View {
        ViewThatFits(in: .horizontal) {
            Text("© OpenStreetMap · OpenMapTiles · OpenFreeMap").lineLimit(1)
            Text("© OpenStreetMap · OpenMapTiles · OpenFreeMap").fontWidth(.condensed).lineLimit(1) // 375 pt : la même ligne, en lettres étroites, au même corps
            Text("© OpenStreetMap\nOpenMapTiles · OpenFreeMap").lineLimit(2) // plus étroit encore
        }
        .font(.footnote).multilineTextAlignment(.leading).foregroundStyle(T.cobalt)
        .padding(.horizontal, T.s1).background(T.crema).padding(.bottom, T.s1) // au ras de la déchirure, sans cacher d'épingle
        .frame(minHeight: T.tap, alignment: .bottomLeading).contentShape(Rectangle())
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
                .screenTop(back: nil, title: "Licences", plate: .always) {
                    Button { dismiss() } label: { KitIcon(.close, size: 22).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.accessibilityLabel("Fermer")
                }
                .accessibilityAction(.escape) { dismiss() }
        }
        .tint(T.cobalt)
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDragIndicator(.hidden).squareSheet()
        .covering()
    }
}
