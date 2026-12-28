import SwiftUI

/// Une ville du guide : ses quartiers, ses sélections, ce qui est ouvert, et comment on choisit. La liste des cafés, elle, est l'Accueil.
struct CityView: View {
    let city: String
    let active: Bool
    @StateObject private var shelf = Shelf<CityGuide>()
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        PageFrame(title: shelf.value?.name ?? "Guide", active: active, read: { await shelf.load("api/cities/\(city).json") }, titled: false) {
            ShelfGate(shelf: shelf) { guide in
                VStack(alignment: .leading, spacing: T.s2) {
                    PageTitle(text: guide.name)
                    Text("\(guide.countryName) · \(plural(guide.cafeCount, "café", "cafés"))").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(T.cobalt)
                CityParagraphs(texts: guide.intro)
                MeGroup {
                    SiteRow(title: "Tous les cafés", icon: "list.bullet", path: "/fr/explore/")
                    SiteRow(title: "Ouverts aujourd’hui", icon: "clock", path: guide.url + "cafes/ouverts-aujourdhui/")
                }
                if !guide.pages(.quartier).isEmpty { CityQuartiers(pages: guide.pages(.quartier)) }
                if !guide.pages(.cafes).isEmpty { MeGroup(title: "Selon l’envie") { ForEach(guide.pages(.cafes), id: \.slug) { SiteRow(title: $0.label, value: "\($0.cafes.count)", path: $0.url) } } }
                if !guide.method.isEmpty { MeGroup(title: "Comment on choisit") { CityParagraphs(texts: guide.method).padding(.top, T.s1) } }
                Questions(list: guide.faq)
            }
        }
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
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        MeGroup(title: "Par quartier", note: "Visite tous les cafés d’un quartier pour décrocher son sticker.") {
            Rangs(columns: size.isAccessibilitySize ? 2 : 3, gap: T.s2, rowGap: T.s4) {
                ForEach(pages, id: \.slug) { p in
                    Button { router.go(p.url) } label: {
                        VStack(spacing: T.s1) {
                            StickerArt(path: p.sticker, side: 88)
                            Text(p.label).font(.subheadline.bold())
                            Text(plural(p.cafes.count, "café", "cafés")).font(.footnote).foregroundStyle(T.muted)
                        }
                        .multilineTextAlignment(.center).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: T.tap).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                }
            }
            .padding(.top, T.s2)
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
    /// Les cafés déjà au passeport ; nil : invité, ou pas encore lu.
    @State private var seen: Set<String>?

    var body: some View {
        PageFrame(title: shelf.value?.pages.first { $0.path == path }?.label ?? "Sélection", active: active, read: read, titled: false) {
            ShelfGate(shelf: shelf) { guide in
                if let page = guide.pages.first(where: { $0.path == path }) {
                    VStack(alignment: .leading, spacing: T.s3) {
                        PageTitle(text: page.title)
                        Text(page.intro).font(.body).lineSpacing(3)
                    }
                    .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    if let meters = page.tourMeters { TourPanel(page: page, meters: meters, seen: seen, store: store, active: active) }
                    TimelineView(.everyMinute) { tick in
                        VStack(spacing: 0) {
                            ForEach(Array(page.cafes.enumerated()), id: \.element.id) { i, stop in
                                StopRow(stop: stop, place: page.tourMeters == nil ? nil : i + 1, cafe: store.cafes.first { $0.id == stop.id }, seen: seen?.contains(stop.id) == true, now: Clock.now(tick.date), store: store)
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
        .onChange(of: router.signedIn) { if $0 != true { seen = nil } }
        .onReceive(router.passport.$life.dropFirst()) { _ in seen = nil; Task { await visited() } } // un autre membre, sans passer par invité
    }
    private func read() async {
        async let mine: Void = visited()
        await shelf.load("api/cities/\(city).json")
        await mine
    }
    private func visited() async {
        guard router.signedIn == true, await router.siteBack() else { return }
        if let ids = await router.visitedCafes() { seen = ids }
    }
}

private struct StopRow: View {
    let stop: CityGuide.Stop
    /// Sa place dans le tour.
    let place: Int?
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
                if place != nil || seen {
                    HStack(spacing: T.s2) {
                        if let place { Text("Étape \(place)").font(.subheadline.bold()) }
                        if seen { Label("Dans ton passeport", systemImage: "checkmark").font(.subheadline.bold()) }
                    }
                }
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
            Text("Dans l’ordre de marche, environ \(TourStart.length(meters)) à vol d’oiseau.").font(.body)
            if let done {
                InkBar(share: Double(done) / Double(max(1, ids.count)))
                Text("Ton tour du quartier : \(done) sur \(ids.count)").font(.subheadline.bold().monospacedDigit())
            }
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
                    if store.phase == .failed { StateMessage(title: "La liste n’a pas pu être chargée.", text: "Vérifie ta connexion, puis réessaie.", drawing: "Pluie") { Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle()) } } else { Waiting(label: "Chargement").frame(height: 240) }
                }
                ForEach(OpenDay.groups(store.cafes, on: date, now: now), id: \.group) { g in
                    MeGroup(title: g.group.title(saved: g.rows.contains { $0.cafe.stale == true })) {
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
