import CoreLocation
import SwiftUI

/// L'Accueil côté app : la ville consultée, son édition (gardée sur le disque, avec sa date) et ce que le site dit au membre (en mémoire seulement : ses
/// habitudes ne s'écrivent pas sur le téléphone). Une réponse partie pour une ville quittée entre-temps se jette. Les règles sont dans Shared/Accueil.swift.
@MainActor final class AccueilModel: ObservableObject {
    enum Mood: Equatable { case usual, different, surprise }
    struct Close: Equatable { let route: CafeRoute, bon: Bool, meters: Double, readAt: Date }

    @Published private(set) var cities: [Ville]
    @Published private(set) var city = API.city
    @Published private(set) var edition: Accueil.Edition?
    /// L'édition montrée vient du téléphone et le site n'a pas répondu : quand elle est arrivée.
    @Published private(set) var since: Date?
    @Published private(set) var mine: Accueil.Mine?
    /// Première arrivée dans cette ville : l'escale, jusqu'à la prochaine relecture.
    @Published private(set) var escale = false
    @Published var mood = Mood.usual
    @Published private(set) var close: Close?
    @Published private(set) var searching = false
    /// Ce que « Autour de moi » a à dire quand il n'ouvre rien.
    @Published private(set) var said: String?
    /// La ville choisie a quitté le guide : c'est au visiteur d'en prendre une autre.
    @Published private(set) var lost = false

    var ville: Ville? { cities.first { $0.slug == city } ?? (edition?.city.slug == city ? edition?.city : nil) }
    var name: String { ville?.name ?? AppRouter.shared.store.cafes.first?.cityName ?? city.capitalized }
    /// Une seule ville : pas de sélecteur.
    var many: Bool { cities.count > 1 }

    private struct Kept: Codable { let at: Date, edition: Accueil.Edition }
    private static func file(_ name: String) -> URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name) }
    private static let villes = file("villes.json"), seenKey = "wc.villes.vues"
    private var seen: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: Self.seenKey) }
    }
    private var readAt = Date.distantPast, mineAt = Date.distantPast
    /// La suggestion de ce jour a été dite au site.
    private var told = ""
    /// Le rang de la dernière lecture du membre : une réponse d'avant le tampon n'écrase pas celle d'après.
    private var asked = 0
    private var telling: Task<Void, Never>?

    init() {
        cities = (try? Data(contentsOf: Self.villes)).flatMap { try? JSONDecoder().decode(Ville.Page.self, from: $0).cities } ?? []
        recall()
        hearCities()
    }
    private func recall() {
        let kept = (try? Data(contentsOf: Self.file("accueil-\(city).json"))).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        edition = kept?.edition; readAt = .distantPast; since = nil
    }
    private func hearCities() { ClubScreen.countries.formUnion(cities.map(\.countrySlug)); ClubScreen.cities.formUnion(cities.map(\.slug)) }

    // MARK: Lire

    /// Au retour sur la page ou au premier plan : après cinq minutes, au changement de jour, ou quand la sélection montrée a expiré.
    func refreshIfOld() async {
        let now = Clock.now(), old = Date().timeIntervalSince(readAt) > 300 || edition?.isOld(at: now) ?? false || since != nil
        if old, readAt != .distantPast { escale = false } // vue : la page du jour reprend. Une ville qu'on vient de choisir n'a encore rien lu
        if old { await refresh() } else if Date().timeIntervalSince(mineAt) > 300 || mine?.isOld(at: now) ?? false { await readMine() }
    }
    func refresh() async {
        await readCities()
        async let page: Void = readEdition()
        async let own: Void = readMine()
        _ = await (page, own)
    }
    /// Tiré à la main : l'escale a été vue, la page du jour reprend.
    func renew() async { escale = false; close = nil; said = nil; await refresh() }

    private func readCities() async {
        // Un site d'avant ces routes répond 404 : une ville, pas de sélecteur.
        guard let data = try? await API.get(API.base.appendingPathComponent("api/villes.json")), let page = try? JSONDecoder().decode(Ville.Page.self, from: data), !page.cities.isEmpty else { return }
        if page.cities != cities { cities = page.cities; hearCities() }
        try? data.write(to: Self.villes, options: .atomic)
        let pick = Ville.pick(UserDefaults.standard.string(forKey: API.cityKey), known: cities)
        if pick.lost {
            if many { if !lost { lost = true; AppRouter.shared.show(.cities) } } else if let only = pick.slug { go(only) }
            return
        }
        if let slug = pick.slug, slug != city { go(slug) }
        UserDefaults.standard.set(city, forKey: API.cityKey) // une ville de plus, rangée avant dans le guide, ne déplace pas ceux qui sont là
        seen.insert(city)
    }

    private func readEdition() async {
        let city = city
        do {
            let data = try await API.get(API.base.appendingPathComponent("api/accueil/\(city).json"))
            guard city == self.city else { return }
            let new = try JSONDecoder().decode(Accueil.Edition.self, from: data)
            if new != edition { edition = new }
            readAt = Date(); since = nil
            try? JSONEncoder().encode(Kept(at: readAt, edition: new)).write(to: Self.file("accueil-\(city).json"), options: .atomic)
        } catch {
            guard city == self.city, !Task.isCancelled else { return }
            // Route absente (site pas encore à jour) ou ville inconnue : la une se tire de la liste des cafés (Accueil.fallback).
            if (error as? URLError)?.code == .fileDoesNotExist { edition = nil; since = nil; readAt = Date(); return }
            since = (try? Data(contentsOf: Self.file("accueil-\(city).json"))).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }?.at
        }
    }

    /// Ce que le site a dit aujourd'hui : un rappel ou une sélection d'hier ne se montre plus.
    func mine(on now: Date) -> Accueil.Mine? { mine.flatMap { $0.day == Parution.key(now) ? $0 : nil } }

    func readMine() async {
        let router = AppRouter.shared, city = city, life = router.passport.life
        guard router.signedIn == true else { return }
        asked += 1; let turn = asked
        let answer = await router.relay("/api/me/accueil/?ville=\(city)" + (escale ? "&escale" : ""))
        guard turn == asked, city == self.city, life == router.passport.life, router.signedIn == true, !Task.isCancelled, let answer else { return }
        if answer.status == 404 { mine = nil; mineAt = Date(); return }
        guard answer.status == 200, let new = Accueil.Mine(answer.body), new.city == city else { return }
        mineAt = Date()
        if new != mine { if new.suggestion != mine?.suggestion { mood = .usual }; mine = new }
    }
    /// Un tampon vient d'être posé : le site a une autre une.
    func stamped() { escale = false; close = nil; Task { await readMine() } }
    /// Une page d'une autre ville que celle choisie : la ville la suit, sinon ses cafés seraient ceux d'ailleurs.
    func follow(_ slug: String?) { if let slug, slug != city, cities.contains(where: { $0.slug == slug }) { go(slug) } }
    func forget() { mine = nil; mineAt = .distantPast; mood = .usual; close = nil; said = nil; told = "" }

    // MARK: Changer de ville

    func choose(_ slug: String) {
        lost = false
        guard slug != city, cities.contains(where: { $0.slug == slug }) else { UserDefaults.standard.set(city, forKey: API.cityKey); return }
        Haptic.choice()
        go(slug, first: !seen.contains(slug))
    }
    private func go(_ slug: String, first: Bool = false) {
        let old = city, router = AppRouter.shared
        UserDefaults.standard.set(slug, forKey: API.cityKey)
        city = slug; lost = false; mine = nil; mineAt = .distantPast; mood = .usual; close = nil; said = nil
        escale = first && many
        seen.insert(slug)
        recall()
        router.filter = ExploreFilter() // un quartier et une recherche ne valent que pour leur ville
        router.map.move(from: old, to: slug, start: MapCanvas.start)
        router.store.moved()
        Task { await readEdition(); await readMine() }
    }

    // MARK: Comme d'hab

    func change(_ new: Mood) {
        guard new != mood else { return }
        Haptic.choice()
        mood = new; close = nil; said = nil
        tell("touche")
    }
    /// La suggestion est à l'écran : le site le sait une fois par jour, sinon son silence après trois jours ignorés ne jouerait pas.
    func shown() {
        guard let mine, mine.front == .dhab, told != mine.day else { return }
        told = mine.day
        tell("vue")
    }
    func tell(_ action: String) {
        let router = AppRouter.shared, who = router.who, before = telling // l'un après l'autre : le site range les deux au même endroit
        telling = Task { await before?.value; _ = await router.write(.dhab, by: who, ["action": action], stales: false) }
    }

    // MARK: À deux pas

    /// « Autour de moi » : la position se demande au toucher, et ne quitte pas le téléphone. Rien à signaler tout près : la Carte, centrée sur soi.
    func around() async {
        guard !searching else { return }
        Haptic.action()
        searching = true; said = nil
        let router = AppRouter.shared, city = city, place = router.place
        let here = await router.store.askPosition()
        searching = false
        guard city == self.city, place == router.place else { return } // parti ailleurs pendant la lecture : rien ne s’ouvre
        guard let here else { return say("Ta position n’est pas disponible. Tu peux l’autoriser dans les réglages de l’iPhone.") }
        let at = here.coordinate, readAt = Clock.fixed ?? here.timestamp
        if let hit = Accueil.nearest(mine?.nearby ?? [], in: router.store.cafes, lat: at.latitude, lon: at.longitude, readAt: readAt, now: Clock.now()) {
            close = Close(route: hit.cafe.route, bon: hit.near.bon, meters: hit.meters, readAt: readAt)
        } else if router.store.cafes.contains(where: { router.store.meters(to: $0) != nil }) {
            router.map.go(MapContext.Camera(lat: at.latitude, lon: at.longitude, zoom: 15), animated: false, fromHere: true)
            router.choose(.map)
        } else { say("Aucun café du guide près de toi. Tu regardes \(name).") }
    }
    private func say(_ text: String) { said = text; UIAccessibility.post(notification: .announcement, argument: text) }
    /// L'adresse à deux pas, tant que la position est fraîche et le café ouvert.
    func near(_ store: ExploreStore, now: Date) -> (cafe: Cafe, close: Close)? {
        guard let close, now.timeIntervalSince(close.readAt) <= Accueil.fresh, let cafe = store.cafe(close.route), cafe.status(at: now).state == .open else { return nil }
        return (cafe, close)
    }
    func back() { Haptic.choice(); close = nil }
}
