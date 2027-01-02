import Combine
import SwiftUI

/// La fiche d'un café, l'affiche déchirée sur une photo. L'ordre est celui où l'on décide devant la porte : le lieu, son nom, s'il est ouvert, où il
/// est, y aller ou tamponner, le bon qu'on peut présenter. Puis trois vues sous des intercalaires qui restent à portée : Infos, Les prix, Journal
/// (App/Fiche/).
/// Elle s'affiche tout de suite avec ce que la liste sait ; le détail la complète quand il arrive.
struct CafeView: View {
    let route: CafeRoute
    /// Cœur et signet, partagés avec les autres fiches ouvertes de ce café.
    @ObservedObject var member: CafeMember
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var detail: CafeDetail?
    /// Le détail ne répond pas : la fiche tient avec la liste, et les horaires affichés sont ceux gardés.
    @State private var failed = false
    @State private var going = false
    /// Le détail a été relu depuis l'ouverture de cet écran : son état d'ouverture vaut d'être montré même s'il vieillit entre deux relectures.
    @State private var checked = false
    @State private var page = 0
    /// La vue choisie (« Infos », « Les prix ») : gardée tant que la fiche est dans la pile, donc au retour d'une liste, du site ou de l'arrière-plan.
    @State private var tab = FicheTab.infos
    /// Le dernier état connu du téléphone, noté par l'Accueil (HomeView) : un oui ou un non, rien du membre.
    @AppStorage("wc.accueil.membre") private var wasMember = HomeView.seen
    @State private var positions = FicheScroll()
    @State private var scroll = ScrollHandle()
    /// La recherche dans la carte : gardée d'une vue à l'autre.
    @State private var menuQuery = ""
    /// La photo a quitté le haut de l'écran : le bandeau Cobalt compact prend sa place, avec le nom du café.
    @State private var pastPhoto = false
    /// Une photo est ouverte en grand.
    @State private var looking = false
    /// Une vue a été choisie depuis l'arrivée : la suivante se découvre au lieu d'être déjà là.
    @State private var picked = false
    @State private var frame = HeroMemo()
    @Namespace private var lens
    @Environment(\.photoFlight) private var flight
    @Environment(\.dockApart) private var apart
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let cafe = store.cafe(route)?.merged(with: detail?.cafe) ?? detail?.cafe.standalone {
                fiche(cafe, detail)
            } else if failed {
                gone
            } else {
                Waiting(label: "Chargement de la fiche").frame(maxHeight: .infinity)
            }
        }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: store.cafe(route)?.shortName ?? detail?.cafe.shortName ?? "Café", tone: pastPhoto ? .cobalt : nil, plate: .never, room: true, leave: leave).environment(\.topCompact, true) // le retour reste rond : la pilule couvrirait l'enseigne
        .task(id: route) {
            detail = store.knownDetail(route)
            while !Task.isCancelled { // un écran resté ouvert : l'état du serveur se relit dès qu'il a deux minutes
                await reload()
                let wait = detail?.generatedAt.map { $0.addingTimeInterval(121).timeIntervalSinceNow } ?? 60
                try? await Task.sleep(nanoseconds: UInt64(max(5, min(wait, 121)) * 1_000_000_000))
            }
        }
        // Elle s'ouvre ou redevient l'écran affiché (retour, onglet, site), on apprend qui regarde, ou une relecture est demandée : l'état a pu changer
        // ailleurs. Une seule série d'essais à la fois : la nouvelle remplace l'ancienne.
        .task(id: [onScreen, router.signedIn, router.rereads] as [AnyHashable]) { if onScreen { await member.follow() } }
        .task(id: router.wish) { await member.resume() }
        .onChange(of: router.sheet == nil) { shut in if shut, onScreen { router.reread() } } // un tampon vient peut-être d'entrer au journal
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if onScreen { router.reread() } }
        // Le réseau s'en va ou revient : on le sait tout de suite, sans attendre la relecture suivante. « Tamponner » se retire ou revient avec lui.
        .onReceive(router.dock.$online.removeDuplicates().dropFirst()) { _ in if onScreen { Task { await reload(force: true) } } }
        .onChange(of: phase) { now in
            guard now == .active, failed || detail?.isStale(at: Date()) != false else { return }
            checked = false // pas d'« Ouvert jusqu’à 18h » périmé pendant la relecture
            Task { await reload() }
        }
    }


    /// Avant iOS 18, la photo repart à sa place dans la liste ; ensuite, c'est le zoom du système.
    private var leave: (() -> Void)? {
        guard let flight else { return nil }
        return { flight.back(route) { if router.path.last == .cafe(route) { router.path.removeLast() } else { dismiss() } } }
    }

    /// La hauteur des intercalaires collés sous le bandeau.
    @State private var segRoom: CGFloat = 56
    /// La hauteur de la tête et de ce qui se décide (HeroHeight.fold).
    @State private var natural: CGFloat = 0
    /// L'état, l'adresse, les actions, l'empreinte du jour et le bon, à leur place dans la page (HeroHeight.rests).
    @State private var stateAt = CGRect.zero
    @State private var placeAt = CGRect.zero
    @State private var noteAt = CGRect.zero // la panne, ou « fermé pour de bon »
    @State private var actAt = CGRect.zero
    @State private var stampAt = CGRect.zero
    @State private var bonAt = CGRect.zero

    /// `force` : demandée au doigt, ou le réseau vient de changer ; on relit même une fiche encore fraîche.
    private func reload(force: Bool = false) async {
        guard force || failed || detail?.isStale(at: Date()) != false else { return }
        if let fresh = await store.detail(route) { detail = fresh; failed = false; SansPrix.note(fresh.cafe.id, priced: Self.priced(fresh)) } else if !Task.isCancelled { failed = true }
        checked = true
        await store.refreshIfOld() // les horaires affichés viennent de la liste : jamais plus de cinq minutes de retard
        // Le site répond qu'il ne connaît pas ce café (404, pas une panne) et la liste non plus. V2 : c'était une autre page du site. V3 : la fiche le dit.
        if !AppRouter.isV3, store.absent.contains(route), store.cafe(route) == nil { router.notACafe(route) }
    }

    /// Commandes de démonstration du pilote, absentes d'une app publiée : « act:fav » (signet), « act:like » (cœur), « demo:actifs » (cœur et signet actifs à
    /// l'affichage, sans rien écrire sur le site), « demo:echec » (le message d'échec), « y:600 » (défiler), « act:photo » (la photo en grand), « cherche:latte » (la carte).
    private func debug(_ id: String, _ cafe: Cafe) -> Bool {
        #if DEBUG
        if id == "act:fav" { if Debug.mayWrite(id) { member.keep(cafe) }; return true }
        if id == "act:like" { if Debug.mayWrite(id) { member.like(cafe) }; return true }
        if id == "act:photo" { return true } // écouté plus bas : il arrive parfois avant la fiche
        if id == "act:bon" { if let bon = member.bon { present(bon) }; return true }
        if id.hasPrefix("y:"), let y = Double(id.dropFirst(2)) { scroll.go(to: y, animated: true); return true }
        if id.hasPrefix("cherche:") { menuQuery = String(id.dropFirst(8)); return true }
        if id.hasPrefix("photo:"), let n = Int(id.dropFirst(6)) { withAnimation(Motion.page) { page = n }; return true }
        if id == "demo:actifs" { member.liked = true; member.likes = (member.likes ?? 0) + 1; member.favorite = true; return true }
        if id == "demo:echec" { router.say("Impossible pour le moment. Réessaie."); return true }
        #endif
        return false
    }

    /// Les horaires sont dans « Infos » : on y revient d'abord, puis on défile une fois la vue en place.
    private func showHours(_ proxy: ScrollViewProxy) {
        if tab != .infos { pick(.infos) }
        Task { try? await Task.sleep(nanoseconds: 100_000_000); bring("horaires", proxy) }
    }

    /// Amène une partie sous le sélecteur, avec un peu d'air : son scotch ne touche pas l'intercalaire.
    private func bring(_ id: String, _ proxy: ScrollViewProxy) {
        if let view = scroll.view, scroll.pin > scroll.y + Double(view.bounds.height) { // trop bas pour être déjà dessinée (très grand texte) : on s'en approche d'abord
            scroll.go(to: scroll.pin)
            DispatchQueue.main.async { bring(id, proxy) }
            return
        }
        let under = UnitPoint(x: 0, y: Double((size.isAccessibilitySize ? 0 : segRoom) + T.s3) / Double(max(1, scroll.view.map { $0.bounds.height - $0.adjustedContentInset.top - $0.adjustedContentInset.bottom } ?? 700)))
        if still { proxy.scrollTo(id, anchor: under) } else { withAnimation(Motion.morph) { proxy.scrollTo(id, anchor: under) } }
        Task { try? await Task.sleep(nanoseconds: 450_000_000); scroll.look() } // arrivé : le bandeau compact suit, même si le déplacement s'est fait sans bruit
    }

    /// Ce que le lien demandait en plus de la fiche (CafeAsk), une seule fois.
    private func answer(_ cafe: Cafe, _ proxy: ScrollViewProxy) {
        guard let asked = router.asked, asked.route == route, onScreen else { return }
        router.asked = nil
        switch asked.what {
        case .stamp: router.stamp(cafe)
        case .tab(let wanted): // le journal attend de savoir qui regarde ; jusque-là, les infos
            tab = wanted
            if wanted != .infos, hasJournal || wanted != .journal { Task { try? await Task.sleep(nanoseconds: 300_000_000); uncover(from: scroll.y) } }
        case .reviews: tab = .infos; Task { try? await Task.sleep(nanoseconds: 300_000_000); bring("avis", proxy) } // la fiche se pose d'abord
        }
    }

    /// Une autre vue : elle reprend où on l'avait laissée (FicheScroll), et se montre.
    private func pick(_ new: FicheTab) {
        guard new != tab else { return uncover(from: scroll.y) } // « Voir ma visite », la fiche remontée en haut
        let y = positions.change(from: tab, to: new, y: scroll.y, pin: scroll.pin)
        picked = true; tab = new
        DispatchQueue.main.async { scroll.go(to: y); uncover(from: y) }
    }
    /// En haut de la fiche, les intercalaires touchent presque la barre basse : la vue choisie s'ouvrirait hors de l'écran. La page monte alors jusqu'à elle.
    private func uncover(from y: Double) {
        guard let view = scroll.view else { return }
        let room = Double(view.bounds.height - view.adjustedContentInset.top - view.adjustedContentInset.bottom)
        if scroll.pin - y > room * 0.4 { scroll.go(to: scroll.pin, animated: !still) }
    }

    private func present(_ bon: Bon) { router.visit(bon.count > 1 ? ShopScreen.bons.site : bon.path) }
    private func look(_ n: Int) { Haptic.choice(); page = n; looking = true }

    private var onScreen: Bool { router.shows(route) }
    /// Tant que le site n'a pas dit qui regarde, le dernier état connu vaut : l'intercalaire d'un membre garde sa place, un invité n'en voit pas.
    private var hasJournal: Bool { router.signedIn ?? wasMember }

    /// Un seul calcul pour les deux écrans : celui d'Accueil, sur la même liste (le serveur y a mis les jours fériés incertains), au même instant.
    /// Hors de la liste : ce que dit le serveur, et rien tant qu'il n'a pas répondu.
    private func status(at now: Date) -> OpenStatus? {
        if let listed = store.cafe(route) {
            guard failed else { return listed.status(at: now) }
            var kept = listed
            kept.stale = true // la fiche ne se relit plus : l'horaire se dit, le présent ne s'affirme pas, même si la liste a moins de cinq minutes
            return kept.status(at: now)
        }
        if failed { return .unsure }
        guard let detail, checked || !detail.isStale(at: Date()) else { return nil }
        return detail.serverStatus
    }

    @ViewBuilder private var gone: some View {
        ScrollView {
            if store.absent.contains(route) {
                StateMessage(title: "Fiche introuvable", text: "Ce café n’est plus dans le guide.", pose: .lookout) { home }
            } else {
                StateMessage(title: "La fiche n’a pas pu être chargée", text: Trouble.now.text, pose: Trouble.now.pose) {
                    Button("Réessayer") { Task { await reload() } }.buttonStyle(ActStyle(main: true))
                    home
                }
            }
        }
        .padding(.top, T.s4)
    }
    private var home: some View { Button(AppRouter.isV3 ? "Revenir à l’accueil" : "Revenir à Explorer") { router.backToExplore() }.buttonStyle(ActStyle()) }

    // MARK: La fiche

    private func fiche(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let photos = Self.photos(cafe, d), closed = cafe.status == "closed"
        let tabs = FicheTab.available(closed: closed, signedIn: hasJournal)
        let on = tabs.contains(tab) ? tab : .infos // déconnecté sur le journal : retour aux infos
        return GeometryReader { screen in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: size.isAccessibilitySize ? [] : .sectionHeaders) {
                        VStack(alignment: .leading, spacing: 0) {
                            hero(cafe, d, photos, screen)
                                .background(GeometryReader { g in Color.clear.onAppear { scroll.edge = g.size.height }.onChange(of: g.size.height) { scroll.edge = $0 } })
                            decide(cafe, d, proxy, screen).padding(.horizontal, T.s4).padding(.top, T.s1).padding(.bottom, T.s2)
                        }
                        .background(GeometryReader { g in Color.clear.onAppear { natural = g.size.height }.onChange(of: g.size.height) { natural = $0 } })
                        // Un bon, une empreinte du jour, une panne : ce qui se décide s'allonge, et la barre tomberait au milieu des intercalaires. Ils
                        // tiennent entiers au-dessus de la barre, ou ils commencent sous le premier écran : décalés à l'image, remontés au premier geste, et redescendus tout en haut.
                        .background(GeometryReader { g in Color.clear.onAppear { scroll.pin = g.size.height }.onChange(of: g.size.height) { scroll.pin = $0 } })
                        Section {
                            view(on, cafe, d, photos, proxy).id(on).modifier(Unrolled(plays: picked))
                                .modifier(RisesWithScroll(start: scroll.start, rest: rest(screen, strip: tabs.count > 1, infos: on == .infos)))
                                .frame(maxWidth: .infinity, minHeight: tabs.count > 1 ? max(0, screen.size.height - segRoom) : nil, alignment: .topLeading) // une vue courte garde les intercalaires en haut
                        } header: {
                            if tabs.count > 1 { strip(tabs, on, priced: d.map { Self.priced($0) } ?? !SansPrix.has(cafe.id)).modifier(RisesWithScroll(start: scroll.start, rest: folded(screen))) }
                        }
                    }
                    .coordinateSpace(name: FirstScreen.page).environment(\.firstScreen, first(screen))
                    .background(GrainProbe()).background(ScrollProbe(handle: scroll))
                }
                .modifier(GrainScroll(active: router.path.last == .cafe(route)))
                .scrollDismissesKeyboard(.immediately)
                .onAppear { answer(cafe, proxy) }
                .onChange(of: router.asked) { _ in answer(cafe, proxy) }
                .onChange(of: router.anchor) { id in // pilote de debug : « vue:prix », « act:fav », « demo:actifs », ou une partie à amener en haut
                    guard let id, !id.hasPrefix("feuille:"), router.path.last == .cafe(route) else { return }
                    if id.hasPrefix("vue:") { if let new = FicheTab(rawValue: String(id.dropFirst(4))) { pick(new) } } else if id == "act:horaires" { showHours(proxy) }
                    else if !debug(id, cafe) { bring(id, proxy) }
                    DispatchQueue.main.async { router.anchor = nil }
                }
            }
        }
        .overlay(alignment: .top) { compact(cafe) }
        .fullScreenCover(isPresented: $looking) { Visionneuse(photos: photos, name: cafe.shortName, key: cafe.slug, page: $page).covering().modifier(LensOpen(space: lens, still: still)).onDisappear { ClockCover.shared.up = false } }
        .onChange(of: looking) { ClockCover.shared.up = $0 } // elle masque l'heure : la fiche Cobalt dessous ne la redemande pas
        #if DEBUG
        .onReceive(AppRouter.shared.$anchor) { if $0 == "act:photo", !photos.isEmpty { looking = true } }
        #endif
        .onAppear { scroll.passed = { pastPhoto = $0 }; scroll.look() }
        .onAppear { Perf.mark("fiche-ready \(cafe.slug)") }
    }

    /// La photo commence sous l'heure : elle remonte dans la place que les commandes réservent.
    private func hero(_ cafe: Cafe, _ d: CafeDetail?, _ photos: [FichePhoto], _ screen: GeometryProxy) -> some View {
        let width = screen.size.width, whole = screen.size.height + screen.safeAreaInsets.top + screen.safeAreaInsets.bottom
        let clock = max(0, screen.safeAreaInsets.top - HeroHeight.bar), shape = frame.shape(photos: photos)
        let height = HeroHeight.visible(width: width, screen: whole, clock: clock, huge: size.isAccessibilitySize)
        let budget = HeroHeight.budget(words: cafe.shortName.contains(" "), photo: height, screen: whole, clock: clock)
        return FicheHero(cafe: cafe, detail: d, route: route, photos: photos, budget: budget, height: height, focus: shape.focus(width: width, visible: height), member: member, signedIn: router.signedIn, page: $page, space: lens, settled: frame.settled, look: look)
            .padding(.top, -HeroHeight.bar)
            .onDisappear { frame.settled = true }
    }

    private func first(_ screen: GeometryProxy) -> FirstScreen {
        let space = frame.space(room: screen.size.height, below: screen.safeAreaInsets.bottom)
        return FirstScreen(room: space.room, below: space.below)
    }
    /// Ce dont les intercalaires descendent à l'ouverture, quand la barre les couperait.
    private func folded(_ screen: GeometryProxy) -> CGFloat { rests(screen)[6] }
    /// L'état, l'adresse, les actions, l'empreinte du jour, le bon, les intercalaires : ce que la barre couperait descend, et remonte avec eux au premier geste.
    private func rests(_ screen: GeometryProxy) -> [CGFloat] {
        let space = first(screen)
        let told = size.isAccessibilitySize ? [.zero, .zero, .zero, .zero] : [stateAt, placeAt, noteAt, actAt] // très grand texte : ils sont plus hauts que l'écran, la page défile
        return HeroHeight.rests((told + [stampAt, bonAt]).map { ($0.minY, $0.height) }, block: natural, strip: segRoom, room: space.room, below: space.below).map { $0 > 0 ? $0 + T.s2 : 0 } // un peu d'air : posé au ras du bord, le haut des lettres dépassait
    }
    /// Une pièce du premier écran : mesurée hors du décalage, à sa place.
    private func piece<V: View>(_ rest: CGFloat, at spot: Binding<CGRect>, @ViewBuilder _ content: () -> V) -> some View {
        content().modifier(RisesWithScroll(start: scroll.start, rest: rest))
            .background(GeometryReader { g in let at = g.frame(in: .named(FirstScreen.page)); Color.clear.onAppear { spot.wrappedValue = at }.onDisappear { spot.wrappedValue = .zero }.onChange(of: at) { spot.wrappedValue = $0 } })
    }
    /// Ce dont le contenu descend : avec les intercalaires, ou seul quand la barre couperait la première rangée d'Infos (son écart, une pastille, un peu d'air).
    private func rest(_ screen: GeometryProxy, strip: Bool, infos: Bool) -> CGFloat {
        let along = strip ? folded(screen) : 0, space = first(screen)
        guard along == 0, infos, natural > 0, !apart else { return along }
        return HeroHeight.push(top: natural + (strip ? segRoom : 0), height: T.s5 + T.tap + T.s2, room: space.room, below: space.below, clear: true)
    }

    private static func priced(_ d: CafeDetail) -> Bool { d.cafe.menu.map { $0.priced == true } ?? true }
    private func strip(_ tabs: [FicheTab], _ on: FicheTab, priced: Bool) -> some View {
        FicheTabs(items: tabs.map { ($0, $0.label(priced: priced)) }, on: on, pick: pick)
            .background(GeometryReader { g in Color.clear.onAppear { segRoom = g.size.height }.onChange(of: g.size.height) { segRoom = $0 } }) // ils grandissent avec le texte
    }

    /// Le bandeau compact descend de sous l'heure quand la photo est passée. Posé dans la place des commandes, au-dessus de ce cadre.
    private func compact(_ cafe: Cafe) -> some View {
        CompactBand(cafe: cafe, member: member, signedIn: router.signedIn)
            .modifier(Unveil(p: pastPhoto ? 1 : 0, from: .top))
            .animation(still ? nil : Motion.change, value: pastPhoto)
            // L'aplat, lui, est là d'un coup : à cet instant le Cobalt du nom passe dessous, rien ne saute, et aucune ligne de la page ne se lit plus
            // entre la bande de l'heure et les intercalaires pendant que le nom se découvre.
            .background { if pastPhoto { T.cobalt } }
            .allowsHitTesting(pastPhoto).accessibilityHidden(!pastPhoto)
            .offset(y: -HeroHeight.bar)
    }

    /// Avant le détail : la photo de la liste, déjà en mémoire. Elle reste dessous le temps que la grande arrive.
    private static func photos(_ cafe: Cafe, _ d: CafeDetail?) -> [FichePhoto] {
        let first: (url: URL?, others: [URL])? = AppRouter.isV3 ? cafe.photo?.sizes(1080) : (Site.media(cafe.photo?.thumb ?? cafe.photo?.url), [])
        let known = [first?.url].compactMap { $0 } + (first?.others ?? [])
        let all: [FichePhoto] = (d?.cafe.photos ?? []).enumerated().compactMap { i, p in
            guard let url = Site.media(p.large ?? p.url) else { return nil }
            let thumb = Site.media(p.thumb), alt = p.alt.flatMap { $0.isEmpty ? nil : $0 }
            return FichePhoto(url: url, others: i == 0 ? known : [thumb].compactMap { $0 }, full: Site.media(p.url), alt: alt, thumb: thumb, by: FichePhoto.credit(p.author, p.platform), focal: p.point ?? (i == 0 ? cafe.photo?.point : nil))
        }
        guard all.isEmpty else { return all }
        return [first?.url].compactMap { $0 }.map { FichePhoto(url: $0, others: first?.others ?? [], full: Site.media(cafe.photo?.url), alt: cafe.photo?.alt, focal: cafe.photo?.point) }
    }

    @ViewBuilder private func view(_ tab: FicheTab, _ cafe: Cafe, _ d: CafeDetail?, _ photos: [FichePhoto], _ proxy: ScrollViewProxy) -> some View {
        switch tab {
        case .infos:
            VStack(alignment: .leading, spacing: T.s5) {
                FicheInfos(cafe: cafe, detail: d, photos: photos, member: member, store: store, look: look)
                if d == nil, failed { // la fiche tient avec la liste ; on dit qu'il en manque
                    StateMessage(title: "Il manque la suite", text: "Avis, photos et liens n’ont pas pu être chargés.", pose: Trouble.now.pose) { Button("Réessayer") { Task { await reload() } }.buttonStyle(ActStyle()) }
                }
                FicheFoot()
            }
        case .prix:
            FichePrix(cafe: cafe, detail: d, failed: failed, drinks: Set(member.journal?.passages.compactMap(\.drink) ?? []), query: $menuQuery, jump: { bring($0, proxy) }, retry: { Task { await reload() } })
                .padding(.bottom, T.s6)
        case .journal: FicheJournal(cafe: cafe, member: member, passport: router.passport).padding(.bottom, T.s6)
        }
    }

    // MARK: Décider

    /// Ouvert ou non, où, et ce qu'on fait : sous la photo debout, chaque pièce entière au premier écran ou entière dessous (`rests`). Très grand texte : l'état et les actions d'abord.
    private func decide(_ cafe: Cafe, _ d: CafeDetail?, _ proxy: ScrollViewProxy, _ screen: GeometryProxy) -> some View {
        let closed = cafe.status == "closed", huge = size.isAccessibilitySize, rest = rests(screen)
        return VStack(alignment: .leading, spacing: 0) { // chaque pièce apporte son écart : un tampon ou un bon absent n'en laisse pas
            VStack(alignment: .leading, spacing: 2) {
                piece(rest[0], at: $stateAt) {
                    TimelineView(.everyMinute) { tick in
                        let now = Clock.now(tick.date)
                        StatusLine(status: status(at: now), closed: closed, notes: under(cafe, now: now)) { showHours(proxy) }
                    }
                }
                if !huge { piece(rest[1], at: $placeAt) { place(cafe) } }
            }
            if closed { piece(rest[2], at: $noteAt) { ClosedNote(kept: member.journal?.passages.isEmpty == false).padding(.top, Self.gap) } } else { act(cafe, screen) } // fermé pour de bon : ni itinéraire, ni tampon, ni bon
            if huge {
                VStack(alignment: .leading, spacing: Self.gap) {
                    place(cafe)
                    PlaceLine(branch: d?.cafe.branch ?? cafe.branch, quartier: cafe.quartier, ink: T.cobalt)
                    let marks = d?.cafe.distinctions?.map(\.label) ?? []
                    if !marks.isEmpty { DistinctionLine(labels: marks, ink: T.cobalt, spoken: "Distinctions : \(marks.joined(separator: ", "))") }
                }
                .padding(.top, Self.gap)
                .modifier(RisesWithScroll(start: scroll.start, rest: rests(screen)[5])) // sous l'empreinte ou le bon descendus : il les suit
            }
        }
        .animation(still ? nil : Motion.change, value: member.bon)
        .animation(still ? nil : Motion.change, value: failed)
    }
    private static let gap: CGFloat = 10
    @ViewBuilder private func act(_ cafe: Cafe, _ screen: GeometryProxy) -> some View {
        let rest = rests(screen)
        // Ce qu'on sait d'aujourd'hui décide du bouton ; l'heure tourne : deux heures après, un second tampon redevient possible.
        FicheToday(passport: router.passport, cafe: cafe.id, journal: member.journal, zone: cafe.calendar) { trace, now in
            let act = Stamp.act(trace, held: router.passport.holds("rebonjour"), now: now)
            // La panne se dit au-dessus des actions, avec l'état qu'elle met en doute : on la lit avant de toucher « Tamponner », pas après.
            if failed { piece(rest[2], at: $noteAt) { FicheTrouble(stamps: act != .review) { await reload(force: true) }.padding(.top, Self.gap) }.transition(.unveil(.top)) }
            piece(rest[3], at: $actAt) { FicheActions(act: act, opening: router.opening == cafe.id, failed: failed, go: { going = true }, stamp: { router.stamp(cafe) }, review: { pick(.journal) }, retry: { await reload(force: true) }).padding(.top, Self.gap) }
        }
        Color.clear.frame(height: 0).sheet(isPresented: $going) { GoSheet(cafe: cafe) }
            #if DEBUG
            .onAppear { if UserDefaults.standard.bool(forKey: "WCGo") { going = true } } // les captures, sans toucher l'écran
            #endif
        piece(rest[4], at: $stampAt) { TodayStamp(passport: router.passport, cafe: cafe.id, journal: member.journal, zone: cafe.calendar, above: Self.gap) { pick(.journal) } }
        TimelineView(.everyMinute) { tick in // passé minuit, un bon expiré s'en va
            if let bon = member.bon, bon.valid(on: Heure.key(Clock.now(tick.date))) { piece(rest[5], at: $bonAt) { ticket(bon).padding(.top, Self.gap) }.transition(.unveil(.top)) }
        }
    }
    /// Les notes précisent l'état : elles se lisent avant l'adresse.
    private func place(_ cafe: Cafe) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TimelineView(.everyMinute) { tick in StatusNotes(notes: under(cafe, now: Clock.now(tick.date))) }
            AddressLine(cafe: cafe, far: store.distance(to: cafe))
        }
    }

    /// Sous l'état : ce qui vient bientôt le contredire. D'où il sort se lit dans « Sources et crédits » ; seule une panne se date ici.
    private func under(_ cafe: Cafe, now: Date) -> [String] {
        guard cafe.status != "closed" else { return [] }
        if failed { return [cafe.comingUp(from: now), store.lastSuccess.map { "Dernière lecture le \(ExploreView.stamp($0))" }].compactMap { $0 } } // la cause est dans le panneau, juste dessous
        return [cafe.comingUp(from: now)].compactMap { $0 }
    }

    /// Un seul bon : le talon ouvre l'écran du comptoir. Plusieurs : on choisit d'abord.
    private func ticket(_ bon: Bon) -> some View {
        let day = bon.lastDay.flatMap { key in Heure.date(key).map { _ in Shop.until(key, now: Clock.now()) } }
        let until = [day, bon.count > 1 ? "\(bon.count) bons ici" : nil].compactMap { $0 }.joined(separator: "\u{00A0}· ")
        let id: String? = if bon.count == 1, case .bon(let id)? = ShopScreen(site: bon.path) { id } else { nil }
        return FicheBon(title: bon.title, until: until, bon: id) { present(bon) }
    }

}

/// Les cafés dont la dernière carte lue n'avait aucun prix : leur intercalaire dit « Au menu » avant même le détail, donc aussi hors ligne.
private enum SansPrix {
    private static let key = "wc.fiche.sansPrix"
    private static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    static func has(_ id: String) -> Bool { ids.contains(id) }
    static func note(_ id: String, priced: Bool) {
        let known = ids
        guard known.contains(id) == priced else { return }
        UserDefaults.standard.set(priced ? known.filter { $0 != id } : known + [id], forKey: key)
    }
}

/// Ce que la photo de tête a décidé en arrivant : la page ne bouge plus ensuite, quoi que le détail, le bon ou l'image apportent.
@MainActor private final class HeroMemo {
    private var kept: HeroHeight?
    /// La tête a quitté l'écran une fois : son entrée ne rejoue pas.
    var settled = false
    private var first: (room: CGFloat, below: CGFloat)?
    /// La place du premier écran, prise à l'ouverture et gardée tant que l'écran ne change pas de taille : le clavier de la carte réduit le cadre et
    /// la barre s'efface pendant une saisie, la page ne doit pas s'allonger sous le doigt pour autant.
    func space(room: CGFloat, below: CGFloat) -> (room: CGFloat, below: CGFloat) {
        if let first, abs(first.room + first.below - room - below) < 1 { return first }
        first = (room, below)
        return (room, below)
    }
    func shape(photos: [FichePhoto]) -> HeroHeight {
        // Le point focal ne change pas la hauteur : il se relit à chaque fois, et la fiche ouverte par un lien le reçoit avec le détail.
        let focal = photos.first?.focal.map { $0.y }
        if var kept { kept.focal = focal; return kept }
        let urls = photos.first.map { [$0.url] + $0.others } ?? []
        let seen = RemoteImage.known(urls).map { $0.size.width / max(1, $0.size.height) }
        let made = HeroHeight(ratio: seen ?? urls.lazy.compactMap { PhotoShapes.ratio(for: $0) }.first, bare: photos.isEmpty, focal: focal)
        kept = made
        return made
    }
}
