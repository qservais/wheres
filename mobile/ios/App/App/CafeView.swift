import MapKit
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
    /// Le détail a été relu depuis l'ouverture de cet écran : son état d'ouverture vaut d'être montré même s'il vieillit entre deux relectures.
    @State private var checked = false
    @State private var page = 0
    /// La vue choisie (« Infos », « Les prix ») : gardée tant que la fiche est dans la pile, donc au retour d'une liste, du site ou de l'arrière-plan.
    @State private var tab = FicheTab.infos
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
        .screenTop(title: store.cafe(route)?.shortName ?? detail?.cafe.shortName ?? "Café", tone: pastPhoto ? .cobalt : nil, plate: .never, room: true, leave: leave).environment(\.topCompact, pastPhoto)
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
        .onChange(of: phase) { now in
            guard now == .active, failed || detail?.isStale(at: Date()) != false else { return }
            checked = false // pas d'« Ouvert jusqu’à 18 h » périmé pendant la relecture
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

    private func reload() async {
        guard failed || detail?.isStale(at: Date()) != false else { return }
        if let fresh = await store.detail(route) { detail = fresh; failed = false } else if !Task.isCancelled { failed = true }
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
    }

    /// Ce que le lien demandait en plus de la fiche (CafeAsk), une seule fois.
    private func answer(_ cafe: Cafe, _ proxy: ScrollViewProxy) {
        guard let asked = router.asked, asked.route == route, onScreen else { return }
        router.asked = nil
        switch asked.what {
        case .stamp: router.stamp(cafe)
        case .tab(let wanted): // le journal attend de savoir qui regarde ; jusque-là, les infos
            tab = wanted
            if wanted != .infos, router.signedIn != false || wanted != .journal { Task { try? await Task.sleep(nanoseconds: 300_000_000); uncover(from: scroll.y) } }
        case .reviews: tab = .infos; Task { try? await Task.sleep(nanoseconds: 300_000_000); bring("avis", proxy) } // la fiche se pose d'abord
        }
    }

    /// Une autre vue : elle reprend où on l'avait laissée (FicheScroll), et se montre.
    private func pick(_ new: FicheTab) {
        guard new != tab else { return }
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

    /// Un seul calcul pour les deux écrans : celui d'Accueil, sur la même liste (le serveur y a mis les jours fériés incertains), au même instant.
    /// Hors de la liste : ce que dit le serveur, et rien tant qu'il n'a pas répondu.
    private func status(at now: Date) -> OpenStatus? {
        if let listed = store.cafe(route) { return listed.status(at: now) }
        if failed { return .unsure }
        guard let detail, checked || !detail.isStale(at: Date()) else { return nil }
        return detail.serverStatus
    }

    @ViewBuilder private var gone: some View {
        ScrollView {
            if store.absent.contains(route) {
                StateMessage(title: "Fiche introuvable", text: "Ce café n’est plus dans le guide.", pose: .lookout) { home }
            } else {
                StateMessage(title: "La fiche n’a pas pu être chargée", text: "Vérifie ta connexion, puis réessaie.", pose: .rain) {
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
        // Tant qu'on ne sait pas qui regarde, « Journal » garde sa place : les intercalaires ne bougent plus quand la réponse arrive.
        let tabs = FicheTab.available(closed: closed, signedIn: router.signedIn != false)
        let on = tabs.contains(tab) ? tab : .infos // déconnecté sur le journal : retour aux infos
        return GeometryReader { screen in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: size.isAccessibilitySize ? [] : .sectionHeaders) {
                        VStack(alignment: .leading, spacing: 0) {
                            hero(cafe, d, photos, screen)
                                .background(GeometryReader { g in Color.clear.onAppear { scroll.edge = g.size.height }.onChange(of: g.size.height) { scroll.edge = $0 } })
                            decide(cafe, d, proxy).padding(.horizontal, T.s4).padding(.top, T.s1).padding(.bottom, T.s4)
                        }
                        .background(GeometryReader { g in Color.clear.onAppear { scroll.pin = g.size.height }.onChange(of: g.size.height) { scroll.pin = $0 } })
                        Section {
                            view(on, cafe, d, photos, proxy).id(on).modifier(Unrolled(plays: picked))
                                .frame(maxWidth: .infinity, minHeight: tabs.count > 1 ? max(0, screen.size.height - segRoom) : nil, alignment: .topLeading) // une vue courte garde les intercalaires en haut
                        } header: {
                            if tabs.count > 1 { strip(tabs, on, priced: d?.cafe.menu.map { $0.priced == true } ?? true) }
                        }
                    }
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
        .fullScreenCover(isPresented: $looking) { Visionneuse(photos: photos, name: cafe.shortName, key: cafe.slug, page: $page).covering().modifier(LensOpen(space: lens, still: still)) }
        #if DEBUG
        .onReceive(AppRouter.shared.$anchor) { if $0 == "act:photo", !photos.isEmpty { looking = true } }
        #endif
        .onAppear { scroll.passed = { pastPhoto = $0 } }
        .onAppear { Perf.mark("fiche-ready \(cafe.slug)") }
    }

    /// La photo commence sous l'heure : elle remonte dans la place que les commandes réservent.
    private func hero(_ cafe: Cafe, _ d: CafeDetail?, _ photos: [FichePhoto], _ screen: GeometryProxy) -> some View {
        let clock = max(0, screen.safeAreaInsets.top - HeroHeight.bar), width = screen.size.width
        let whole = screen.size.height + screen.safeAreaInsets.top + screen.safeAreaInsets.bottom
        let shape = frame.shape(photos: photos, closed: cafe.status == "closed", bon: member.bon != nil || router.signedIn != false)
        let name = FicheHero.room(cafe.shortName, width: width - T.s4 * 2)
        let height = shape.visible(width: width, screen: whole, clock: clock, name: name, huge: size.isAccessibilitySize)
        return FicheHero(cafe: cafe, detail: d, route: route, photos: photos, height: height, member: member, signedIn: router.signedIn, page: $page, space: lens, settled: frame.settled, look: look)
            .padding(.top, -HeroHeight.bar)
            .onDisappear { frame.settled = true }
    }

    private func strip(_ tabs: [FicheTab], _ on: FicheTab, priced: Bool) -> some View {
        FicheTabs(items: tabs.map { ($0, $0.label(priced: priced)) }, on: on, pick: pick)
            .background(GeometryReader { g in Color.clear.onAppear { segRoom = g.size.height }.onChange(of: g.size.height) { segRoom = $0 } }) // ils grandissent avec le texte
    }

    /// Le bandeau compact descend de sous l'heure quand la photo est passée. Posé dans la place des commandes, au-dessus de ce cadre.
    private func compact(_ cafe: Cafe) -> some View {
        CompactBand(cafe: cafe, member: member, signedIn: router.signedIn, dock: router.dock)
            .modifier(Unveil(p: pastPhoto ? 1 : 0, from: .top))
            .animation(still ? nil : Motion.change, value: pastPhoto)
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
            return FichePhoto(url: url, others: i == 0 ? known : [thumb].compactMap { $0 }, full: Site.media(p.url), alt: alt, thumb: thumb, by: FichePhoto.credit(p.author, p.platform))
        }
        guard all.isEmpty else { return all }
        return [first?.url].compactMap { $0 }.map { FichePhoto(url: $0, others: first?.others ?? [], full: Site.media(cafe.photo?.url), alt: cafe.photo?.alt) }
    }

    @ViewBuilder private func view(_ tab: FicheTab, _ cafe: Cafe, _ d: CafeDetail?, _ photos: [FichePhoto], _ proxy: ScrollViewProxy) -> some View {
        switch tab {
        case .infos:
            VStack(alignment: .leading, spacing: T.s5) {
                FicheInfos(cafe: cafe, detail: d, photos: photos, member: member, store: store, look: look)
                if d == nil, failed { // la fiche tient avec la liste ; on dit qu'il en manque
                    StateMessage(title: "Il manque la suite", text: "Avis, photos et liens n’ont pas pu être chargés.", pose: .rain) { Button("Réessayer") { Task { await reload() } }.buttonStyle(ActStyle()) }
                }
                FicheFoot()
            }
        case .prix:
            FichePrix(cafe: cafe, detail: d, failed: failed, drinks: Set(member.journal?.passages.compactMap(\.drink) ?? []), query: $menuQuery, jump: { bring($0, proxy) }, retry: { Task { await reload() } })
                .padding(.bottom, T.s6)
        case .journal: FicheJournal(cafe: cafe, member: member).padding(.bottom, T.s6)
        }
    }

    // MARK: Décider

    /// Ouvert ou non, où, et ce qu'on fait : tout tient avant le premier défilement. Très grand texte : l'état et les actions d'abord.
    private func decide(_ cafe: Cafe, _ d: CafeDetail?, _ proxy: ScrollViewProxy) -> some View {
        let closed = cafe.status == "closed", huge = size.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) { // chaque pièce apporte son écart : un tampon ou un bon absent n'en laisse pas
            VStack(alignment: .leading, spacing: 2) {
                TimelineView(.everyMinute) { tick in
                    let now = Clock.now(tick.date)
                    StatusLine(status: status(at: now), closed: closed, notes: under(cafe, d, now: now)) { showHours(proxy) }
                }
                if !huge { place(cafe, d) }
            }
            if closed { ClosedNote(kept: member.journal?.passages.isEmpty == false).padding(.top, Self.gap) } else { act(cafe) } // fermé pour de bon : ni itinéraire, ni tampon, ni bon
            if huge {
                VStack(alignment: .leading, spacing: Self.gap) {
                    place(cafe, d)
                    PlaceLine(branch: d?.cafe.branch ?? cafe.branch, quartier: cafe.quartier, ink: T.cobalt)
                    let marks = d?.cafe.distinctions?.map(\.label) ?? []
                    if !marks.isEmpty { DistinctionLine(labels: marks, ink: T.cobalt, spoken: "Distinctions : \(marks.joined(separator: ", "))") }
                }
                .padding(.top, Self.gap)
            }
        }
        .animation(still ? nil : Motion.change, value: member.bon)
    }
    private static let gap: CGFloat = 10
    @ViewBuilder private func act(_ cafe: Cafe) -> some View {
        FicheActions(opening: router.opening == cafe.id, go: { Self.directions(to: cafe) }, stamp: { router.stamp(cafe) }).padding(.top, Self.gap)
        if failed { UnsentNote(retry: reload).padding(.top, Self.gap) }
        TodayStamp(passport: router.passport, cafe: cafe.id, journal: member.journal, above: Self.gap) { pick(.journal) }
        TimelineView(.everyMinute) { tick in // passé minuit, un bon expiré s'en va
            if let bon = member.bon, bon.valid(on: Heure.key(Clock.now(tick.date))) { ticket(bon).padding(.top, Self.gap).transition(.unveil(.top)) }
        }
    }
    private func place(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            AddressLine(cafe: cafe, far: store.distance(to: cafe))
            TimelineView(.everyMinute) { tick in StatusNotes(notes: under(cafe, d, now: Clock.now(tick.date))) }
        }
    }

    /// Sous l'état : ce qui vient bientôt le contredire, puis d'où il sort et de quand.
    private func under(_ cafe: Cafe, _ d: CafeDetail?, now: Date) -> [String] {
        guard cafe.status != "closed" else { return [] }
        if failed, let saved = store.lastSuccess { return [Self.news(cafe, now), (Trouble.now == .offline ? "Hors ligne\u{00A0}: horaires" : "Horaires") + " enregistrés le \(ExploreView.stamp(saved))"].compactMap { $0 } }
        return [Self.news(cafe, now), cafe.week.isEmpty ? nil : FicheInfos.verified(d?.cafe, now: now).map { "Vérifié le \($0)" }].compactMap { $0 }
    }

    /// Le prochain jour qui change vraiment quelque chose : un jour relevé aux heures habituelles cacherait la fermeture d'après. La partie Horaires les dit tous.
    private static func news(_ cafe: Cafe, _ now: Date) -> String? {
        let usual = Dictionary(cafe.week.map { ($0.day, $0.text) }, uniquingKeysWith: { a, _ in a }) // vide : semaine inconnue, rien n'est habituel
        let changed = Dictionary(grouping: cafe.exceptions ?? [], by: \.date).filter { date, slots in
            guard let day = Heure.date(date), !slots.contains(where: { $0.closed || $0.unconfirmed == true || $0.note?.isEmpty == false }) else { return true }
            let text = slots.sorted { ($0.opens ?? "") < ($1.opens ?? "") }
                .map { e in "\(e.opens.flatMap(Heure.minutes).map(Heure.label) ?? "?")–\(e.closes.flatMap(Heure.minutes).map(Heure.label) ?? "?")" }.joined(separator: ", ")
            return usual[Heure.jours[Heure.weekday(day)]] != text
        }
        let kept = Cafe(id: cafe.id, status: cafe.status, slug: cafe.slug, name: cafe.name, address: cafe.address, lat: cafe.lat, lon: cafe.lon, citySlug: cafe.citySlug,
                        countrySlug: cafe.countrySlug, hours: cafe.hours, exceptions: cafe.exceptions?.filter { changed[$0.date] != nil })
        return kept.comingUp(from: now)
    }

    /// Un seul bon : le talon ouvre l'écran du comptoir. Plusieurs : on choisit d'abord.
    private func ticket(_ bon: Bon) -> some View {
        let day = bon.lastDay.flatMap(Heure.date).map { "Jusqu’au \(Heure.day($0, now: Clock.now()))" }
        let until = [day, bon.count > 1 ? "\(bon.count) bons ici" : nil].compactMap { $0 }.joined(separator: "\u{00A0}· ")
        let id: String? = if bon.count == 1, case .bon(let id)? = ShopScreen(site: bon.path) { id } else { nil }
        return FicheBon(title: bon.title, until: until, bon: id) { present(bon) }
    }

    /// Plans, directement : pas de feuille de choix.
    private static func directions(to cafe: Cafe) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: cafe.coordinate))
        item.name = cafe.shortName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }
}

/// Ce que la photo de tête a décidé en arrivant : la page ne bouge plus ensuite, quoi que le détail, le bon ou l'image apportent.
@MainActor private final class HeroMemo {
    private var kept: HeroHeight?
    /// La tête a quitté l'écran une fois : son entrée ne rejoue pas.
    var settled = false
    func shape(photos: [FichePhoto], closed: Bool, bon: Bool) -> HeroHeight {
        if let kept { return kept }
        let urls = photos.first.map { [$0.url] + $0.others } ?? []
        let seen = RemoteImage.known(urls).map { $0.size.width / max(1, $0.size.height) }
        let made = HeroHeight(ratio: seen ?? urls.lazy.compactMap { PhotoShapes.ratio(for: $0) }.first, bare: photos.isEmpty, closed: closed, bon: bon)
        kept = made
        return made
    }
}
