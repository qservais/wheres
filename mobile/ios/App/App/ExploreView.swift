import Combine
import CoreLocation
import SwiftUI

/// D'où viennent les données : le site, ou un dossier de fixtures en debug (`-WCAPIBase file:///…`, mobile/ios/tests/README.md).
enum API {
    /// La ville consultée : le dernier choix (AccueilModel). Avant la première lecture de la liste des villes, celle par laquelle le guide a commencé.
    static let cityKey = "wc.ville"
    static var city: String { UserDefaults.standard.string(forKey: cityKey) ?? "liege" }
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
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard status == 200 else { throw URLError(status == 404 ? .fileDoesNotExist : .badServerResponse) }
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
    /// Debug (`-WCFrom <date>`) : l'horloge part de là et avance, pour passer minuit.
    private static let shift: TimeInterval = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "WCFrom").flatMap { ISO8601DateFormatter().date(from: $0) }.map { $0.timeIntervalSinceNow } ?? 0
        #else
        return 0
        #endif
    }()
    static func now(_ real: Date = Date()) -> Date { fixed ?? real.addingTimeInterval(shift) }
}

@MainActor
final class ExploreStore: ObservableObject {
    enum Phase { case loading, ready, failed }
    @Published private(set) var cafes: [Cafe] = [] { didSet { twins = Cafes.twins(cafes) } }
    /// Ceux qu'un nom seul ne distingue pas : leur rue s'écrit à côté.
    private(set) var twins: Set<String> = []
    @Published private(set) var phase = Phase.loading
    /// La liste affichée vient du disque et le site ne répond pas : date de cette liste.
    @Published private(set) var staleSince: Date?
    @Published private(set) var here: CLLocation?
    /// Une lecture du site est en cours : le bandeau « Hors ligne » attend son verdict.
    @Published private(set) var refreshing = false
    /// Les cafés déjà au journal du membre, lus quand on demande « Pas encore visités » (AppRouter.readVisits) et d'avance par l'Accueil (JournalAhead). En mémoire seulement.
    @Published private(set) var visits = Heard<Set<String>>()
    /// Mes passages par café, pour « Mes plus visités ». Oubliés avec les visites.
    @Published var passages: [String: Int] = [:]
    func learn(_ new: Heard<Set<String>>) { visits = new; if new.value == nil { passages = [:] }; cafes = marked(cafes) }
    private func marked(_ list: [Cafe]) -> [Cafe] { list.map { var c = $0; c.unvisited = visits.value.map { !$0.contains(c.id) }; return c } }
    private var details: [CafeRoute: CafeDetail] = [:]
    /// Les cafés que le site dit ne pas connaître (404). Une panne ou une coupure n'en fait pas partie.
    private(set) var absent: Set<CafeRoute> = []
    private var located = false

    private static var file: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("explore-\(API.city).json") }
    /// Dernière liste reçue du site. Dans les réglages de l'app, pas lue sur le fichier (API à raison déclarée).
    private static var okKey: String { "wc.explore.ok.\(API.city)" }
    private(set) var lastSuccess: Date? {
        get { UserDefaults.standard.object(forKey: Self.okKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Self.okKey) }
    }
    private var isFresh: Bool { lastSuccess.map { Date().timeIntervalSince($0) < 300 } ?? false }

    init() { recall() }
    /// Une autre ville : sa dernière liste, tout de suite, puis le site. Ce qui était en route pour l'ancienne sera jeté (`read`).
    func moved() {
        reading.drop()
        phase = .loading; staleSince = nil; cafes = []
        recall()
        Task { await refresh() }
    }
    private func recall() {
        // La dernière liste connue, lue avant la première image : pas d'écran vide au lancement, et une liste hors ligne.
        if let data = try? Data(contentsOf: Self.file), let page = try? JSONDecoder().decode(Cafes.Page.self, from: data), !page.cafes.isEmpty {
            cafes = marked(Self.listed(page.cafes)); twins = Cafes.twins(cafes) // didSet se tait dans init
            phase = .ready
            if !isFresh { staleSince = lastSuccess ?? .distantPast } // plus de 5 minutes : à confirmer par le site
        }
    }

    private static func listed(_ all: [Cafe]) -> [Cafe] {
        ClubScreen.countries.formUnion(all.map(\.countrySlug)); ClubScreen.cities.formUnion(all.map(\.citySlug)) // celles des autres villes viennent de villes.json
        return all.filter { $0.status != "closed" }
    }
    func cafe(_ route: CafeRoute) -> Cafe? { cafes.first { $0.slug == route.slug && $0.citySlug == route.city } }

    /// À l'affichage d'Explorer et au retour au premier plan : relire le site seulement si la liste a plus de 5 minutes.
    func refreshIfOld() async {
        if !located { located = true; Task { await locate() } }
        if !isFresh || cafes.isEmpty || staleSince != nil || !AppRouter.shared.dock.online { await refresh() } // sans réseau, la lecture rate aussitôt et la liste se dit enregistrée
    }

    /// Une seule lecture en vol, partagée par Accueil, la Carte et la fiche. Le réseau revenu en demande une neuve : celle partie sans lui ne vaut rien.
    func refresh() async { _ = await reading.run(turn: AppRouter.shared.dock.online ? 1 : 0) { await self.read(); return true } }
    private let reading = Lecture()
    private func read() async {
        let city = API.city
        refreshing = AppRouter.shared.dock.online // hors ligne, rien à attendre : le bandeau reste dit
        defer { if city == API.city { refreshing = false } }
        do {
            let data = try await API.get(API.list)
            guard city == API.city else { return } // arrivée après un changement de ville : elle ne dit rien de celle-ci
            let fresh = Self.listed(try JSONDecoder().decode(Cafes.Page.self, from: data).cafes)
            guard !fresh.isEmpty else { throw URLError(.zeroByteResource) } // une liste vide en 200 est une panne : on garde ce qu'on a
            cafes = marked(fresh)
            try? data.write(to: Self.file, options: .atomic)
            lastSuccess = Date()
            staleSince = nil
            phase = .ready
            if !AppRouter.shared.dock.online { saved() } // une réponse partie avant la coupure : tant que le bandeau est là, l'horaire est celui du téléphone
            Task { await locate() } // à part : le geste de rafraîchissement n'attend pas le GPS
        } catch {
            if city != API.city || Task.isCancelled || (error as? URLError)?.code == .cancelled { return } // l'écran est parti : ce n'est pas une panne
            if cafes.isEmpty { phase = .failed } else { saved() }
        }
    }

    /// Ce qu'on montre vient du téléphone. Dit dès que le réseau part, sans attendre qu'une lecture échoue.
    func saved() {
        guard !cafes.isEmpty, staleSince == nil || cafes.contains(where: { $0.stale != true }) else { return }
        staleSince = lastSuccess ?? .distantPast; cafes = cafes.map { var c = $0; c.stale = true; return c }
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

    /// « Autour de moi », sur la Carte : le seul endroit qui pose la question, au toucher. nil : refusée, ou introuvable.
    func askPosition() async -> CLLocation? {
        let reader = OneShotLocation()
        guard await reader.allowed(ask: true) else { here = nil; return nil }
        here = await firstAnswer(within: 10) { await reader.current() }
        return here
    }

    /// Une position lue ailleurs, à la demande du membre. En mémoire seulement, comme les autres.
    func found(_ place: CLLocation) { here = place }

    func meters(to cafe: Cafe) -> Double? { here.map(cafe.meters).flatMap { $0 <= Cafes.reach ? $0 : nil } }
    func distance(to cafe: Cafe) -> String? {
        meters(to: cafe).map(Cafes.label) // hors des villes du guide, une distance ne dit rien
    }

    /// Le détail d'une fiche, frais. nil : la route ne répond pas 200 ou ne rend pas notre JSON (le site en panne rend une page HTML) ;
    /// la fiche garde alors ce que la liste sait.
    func detail(_ route: CafeRoute) async -> CafeDetail? {
        let data: Data
        do { data = try await API.get(API.detail(route)) } catch { if (error as? URLError)?.code == .fileDoesNotExist { absent.insert(route) }; return nil }
        guard let d = try? JSONDecoder().decode(CafeDetail.self, from: data), d.cafe.slug == route.slug else { return nil }
        details[route] = d
        absent.remove(route)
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
                            Text(count(shown.count)).font(.footnote.weight(.semibold)).foregroundStyle(T.muted)
                                .padding(.horizontal, T.s4).padding(.top, 4).padding(.bottom, 8)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(shown, id: \.id) { cafe in
                                NavigationLink(value: Screen.cafe(cafe.route)) {
                                    CafeRow(cafe: cafe, status: cafe.status(at: now), distance: store.distance(to: cafe))
                                        .overlay(alignment: .bottom) { Hairline().padding(.horizontal, T.s4) }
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
        .toolbar { ToolbarItem(placement: .principal) { Text("EXPLORER").font(.section).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader) } }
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

    private func set(_ change: () -> Void) { reduceMotion ? change() : withAnimation(Motion.change, change) }

    private func count(_ n: Int) -> String {
        let total = store.cafes.count, city = AppRouter.shared.accueil.name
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

    private func offline(_ since: Date) -> some View { OfflineBanner(text: Self.stale(since)).padding(.horizontal, T.s4).padding(.bottom, T.s2) }
    static func stale(_ since: Date) -> String {
        let why = Trouble.now == .offline ? "Hors ligne" : "Le service ne répond pas" // la cause vraie, pas toujours le réseau
        return since == .distantPast ? "\(why)\u{00A0}: les horaires ont pu changer. Tire vers le bas pour réessayer."
            : "\(why)\u{00A0}: liste du \(stamp(since)). Les horaires ont pu changer. Tire vers le bas pour réessayer."
    }

    /// La même cause, en une ligne : « Pas de réseau. Liste du 29 décembre à 14 h 45. » Pour l'Accueil, où la note ne doit pas chasser la une.
    static func dated(_ since: Date) -> String {
        since == .distantPast ? "\(Trouble.now.title). Les horaires ont pu changer." : "\(Trouble.now.title). Liste du \(stamp(since))."
    }

    /// « 27 décembre à 14 h 05 »
    static func stamp(_ date: Date) -> String {
        let c = Cafe.calendar.dateComponents([.hour, .minute], from: date)
        return "\(Heure.long(date).drop { $0 != " " }.dropFirst()) à\u{00A0}\(Heure.label(c.hour! * 60 + c.minute!))"
    }

    @ViewBuilder private var starting: some View {
        if store.phase == .failed {
            StateMessage(title: "La liste n’a pas pu être chargée.", text: "Vérifie ta connexion, puis réessaie.") {
                Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(ActStyle())
            }
            .padding(.top, 56)
        } else if slow {
            ProgressView().tint(T.cobalt).frame(maxWidth: .infinity).padding(.top, 80).accessibilityLabel("Chargement des cafés")
        }
    }

    private var nothing: some View {
        StateMessage(title: "Aucun café ne correspond.", text: filter.openNow ? "Aucun n’est ouvert en ce moment avec ces critères." : "Essaie un autre mot ou retire un filtre.") {
            Button("Tout effacer") { set { filter = ExploreFilter() } }.buttonStyle(ActStyle())
        }
        .padding(.top, 56)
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
                        Text(shown.count == 1 ? "1 café" : "\(shown.count) cafés").font(.footnote.weight(.semibold)).foregroundStyle(T.muted)
                            .padding(.horizontal, T.s4).padding(.vertical, 8).accessibilityAddTraits(.isHeader)
                    }
                    ForEach(shown, id: \.id) { cafe in
                        NavigationLink(value: Screen.cafe(cafe.route)) {
                            CafeRow(cafe: cafe, status: cafe.status(at: now), distance: store.distance(to: cafe))
                                .overlay(alignment: .bottom) { Hairline().padding(.horizontal, T.s4) }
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
                Text(list.title.poster).font(.section).foregroundStyle(T.cobalt)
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

    // Le catalogue : chaque rangée pose un repère. Sa place se lit au moment d'enregistrer, rien ne se calcule pendant le défilement
    // (onAppear et onDisappear ne suffisent pas : une LazyVStack garde en vie des rangées déjà sorties par le haut).
    fileprivate let marks = NSMapTable<NSString, UIView>.strongToWeakObjects()
    private var last: String?
    /// La rangée à remettre en haut. Une fiche par-dessus retire la liste de la fenêtre : la dernière rangée notée vaut encore ; celle d'avant la relance, tant qu'elle n'est pas rendue.
    @MainActor @discardableResult func note() -> String? { last = restore ?? seen ?? last; return last }
    /// La première rangée encore visible sous les commandes du haut.
    @MainActor private var seen: String? {
        let ids = (marks.keyEnumerator().allObjects as? [NSString]) ?? []
        return ids.compactMap { id -> (String, CGFloat)? in
            guard let view = marks.object(forKey: id), let window = view.window else { return nil }
            let frame = view.convert(view.bounds, to: window)
            return frame.maxY > window.safeAreaInsets.top + 64 + 24 ? (id as String, frame.minY) : nil // les commandes du haut, et un reste trop mince pour compter
        }.min { $0.1 < $1.1 }?.0
    }
}
struct RowMark: UIViewRepresentable {
    let id: String
    let rows: RowTracker
    func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; v.isAccessibilityElement = false; return v }
    func updateUIView(_ view: UIView, context: Context) { rows.marks.setObject(view, forKey: id as NSString) }
}

extension Cafe {
    /// La rue, quand rien d'autre ne le distingue d'un café du même nom.
    @MainActor var twinStreet: String? { branch == nil && AppRouter.shared.store.twins.contains(id) ? address : nil }
    /// Ce qui distingue deux cafés du même nom, écrit sous le nom : « rue des Carmes » y prend sa capitale. nil : rien à dire.
    static func twinLine(_ said: String?) -> String? {
        guard let said, !said.isEmpty else { return nil }
        return said.prefix(1).uppercased() + said.dropFirst()
    }
}

/// Quartier, rue et distance. Trop longs pour une ligne, ils passent à la ligne à la place du point : il ne reste jamais seul. « Saint-Paul » ne se coupe pas.
struct WhereLine: View {
    let place: String
    var body: some View {
        let said = place.replacingOccurrences(of: "-", with: "\u{2011}")
        ViewThatFits(in: .horizontal) { Text(said).lineLimit(1); Text(said.replacingOccurrences(of: "\u{00A0}· ", with: "\n")) }
    }
}

/// Un café sur une ligne : sa photo coupée, son nom en affiche, son état, sa place. La même partout où l'on choisit dans une liste.
struct CafeRow: View {
    let cafe: Cafe
    let status: OpenStatus
    let distance: String?
    /// La photo s'agrandit vers celle de la fiche (la Carte).
    var zoom = false
    /// Faux : la ligne porte ses propres boutons à droite (À visiter).
    var chevron = true
    /// Sans fond de carte, la rue situe mieux que le quartier (comme data-fond, carte.astro).
    var street = false
    /// Les résultats du catalogue : plus haute, plus grande, et une photo couchée reste couchée.
    var large = false
    /// Une sélection : son rang, en Tomate devant le nom, et les attributs du café en pictos, comme sur le site.
    var rank: Int?
    /// Déjà au passeport : une coche sur la photo. Connue après coup, elle ne déplace aucune ligne.
    var stamped = false
    @Environment(\.dynamicTypeSize) private var size

    /// Deux cafés du même nom : la rue, ou l'adresse dite dans le nom, s'écrit juste sous le nom, avant l'état. Jamais pour un café seul de son nom.
    /// Sans fond de carte, la ligne du lieu donne déjà l'adresse.
    private var twin: String? { street ? nil : Cafe.twinLine(cafe.branch ?? cafe.twinStreet) }
    private var place: String {
        let said = [street ? cafe.branch : nil, street ? cafe.address : cafe.quartier, distance].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\u{00A0}· ")
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    var body: some View {
        // Très grand texte : la photo au-dessus, le nom sur toute la largeur, sans mot coupé.
        (size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(alignment: large ? .center : .top, spacing: T.s3))) {
            if !after { photo }
            VStack(alignment: .leading, spacing: 4) {
                if size.isAccessibilitySize { if let rank { PosterFit("\(rank)", cap: 44, ink: T.tomateText, slams: false) }; PosterFit(cafe.shortName, slams: false) } // sur deux lignes, la police laisserait un trou entre elles
                else { (Text(rank.map { "\($0) " } ?? "").foregroundColor(T.tomateText) + Text(cafe.shortName.poster)).font(.custom("BowlbyOne-Regular", size: large ? 21 : 17, relativeTo: large ? .title3 : .headline)).foregroundStyle(T.cobalt) }
                if let twin { Text(twin).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt) }
                OpenLine(status: status, stacked: size.isAccessibilitySize, whole: rank != nil)
                if !place.isEmpty { WhereLine(place: place).font(.subheadline).foregroundStyle(T.muted) }
                if rank != nil { Traits(tags: cafe.tags ?? []).dynamicTypeSize(...DynamicTypeSize.accessibility1) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if after { photo }
            if !size.isAccessibilitySize { Spacer(minLength: 0) }
            if chevron, !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16, relativeTo: .headline).foregroundStyle(T.cobalt).padding(.top, 4) }
        }
        .padding(.horizontal, T.s4).padding(.vertical, large ? 10 : T.s3)
        .frame(maxWidth: .infinity, minHeight: large ? 124 : T.rowH, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([rank.map { "\($0)" } ?? "", cafe.shortName, stamped ? "dans ton passeport" : "", twin ?? "", place.replacingOccurrences(of: "\u{00A0}· ", with: ", "), status.spoken, rank == nil ? "" : (cafe.tags ?? []).compactMap(Envies.label).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
    /// Un résultat en très grand texte : le nom et l'état d'abord, puis la photo entière. Au-dessus, elle les chassait de l'écran, ou n'était plus qu'une bande.
    private var after: Bool { large && size.isAccessibilitySize }
    /// Une institution garde son double filet dans les résultats ; sur une vignette, il mangerait la photo.
    private var framing: PhotoFrame { large ? .card(PhotoMark.first(of: cafe.badges), key: cafe.slug) : .scissors(for: cafe.slug) }
    /// Dans les résultats, toutes les photos tiennent dans la même colonne : les noms partent du même bord, que la photo soit debout ou couchée.
    private static let slot: CGFloat = 112
    private var photo: some View {
        let lying = large && cafe.shape >= FeedShape.lying
        let tall: CGFloat = !large ? 76 : lying ? 84 : 104, wide: CGFloat = !large ? 76 : lying ? Self.slot : 96
        let full = size.isAccessibilitySize // une bande sur toute la largeur : une vignette flotterait au-dessus d'un nom géant
        return PrintedPhoto(cafe.photo, key: cafe.slug, width: full ? 1080 : large ? 640 : 320, ratio: after ? cafe.shape : full ? nil : wide / tall, framing: full && !large ? .edge : framing)
            .source(of: zoom ? cafe.route : nil).frame(width: full ? nil : wide, height: after ? nil : full ? 132 : tall).frame(maxWidth: full ? .infinity : nil)
            .overlay(alignment: .bottomTrailing) {
                if stamped {
                    KitIcon(.check, size: 16).foregroundStyle(T.crema).frame(width: 26, height: 26).background(T.cobalt, in: Circle()).overlay { Circle().stroke(T.crema, lineWidth: 2) }
                        .offset(x: full ? -T.s2 : 5, y: full ? -T.s2 : 5)
                }
            }
            .frame(width: large && !full ? Self.slot : nil, alignment: .leading)
    }
}

/// Les attributs d'un café en pictos : quatre au plus, puis « + », la liste entière est sur sa fiche. CafeRow les dit à VoiceOver.
private struct Traits: View {
    let tags: [String]
    @ScaledMetric(relativeTo: .subheadline) private var side: CGFloat = 30
    var body: some View {
        let known = tags.filter { Envies.label($0) != nil }, shown = known.count > 4 ? Array(known.prefix(3)) : known
        HStack(spacing: 4) {
            ForEach(shown, id: \.self) { tag in box { KitIcon(ServiceRow.icon(tag), size: 20) } }
            if known.count > shown.count { box { Text("+").font(.subheadline.weight(.bold)) } }
        }
        .foregroundStyle(T.cobalt).padding(.top, 2)
    }
    private func box<C: View>(@ViewBuilder _ content: () -> C) -> some View { content().frame(width: side, height: side).overlay(Rectangle().strokeBorder(T.cobalt.opacity(0.45), lineWidth: 1)) }
}
