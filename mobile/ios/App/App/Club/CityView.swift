import SwiftUI

/// Une ville du guide : son plan, son nom scotché dessus, où j'en suis, puis ses quartiers à explorer. La liste des cafés, elle, est à l'Accueil.
struct CityView: View {
    let city: String
    let active: Bool
    @StateObject private var shelf = Shelf<CityGuide>()
    @EnvironmentObject private var router: AppRouter
    @State private var seen: Set<String>?

    var body: some View {
        GuidePage(title: shelf.value?.name ?? "Guide", active: active, tone: shelf.value == nil ? .crema : .cobalt, read: { await shelf.load("api/cities/\(city).json") }) {
            if let guide = shelf.value { CityHead(guide: guide, done: seen.map(guide.visited)) } else { GuideName(text: "Guide") }
        } content: {
            ShelfGate(shelf: shelf) { guide in
                CityCount(guide: guide, done: seen.map(guide.visited))
                doors
                if !guide.pages(.quartier).isEmpty { CityQuartiers(pages: guide.pages(.quartier), seen: seen, won: { router.won($0, in: city) }) }
                KitRow(title: "Ouverts aujourd’hui", kit: .clock, path: guide.url + "cafes/ouverts-aujourdhui/")
                if !guide.pages(.cafes).isEmpty { EnvieChips(pages: guide.pages(.cafes)) }
                MeGroup(title: "Le guide") { CityParagraphs(texts: guide.intro + guide.method).padding(.top, T.s1) }
                Questions(list: guide.faq)
            }
        }
        .modifier(Visited(seen: $seen, active: active))
    }
    private var doors: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: T.s2) { addresses; plan.fixedSize(horizontal: true, vertical: false) } // la place restante va à la première
            VStack(spacing: T.s2) { addresses; plan }
        }
    }
    private var addresses: some View { Button("Toutes les adresses") { router.go("/fr/explore/") }.buttonStyle(ActStyle(main: true)) }
    private var plan: some View { Button { router.go("/fr/carte/") } label: { Label("La carte", kit: .map) }.buttonStyle(ActStyle()) }
}

/// Le cadre des pages du guide : une tête qui va jusqu'aux bords et sous l'heure, puis la page. Relu tant que l'écran est affiché, comme `PageScroll`.
private struct GuidePage<Head: View, Content: View>: View {
    let title: String
    let active: Bool
    /// Ce que la tête pose en haut. Elle garde 64 libres pour les commandes.
    let tone: Tone
    let read: () async -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.zIndex(1)
                LazyVStack(alignment: .leading, spacing: T.s6) { content }.padding(.horizontal, T.s4).padding(.top, T.s4).padding(.bottom, T.s5)
            }
            .frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .scrollDismissesKeyboard(.interactively)
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: title, tone: tone) { RootActions() }
    }
}

/// Le nom d'une page du guide qui n'a pas d'image : scotché sur la Crema, sous les commandes.
private struct GuideName: View {
    let text: String
    var body: some View { TapedTitle(text, size: .points(34)).topTitle().padding(.horizontal, T.s4).padding(.top, 64) }
}

/// Une ligne vers une adresse du site, avec un picto de la maison.
private struct KitRow: View {
    let title: String
    let kit: KitIcon.Name
    let path: String
    @EnvironmentObject private var router: AppRouter
    var body: some View { Button { router.go(path) } label: { NavRow(title: title, kit: kit) }.buttonStyle(PressStyle()) }
}

private extension AppRouter {
    /// Ce sticker de quartier est-il déjà obtenu ? Faux tant que le Passeport n'est pas lu.
    func won(_ page: CityGuide.Page, in city: String) -> Bool { passport.heard.value?.stickers.contains { $0.id.hasPrefix("quartier:\(city):") && $0.id.hasSuffix(":\(page.slug)") } == true }
}

/// Les cafés déjà au passeport ; nil : invité, ou pas encore lu. Relu quand l'écran revient, quand un tampon arrive, et vidé avec le membre.
private struct Visited: ViewModifier {
    @Binding var seen: Set<String>?
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @State private var round = 0
    func body(content: Content) -> some View {
        content
            .task(id: [active, router.signedIn, router.rereads, round] as [AnyHashable]) { if active { await read() } }
            .onChange(of: router.signedIn) { if $0 != true { seen = nil } }
            .onReceive(router.passport.$life.dropFirst()) { _ in seen = nil }
            .onReceive(router.passport.$round.dropFirst()) { round = $0 }
    }
    private func read() async {
        guard router.signedIn == true else { return }
        let life = router.passport.life
        var visits = Heard<Set<String>>()
        visits.hearVisits(await router.relay("/api/me/journal/"), signedIn: true)
        guard life == router.passport.life, !Task.isCancelled, let ids = visits.value else { return } // une panne garde ce qu'on montrait
        seen = ids
    }
}

/// La tête d'une ville. Un aplat Cobalt sous l'heure et les commandes, puis le plan illustré de Liège, ou le timbre d'une ville sans plan. Le nom est scotché à cheval sur le bas.
private struct CityHead: View {
    let guide: CityGuide
    let done: Int?
    @Environment(\.dynamicTypeSize) private var size
    /// Les fichiers du kit portent le nom anglais de la ville (src/lib/city-stamps.ts) ; le guide ne donne que le sien.
    private static let english = ["bruxelles": "brussels", "anvers": "antwerp", "gand": "ghent", "louvain": "leuven", "aix-la-chapelle": "aachen"]
    private var mapped: Bool { guide.slug == "liege" }

    private var big: Bool { size.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if mapped { CityPlan(south: big ? 268 : 300) } // en très grand texte, le nom ne couvre plus le bas du plan : on le coupe au-dessus des repères du sud
                else { stamp.frame(maxWidth: .infinity).padding(.bottom, big ? T.s4 : 64) }
            }
            .padding(.top, 64).background { T.cobalt.ignoresSafeArea(edges: .top) }
            T.cobalt.frame(height: T.stroke)
            TapedTitle(guide.name, size: .points(points)).topTitle().padding(.horizontal, T.s4).padding(.top, big ? T.s3 : -12 - points)
        }
    }
    /// Le nom est le géant de l'écran. Liège est court : il tient en 70 dès 350 points de large.
    private var points: CGFloat { size > .xLarge ? 40 : mapped && UIScreen.main.bounds.width >= 350 ? 70 : 54 }
    private var stamp: some View {
        StickerArt(path: "/brand/city-stamps/png/\(Self.english[guide.slug] ?? guide.slug).png", side: big ? 132 : 200).rotationEffect(.degrees(big ? 0 : -3)).accessibilityHidden(true)
    }
}

/// Le plan de Liège, prêt hors du fil principal, découvert d'un bord net quand il arrive.
private struct CityPlan: View {
    /// Jusqu'où il se voit, en points du dessin. Les repères du sud passent sous l'étiquette du nom, pas sous son scotch.
    let south: CGFloat
    @State private var plan: UIImage?
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    /// Ce qu'on retire à gauche (son cadre) et à droite : aucun nom de quartier ni repère n'est coupé, à aucune largeur.
    private static let map = CGSize(width: 497, height: 402.6), west: CGFloat = 3, east: CGFloat = 43
    private let k = UIScreen.main.bounds.width / (Self.map.width - Self.west - Self.east)

    var body: some View {
        T.paperLo.frame(height: south * k).overlay(alignment: .topLeading) {
            if let plan { Image(uiImage: plan).resizable().frame(width: Self.map.width * k, height: Self.map.height * k).modifier(Unveil(p: shown)).offset(x: -Self.west * k) }
        }
        .clipped().accessibilityHidden(true)
        .task {
            if plan != nil { shown = 1; return } // quitté pendant l'impression : au retour, le plan est là
            guard let ready = await AmeArt.liegeCarte.uiImage?.byPreparingForDisplay(), !Task.isCancelled else { return }
            plan = ready
            try? await Task.sleep(nanoseconds: 16_000_000) // une image : le masque a un départ d'où monter
            withAnimation(still ? nil : Motion.unveil) { shown = 1 }
        }
    }
}

/// « 38 cafés de spécialité. Tu en as exploré 12. », et une case par café.
private struct CityCount: View {
    let guide: CityGuide
    let done: Int?
    private var phrase: String {
        let all = plural(guide.cafeCount, "café de spécialité", "cafés de spécialité") + "."
        switch done {
        case nil: return all
        case 0: return plural(guide.cafeCount, "café de spécialité", "cafés de spécialité") + " à explorer."
        case let n? where n >= guide.cafeCount: return all + " Tout visité."
        case let n?: return all + " Tu en as exploré\u{00A0}\(n)."
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text(phrase).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let done { CityCells(done: done, of: guide.cafeCount, goal: nil, tone: .crema, label: "\(done) sur \(guide.cafeCount) dans ton passeport") }
        }
        .foregroundStyle(T.cobalt)
    }
}

/// La part visitée, en encre et en mots.
private struct InkCount: View {
    let done: Int, of: Int
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            CityCells(done: done, of: of, goal: nil, columns: 10, tone: .crema).accessibilityHidden(true) // la phrase dit le compte
            Text(done >= of ? "Tout visité" : "\(done) sur \(of) dans ton passeport").font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CityParagraphs: View {
    let texts: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) { ForEach(texts, id: \.self) { Text($0) } }
            .font(.body).lineSpacing(3).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
}

private struct CityQuartiers: View {
    let pages: [CityGuide.Page]
    let seen: Set<String>?
    let won: (CityGuide.Page) -> Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            TapedTitle(pages.count > 1 ? "Par quartier" : "Son quartier", tone: .praline, size: .points(21))
            if pages.count == 1 || size.isAccessibilitySize { ForEach(pages, id: \.slug) { door($0, wide: true) } }
            else { Rangs(columns: three ? 3 : 2, gap: T.s2, rowGap: T.s5) { ForEach(pages, id: \.slug) { door($0, wide: false) } } }
        }
        .padding(.horizontal, T.s4).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
        .background { Tone.praline.ground.clipShape(TornEdge([.top, .bottom], depth: 8, seed: 16)).padding(.top, 32) } // le titre passe la couture
        .padding(.horizontal, -T.s4) // l'aplat va d'un bord à l'autre
    }
    /// Trois stickers de front, comme sur la planche ; deux quand l'écran est étroit ou le texte grand.
    private var three: Bool { size <= .xLarge && UIScreen.main.bounds.width >= 360 }
    private func door(_ p: CityGuide.Page, wide: Bool) -> some View { QuartierDoor(page: p, seen: seen, won: won(p), wide: wide, side: three ? 108 : 120) }
}

/// L'entrée d'un quartier : son sticker, son nom, ce qu'il reste à y voir. Le sticker prend ses couleurs une fois gagné ; un invité le voit tel quel.
private struct QuartierDoor: View {
    let page: CityGuide.Page
    let seen: Set<String>?
    let won: Bool
    /// Seul sur sa ligne : l'image à côté des mots.
    let wide: Bool
    let side: CGFloat
    @EnvironmentObject private var router: AppRouter
    private var left: Int? { seen.map { s in page.cafes.filter { !s.contains($0.id) }.count } }
    private var said: String {
        switch left {
        case nil: plural(page.cafes.count, "café", "cafés")
        case 0: "Tout visité"
        case let n? where won: "Gagné, encore \(n) à voir"
        case let n? where n == page.cafes.count: "\(n) à découvrir"
        case let n?: "Encore \(n) sur \(page.cafes.count)"
        }
    }
    var body: some View {
        Button { router.go(page.url) } label: {
            if wide {
                SideBySide(alignment: .center, gap: T.s4) {
                    StickerArt(path: page.sticker, side: 112, won: left == nil || left == 0 || won)
                    VStack(alignment: .leading, spacing: T.s1) { words }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: T.s1) { StickerArt(path: page.sticker, side: side, won: left == nil || left == 0 || won); words }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(T.espresso).buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .accessibilityHint(left == 0 || won ? "" : "Visite tous les cafés du quartier pour décrocher son sticker.")
    }
    @ViewBuilder private var words: some View {
        Text(page.label).font(.headline).fixedSize(horizontal: false, vertical: true)
        if left == 0 || won && left != nil { Label(said, kit: .check, size: 16).font(.subheadline.bold()) } else { Text(said).font(.subheadline) }
    }
}

/// Les sélections de la ville, en pastilles : on choisit une envie, pas une ligne de tableau.
private struct EnvieChips: View {
    let pages: [CityGuide.Page]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle("Selon l’envie", tilt: 1.5, size: .points(21))
            Flow(spacing: T.s2) {
                ForEach(pages, id: \.slug) { p in
                    Button { router.go(p.url) } label: { AttrChip(label: "\(p.label) · \(p.cafes.count)").frame(minHeight: T.tap).contentShape(Capsule()) }
                        .buttonStyle(PressStyle()).accessibilityLabel("\(p.label), \(plural(p.cafes.count, "café", "cafés"))")
                }
            }
        }
    }
}

/// Les questions d'une page, repliées.
struct Questions: View {
    let list: [CityGuide.Question]
    var body: some View {
        if !list.isEmpty {
            MeGroup(title: "Questions") {
                ForEach(list, id: \.q) { q in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(q.a).font(.body).lineSpacing(3).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s2)
                            ForEach(q.links ?? [], id: \.url) { SiteRow(title: $0.name, path: $0.url) }
                        }
                    } label: { Text(q.q).font(.body.bold()).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading) }
                        .disclosureGroupStyle(Unfold()).foregroundStyle(T.cobalt).padding(.vertical, T.s1).overlay(alignment: .bottom) { InkDashes() }
                }
            }
        }
    }
}

/// Une sélection (« Brunch »), ou un quartier et son tour dans l'ordre de marche.
struct ThemeView: View {
    let city: String
    let path: String
    let first: [String]
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var shelf = Shelf<CityGuide>()
    @EnvironmentObject private var router: AppRouter
    @State private var seen: Set<String>?

    var body: some View {
        let page = shelf.value?.pages.first { $0.path == path }
        GuidePage(title: page?.label ?? "Sélection", active: active, tone: page?.tourMeters == nil ? .crema : .cobalt, read: { await shelf.load("api/cities/\(city).json") }) {
            if let page, page.tourMeters != nil { QuartierHead(page: page, seen: seen, won: router.won(page, in: city)) } else { GuideName(text: page?.title ?? "Sélection") }
        } content: {
            ShelfGate(shelf: shelf) { guide in
                if let page {
                    if let meters = page.tourMeters {
                        QuartierCount(page: page, seen: seen)
                        Walk(stops: page.cafes, seen: seen, store: store)
                        TourPanel(page: page, meters: meters, seen: seen, store: store, active: active)
                    } else {
                        Text(page.intro).font(.body).lineSpacing(3).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                        TimelineView(.everyMinute) { tick in
                            VStack(spacing: 0) {
                                ForEach(ClubScreen.lead(page.cafes, with: first) { s in store.cafes.first { $0.id == s.id }?.slug }) { stop in StopRow(stop: stop, cafe: store.cafes.first { $0.id == stop.id }, seen: seen?.contains(stop.id) == true, now: Clock.now(tick.date), store: store) }
                            }
                        }
                    }
                    Questions(list: page.faq)
                    KitRow(title: "Le guide de \(guide.name)", kit: .map, path: guide.url)
                } else {
                    StateMessage(title: "Cette sélection n’est plus là", text: "Le guide a changé depuis.", pose: .lookout) { Button("Voir le guide") { router.go(guide.url) }.buttonStyle(ActStyle()) }
                }
            }
        }
        .modifier(Visited(seen: $seen, active: active))
    }
}

/// Une sélection de la rédaction : la même liste que la page du site, dans le même ordre. L'Accueil l'a déjà en mémoire ; sinon elle se lit.
/// Finie, ou d'un site qui ne donne pas la liste, la page de son thème la remplace quand on le connaît.
struct SelectionView: View {
    let city: String
    let id: String
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var shelf = Shelf<Accueil.Edition>()
    /// Le guide de la ville : la phrase de la rédaction sur chaque café, la même que sur le site.
    @StateObject private var guide = Shelf<CityGuide>()
    @State private var seen: Set<String>?

    var body: some View {
        let home = AppRouter.shared.accueil
        let known = [home.mine?.selection, home.edition?.selection, shelf.value?.selection].compactMap { $0 }.first { $0.id == id }
        if let known, let theme = known.theme, known.list == nil || !known.holds(at: Clock.now()) {
            ThemeView(city: city, path: "cafes/\(theme)", first: known.cafes.compactMap { id in store.cafes.first { $0.id == id }?.slug }, active: active, store: store)
        } else {
            GuidePage(title: known?.title ?? "Sélection", active: active, tone: .crema, read: { await shelf.load("api/accueil/\(city).json"); await guide.load("api/cities/\(city).json") }) {
                GuideName(text: known?.title ?? "Sélection")
            } content: {
                if let known { list(known) }
                else if shelf.fresh {
                    StateMessage(title: "Cette sélection n’est plus là", text: "Le guide a changé depuis.", pose: .lookout) { Button("Voir le guide") { AppRouter.shared.nav.push(.club(.city(city))) }.buttonStyle(ActStyle(main: true)) }
                } else if shelf.old || shelf.state == .failed { Unavailable { AppRouter.shared.reread() } }
                else if shelf.state == .absent { Unavailable(cause: .gone) { EmptyView() } }
                else { FormWaiting() }
            }
            .modifier(Visited(seen: $seen, active: active))
        }
    }
    @ViewBuilder private func list(_ selection: Accueil.Selection) -> some View {
        let facts = Dictionary((guide.value?.pages ?? []).flatMap(\.cafes).map { ($0.id, $0.fact) }) { a, _ in a }
        let cafes = (selection.list ?? selection.cafes).compactMap { id in store.cafes.first { $0.id == id } }
        if let intro = selection.intro, !intro.isEmpty { Text(intro).font(.body).lineSpacing(3).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
        if cafes.isEmpty {
            if store.phase == .failed { Unavailable(kept: "La liste n’est pas encore chargée.") { Task { await store.refresh() } } } else { FormWaiting() }
        } else { TapedTitle(cafes.count == 1 ? "L’adresse" : "Les \(cafes.count) adresses", tilt: 1.5, size: .points(23)).padding(.top, T.s3) }
        TimelineView(.everyMinute) { tick in
            VStack(spacing: 0) {
                ForEach(Array(cafes.enumerated()), id: \.element.id) { n, cafe in
                    VStack(alignment: .leading, spacing: 0) {
                        NavigationLink(value: Screen.cafe(cafe.route)) { CafeRow(cafe: cafe, status: cafe.status(at: Clock.now(tick.date)), distance: store.distance(to: cafe), street: true, rank: n + 1) }.buttonStyle(.plain).padding(.horizontal, -T.s4)
                        if let fact = facts[cafe.id], !fact.hasPrefix(cafe.address) { // sans phrase de la rédaction, le site redonne l'adresse, déjà dite
                            Text(fact).font(.subheadline).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s3) }
                        if seen?.contains(cafe.id) == true { Label("Dans ton passeport", kit: .check, size: 16).font(.subheadline.bold()).foregroundStyle(T.cobalt).padding(.bottom, T.s3) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { InkDashes() }
                }
            }
        }
    }
}

/// La tête d'un quartier : le même cadre que sa ville, avec son sticker à la place du plan. Il prend ses couleurs une fois gagné ; un invité le voit tel quel.
private struct QuartierHead: View {
    let page: CityGuide.Page
    let seen: Set<String>?
    let won: Bool
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    private var colored: Bool { won || seen.map { s in page.cafes.allSatisfy { s.contains($0.id) } } ?? true }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StickerArt(path: page.sticker, side: big ? 132 : 180, won: colored).rotationEffect(.degrees(big ? 0 : 3)).accessibilityHidden(true)
                .frame(maxWidth: .infinity).padding(.top, 64).padding(.bottom, big ? T.s4 : 56)
                .background { T.cobalt.ignoresSafeArea(edges: .top) }
            TapedTitle(page.label, size: .points(size > .xLarge ? 32 : 40)).topTitle().padding(.horizontal, T.s4).padding(.top, big ? T.s3 : -48)
        }
    }
}

/// Combien de cafés, sur quelle distance, et ce que j'y ai déjà visité.
private struct QuartierCount: View {
    let page: CityGuide.Page
    let seen: Set<String>?
    var body: some View {
        let done = seen.map { s in page.cafes.filter { s.contains($0.id) }.count }
        VStack(alignment: .leading, spacing: T.s3) {
            Text(plural(page.cafes.count, "café", "cafés") + (page.tourMeters.map { ", environ \(TourStart.length($0)) à vol d’oiseau" } ?? "")).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let done { InkCount(done: done, of: page.cafes.count) }
        }
        .foregroundStyle(T.cobalt)
    }
}

/// La promenade : un repère d'encre par café, dans l'ordre de marche, reliés par le chemin.
private struct Walk: View {
    let stops: [CityGuide.Stop]
    let seen: Set<String>?
    let store: ExploreStore
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize // le repère passe au-dessus des mots, qui prennent toute la largeur
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: T.s3))
        TimelineView(.everyMinute) { tick in
            VStack(spacing: 0) {
                ForEach(Array(stops.enumerated()), id: \.element.id) { i, stop in
                    line {
                        VStack(spacing: T.s1) {
                            InkStep(number: i + 1, done: seen?.contains(stop.id) == true)
                            if !big, i < stops.count - 1 { Trail().stroke(T.cobalt.opacity(0.5), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 7])).frame(width: 14).frame(maxHeight: .infinity).padding(.bottom, T.s1) }
                        }
                        WalkStop(stop: stop, place: i + 1, cafe: store.cafes.first { $0.id == stop.id }, seen: seen?.contains(stop.id) == true, now: Clock.now(tick.date))
                            .padding(.bottom, i < stops.count - 1 ? T.s5 : 0)
                    }
                    .fixedSize(horizontal: false, vertical: true) // le chemin prend la hauteur des mots
                }
            }
        }
    }
}

/// Un repère du chemin : un anneau à visiter, un rond encré une fois le café au passeport.
private struct InkStep: View {
    let number: Int
    let done: Bool
    var body: some View {
        ZStack {
            if done { Circle().fill(T.tomate) } else { Circle().strokeBorder(T.cobalt, lineWidth: 2) }
            Text("\(number)").font(.barTitle).foregroundStyle(done ? T.espresso : T.cobalt)
        }
        .frame(width: 40, height: 40).accessibilityHidden(true) // l'étape se dit avec le café
    }
}

/// Le chemin d'un café au suivant : il serpente à peine.
private struct Trail: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addCurve(to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.maxX + r.width, y: r.minY + r.height * 0.33), control2: CGPoint(x: r.minX - r.width, y: r.minY + r.height * 0.67))
        }
    }
}

private struct WalkStop: View {
    let stop: CityGuide.Stop
    let place: Int
    /// nil : plus dans la liste du guide, ou elle n'est pas chargée.
    let cafe: Cafe?
    let seen: Bool
    let now: Date
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if let cafe { NavigationLink(value: Screen.cafe(cafe.route)) { line }.buttonStyle(PressStyle()) } else { line }
    }
    private var line: some View {
        HStack(alignment: .top, spacing: T.s3) {
            VStack(alignment: .leading, spacing: T.s1) {
                Text(stop.name).font(.headline)
                if seen { Label("Dans ton passeport", kit: .check, size: 16).font(.subheadline.bold()) }
                if let status = cafe?.status(at: now) { OpenLine(status: status) }
                if let note = stop.note { Text(note).font(.subheadline).foregroundStyle(T.muted) }
                Text(stop.fact).font(.subheadline)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let photo = cafe?.photo, !size.isAccessibilitySize { PrintedPhoto(photo, key: stop.id, width: 160, ratio: PhotoFrame.square, framing: .scissors(for: stop.id)).frame(width: 84, height: 84).accessibilityHidden(true) }
        }
        .foregroundStyle(T.cobalt).padding(.top, T.s2).contentShape(Rectangle())
        .accessibilityElement(children: .combine).accessibilityLabel(["Étape \(place)", stop.name, seen ? "dans ton passeport" : nil, cafe?.status(at: now).spoken, stop.note, stop.fact].compactMap { $0 }.joined(separator: ", "))
    }
}

private struct StopRow: View {
    let stop: CityGuide.Stop
    let cafe: Cafe?
    let seen: Bool
    let now: Date
    let store: ExploreStore
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let cafe {
                NavigationLink(value: Screen.cafe(cafe.route)) { CafeRow(cafe: cafe, status: cafe.status(at: now), distance: store.distance(to: cafe)) }.buttonStyle(.plain).padding(.horizontal, -T.s4)
            } else { Text(stop.name).font(.headline).foregroundStyle(T.cobalt).padding(.top, T.s3) }
            VStack(alignment: .leading, spacing: T.s1) {
                if seen { Label("Dans ton passeport", kit: .check, size: 16).font(.subheadline.bold()) }
                if let note = stop.note { Text(note).font(.subheadline.bold()) }
                ForEach(stop.hours ?? [], id: \.day) { h in Text("\(h.day)\u{00A0}: \(h.slots.isEmpty ? "Fermé" : h.slots.joined(separator: ", "))").font(.subheadline) }
                Text(stop.fact).font(.subheadline).foregroundStyle(T.muted)
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s3)
        }
        .frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { InkDashes() }
    }
}

/// Le tour du quartier : sa longueur, où j'en suis, et l'activité en direct sur l'écran verrouillé.
private struct TourPanel: View {
    let page: CityGuide.Page
    let meters: Double
    let seen: Set<String>?
    let store: ExploreStore
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @State private var running = false
    @State private var busy = false
    /// Des adresses fermées aujourd'hui : on le dit une fois, le toucher suivant part quand même.
    @State private var warning: String?
    /// La personne sait qu'un autre tour s'arrêtera.
    @State private var replacing = false
    @State private var problem: String?

    private var ids: [String] { page.cafes.map(\.id) }
    private var done: Int? { seen.map { s in ids.filter(s.contains).count } }
    private static var possible: Bool { if #available(iOS 16.2, *) { true } else { false } }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle("Le tour à pied", size: .points(21))
            Text(page.intro).font(.body).lineSpacing(3)
            if let warning { Text(warning).font(.subheadline) }
            if let problem { Problem(text: problem) }
            if Self.possible, done.map({ $0 < ids.count }) ?? running { // la dernière visite finit le tour : plus rien à arrêter
                Button(running ? "Arrêter le tour" : warning == nil ? "Commencer le tour" : "Commencer quand même") { touch() }
                    .buttonStyle(ActStyle(main: !running, busy: busy)).disabled(busy)
            }
            Button("Voir sur la Carte") { router.go("/fr/carte/" + SiteQuery.of([("q", page.label)])) }.buttonStyle(ActStyle())
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .task(id: "\(active) \(router.signedIn == true) \(done ?? -1)") { if active, router.signedIn == true { let now = await router.tour(.state, path: page.url); if now != .failed { running = now == .on } } else if router.signedIn == false { running = false } }
    }

    private func touch() {
        if !running, warning == nil, let said = TourStart.warning(store.cafes.filter { ids.contains($0.id) }, seen: seen ?? [], now: Clock.now()) {
            warning = said; UIAccessibility.post(notification: .announcement, argument: said)
            return
        }
        Haptic.action()
        busy = true; problem = nil
        let replace = replacing
        let act: TourAct = running ? .stop : .start
        Task {
            let now = await router.tour(act, path: page.url, label: page.label, ids: ids, replace: replace)
            if now == .unsure { // l'attente est finie, pas forcément le départ : seule la relecture le dit
                let real = await router.tour(.state, path: page.url)
                if real != .failed { running = real == .on }
                busy = false; warning = nil; replacing = false
                if act == .start, real == .on { Haptic.success(); return router.say("C’est parti\u{00A0}! Ton tour s’affiche sur l’écran verrouillé.") }
                if act == .stop, real == .off { return router.say("Tour arrêté.") }
                return say(act == .start ? "On ne sait pas si le tour a commencé\u{00A0}: la réponse n’est pas arrivée. Regarde l’écran verrouillé avant de réessayer." : "On ne sait pas si le tour est arrêté\u{00A0}: la réponse n’est pas arrivée. Regarde l’écran verrouillé avant de réessayer.")
            }
            busy = false; warning = nil; replacing = false
            switch now {
            case .other:
                warning = "Un autre tour est en cours. Si tu commences celui-ci, l’autre s’arrête."; replacing = true
                UIAccessibility.post(notification: .announcement, argument: warning)
            case .on: running = true; Haptic.success(); router.say("C’est parti\u{00A0}! Ton tour s’affiche sur l’écran verrouillé.")
            case .off: running = false; router.say("Tour arrêté.")
            case .denied: say("Impossible de l’afficher\u{00A0}: autorise les activités en direct dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}», puis réessaie.")
            case .failed, .unsure: say(act == .stop ? "Le tour n’a pas pu s’arrêter. Réessaie." : "Le tour n’a pas pu commencer. Vérifie ta connexion, puis réessaie.")
            }
        }
    }
    private func say(_ text: String) { problem = text; UIAccessibility.post(notification: .announcement, argument: text) }
}

/// Où boire un café maintenant, ou un des six jours suivants : calculé sur le téléphone, avec la règle de la fiche.
struct OpenDayView: View {
    let active: Bool
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    private let asked: String?
    /// nil : aujourd'hui.
    @State private var day: String?

    init(day: String?, active: Bool, store: ExploreStore) { self.active = active; self.store = store; asked = day; _day = State(initialValue: day) }

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let now = Clock.now(tick.date), cal = store.cafes.first?.calendar ?? Cafe.calendar, country = store.cafes.first?.countrySlug ?? "belgique", days = OpenDay.days(from: now, country: country, in: cal), date = days.first { Heure.key($0, in: cal) == day } ?? now
            GuidePage(title: "Ouverts", active: active, tone: .crema, read: { await store.refresh() }) {
                GuideName(text: Heure.key(date, in: cal) == Heure.key(now, in: cal) ? "Ouverts aujourd’hui" : (days.prefix(7).contains(date) ? "Ouverts \(Heure.jours[Heure.weekday(date, in: cal)])" : "Ouverts le \(Heure.day(date, now: now, in: cal))"))
            } content: {
                VStack(alignment: .leading, spacing: T.s2) {
                    Text(Heure.long(date, in: cal).prefix(1).uppercased() + Heure.long(date, in: cal).dropFirst()).font(.subheadline.weight(.semibold))
                    if let name = Feries.name(date, country: country, in: cal) { Text("\(name)\u{00A0}: les horaires habituels sont à vérifier auprès du café.").font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                }
                .foregroundStyle(T.cobalt)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: T.s2) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            FilterChip(label: (i == 0 ? "Aujourd’hui" : i == 1 ? "Demain" : i < 7 ? Heure.jours[Heure.weekday(d, in: cal)].capitalized : Heure.day(d, now: now, in: cal)) + (Feries.name(d, country: country, in: cal).map { " · \($0)" } ?? ""), on: Heure.key(d, in: cal) == Heure.key(date, in: cal)) { day = i == 0 ? nil : Heure.key(d, in: cal) }
                        }
                    }
                    .padding(.horizontal, T.s4)
                }
                .padding(.horizontal, -T.s4)
                if let since = store.staleSince { OfflineBanner(text: ExploreView.stale(since)) }
                if store.cafes.isEmpty {
                    if store.phase == .failed { Unavailable { Task { await store.refresh() } } } else { Waiting(label: "Chargement").frame(height: 240) }
                }
                ForEach(OpenDay.groups(store.cafes, on: date, now: now), id: \.group) { g in
                    MeGroup(title: g.group.title(saved: g.rows.contains { $0.cafe.stale == true })) {
                        ForEach(g.rows) { r in
                            NavigationLink(value: Screen.cafe(r.cafe.route)) { NavRow(title: r.cafe.name, detail: [r.text, r.cafe.quartier ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")) }.buttonStyle(PressStyle())
                        }
                    }
                }
                Text("Les horaires habituels, remplacés par ce que le café annonce pour un jour particulier. Un jour férié sans annonce reste «\u{00A0}à confirmer\u{00A0}», jamais «\u{00A0}fermé\u{00A0}».").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                SiteRow(title: "Comment on vérifie les horaires", path: "/fr/methode/horaires/")
            }
        }
        .onChange(of: asked) { day = $0 }
    }
}
