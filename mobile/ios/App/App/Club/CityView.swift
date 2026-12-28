import SwiftUI

/// Une ville du guide : son timbre et où j'en suis, puis ses quartiers à explorer. La liste des cafés, elle, est l'Accueil.
struct CityView: View {
    let city: String
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var shelf = Shelf<CityGuide>()
    @EnvironmentObject private var router: AppRouter
    @State private var seen: Set<String>?

    var body: some View {
        PageFrame(title: shelf.value?.name ?? "Guide", active: active, read: { await shelf.load("api/cities/\(city).json") }, titled: false) {
            ShelfGate(shelf: shelf) { guide in
                CityHead(guide: guide, done: seen.map { guide.visited($0, listed: store.cafes.filter { $0.citySlug == city }.map(\.id)) })
                if !guide.pages(.quartier).isEmpty { CityQuartiers(pages: guide.pages(.quartier), seen: seen, won: { router.won($0, in: city) }) }
                MeGroup {
                    SiteRow(title: "Tous les cafés", icon: "list.bullet", path: "/fr/explore/")
                    SiteRow(title: "Ouverts aujourd’hui", icon: "clock", path: guide.url + "cafes/ouverts-aujourdhui/")
                }
                if !guide.pages(.cafes).isEmpty { EnvieChips(pages: guide.pages(.cafes)) }
                MeGroup(title: "Le guide") { CityParagraphs(texts: guide.intro + guide.method).padding(.top, T.s1) }
                Questions(list: guide.faq)
            }
        }
        .modifier(Visited(seen: $seen, active: active))
    }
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

private struct CityHead: View {
    let guide: CityGuide
    let done: Int?
    @Environment(\.dynamicTypeSize) private var size
    /// Les fichiers du kit portent le nom anglais de la ville (src/lib/city-stamps.ts) ; le guide ne donne que le sien.
    private static let english = ["bruxelles": "brussels", "anvers": "antwerp", "gand": "ghent", "louvain": "leuven", "aix-la-chapelle": "aachen"]
    var body: some View {
        SideBySide(alignment: .center, gap: T.s4, stacked: T.s3) {
            VStack(alignment: .leading, spacing: T.s2) {
                PageTitle(text: guide.name)
                Text("\(plural(guide.cafeCount, "café", "cafés")) à explorer").font(.body.bold())
                if let done { InkCount(done: done, of: guide.cafeCount) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            StickerArt(path: "/brand/city-stamps/png/\(Self.english[guide.slug] ?? guide.slug).png", side: size.isAccessibilitySize ? 96 : 132).rotationEffect(.degrees(-3))
        }
        .padding(.bottom, T.s2)
        .foregroundStyle(T.cobalt)
    }
}

/// La part visitée, en encre et en mots.
private struct InkCount: View {
    let done: Int, of: Int
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            InkBar(share: Double(done) / Double(max(1, of)))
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
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: pages.count > 1 ? "Par quartier" : "Son quartier")
            if pages.count == 1 || size.isAccessibilitySize { ForEach(pages, id: \.slug) { door($0, wide: true) } }
            else { Rangs(columns: 2, gap: T.s3, rowGap: T.s5) { ForEach(pages, id: \.slug) { door($0, wide: false) } } }
        }
    }
    private func door(_ p: CityGuide.Page, wide: Bool) -> some View { QuartierDoor(page: p, seen: seen, won: won(p), wide: wide) }
}

/// L'entrée d'un quartier : son sticker, son nom, ce qu'il reste à y voir. Le sticker prend ses couleurs une fois gagné ; un invité le voit tel quel.
private struct QuartierDoor: View {
    let page: CityGuide.Page
    let seen: Set<String>?
    let won: Bool
    /// Seul sur sa ligne : l'image à côté des mots.
    let wide: Bool
    @EnvironmentObject private var router: AppRouter
    private var left: Int? { seen.map { s in page.cafes.filter { !s.contains($0.id) }.count } }
    private var said: String {
        switch left {
        case nil: plural(page.cafes.count, "café", "cafés")
        case 0: "Tout visité"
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
                VStack(spacing: T.s1) { StickerArt(path: page.sticker, side: 128, won: left == nil || left == 0 || won); words }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(T.cobalt).buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .accessibilityHint(left == 0 || won ? "" : "Visite tous les cafés du quartier pour décrocher son sticker.")
    }
    @ViewBuilder private var words: some View {
        Text(page.label).font(.headline).fixedSize(horizontal: false, vertical: true)
        if left == 0 { Label(said, systemImage: "checkmark").font(.subheadline.bold()) } else { Text(said).font(.subheadline).foregroundStyle(T.muted) }
    }
}

/// Les sélections de la ville, en pastilles : on choisit une envie, pas une ligne de tableau.
private struct EnvieChips: View {
    let pages: [CityGuide.Page]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            SectionTitle(text: "Selon l’envie")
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
                        .disclosureGroupStyle(Unfold()).foregroundStyle(T.cobalt).padding(.vertical, T.s1).overlay(alignment: .bottom) { Hairline() }
                }
            }
        }
    }
}

/// Une sélection (« Brunch »), ou un quartier et son tour dans l'ordre de marche.
struct ThemeView: View {
    let city: String
    let path: String
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var shelf = Shelf<CityGuide>()
    @EnvironmentObject private var router: AppRouter
    @State private var seen: Set<String>?

    var body: some View {
        PageFrame(title: shelf.value?.pages.first { $0.path == path }?.label ?? "Sélection", active: active, read: { await shelf.load("api/cities/\(city).json") }, titled: false) {
            ShelfGate(shelf: shelf) { guide in
                if let page = guide.pages.first(where: { $0.path == path }) {
                    if let meters = page.tourMeters {
                        QuartierHead(page: page, seen: seen, won: router.won(page, in: city))
                        Walk(stops: page.cafes, seen: seen, store: store)
                        TourPanel(page: page, meters: meters, seen: seen, store: store, active: active)
                    } else {
                        VStack(alignment: .leading, spacing: T.s3) {
                            PageTitle(text: page.title)
                            Text(page.intro).font(.body).lineSpacing(3)
                        }
                        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                        TimelineView(.everyMinute) { tick in
                            VStack(spacing: 0) {
                                ForEach(page.cafes) { stop in StopRow(stop: stop, cafe: store.cafes.first { $0.id == stop.id }, seen: seen?.contains(stop.id) == true, now: Clock.now(tick.date), store: store) }
                            }
                        }
                    }
                    Questions(list: page.faq)
                    SiteRow(title: "Le guide de \(guide.name)", icon: "building.2", path: guide.url)
                } else {
                    StateMessage(title: "Cette sélection n’est plus là", text: "Le guide a changé depuis.", drawing: "Vide") { Button("Voir le guide") { router.go(guide.url) }.buttonStyle(ActStyle()) }
                }
            }
        }
        .modifier(Visited(seen: $seen, active: active))
    }
}

/// Le quartier : son nom, son sticker, ce que j'y ai déjà visité.
private struct QuartierHead: View {
    let page: CityGuide.Page
    let seen: Set<String>?
    let won: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let done = seen.map { s in page.cafes.filter { s.contains($0.id) }.count }
        VStack(alignment: .leading, spacing: T.s3) {
            PageTitle(text: page.label)
            SideBySide(alignment: .center, gap: T.s4) {
                VStack(alignment: .leading, spacing: T.s2) {
                    Text(plural(page.cafes.count, "café", "cafés") + (page.tourMeters.map { ", environ \(TourStart.length($0)) à vol d’oiseau" } ?? "")).font(.body.bold())
                    if let done { InkCount(done: done, of: page.cafes.count) }
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                StickerArt(path: page.sticker, side: size.isAccessibilitySize ? 96 : 112, won: done == nil || done == page.cafes.count || won)
            }
        }
        .foregroundStyle(T.cobalt)
    }
}

/// La promenade : un repère d'encre par café, dans l'ordre de marche, reliés par le chemin.
private struct Walk: View {
    let stops: [CityGuide.Stop]
    let seen: Set<String>?
    let store: ExploreStore
    var body: some View {
        TimelineView(.everyMinute) { tick in
            VStack(spacing: 0) {
                ForEach(Array(stops.enumerated()), id: \.element.id) { i, stop in
                    HStack(alignment: .top, spacing: T.s3) {
                        VStack(spacing: T.s1) {
                            InkStep(number: i + 1, done: seen?.contains(stop.id) == true)
                            if i < stops.count - 1 { Trail().stroke(T.cobalt.opacity(0.5), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 7])).frame(width: 14).frame(maxHeight: .infinity).padding(.bottom, T.s1) }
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
            Text("\(number)").font(.barTitle).foregroundStyle(done ? T.crema : T.cobalt)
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
                if seen { Label("Dans ton passeport", systemImage: "checkmark").font(.subheadline.bold()) }
                if let status = cafe?.status(at: now) { OpenLine(status: status) }
                if let note = stop.note { Text(note).font(.subheadline).foregroundStyle(T.muted) }
                Text(stop.fact).font(.subheadline)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let photo = cafe?.photo, !size.isAccessibilitySize { RemoteImage(url: Site.media(photo.thumb ?? photo.url)).frame(width: 76, height: 76).accessibilityHidden(true) }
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
                if seen { Label("Dans ton passeport", systemImage: "checkmark").font(.subheadline.bold()) }
                if let note = stop.note { Text(note).font(.subheadline.bold()) }
                ForEach(stop.hours ?? [], id: \.day) { h in Text("\(h.day) : \(h.slots.isEmpty ? "Fermé" : h.slots.joined(separator: ", "))").font(.subheadline) }
                Text(stop.fact).font(.subheadline).foregroundStyle(T.muted)
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s3)
        }
        .frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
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
            SectionTitle(text: "Le tour à pied")
            Text(page.intro).font(.body).lineSpacing(3)
            if let warning { Text(warning).font(.subheadline) }
            if let problem { Problem(text: problem) }
            if Self.possible, done.map({ $0 < ids.count }) ?? running { // la dernière visite finit le tour : plus rien à arrêter
                Button { touch() } label: { if busy { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") } else { Text(running ? "Arrêter le tour" : warning == nil ? "Commencer le tour" : "Commencer quand même") } }
                    .buttonStyle(ActStyle(main: !running)).disabled(busy)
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
                if act == .start, real == .on { Haptic.success(); return router.say("C’est parti ! Ton tour s’affiche sur l’écran verrouillé.") }
                if act == .stop, real == .off { return router.say("Tour arrêté.") }
                return say(act == .start ? "On ne sait pas si le tour a commencé : la réponse n’est pas arrivée. Regarde l’écran verrouillé avant de réessayer." : "On ne sait pas si le tour est arrêté : la réponse n’est pas arrivée. Regarde l’écran verrouillé avant de réessayer.")
            }
            busy = false; warning = nil; replacing = false
            switch now {
            case .other:
                warning = "Un autre tour est en cours. Si tu commences celui-ci, l’autre s’arrête."; replacing = true
                UIAccessibility.post(notification: .announcement, argument: warning)
            case .on: running = true; Haptic.success(); router.say("C’est parti ! Ton tour s’affiche sur l’écran verrouillé.")
            case .off: running = false; router.say("Tour arrêté.")
            case .denied: say("Impossible de l’afficher : autorise les activités en direct dans Réglages, Where’s Coffee?, puis réessaie.")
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
            let now = Clock.now(tick.date), days = OpenDay.days(from: now), date = days.first { Heure.key($0) == day } ?? now
            PageFrame(title: "Ouverts", active: active, read: { await store.refresh() }, titled: false) {
                VStack(alignment: .leading, spacing: T.s2) {
                    PageTitle(text: Heure.key(date) == Heure.key(now) ? "Ouverts aujourd’hui" : (days.prefix(7).contains(date) ? "Ouverts \(Heure.jours[Heure.weekday(date)])" : "Ouverts le \(Heure.day(date, now: now))"))
                    Text(Heure.long(date).prefix(1).uppercased() + Heure.long(date).dropFirst()).font(.subheadline.weight(.semibold))
                    if let name = Feries.name(date) { Text("\(name) : les horaires habituels sont à vérifier auprès du café.").font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                }
                .foregroundStyle(T.cobalt)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: T.s2) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            FilterChip(label: (i == 0 ? "Aujourd’hui" : i == 1 ? "Demain" : i < 7 ? Heure.jours[Heure.weekday(d)].capitalized : Heure.day(d, now: now)) + (Feries.name(d).map { " · \($0)" } ?? ""), on: Heure.key(d) == Heure.key(date)) { day = i == 0 ? nil : Heure.key(d) }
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
                    MeGroup(title: g.group.title) {
                        ForEach(g.rows) { r in
                            NavigationLink(value: Screen.cafe(r.cafe.route)) { NavRow(title: r.cafe.name, detail: [r.text, r.cafe.quartier ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")) }.buttonStyle(PressStyle())
                        }
                    }
                }
                Text("Les horaires habituels, remplacés par ce que le café annonce pour un jour particulier. Un jour férié sans annonce reste « à confirmer », jamais « fermé ».").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                SiteRow(title: "Comment on vérifie les horaires", path: "/fr/methode/horaires/")
            }
        }
        .onChange(of: asked) { day = $0 }
    }
}
