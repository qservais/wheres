import Combine
import CoreLocation
import SwiftUI

/// D'où viennent les données : le site, ou un dossier de fixtures en debug (`-WCAPIBase file:///…`, mobile/ios/tests/README.md).
enum API {
    static let city = "liege" // shortcut: une seule ville dans le guide ; un choix de ville le jour où une deuxième ouvre.
    static let base: URL = {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "WCAPIBase"), let url = URL(string: s) { return url }
        #endif
        return Site.base
    }()
    static var list: URL {
        let url = base.appendingPathComponent("api/cafes.json")
        return base.isFileURL ? url : URL(string: "\(url.absoluteString)?city=\(city)")!
    }
    static func detail(_ route: CafeRoute) -> URL { base.appendingPathComponent("api/cafes/\(route.city)/\(route.slug).json") }

    static func get(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10))
        guard (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// L'heure affichée : celle du téléphone, ou une heure figée pour les captures (`-WCNow 2026-12-28T09:00:00Z`, debug).
enum Clock {
    static let fixed: Date? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "WCNow").flatMap { ISO8601DateFormatter().date(from: $0) }
        #else
        return nil
        #endif
    }()
    static func now(_ real: Date = Date()) -> Date { fixed ?? real }
}

@MainActor
final class ExploreStore: ObservableObject {
    enum Phase { case loading, ready, failed }
    @Published private(set) var cafes: [Cafe] = []
    @Published private(set) var phase = Phase.loading
    /// La liste affichée vient du disque et le site ne répond pas : date de cette liste.
    @Published private(set) var staleSince: Date?
    @Published private(set) var here: CLLocation?
    /// Une lecture du site est en cours : le bandeau « Hors ligne » attend son verdict.
    @Published private(set) var refreshing = false
    private var details: [CafeRoute: CafeDetail] = [:]
    private var located = false

    private static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("explore-\(API.city).json")
    /// Dernière liste reçue du site. Dans les réglages de l'app, pas lue sur le fichier (API à raison déclarée).
    private static let okKey = "wc.explore.ok"
    private var lastSuccess: Date? {
        get { UserDefaults.standard.object(forKey: Self.okKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Self.okKey) }
    }
    private var isFresh: Bool { lastSuccess.map { Date().timeIntervalSince($0) < 300 } ?? false }

    init() {
        // La dernière liste connue, lue avant la première image : pas d'écran vide au lancement, et une liste hors ligne.
        if let data = try? Data(contentsOf: Self.file), let page = try? JSONDecoder().decode(Cafes.Page.self, from: data), !page.cafes.isEmpty {
            cafes = Self.listed(page.cafes)
            phase = .ready
            if !isFresh { staleSince = lastSuccess ?? .distantPast } // plus de 5 minutes : à confirmer par le site
        }
    }

    private static func listed(_ all: [Cafe]) -> [Cafe] { all.filter { $0.status != "closed" } }
    func cafe(_ route: CafeRoute) -> Cafe? { cafes.first { $0.slug == route.slug && $0.citySlug == route.city } }

    /// À l'affichage d'Explorer et au retour au premier plan : relire le site seulement si la liste a plus de 5 minutes.
    func refreshIfOld() async {
        if !located { located = true; Task { await locate() } }
        if !isFresh || cafes.isEmpty { await refresh() }
    }

    func refresh() async {
        refreshing = true
        defer { refreshing = false }
        do {
            let data = try await API.get(API.list)
            let fresh = Self.listed(try JSONDecoder().decode(Cafes.Page.self, from: data).cafes)
            guard !fresh.isEmpty else { throw URLError(.zeroByteResource) } // une liste vide en 200 est une panne : on garde ce qu'on a
            cafes = fresh
            try? data.write(to: Self.file, options: .atomic)
            lastSuccess = Date()
            staleSince = nil
            phase = .ready
            Task { await locate() } // à part : le geste de rafraîchissement n'attend pas le GPS
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { return } // l'écran est parti : ce n'est pas une panne
            if cafes.isEmpty { phase = .failed } else { staleSince = lastSuccess ?? .distantPast }
        }
    }

    /// La première réponse, liste ou échec : un lien reçu au lancement attend de savoir si son café est dans le guide.
    func settled() async {
        if phase != .loading { return }
        for await p in $phase.values where p != .loading { break }
    }

    /// La position, seulement si elle est déjà accordée : Explorer ne pose jamais la question.
    private func locate() async {
        let reader = OneShotLocation()
        guard await reader.allowed(ask: false) else { here = nil; return }
        here = await reader.current()
    }

    func distance(to cafe: Cafe) -> String? {
        guard let here else { return nil }
        let m = cafe.meters(from: here)
        return m <= Cafes.reach ? Cafes.label(meters: m) : nil // hors des villes du guide, une distance ne dit rien
    }

    /// Le détail d'une fiche, frais. nil : la route ne répond pas 200 ou ne rend pas notre JSON (le site en panne rend une page HTML) ;
    /// la fiche garde alors ce que la liste sait.
    func detail(_ route: CafeRoute) async -> CafeDetail? {
        guard let data = try? await API.get(API.detail(route)), let d = try? JSONDecoder().decode(CafeDetail.self, from: data), d.cafe.slug == route.slug else { return nil }
        details[route] = d
        return d
    }
    func knownDetail(_ route: CafeRoute) -> CafeDetail? { details[route] }
}

struct ExploreView: View {
    @ObservedObject var store: ExploreStore
    @Binding var filter: ExploreFilter
    /// Les lignes à l'écran, notées sans réévaluer la liste (RowTracker n'est pas observé).
    let rows: RowTracker
    @Environment(\.scenePhase) private var phase
    @State private var slow = false
    @State private var restored = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TimelineView(.everyMinute) { tick in // un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure
            let now = Clock.now(tick.date), shown = filter.apply(to: store.cafes, now: now)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !store.cafes.isEmpty { quartiers; chips }
                        if let since = store.staleSince, !store.refreshing { offline(since) }
                        if store.cafes.isEmpty { starting } else if shown.isEmpty { nothing } else {
                            Text(count(shown.count)).font(.footnote.weight(.semibold)).foregroundStyle(Kit.muted)
                                .padding(.horizontal, T.s4).padding(.top, 4).padding(.bottom, 8)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(shown, id: \.id) { cafe in
                                NavigationLink(value: Screen.cafe(cafe.route)) {
                                    CafeRow(cafe: cafe, status: cafe.status(at: now), distance: store.distance(to: cafe))
                                        .overlay(alignment: .bottom) { Hairline().padding(.leading, T.s4) }
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(TapGesture().onEnded { Perf.mark("tap \(cafe.slug)") })
                                .id(cafe.id)
                                .onAppear { rows.visible.insert(cafe.id) }
                                .onDisappear { rows.visible.remove(cafe.id) }
                            }
                            .onAppear { Perf.once("explore-ready") }
                        }
                    }
                    .padding(.bottom, 12)
                    .background(GrainProbe())
                }
                .modifier(GrainScroll(active: router.path.isEmpty))
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await store.refresh() }
                .onChange(of: store.cafes.count) { _ in restore(proxy) }
                .onAppear { restore(proxy) }
                .onChange(of: router.anchor) { slug in if let id = store.cafes.first(where: { $0.slug == slug })?.id { proxy.scrollTo(id, anchor: .top) } }
            }
        }
        .background(T.crema.ignoresSafeArea())
        .navigationTitle("Explorer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("EXPLORER").font(Kit.display(20, relativeTo: .headline)).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader) } }
        .searchable(text: $filter.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Café, rue, quartier…")
        .autocorrectionDisabled()
        .toolbarBackground(T.crema, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar) // opaque : rien de ce qui défile ne se lit sous l'en-tête
        .task { await store.refreshIfOld() }
        .onChange(of: phase) { now in if now == .active { Task { await store.refreshIfOld() } } } // un café fermé ce matin ne reste pas « Ouvert »
        .task { try? await Task.sleep(nanoseconds: 500_000_000); slow = true } // en deçà, un indicateur ne ferait que clignoter
    }

    private func restore(_ proxy: ScrollViewProxy) {
        guard !restored, !store.cafes.isEmpty else { return }
        if let top = rows.restore, store.cafes.contains(where: { $0.id == top }) { proxy.scrollTo(top, anchor: .top) }
        DispatchQueue.main.async { restored = true }
    }

    private func set(_ change: () -> Void) { reduceMotion ? change() : withAnimation(.easeOut(duration: 0.2), change) }

    private func count(_ n: Int) -> String {
        let total = store.cafes.count, city = store.cafes.first?.cityName ?? "Liège"
        if filter.isEmpty { return total == 1 ? "1 café à \(city)" : "\(total) cafés à \(city)" }
        return n == 1 ? "1 café sur \(total)" : "\(n) cafés sur \(total)"
    }

    /// Les quartiers de la liste, du plus fourni au moins fourni : un seul à la fois, combinable avec les envies.
    private var quartiers: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ExploreFilter.quartiers(in: store.cafes), id: \.self) { name in
                    FilterChip(label: name, on: filter.quartier == name) { set { filter.quartier = filter.quartier == name ? nil : name } }
                }
            }
            .padding(.horizontal, T.s4).padding(.top, 8)
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Quartiers")
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(label: "Ouvert maintenant", on: filter.openNow) { set { filter.openNow.toggle() } }
                ForEach(Envies.available(in: store.cafes), id: \.self) { tag in
                    FilterChip(label: Envies.label(tag) ?? tag, on: filter.tags.contains(tag)) {
                        set { if filter.tags.remove(tag) == nil { filter.tags.insert(tag) } }
                    }
                }
            }
            .padding(.horizontal, T.s4).padding(.vertical, 8)
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Envies")
    }

    private func offline(_ since: Date) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "wifi.slash").accessibilityHidden(true)
            Text(since == .distantPast ? "Hors ligne : les horaires ont pu changer. Tire vers le bas pour réessayer."
                 : "Hors ligne : liste du \(Self.stamp(since)). Les horaires ont pu changer. Tire vers le bas pour réessayer.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(T.miel)
        .padding(.horizontal, T.s4).padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }

    /// « 27 décembre à 14 h 05 »
    static func stamp(_ date: Date) -> String {
        let c = Cafe.calendar.dateComponents([.hour, .minute], from: date)
        return "\(Heure.long(date).drop { $0 != " " }.dropFirst()) à \(Heure.label(c.hour! * 60 + c.minute!))"
    }

    @ViewBuilder private var starting: some View {
        if store.phase == .failed {
            message("La liste n’a pas pu être chargée.", "Vérifie ta connexion, puis réessaie.") {
                Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle())
            }
        } else if slow {
            ProgressView().tint(T.cobalt).frame(maxWidth: .infinity).padding(.top, 80).accessibilityLabel("Chargement des cafés")
        }
    }

    private var nothing: some View {
        message("Aucun café ne correspond.", filter.openNow ? "Aucun n’est ouvert en ce moment avec ces critères." : "Essaie un autre mot ou retire un filtre.") {
            Button("Tout effacer") { set { filter = ExploreFilter() } }.buttonStyle(ActStyle())
        }
    }

    private func message<A: View>(_ title: String, _ body: String, @ViewBuilder action: () -> A) -> some View {
        VStack(spacing: 12) {
            SectionTitle(text: title).multilineTextAlignment(.center)
            Text(body).font(.body).foregroundStyle(T.cobalt).multilineTextAlignment(.center)
            action().padding(.top, 8).frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 56)
    }
}

/// Les cafés d'une envie ou d'un quartier, ouverts depuis une fiche : une liste de résultats avec son titre, poussée sur la pile.
/// Les filtres d'Explorer ne sont pas touchés, et le retour rend la fiche d'où l'on vient.
struct FilteredListView: View {
    let list: ListFilter
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let now = Clock.now(tick.date), shown = list.filter.apply(to: store.cafes, now: now)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if shown.isEmpty {
                        Text(store.cafes.isEmpty ? "La liste n’est pas encore chargée." : "Aucun café ici pour le moment.").font(.body).foregroundStyle(T.cobalt)
                            .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 56)
                    } else {
                        Text(shown.count == 1 ? "1 café" : "\(shown.count) cafés").font(.footnote.weight(.semibold)).foregroundStyle(Kit.muted)
                            .padding(.horizontal, T.s4).padding(.vertical, 8).accessibilityAddTraits(.isHeader)
                    }
                    ForEach(shown, id: \.id) { cafe in
                        NavigationLink(value: Screen.cafe(cafe.route)) {
                            CafeRow(cafe: cafe, status: cafe.status(at: now), distance: store.distance(to: cafe))
                                .overlay(alignment: .bottom) { Hairline().padding(.leading, T.s4) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 12)
                .background(GrainProbe())
            }
            .modifier(GrainScroll(active: router.path.last == .list(list)))
        }
        .background(T.crema.ignoresSafeArea())
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(list.title.uppercased(with: Locale(identifier: "fr"))).font(Kit.display(20, relativeTo: .headline)).foregroundStyle(T.cobalt)
                    .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            }
        }
        .toolbarBackground(T.crema, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Les lignes visibles d'Explorer : un objet simple, non observé, pour que chaque ligne qui entre ou sort ne réévalue pas la liste.
final class RowTracker {
    var visible: Set<String> = []
    /// Première ligne à rendre visible après une relance par le système.
    var restore: String?
}

struct CafeRow: View {
    let cafe: Cafe
    let status: OpenStatus
    let distance: String?
    @Environment(\.dynamicTypeSize) private var size

    private var place: String { [cafe.branch, cafe.quartier, distance].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RemoteImage(url: Site.media(cafe.photo?.thumb ?? cafe.photo?.url))
                .frame(width: size.isAccessibilitySize ? 56 : 76, height: size.isAccessibilitySize ? 56 : 76)
            VStack(alignment: .leading, spacing: 4) {
                Text(cafe.shortName).font(.headline).foregroundStyle(T.cobalt)
                if !place.isEmpty { Text(place).font(.subheadline).foregroundStyle(Kit.muted) }
                OpenLine(status: status)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(T.cobalt).padding(.top, 4).accessibilityHidden(true)
        }
        .padding(.horizontal, T.s4).padding(.vertical, 12)
        .frame(minHeight: T.rowH)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([cafe.shortName, place.replacingOccurrences(of: " · ", with: ", "), status.spoken].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}
