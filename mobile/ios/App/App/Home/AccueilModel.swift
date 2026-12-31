import CoreLocation
import CryptoKit
import SwiftUI

/// L'Accueil côté app : la ville consultée, son édition (gardée sur le disque, avec sa date) et ce que le site dit au membre (sa une seule, gardée pour la
/// journée, chiffrée quand l'iPhone est verrouillé : l'ouverture suivante la montre tout de suite ; `Accueil.Mine.kept` dit ce qui s'écrit). Une réponse partie pour une ville quittée entre-temps se jette. Les règles sont dans Shared/Accueil.swift.
@MainActor final class AccueilModel: ObservableObject {
    enum Mood: Equatable { case usual, different, surprise }
    struct Close: Equatable { let route: CafeRoute, near: Accueil.Near, meters: Double, readAt: Date; var bon: Bool { near.bon } }

    @Published private(set) var cities: [Ville]
    @Published private(set) var city = API.city
    @Published private(set) var edition: Accueil.Edition?
    /// L'édition montrée vient du téléphone et le site n'a pas répondu : quand elle est arrivée.
    @Published private(set) var since: Date?
    @Published private(set) var mine: Accueil.Mine?
    /// Un membre était là, et sa une n'est pas gardée : l'en-tête et la place de la une attendent sa réponse, au plus `patience`.
    @Published private(set) var waiting = false
    static let patience: UInt64 = 2_500_000_000
    /// Le site a confirmé la une de ce membre : ce qui vient du téléphone n'engage rien en son nom.
    @Published private(set) var sure = false
    /// Première arrivée dans cette ville : l'escale, jusqu'à la prochaine relecture.
    /// Gardée jusqu'au soir : l'app rouverte juste après le choix d'une ville s'ouvre encore sur son escale.
    @Published private(set) var escale = false { didSet { UserDefaults.standard.set(escale ? escaleMark : nil, forKey: "wc.escale") } }
    private var escaleMark: String { city + " " + Parution.key(Clock.now(), in: calendar) }
    @Published var mood = Mood.usual
    @Published private(set) var close: Close?
    @Published private(set) var searching = false
    /// Le jour où le membre a masqué la suggestion. Elle reste masquée même si le site n'a pas pu l'apprendre.
    @Published private var maskedOn = UserDefaults.standard.string(forKey: maskedKey) { didSet { UserDefaults.standard.set(maskedOn, forKey: Self.maskedKey) } }
    private static let maskedKey = "wc.dhab.masque"
    /// Ce qui était à l’écran, pour le remettre tel quel.
    private var masked: (mine: Accueil.Mine, mood: Mood)?
    /// Le rang du dernier masquage ou de la dernière annulation : la relecture d’un plus ancien ne le défait pas.
    private var kept = 0
    /// Le masquage n'est pas arrivé jusqu'au site : il repart à la prochaine lecture réussie, une fois par lecture.
    private var owed = false
    var hidden: Bool { maskedOn != nil && maskedOn == mine?.day }
    /// La une dit qu'elle est masquée et propose de la revoir : le site le confirme, ou l'app attend encore sa réponse.
    func masks(on now: Date) -> Bool { mine(on: now).map { $0.hidden == true || hidden && ($0.front == .dhab || $0.hidden == nil) } ?? false }
    /// La ville choisie a quitté le guide : c'est au visiteur d'en prendre une autre.
    @Published private(set) var lost = false

    var ville: Ville? { cities.first { $0.slug == city } ?? (edition?.city.slug == city ? edition?.city : nil) }
    var name: String { ville?.name ?? AppRouter.shared.store.cafes.first?.cityName ?? city.capitalized }
    private var timezone: String? { ville?.timezone ?? edition?.city.timezone }
    /// Le jour et l'heure de la ville consultée.
    var calendar: Calendar { Cafe.calendar(in: timezone) }
    /// Le pays, quand le guide en a plusieurs, et l'heure de la ville quand ce n'est pas celle du téléphone. nil : rien à préciser.
    func whereabouts(_ now: Date) -> String? { ville.flatMap { v in
        let far = Cafe.calendar(in: v.timezone).timeZone.secondsFromGMT(for: now) != TimeZone.current.secondsFromGMT(for: now)
        let said = [Set(cities.map(\.countrySlug)).count > 1 ? v.countryName : nil, far ? v.hour(now) : nil].compactMap { $0 }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    } }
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
    /// Change quand le membre part : un geste fait sur sa une ne s'envoie pas au nom du suivant.
    private var era = 0

    // La une du membre, gardée pour la journée. Un seul fichier : une ville, un compte, un jour.
    private static let mineFile = file("accueil-moi.json")
    /// Le compte du fichier gardé, en empreinte : son repère ne s'écrit jamais.
    private var keptFor: String?
    /// Le jour du fichier est passé, dans sa ville.
    private var keptOver: ((Date) -> Bool)?
    /// La dernière réponse, tant que son compte n'est pas connu pour la garder.
    private var unkept: [String: Any]?
    private static func mark(_ who: String) -> String { SHA256.hash(data: Data(who.utf8)).map { String(format: "%02x", $0) }.joined() }

    init() {
        cities = (try? Data(contentsOf: Self.villes)).flatMap { try? JSONDecoder().decode(Ville.Page.self, from: $0).cities } ?? []
        owed = maskedOn != nil // l'app s'est peut-être fermée avant la réponse
        recall()
        escale = many && UserDefaults.standard.string(forKey: "wc.escale") == escaleMark
        hearCities()
        recallMine()
        waiting = mine == nil && UserDefaults.standard.bool(forKey: "wc.accueil.membre")
    }
    /// Celle d'aujourd'hui, dans cette ville ; d'hier, ou finie, elle s'efface. Illisible (téléphone verrouillé) : elle reste, sans se montrer.
    private func recallMine() {
        guard let data = try? Data(contentsOf: Self.mineFile) else { return }
        guard let kept = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let account = kept["compte"] as? String else { return eraseMine() }
        guard let une = kept["une"] as? [String: Any] else { // après un tampon : le compte seul, jusqu'au soir
            guard let day = kept["jour"] as? String, day == Parution.key(Clock.now(), in: Cafe.calendar(in: kept["fuseau"] as? String)) else { return eraseMine() }
            keptFor = account; return
        }
        guard une["firstName"] == nil, var read = Accueil.Mine(une) else { return eraseMine() } // une copie d'avant le 31/12/2026 disait le prénom
        read.timezone = kept["fuseau"] as? String
        guard !read.isOld(at: Clock.now()) else { return eraseMine() }
        keptFor = account; keptOver = { [read] in !read.isToday($0) }
        if read.city == city { mine = read }
    }
    private func keepMine(_ body: [String: Any]) {
        if var read = Accueil.Mine(body) { read.timezone = timezone; keptOver = { [read] in !read.isToday($0) } }
        guard let who = AppRouter.shared.who, !who.isEmpty else { unkept = body; return }
        if let keptFor, keptFor != Self.mark(who) { maskedOn = nil; masked = nil; owed = false } // le masquage d'un autre ne part pas au nom de celui-ci
        unkept = nil; keptFor = Self.mark(who)
        var kept: [String: Any] = ["compte": Self.mark(who)]
        kept["une"] = Accueil.Mine.kept(body); kept["fuseau"] = timezone
        if kept["une"] == nil { kept["jour"] = body["day"] as? String }
        guard let data = try? JSONSerialization.data(withJSONObject: kept), (try? data.write(to: Self.mineFile, options: [.atomic, .completeFileProtection])) != nil else { return eraseMine() }
    }
    private func eraseMine() { unkept = nil; keptFor = nil; keptOver = nil; try? FileManager.default.removeItem(at: Self.mineFile) }
    /// Le site dit qui est là (« » : un invité). Un autre que celui du fichier : rien du précédent ne reste.
    func heard(_ who: String?) {
        guard let who else { return }
        if who.isEmpty { if mine != nil || keptFor != nil || waiting { forget() } else { eraseMine() } } // un fichier illisible, téléphone verrouillé, part aussi
        else if let keptFor, keptFor != Self.mark(who) { forget(); Task { await readMine() } }
        else if let unkept { keepMine(unkept); sure = true; settle() }
    }
    /// Personne n'a répondu à temps : le magazine.
    func late() { if waiting { glide { waiting = false } } }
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
        if old { await refresh() } else if owed || Date().timeIntervalSince(mineAt) > 300 || mine?.isOld(at: now) ?? false { await readMine() }
    }
    func refresh() async {
        await readCities()
        async let page: Void = readEdition()
        async let own: Void = readMine()
        _ = await (page, own)
    }
    /// Tiré à la main : l'escale a été vue, la page du jour reprend.
    func renew() async { escale = false; close = nil; await refresh() }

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
    func mine(on now: Date) -> Accueil.Mine? { mine.flatMap { $0.isToday(now) ? $0.valid(at: now) : nil } }

    /// Une autre une que personne n'a touchée : le même bord qui monte que pour un choix.
    private func glide(_ change: () -> Void) { UIAccessibility.isReduceMotionEnabled ? change() : withAnimation(Motion.change, change) }

    func readMine() async {
        let router = AppRouter.shared, city = city, life = router.passport.life
        if keptOver?(Clock.now()) == true { eraseMine() } // passé minuit, même sans réseau
        guard router.signedIn == true else { return }
        asked += 1; let turn = asked
        let answer = await router.relay("/api/me/accueil/?ville=\(city)" + (escale ? "&escale" : ""))
        guard turn == asked, city == self.city, life == router.passport.life, router.signedIn == true, !Task.isCancelled else { return }
        guard let answer else { return late() }
        if answer.status == 200, answer.body["signedIn"] as? Bool == false { return router.learned(signedIn: false) }
        if answer.status == 404 { eraseMine(); mine = nil; waiting = false; mineAt = Date(); return }
        guard answer.status == 200, var new = Accueil.Mine(answer.body), new.city == city else { return late() }
        new.timezone = timezone
        mineAt = Date()
        keepMine(answer.body)
        if new != mine || waiting { glide { if !new.suggests(like: mine) { mood = .usual }; mine = new; waiting = false } }
        if !sure, unkept == nil { sure = true } // son compte est dit : un geste peut partir en son nom
        settle()
    }
    /// Le site répond de nouveau : ce qu'il n'a pas su se renvoie, sauf s'il le sait déjà ou si le jour a changé.
    private func settle() {
        guard owed, sure, let mine else { return }
        if maskedOn == mine.day, mine.front != .dhab, mine.hidden != true { return } // une autre une passe devant : à redire quand la suggestion revient
        owed = false
        if maskedOn == mine.day, mine.front == .dhab, mine.hidden != true { keep([:]) }
    }
    /// Un tampon vient d'être posé : le site a une autre une.
    func stamped() { escale = false; close = nil; Task { await readMine() } }
    /// Une page d'une autre ville que celle choisie : la ville la suit, sinon ses cafés seraient ceux d'ailleurs.
    func follow(_ slug: String?) { if let slug, slug != city, cities.contains(where: { $0.slug == slug }) { go(slug) } }
    func forget() { maskedOn = nil; owed = false; masked = nil; mine = nil; mineAt = .distantPast; mood = .usual; close = nil; told = ""; waiting = false; sure = false; era += 1; eraseMine() }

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
        city = slug; lost = false; masked = nil; mine = nil; mineAt = .distantPast; mood = .usual; close = nil; waiting = false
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
        mood = new; close = nil
        tell("touche")
    }
    /// La suggestion est à l'écran : le site le sait une fois par jour, sinon son silence après trois jours ignorés ne jouerait pas.
    func shown() {
        guard let mine, mine.front == .dhab, told != mine.day else { return }
        told = mine.day
        tell("vue")
    }
    func tell(_ action: String) {
        let before = telling, send = send(["action": action]) // l'un après l'autre : le site range les deux au même endroit
        telling = Task { await before?.value; _ = await send() }
    }
    /// Au nom du membre de cet instant. Touché avant que le site l'ait reconnu : l'envoi l'attend, et ne part jamais pour un autre.
    private func send(_ form: [String: String]) -> () async -> SiteAnswer? {
        let router = AppRouter.shared, who = sure ? router.who : nil, known = sure, era = era
        return {
            for _ in 0..<150 where !self.sure && self.era == era { try? await Task.sleep(nanoseconds: 100_000_000) }
            guard self.sure, self.era == era else { return nil }
            return await router.write(.dhab, by: known ? who : router.who, form, stales: false).map { SiteAnswer(status: $0.status, body: $0.body) }
        }
    }

    /// « Masquer pour aujourd'hui » : la une revient au magazine tout de suite, puis le site range le reste de la page. Le réglage permanent n'y est pour rien.
    func hide() {
        guard let mine else { return }
        masked = (mine, mood); maskedOn = mine.day; close = nil
        UIAccessibility.post(notification: .announcement, argument: "Suggestion masquée jusqu’à demain.")
        keep([:])
    }
    func unhide() {
        Haptic.choice()
        maskedOn = nil; asked += 1 // une lecture d'avant l'annulation dirait encore « masquée »
        if let masked, masked.mine.city == city, masked.mine.day == mine?.day { mine = masked.mine; mood = masked.mood }
        masked = nil
        keep(["action": "annuler"])
    }
    private func keep(_ form: [String: String]) {
        kept += 1; owed = false
        let before = telling, turn = kept, send = send(form)
        telling = Task {
            await before?.value
            let done = await send()
            guard turn == kept else { return }
            if let done, done.status < 400 { return await readMine() }
            owed = maskedOn != nil
            if mine?.front != .dhab { say(Trouble.now.title) } // rien n’a bougé à l’écran : le dire
        }
    }

    // MARK: À l'heure dite

    /// Le prochain instant où la une change sans que personne n'y touche.
    func due(after now: Date) -> Date? {
        [mine?.stamp?.until?.date, mine?.until?.date, mine?.bonEnds?.date, edition?.until?.date, close?.near.ends?.date, close?.readAt.addingTimeInterval(Accueil.fresh), mine?.selection?.until?.date, edition?.selection?.until?.date].compactMap { $0 }.filter { $0 > now }.min()
    }
    func wait() async {
        guard Clock.fixed == nil, let due = due(after: Clock.now()) else { return }
        do { try await Task.sleep(nanoseconds: UInt64((due.timeIntervalSince(Clock.now()) + 0.05) * 1e9)) } catch { return }
        objectWillChange.send()
        Task { await refreshIfOld() } // à part : la page refaite change l’échéance, et annule la tâche qui attendait
    }

    // MARK: À deux pas

    /// « Autour de moi » : la position se demande au toucher, et ne quitte pas le téléphone. Rien à signaler tout près : la Carte, centrée sur soi.
    func around() async {
        guard !searching else { return }
        Haptic.action()
        searching = true
        let router = AppRouter.shared, city = city, place = router.place
        let here = await router.store.askPosition()
        searching = false
        guard city == self.city, place == router.place else { return } // parti ailleurs pendant la lecture : rien ne s’ouvre
        guard let here else { return say("Ta position n’est pas disponible. Tu peux l’autoriser dans les réglages de l’iPhone.") }
        let at = here.coordinate, readAt = Clock.fixed ?? here.timestamp
        if let hit = Accueil.nearest(mine?.nearby ?? [], in: router.store.cafes, lat: at.latitude, lon: at.longitude, readAt: readAt, now: Clock.now()) {
            glide { close = Close(route: hit.cafe.route, near: hit.near, meters: hit.meters, readAt: readAt) }
        } else if router.store.cafes.contains(where: { router.store.meters(to: $0) != nil }) {
            router.map.go(MapContext.Camera(lat: at.latitude, lon: at.longitude, zoom: 15), animated: false, fromHere: true)
            router.choose(.map)
        } else { say("Aucun café du guide près de toi. Tu regardes \(name).") }
    }
    /// Au-dessus de la barre : une ligne ajoutée à la une déplacerait le bouton touché.
    private func say(_ text: String) { AppRouter.shared.say(text) }
    /// L'adresse à deux pas, tant que la position est fraîche, le bon valable et le café ouvert pour sûr.
    func near(_ store: ExploreStore, now: Date) -> (cafe: Cafe, close: Close)? {
        guard let close, now.timeIntervalSince(close.readAt) <= Accueil.fresh, let left = close.near.at(now), let cafe = store.cafe(close.route) else { return nil }
        let status = cafe.status(at: now)
        guard status.state == .open, !status.saved else { return nil }
        return (cafe, Close(route: close.route, near: left, meters: close.meters, readAt: close.readAt))
    }
    func back() { Haptic.choice(); close = nil }
}
