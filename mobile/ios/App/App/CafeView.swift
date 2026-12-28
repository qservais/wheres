import MapKit
import SwiftUI

/// La fiche d'un café, dans l'ordre où l'on décide devant la porte : le lieu en photo, son nom, s'il est ouvert, où il est, y aller ou tamponner,
/// le bon qu'on peut présenter. Puis trois vues sous un sélecteur qui reste à portée : Infos, Les prix, Journal (App/Fiche/).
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
    /// La photo a quitté le haut de l'écran : la barre prend un fond Crema opaque, et le nom du café.
    @State private var pastPhoto = false

    var body: some View {
        Group {
            if let cafe = store.cafe(route)?.merged(with: detail?.cafe) ?? detail?.cafe.standalone {
                fiche(cafe, detail)
            } else if failed {
                gone
            } else {
                ProgressView().tint(T.cobalt).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(T.crema.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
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

    /// La hauteur du sélecteur collé sous la barre, marges comprises.
    @State private var segRoom = T.tap + T.s2 * 2

    private func reload() async {
        guard failed || detail?.isStale(at: Date()) != false else { return }
        if let fresh = await store.detail(route) { detail = fresh; failed = false } else if !Task.isCancelled { failed = true }
        checked = true
        await store.refreshIfOld() // les horaires affichés viennent de la liste : jamais plus de cinq minutes de retard
        // Le site répond qu'il ne connaît pas ce café (404, pas une panne) et la liste non plus. V2 : c'était une autre page du site. V3 : la fiche le dit.
        if !AppRouter.isV3, store.absent.contains(route), store.cafe(route) == nil { router.notACafe(route) }
    }

    /// Commandes de démonstration du pilote, absentes d'une app publiée : « act:fav » (signet), « act:like » (cœur), « demo:actifs » (cœur et signet actifs à
    /// l'affichage, sans rien écrire sur le site), « demo:echec » (le message d'échec), « y:600 » (défiler), « act:photo » (Galerie), « cherche:latte » (la carte).
    private func debug(_ id: String, _ cafe: Cafe) -> Bool {
        #if DEBUG
        if id == "act:fav" { if Debug.mayWrite(id) { member.keep(cafe) }; return true }
        if id == "act:like" { if Debug.mayWrite(id) { member.like(cafe) }; return true }
        if id == "act:photo" { return true }
        if id == "act:bon" { if let bon = member.bon { present(bon) }; return true }
        if id.hasPrefix("y:"), let y = Double(id.dropFirst(2)) { scroll.go(to: y, animated: true); return true }
        if id.hasPrefix("cherche:") { menuQuery = String(id.dropFirst(8)); return true }
        if id.hasPrefix("photo:"), let n = Int(id.dropFirst(6)) { withAnimation { page = n }; return true }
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

    /// Amène une partie juste sous le sélecteur.
    private func bring(_ id: String, _ proxy: ScrollViewProxy) {
        if let view = scroll.view, scroll.pin > scroll.y + Double(view.bounds.height) { // trop bas pour être déjà dessinée (très grand texte) : on s'en approche d'abord
            scroll.go(to: scroll.pin)
            DispatchQueue.main.async { bring(id, proxy) }
            return
        }
        let under = UnitPoint(x: 0, y: size.isAccessibilitySize ? 0 : Double(segRoom) / Double(max(1, scroll.view.map { $0.bounds.height - $0.adjustedContentInset.top - $0.adjustedContentInset.bottom } ?? 700)))
        if still { proxy.scrollTo(id, anchor: under) } else { withAnimation(Motion.morph) { proxy.scrollTo(id, anchor: under) } }
    }

    /// Ce que le lien demandait en plus de la fiche (CafeAsk), une seule fois.
    private func answer(_ cafe: Cafe, _ proxy: ScrollViewProxy) {
        guard let asked = router.asked, asked.route == route, onScreen else { return }
        router.asked = nil
        switch asked.what {
        case .stamp: router.stamp(cafe)
        case .tab(let wanted): tab = wanted // le journal attend de savoir qui regarde ; jusque-là, les infos
        case .reviews: tab = .infos; Task { try? await Task.sleep(nanoseconds: 300_000_000); bring("avis", proxy) } // la fiche se pose d'abord
        }
    }

    /// Une autre vue : le sélecteur ne bouge pas sous le doigt, et la vue reprend où on l'avait laissée (FicheScroll).
    private func pick(_ new: FicheTab) {
        guard new != tab else { return }
        let y = positions.change(from: tab, to: new, y: scroll.y, pin: scroll.pin)
        tab = new
        DispatchQueue.main.async { scroll.go(to: y) }
    }

    private func present(_ bon: Bon) { router.visit(bon.count > 1 ? ShopScreen.bons.site : bon.path) }

    private var onScreen: Bool { router.shows(route) }

    /// Un seul calcul pour les deux écrans : celui d'Accueil, sur la même liste (le serveur y a mis les jours fériés incertains), au même instant.
    /// Hors de la liste : ce que dit le serveur, et rien tant qu'il n'a pas répondu.
    private func status(at now: Date) -> OpenStatus? {
        if let listed = store.cafe(route) { return listed.status(at: now) }
        if failed { return .unsure }
        guard let detail, checked || !detail.isStale(at: Date()) else { return nil }
        return detail.serverStatus
    }

    private var gone: some View {
        VStack(spacing: 12) {
            if store.absent.contains(route) {
                SectionTitle(text: "Fiche introuvable")
                Text("Ce café n’est plus dans le guide.").foregroundStyle(T.cobalt)
            } else {
                SectionTitle(text: "La fiche n’a pas pu être chargée")
                Text("Vérifie ta connexion, puis réessaie.").foregroundStyle(T.cobalt)
                Button("Réessayer") { Task { await reload() } }.buttonStyle(ActStyle(main: true)).frame(maxWidth: 280)
            }
            Button(AppRouter.isV3 ? "Revenir à l’accueil" : "Revenir à Explorer") { router.backToExplore() }.buttonStyle(ActStyle()).frame(maxWidth: 280)
        }
        .multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fiche(_ cafe: Cafe, _ d: CafeDetail?) -> some View {
        let photos = Self.photos(cafe, d)
        // Sur la barre Cobalt d'une fiche sans photo, là où le système ne dessine pas de rond clair : icônes Crema.
        let ink = photos.isEmpty && !pastPhoto && !Surface.plain ? T.crema : T.cobalt
        let closed = cafe.status == "closed", counted = !pastPhoto // à côté du nom, le nombre de cœurs lui prendrait sa place
        let tabs = FicheTab.available(closed: closed, signedIn: router.maybeMember) // avant la réponse du site : la place est déjà là
        let on = tabs.contains(tab) ? tab : .infos // déconnecté sur le journal : retour aux infos
        return GeometryReader { screen in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: size.isAccessibilitySize ? [] : .sectionHeaders) {
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                if !photos.isEmpty { Galerie(photos: photos, name: cafe.shortName, page: $page).padding(.top, -screen.safeAreaInsets.top) }
                                banner(cafe, d, bare: photos.isEmpty)
                            }
                            .background(GeometryReader { g in Color.clear.onAppear { scroll.edge = g.size.height }.onChange(of: g.size.height) { scroll.edge = $0 } })
                            decide(cafe, d, proxy).padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, tabs.count > 1 ? T.s2 : T.s4)
                        }
                        .background(GeometryReader { g in Color.clear.onAppear { scroll.pin = g.size.height }.onChange(of: g.size.height) { scroll.pin = $0 } })
                        Section {
                            view(on, cafe, d, proxy, width: screen.size.width)
                                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s6)
                                .frame(maxWidth: .infinity, minHeight: tabs.count > 1 ? max(0, screen.size.height - segRoom) : nil, alignment: .topLeading) // une vue courte garde le sélecteur en haut
                        } header: {
                            if tabs.count > 1 {
                                Seg(label: "Vues de la fiche", items: tabs.map { ($0, $0.label(priced: d?.cafe.menu.map { $0.priced == true } ?? true)) }, on: on, pick: pick)
                                    .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.crema)
                                    .background(GeometryReader { g in Color.clear.onAppear { segRoom = g.size.height }.onChange(of: g.size.height) { segRoom = $0 } }) // il grandit avec le texte
                            }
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
        // Sans photo, le bandeau Cobalt monte jusqu'en haut de l'écran : la barre prend sa couleur.
        // Dès que la photo a quitté le haut, la barre a un fond Crema opaque jusqu'en haut de l'écran, et le nom du café : rien ne se lit dessous.
        .toolbarBackground(photos.isEmpty || pastPhoto ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(AnyShapeStyle(pastPhoto ? T.crema : photos.isEmpty ? T.cobalt : Color.clear), for: .navigationBar) // rien sur la photo : pas même un voile
        .onAppear { scroll.passed = { pastPhoto = $0 } }
        .navigationTitle(pastPhoto ? cafe.shortName : "") // sur la photo, un titre ferait poser au système un voile sous la barre
        .toolbar {
            // Le cœur et le signet « À visiter » du site, à côté du partage. Fermé pour de bon : le partage seul.
            if pastPhoto { // sur la photo, pas de titre : le système poserait un voile sous la barre
                ToolbarItem(placement: .principal) {
                    // Un nom court tient sur une ligne ; plus long, il se réduit, puis passe à deux lignes. 150 pt : la barre écarte un titre trop large
                    // de 3 pt, et le compteur de cœurs lui laisse cette place. Les commandes ne grandissent pas.
                    ViewThatFits(in: .horizontal) {
                        ForEach([1, 0.85, 0.72], id: \.self) { k in Text(cafe.shortName.poster).font(.barTitle(k)).lineLimit(1) }
                        Text(cafe.shortName.poster).font(.barTitle(0.85)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(T.cobalt).frame(minWidth: 0, maxWidth: 150, minHeight: 34).fixedSize(horizontal: false, vertical: true).dynamicTypeSize(.large).accessibilityHidden(true)
                }
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if cafe.status != "closed" {
                    Button { member.like(cafe) } label: {
                        HStack(spacing: 4) {
                            HeartMark(liked: member.liked, ink: ink)
                            if counted { Text(member.likes.map { $0 > 0 ? "\($0)" : "" } ?? "").frame(minWidth: Self.likesRoom, alignment: .leading).font(.subheadline.bold().monospacedDigit()).foregroundStyle(ink).contentTransition(.numericText()).animation(still ? nil : Motion.change, value: member.likes).dynamicTypeSize(.large) }
                        }
                        .padding(.horizontal, counted ? 10 : 0).frame(minWidth: Self.barItem, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
                    }
                    .accessibilityLabel("J’aime").accessibilityValue(member.likes.map { $0 == 1 ? "1 cœur" : "\($0) cœurs" } ?? "")
                    .accessibilityAddTraits(member.liked == true ? .isSelected : [])
                    Button { member.keep(cafe) } label: {
                        BookmarkMark(kept: member.favorite, ink: ink)
                            .frame(minWidth: Self.barItem, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
                    }
                    .accessibilityLabel("À visiter").accessibilityValue(member.favorite == true ? "Ajouté" : "").accessibilityHint(router.signedIn == false ? "Demande de te connecter" : "")
                    .accessibilityAddTraits(member.favorite == true ? .isSelected : [])
                }
                ShareLink(item: cafe.url) {
                    Image(systemName: "square.and.arrow.up").dynamicTypeSize(.large).frame(minWidth: Self.barItem, minHeight: T.tap).modifier(BarDisc())
                }
                .accessibilityLabel("Partager")
            }
        }
        .toolbarColorScheme(photos.isEmpty && !pastPhoto ? .dark : nil, for: .navigationBar)
        .onAppear { Perf.mark("fiche-ready \(cafe.slug)") }
    }

    /// Avant le détail : la photo de la liste, déjà en mémoire. Elle reste dessous le temps que la grande arrive.
    private static func photos(_ cafe: Cafe, _ d: CafeDetail?) -> [FichePhoto] {
        let first: (url: URL?, others: [URL])? = AppRouter.isV3 ? cafe.photo?.sizes(1080) : (Site.media(cafe.photo?.thumb ?? cafe.photo?.url), [])
        let all: [FichePhoto] = (d?.cafe.photos ?? []).enumerated().compactMap { i, p in
            Site.media(p.large ?? p.url).map { FichePhoto(url: $0, others: i == 0 ? [first?.url].compactMap { $0 } + (first?.others ?? []) : [Site.media(p.thumb)].compactMap { $0 }, full: Site.media(p.url), alt: p.alt.flatMap { $0.isEmpty ? nil : $0 }) }
        }
        return all.isEmpty ? [first?.url].compactMap { $0 }.map { FichePhoto(url: $0, others: first?.others ?? [], full: Site.media(cafe.photo?.url), alt: cafe.photo?.alt) } : all
    }

    @ViewBuilder private func view(_ tab: FicheTab, _ cafe: Cafe, _ d: CafeDetail?, _ proxy: ScrollViewProxy, width: CGFloat) -> some View {
        switch tab {
        case .infos:
            VStack(alignment: .leading, spacing: T.s5) {
                FicheInfos(cafe: cafe, detail: d, member: member, store: store, width: width)
                if d == nil, failed { // la fiche tient avec la liste ; on dit qu'il en manque
                    StateMessage(title: "Il manque la suite", text: "Avis, photos et liens n’ont pas pu être chargés.") { Button("Réessayer") { Task { await reload() } }.buttonStyle(ActStyle()) }
                }
            }
        case .prix: FichePrix(cafe: cafe, detail: d, failed: failed, drinks: Set(member.journal?.passages.compactMap(\.drink) ?? []), query: $menuQuery, jump: { bring($0, proxy) }, retry: { Task { await reload() } })
        case .journal: FicheJournal(cafe: cafe, member: member)
        }
    }

    /// Le verre du système ajoute 28 pt à chaque commande : 32 suffisent à faire 60 pt au doigt, et le nom du café garde sa place au milieu.
    private static let barItem: CGFloat = Surface.plain ? T.tap : 32

    /// La place de deux chiffres, gardée avant et sans eux : le nombre de cœurs arrive après la fiche, et ne pousse plus la capsule.
    private static let likesRoom: CGFloat = 20

    // MARK: En-tête

    private func banner(_ cafe: Cafe, _ d: CafeDetail?, bare: Bool) -> some View {
        let sticker = d?.stickerURL
        return VStack(alignment: .leading, spacing: T.s1) {
            if !size.isAccessibilitySize { place(cafe, d, ink: T.crema).frame(maxWidth: .infinity, minHeight: sticker == nil ? nil : 30, alignment: .leading).padding(.trailing, sticker == nil ? 0 : 100) } // le nom commence sous le sticker
            PosterText(text: d?.cafe.shortName ?? cafe.shortName, font: .poster).foregroundStyle(T.crema)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !size.isAccessibilitySize { marks(d, ink: T.miel) }
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(T.cobalt)
        .overlay(alignment: .topTrailing) {
            // Sticker du café partenaire : à cheval sur la photo et le bandeau. Décoratif.
            if let sticker { StickerImage(url: sticker).frame(width: 88, height: 88).offset(x: -T.s4, y: bare ? 0 : -52).accessibilityHidden(true).allowsHitTesting(false) }
        }
    }

    /// L'antenne et le quartier. Très grand texte : l'un sous l'autre, chacun sur sa largeur.
    @ViewBuilder private func place(_ cafe: Cafe, _ d: CafeDetail?, ink: Color) -> some View {
        let branch = d?.cafe.branch ?? cafe.branch, quartier = cafe.quartier.flatMap { $0.isEmpty ? nil : $0 }
        let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 6))
        row {
            if let branch { Text(quartier == nil || size.isAccessibilitySize ? branch : "\(branch) ·") }
            if let quartier {
                // Le quartier mène à ses cafés : une liste poussée sur la pile, d'où l'on revient à cette fiche.
                NavigationLink(value: Screen.list(ListFilter(quartier: quartier))) {
                    HStack(spacing: 4) { Text(quartier).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true) }
                        .frame(minHeight: T.tap).contentShape(Rectangle()).padding(.vertical, size.isAccessibilitySize ? 0 : -T.s2) // 44 pt au doigt, une ligne à l'œil
                }
                .accessibilityLabel("Quartier : \(quartier)").accessibilityHint("Affiche les cafés du quartier")
            }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(ink).tint(ink).fixedSize(horizontal: false, vertical: true)
    }
    @ViewBuilder private func marks(_ d: CafeDetail?, ink: Color) -> some View {
        if let marks = d?.cafe.distinctions?.map(\.label), !marks.isEmpty {
            Text(marks.joined(separator: "\u{00A0}· ")).font(.subheadline.bold()).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true).accessibilityLabel("Distinctions : \(marks.joined(separator: ", "))")
        }
    }

    // MARK: Décider

    /// Ouvert ou non, où, et ce qu'on fait : tout tient avant le premier défilement.
    private func decide(_ cafe: Cafe, _ d: CafeDetail?, _ proxy: ScrollViewProxy) -> some View {
        let closed = cafe.status == "closed"
        return VStack(alignment: .leading, spacing: T.s2) {
            VStack(alignment: .leading, spacing: 0) {
            TimelineView(.everyMinute) { tick in
                let now = Clock.now(tick.date), status = status(at: now)
                Button { showHours(proxy) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                        VStack(alignment: .leading, spacing: 2) {
                            if let status { OpenLine(status: status, font: .body) }
                            if !size.isAccessibilitySize { notes(cafe, d, now: now) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: T.s2)
                        if !closed { Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true) }
                    }
                    .padding(.vertical, T.s1).frame(minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).allowsHitTesting(!closed) // fermé pour de bon : une ligne à lire, sans la griser
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(([status?.spoken ?? "Horaires"] + under(cafe, d, now: now)).joined(separator: ". ")).accessibilityHint(closed ? "" : "Affiche les horaires")
                .accessibilityAddTraits(closed ? [] : .isButton)
            }
            if !size.isAccessibilitySize { address(cafe) }
            }
            if !closed { // fermé pour de bon : ni itinéraire, ni tampon, ni bon
                actions(cafe).padding(.top, T.s1)
                if failed { Unsent(retry: reload) }
                Today(passport: router.passport, cafe: cafe.id, journal: member.journal) { pick(.journal) }
                TimelineView(.everyMinute) { tick in // passé minuit, un bon expiré s'en va
                    if let bon = member.bon, bon.valid(on: Heure.key(Clock.now(tick.date))) { present(bon, cafe).transition(.opacity) }
                }
            }
            if size.isAccessibilitySize { notes(cafe, d, now: Clock.now()).accessibilityHidden(true); address(cafe); place(cafe, d, ink: T.cobalt); marks(d, ink: T.cobalt) } // l'état et les actions d'abord
        }
        .animation(Motion.change, value: member.bon)
    }

    /// Sous l'état : ce qui vient bientôt le contredire, puis d'où il sort et de quand.
    private func under(_ cafe: Cafe, _ d: CafeDetail?, now: Date) -> [String] {
        guard cafe.status != "closed" else { return [] }
        if failed, let saved = store.lastSuccess { return [cafe.comingUp(from: now), (Trouble.now == .offline ? "Hors ligne\u{00A0}: horaires" : "Horaires") + " enregistrés le \(ExploreView.stamp(saved))"].compactMap { $0 } }
        return [cafe.comingUp(from: now), cafe.week.isEmpty ? nil : FicheInfos.verified(d?.cafe, now: now).map { "Vérifié le \($0)" }].compactMap { $0 }
    }

    @ViewBuilder private func notes(_ cafe: Cafe, _ d: CafeDetail?, now: Date) -> some View {
        if d == nil, !failed, cafe.status != "closed", !cafe.week.isEmpty { Text("Vérifié").font(.footnote).hidden() } // « Vérifié le… » vient avec le détail : sa ligne est déjà là
        ForEach(under(cafe, d, now: now), id: \.self) { Text($0).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.leading, T.s4) }
    }

    /// Le bon, en petit ticket : ce qu'il offre d'abord, jusqu'à quand, puis le geste.
    private func present(_ bon: Bon, _ cafe: Cafe) -> some View {
        let until = [bon.lastDay.flatMap(Heure.date).map { "Jusqu’au \(Heure.day($0, now: Clock.now()))" }, bon.count > 1 ? "\(bon.count) bons ici" : nil].compactMap { $0 }.joined(separator: "\u{00A0}· ")
        let id: String? = if bon.count == 1, case .bon(let id)? = ShopScreen(site: bon.path) { id } else { nil }
        return SmallTicket(title: bon.title, detail: until, bon: id) { present(bon) }
    }

    /// Tamponné aujourd'hui : la fiche s'en souvient, et mène à son journal. Sa propre vue : la fiche n'observe pas le passeport.
    private struct Today: View {
        @ObservedObject var passport: PassportModel
        let cafe: String, journal: Journal?
        let open: () -> Void
        var body: some View {
            TimelineView(.everyMinute) { tick in // elle ne passe pas minuit
                let now = Clock.now(tick.date)
                if let trace = passport.trace(cafe, now: now) ?? Stamp.Trace(journal, now: now) { TodayTrace(trace: trace, open: open).transition(.opacity) }
            }
        }
    }

    /// Avant de toucher « Tamponner », pas après avoir tout rempli. Le réseau n'est en cause que si le téléphone n'en a pas.
    private struct Unsent: View {
        let retry: () async -> Void
        @ObservedObject private var dock = AppRouter.shared.dock
        var body: some View {
            HStack(spacing: T.s3) {
                Text(dock.online ? "Le service ne répond pas. Ton tampon risque de ne pas s’enregistrer." : "Tamponner demande du réseau\u{00A0}: rien ne s’enregistre hors ligne.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button("Réessayer") { Haptic.action(); Task { await retry() } }.buttonStyle(SmallAct())
            }
        }
    }

    private func actions(_ cafe: Cafe) -> some View {
        let go = Button { Haptic.action(); Self.directions(to: cafe) } label: { Label("Y aller", systemImage: "arrow.triangle.turn.up.right.diamond").fixedSize(horizontal: !size.isAccessibilitySize, vertical: false) }
            .buttonStyle(ActStyle()).accessibilityHint("Ouvre l’itinéraire dans Plans")
        let stamp = Button { router.stamp(cafe) } label: {
                if router.opening == cafe.id { HStack(spacing: T.s2) { ProgressView().tint(T.cobalt); Text("Un instant…") } } else { Label { Text("Tamponner") } icon: { Image("NavStamp").resizable().frame(width: 22, height: 22) }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false) } // on lit d'abord le passage du jour
            }
            .buttonStyle(ActStyle(main: true)).accessibilityHint("Ouvre le tampon de ce café")
        return Group {
            if size.isAccessibilitySize { VStack(spacing: 12) { stamp; go } } else { HStack(spacing: 12) { go; stamp } }
        }
    }

    /// Plans, directement : pas de feuille de choix.
    private static func directions(to cafe: Cafe) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: cafe.coordinate))
        item.name = cafe.shortName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    private func address(_ cafe: Cafe) -> some View {
        let town = [cafe.postalCode, cafe.cityName].compactMap { $0 }.joined(separator: " "), far = store.distance(to: cafe)
        return HStack(alignment: .firstTextBaseline, spacing: T.s2) {
            Text(cafe.address + (town.isEmpty ? "" : ", \(town)")).font(.body).foregroundStyle(T.cobalt).textSelection(.enabled)
            Spacer(minLength: 0)
            if let far { Text(far).font(.body.monospacedDigit()).foregroundStyle(T.muted) }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.leading, T.s4)
        .accessibilityElement(children: .ignore).accessibilityLabel(["Adresse : \(cafe.address), \(town)", far.map { "à \($0)" }].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Le sticker garde ses proportions et sa transparence, sans fond de remplacement.
private struct StickerImage: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear } }
            .task(id: url) { if let (data, _) = try? await URLSession.shared.data(from: url) { image = UIImage(data: data) } }
    }
}

