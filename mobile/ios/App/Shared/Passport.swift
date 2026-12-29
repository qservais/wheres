import Foundation

// Le Passeport natif : ce que l'API donne et ce que l'écran en fait, sans interface (mobile/ios/tests/passport-test.swift).
// Les chiffres sont ceux du serveur : l'app n'en calcule aucun. Rien de ce fichier ne s'écrit sur l'appareil.

/// GET /api/me/passport/ (docs/api-mobile.md). Un élément mal formé est ignoré, pas le Passeport.
struct Passport: Equatable {
    struct City: Equatable, Identifiable {
        struct Step: Equatable { let current: Int, target: Int, hint: String? }
        let slug: String, name: String, country: String, cafes: Int, discovered: Bool, complete: Bool
        let progress: Step?, firstDay: String?, stamp: String?
        var id: String { slug }
        var path: String { "/fr/\(country)/\(slug)/" }
    }
    struct Sticker: Equatable, Identifiable {
        let id: String, name: String, text: String, family: String
        /// Chemin d'un PNG du site, ou nil : l'app pose alors un repli.
        let art: String?
        let seen: Bool, awardedOn: String?
    }
    struct Goal: Equatable, Identifiable {
        let id: String, name: String, text: String, family: String, art: String?, current: Int, target: Int, href: String?
        var share: Double { target > 0 ? min(1, max(0, Double(current) / Double(target))) : 0 }
        /// Ce qu'il reste à faire, la même phrase partout. Le carnet complet compte des quartiers : on le dit, sinon on lit des cafés.
        /// Son nom, « Liège · Carnet complet », se dit sans la ville, écrite juste au-dessus, et ne se coupe pas.
        /// Le site écrit « Encore 7 pour Liège · Local Legend. » : le point médian restait seul en bout de ligne. On dit « pour Local Legend, à Liège. »
        func phrase(_ text: String) -> String {
            let left = target - current
            if id.hasPrefix("carnet-complet:"), left > 0 {
                let short = (name.components(separatedBy: "·").last ?? name).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "\u{00A0}")
                return (left == 1 ? "Plus qu’un quartier" : "Encore \(left)\u{00A0}quartiers") + " à finir pour le sticker \(short)."
            }
            guard let pour = text.range(of: " pour "), let dot = text.range(of: "·", range: pour.upperBound..<text.endIndex) else { return text }
            let city = text[pour.upperBound..<dot.lowerBound].trimmingCharacters(in: .whitespaces)
            var name = text[dot.upperBound...].trimmingCharacters(in: .whitespaces)
            if name.hasSuffix(".") { name.removeLast() }
            guard !city.isEmpty, !name.isEmpty else { return text }
            return "\(text[..<pour.upperBound])\(name), à\u{00A0}\(city)."
        }
    }
    struct Place: Equatable {
        let id: String, name: String, city: String, cityName: String, country: String, slug: String
        var path: String { "/fr/\(country)/\(city)/\(slug)/" }
        /// Sans l'antenne entre parenthèses, comme Cafe.shortName.
        var shortName: String { name.replacingOccurrences(of: #"\s*\([^()]+\)\s*$"#, with: "", options: .regularExpression) }
        init?(_ json: Any?) {
            guard let j = json as? [String: Any], let id = j["id"] as? String, let name = j["name"] as? String, let slug = j["slug"] as? String, let city = j["citySlug"] as? String, let country = j["countrySlug"] as? String else { return nil }
            self.id = id; self.name = name; self.slug = slug; self.city = city; self.country = country
            cityName = j["cityName"] as? String ?? ""
        }
    }
    /// Un passage (le même que sur la fiche, Fiche.swift) et son café.
    @dynamicMemberLookup struct Visit: Equatable, Identifiable {
        let passage: Passage, place: Place
        var id: String { passage.id }
        subscript<V>(dynamicMember key: KeyPath<Passage, V>) -> V { passage[keyPath: key] }
        init?(_ j: [String: Any]) {
            guard let passage = Passage(j), let place = Place(j["cafe"]) else { return nil }
            self.passage = passage; self.place = place
        }
    }
    struct Streak: Equatable { let weeks: Int, best: Int, joker: Bool, thisWeek: Bool }
    struct Quest: Equatable { let label: String, href: String, cta: String, done: Bool, woffees: Int }

    let woffees: Int?, cafes: Int, stickerCount: Int, pending: Bool
    let active: City?, cities: [City], recent: [Visit], stickers: [Sticker], goals: [Goal]
    let next: (goal: Goal, text: String)?
    let streak: Streak?, quest: Quest?

    init?(_ body: [String: Any]) {
        guard body["signedIn"] as? Bool == true, let counts = body["counts"] as? [String: Any], let list = body["cities"] as? [[String: Any]] else { return nil }
        woffees = body["woffees"] as? Int
        cafes = counts["cafes"] as? Int ?? 0; stickerCount = counts["stickers"] as? Int ?? 0
        pending = body["pending"] as? Bool ?? false
        cities = list.compactMap { c in
            guard let slug = c["slug"] as? String, let name = c["name"] as? String, let country = c["countrySlug"] as? String else { return nil }
            let p = c["progress"] as? [String: Any]
            let step = (p?["current"] as? Int).flatMap { now in (p?["target"] as? Int).map { City.Step(current: now, target: $0, hint: p?.text("hint")) } }
            return City(slug: slug, name: name, country: country, cafes: c["cafes"] as? Int ?? 0, discovered: c["discovered"] as? Bool ?? false, complete: c["complete"] as? Bool ?? false, progress: step, firstDay: c.text("firstDay"), stamp: c.text("stamp"))
        }
        let slug = body["activeCity"] as? String
        active = cities.first { $0.slug == slug }
        recent = body.list("recent").compactMap(Visit.init)
        stickers = Self.stickers(body)
        goals = body.list("goals").compactMap { g in
            guard let id = g["id"] as? String, let name = g["name"] as? String, let now = g["current"] as? Int, let target = g["target"] as? Int else { return nil }
            return Goal(id: id, name: name, text: g.text("description") ?? "", family: g.text("family") ?? "", art: g.text("art"), current: now, target: target, href: g.text("href"))
        }
        let n = body["next"] as? [String: Any], goal = goals.first { $0.id == n?["id"] as? String }
        next = goal.flatMap { g in n?.text("text").map { (g, $0) } }
        streak = (body["streak"] as? [String: Any]).map { Streak(weeks: $0["weeks"] as? Int ?? 0, best: $0["best"] as? Int ?? 0, joker: $0["joker"] as? Bool ?? false, thisWeek: $0["thisWeek"] as? Bool ?? false) }
        quest = (body["quest"] as? [String: Any]).flatMap { q in
            guard let label = q["label"] as? String, let href = q["href"] as? String, let cta = q["cta"] as? String else { return nil }
            return Quest(label: label, href: href, cta: cta, done: q["done"] as? Bool ?? false, woffees: q["woffees"] as? Int ?? 0)
        }
    }
    /// Aussi la réponse de POST /api/me/stickers/ : la même forme, sans date.
    /// Les gains d'un tampon, déjà nommés et dessinés dans sa réponse. nil : elle ne les donne pas tous, le Passeport relu le fera.
    static func gains(_ body: [String: Any]) -> [Sticker]? {
        guard body["stickers"] is [Any] else { return nil }
        let given = stickers(body), ids = body["newBadges"] as? [String] ?? []
        let known = ids.compactMap { id in given.first { $0.id == id } }
        return known.count == ids.count ? known : nil
    }
    /// Ce que VoiceOver dit quand ils se collent.
    static func said(_ stickers: [Sticker]) -> String { (stickers.count < 2 ? "Sticker gagné" : "Stickers gagnés") + "\u{00A0}: " + stickers.map(\.name).joined(separator: ", ") }
    static func stickers(_ body: [String: Any]) -> [Sticker] {
        body.list("stickers").compactMap { s in
            guard let id = s["id"] as? String, let name = s["name"] as? String else { return nil }
            return Sticker(id: id, name: name, text: s.text("description") ?? "", family: s.text("family") ?? "", art: s.text("art"), seen: s["seen"] as? Bool ?? true, awardedOn: s.text("awardedOn"))
        }
    }
    static func == (a: Passport, b: Passport) -> Bool {
        a.woffees == b.woffees && a.cafes == b.cafes && a.stickerCount == b.stickerCount && a.pending == b.pending && a.active == b.active && a.cities == b.cities && a.recent == b.recent
            && a.stickers == b.stickers && a.goals == b.goals && a.next?.goal == b.next?.goal && a.next?.text == b.next?.text && a.streak == b.streak && a.quest == b.quest
    }

    /// Un quartier de cette ville, obtenu ou en route, dans l'ordre de l'alphabet : sa place ne bouge pas quand il est gagné.
    enum Slot: Equatable, Identifiable {
        case held(Sticker), toWin(Goal)
        var id: String { switch self { case .held(let s): s.id; case .toWin(let g): g.id } }
        var name: String { switch self { case .held(let s): s.name; case .toWin(let g): g.name } }
    }
    func districts(of city: String) -> [Slot] {
        let mine = { (id: String) in id.hasPrefix("quartier:\(city):") }
        return (stickers.filter { mine($0.id) }.map(Slot.held) + goals.filter { mine($0.id) }.map(Slot.toWin))
            .sorted { $0.name.compare($1.name, options: [.diacriticInsensitive, .caseInsensitive]) == .orderedAscending }
    }
    /// Les objectifs, par thème, dans l'ordre de la planche du site (planche.astro). Un thème inconnu vient à la fin, sans titre inventé.
    static let families = [("ville", "Paliers de ville"), ("quartier", "Quartiers"), ("theme", "Envies"), ("voyage", "Voyage"), ("habitudes", "Habitudes"), ("avis", "Avis"), ("bienvenue", "Bienvenue"), ("eclaireurs", "Les Éclaireurs")]
    var goalGroups: [(id: String, title: String, goals: [Goal])] {
        let known = Self.families.map { f in (id: f.0, title: f.1, goals: goals.filter { $0.family == f.0 }) }
        let ids = Set(Self.families.map(\.0)), rest = goals.filter { !ids.contains($0.family) }
        return (known + [(id: "autres", title: "Autres", goals: rest)]).filter { !$0.goals.isEmpty }
    }
}

private extension [String: Any] {
    func text(_ key: String) -> String? { (self[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
    func list(_ key: String) -> [[String: Any]] { (self[key] as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
}

/// Une réponse du site : son état, son corps, et le délai demandé par un 429.
struct SiteAnswer { var status: Int; var body: [String: Any] = [:]; var retryAfter: Double? = nil }

/// Ce qu'un écran de membre montre. Seul un 200 qui dit « pas connecté » fait un invité ; une panne ou un silence gardent ce qu'on montrait.
struct Heard<Value: Equatable>: Equatable {
    enum Shown: Equatable { case waiting, guest, failed, ready(Value) }
    private(set) var shown = Shown.waiting
    /// Ce qu'on montre date d'avant une lecture qui a échoué.
    private(set) var late = false
    /// La dernière lecture réussie : ce qu'on montre date de là.
    private(set) var readAt: Date?
    var value: Value? { if case .ready(let v) = shown { return v } else { return nil } }

    mutating func hear(_ answer: SiteAnswer?, at now: Date = Date(), _ read: ([String: Any]) -> Value?) {
        if answer?.status == 200, answer?.body["signedIn"] as? Bool == false { shown = .guest; late = false; readAt = nil }
        else if answer?.status == 200, let v = answer.flatMap({ read($0.body) }) { shown = .ready(v); late = false; readAt = now }
        else { switch shown { case .ready: late = true; case .guest: break; case .waiting, .failed: shown = .failed } }
    }
    /// La suite d'une liste : ce qu'on montre grandit, sans changer d'état.
    mutating func grow(_ change: (inout Value) -> Void) { if case .ready(var v) = shown { change(&v); shown = .ready(v) } }
    /// « Réessayer » : l'attente reprend, sans cacher ce qu'on montrait.
    mutating func retrying() { if shown == .failed { shown = .waiting } }
}

/// Les cafés déjà visités, pour « Pas encore visités ». Ici une liste périmée ment (un café tamponné y paraît nouveau) : une lecture ratée se dit.
extension Heard where Value == Set<String> {
    /// Une lecture part. Montré en invité alors qu'on est connecté depuis : on repart de zéro.
    mutating func asking(signedIn: Bool?) { if signedIn == true, shown == .guest { self = Heard() }; retrying() }
    mutating func hearVisits(_ answer: SiteAnswer?, signedIn: Bool?) {
        asking(signedIn: signedIn)
        hear(answer) { ($0["cafes"] as? [[String: Any]]).map { Set($0.compactMap { $0["id"] as? String }) } }
        if late { shown = .failed; late = false }
    }
}

/// La demande des stickers en attente (POST /api/me/stickers/) : une à la fois, bornée, et jamais avant le délai d'un 429.
struct Claim: Equatable {
    enum Next: Equatable {
        /// Ceux que cet appel vient de donner.
        case reveal([Passport.Sticker])
        /// La réponse s'est perdue : le Passeport relu dira ce qui est nouveau.
        case compare
        case wait(Double)
        case nothing
    }
    static let tries = 3
    private(set) var busy = false
    private var left = Claim.tries
    private var until = Date.distantPast

    /// Le Passeport s'ouvre : les essais repartent. Un délai demandé par le site, lui, tient.
    mutating func opened() { if !busy { left = Self.tries } }
    mutating func start(pending: Bool, now: Date) -> Bool {
        guard pending, !busy, left > 0, now >= until else { return false }
        busy = true; left -= 1
        return true
    }
    mutating func hear(_ answer: SiteAnswer?, now: Date) -> Next {
        busy = false
        guard let answer else { return .compare }
        switch answer.status {
        case 200: return .reveal(Passport.stickers(answer.body))
        case 429:
            let wait = min(600, max(1, answer.retryAfter ?? 60))
            until = now.addingTimeInterval(wait); left += 1 // rien n'a été attribué : l'essai ne compte pas
            return .wait(wait)
        default: return .nothing // panne, session perdue : la relecture du Passeport le dira
        }
    }
}

/// Un geste du téléphone par événement réel : le premier passe, les suivants se taisent.
struct Premier: Equatable {
    private var done = false
    mutating func come() -> Bool { defer { done = true }; return !done }
}

/// L'un après l'autre, tant que l'écran est là : ce qui n'a pas été posé n'a pas été vu.
@MainActor func oneByOne<Item>(_ items: [Item], while there: () -> Bool, pause: () async -> Void, _ lay: (Item) -> Void) async {
    for item in items {
        guard there(), !Task.isCancelled else { return }
        lay(item)
        await pause()
    }
}

/// Les stickers à coller : chacun une seule fois, et pas dans la collection avant de l'avoir été.
struct Reveal: Equatable {
    private(set) var queue: [Passport.Sticker] = []
    private var done: Set<String> = []
    /// Gagnés par un tampon (`newBadges`) : leur nom et leur dessin viendront avec le Passeport.
    private var expected: Set<String> = []
    /// Le site doit encore apprendre qu'ils ont été vus (POST /api/scc/reveal/).
    private(set) var owed = false

    mutating func add(_ stickers: [Passport.Sticker]) {
        for s in stickers where !done.contains(s.id) && !queue.contains(where: { $0.id == s.id }) { queue.append(s) }
    }
    mutating func expect(_ ids: [String]) { expected.formUnion(ids) }
    /// Une page du site s'apprête à les montrer (le ticket) : pas une deuxième fois ici.
    mutating func skip(_ ids: [String]) { done.formUnion(ids); expected.subtract(ids); queue.removeAll { ids.contains($0.id) } }
    /// Le Passeport relu : ce que le site tient pour vu ne se rejoue pas ; le reste s'ajoute.
    mutating func settle(with stickers: [Passport.Sticker]) {
        let seen = Set(stickers.filter(\.seen).map(\.id))
        queue.removeAll { !$0.seen && seen.contains($0.id) }
        if !stickers.contains(where: { !$0.seen }) { owed = false }
        add(stickers.filter { !$0.seen || expected.contains($0.id) })
        expected.subtract(stickers.map(\.id))
    }
    /// Le prochain à coller. Pris, il ne reviendra plus.
    mutating func take() -> Passport.Sticker? {
        guard !queue.isEmpty else { return nil }
        let s = queue.removeFirst()
        done.insert(s.id)
        if !s.seen { owed = true }
        return s
    }
    /// Collé ailleurs, à l'instant (la feuille du tampon) : il ne se rejouera pas.
    mutating func take(_ id: String) {
        guard let i = queue.firstIndex(where: { $0.id == id }) else { return }
        let s = queue.remove(at: i)
        queue.insert(s, at: 0)
        _ = take()
    }
    mutating func told() { owed = false }
    /// La collection, sans ceux qui attendent d'être collés.
    func shown(_ stickers: [Passport.Sticker]) -> [Passport.Sticker] { stickers.filter { s in done.contains(s.id) || s.seen && !expected.contains(s.id) && !queue.contains { $0.id == s.id } } }
}

/// Le journal (GET /api/me/journal/), tranche après tranche, et de quoi le filtrer.
struct Log: Equatable {
    struct City: Equatable, Identifiable { let id: String, name: String }
    struct Album: Equatable, Identifiable {
        let place: Passport.Place, quartier: String?, passages: Int, lastDay: String?, status: Passage.Status?, closed: Bool
        var id: String { place.id }
    }
    struct Choices: Equatable { var cities: [City] = [], years: [String] = [], cafes: [Album] = [] }
    private(set) var total: Int
    private(set) var visits: [Passport.Visit]
    private(set) var next: String?
    /// La première tranche seule les porte, et pas pour un seul café.
    private(set) var choices: Choices?

    init?(_ body: [String: Any]) {
        guard body["signedIn"] as? Bool == true, body["passages"] is [Any] else { return nil }
        visits = body.list("passages").compactMap(Passport.Visit.init)
        total = body["total"] as? Int ?? visits.count
        next = body.text("next")
        guard let f = body["filters"] as? [String: Any] else { choices = nil; return }
        choices = Choices(
            cities: f.list("cities").compactMap { c in (c["id"] as? String).flatMap { id in (c["name"] as? String).map { City(id: id, name: $0) } } },
            years: (f["years"] as? [Any] ?? []).map { "\($0)" },
            cafes: body.list("cafes").compactMap { c in
                Passport.Place(c).map { Album(place: $0, quartier: c.text("quartier"), passages: c["passages"] as? Int ?? 0, lastDay: c.text("lastDay"), status: c.text("status").flatMap(Passage.Status.init), closed: c["cafeStatus"] as? String == "closed") }
            })
    }
    /// La tranche demandée après `after`, si c'est encore elle qui suit. Un passage déjà là ne se répète pas.
    mutating func append(_ more: Log, after: String) {
        guard next == after else { return }
        let known = Set(visits.map(\.id))
        visits += more.visits.filter { !known.contains($0.id) }
        total = more.total; next = more.next
    }
    struct Month: Equatable, Identifiable { let id: String, title: String; var visits: [Passport.Visit] }
    var months: [Month] {
        visits.reduce(into: []) { out, v in
            let key = v.day.map { String($0.prefix(7)) } ?? "sans-date"
            if out.last?.id == key { out[out.count - 1].visits.append(v) } else { out.append(Month(id: key, title: Jour.month(key) ?? "Souvenirs sans date", visits: [v])) }
        }
    }
}
extension Log.Choices {
    /// « Mes cafés » : les derniers visités d'abord, un souvenir sans date après ; ou les plus visités (journal.astro).
    func album(often: Bool) -> [Log.Album] {
        cafes.sorted { a, b in
            if often, a.passages != b.passages { return a.passages > b.passages }
            if (a.lastDay ?? "") != (b.lastDay ?? "") { return (a.lastDay ?? "") > (b.lastDay ?? "") }
            return a.place.name.compare(b.place.name, options: [.diacriticInsensitive, .caseInsensitive]) == .orderedAscending
        }
    }
}

/// GET /api/me/month/ et /api/me/year/ : les phrases et les chiffres du site, tels quels.
struct MonthRecap: Equatable {
    struct Figure: Equatable { let value: String, unit: String }
    struct Line: Equatable, Identifiable { let id: String, title: String, name: String, note: String? }
    /// Coupé sur cet appareil par un réglage du site.
    let off: Bool
    let month: String, label: String, current: Bool, previous: String?, next: String?, passages: Int
    let figures: [Figure], lines: [Line], shareText: String?
    init?(_ b: [String: Any]) {
        guard b["signedIn"] as? Bool == true else { return nil }
        off = b["off"] as? Bool ?? false
        guard off || b["month"] is String else { return nil }
        month = b.text("month") ?? ""; label = b.text("label") ?? ""; current = b["current"] as? Bool ?? false
        previous = b.text("previous"); next = b.text("next"); passages = b["passages"] as? Int ?? 0
        figures = b.list("figures").compactMap { f in f["value"].flatMap { v in f.text("unit").map { Figure(value: "\(v)", unit: $0) } } }
        lines = b.list("lines").compactMap { l in l.text("id").flatMap { id in l.text("name").map { Line(id: id, title: l.text("title") ?? "", name: $0, note: l.text("note")) } } }
        shareText = b.text("shareText")
    }
}
struct YearRecap: Equatable {
    struct Page: Equatable, Identifiable { let id: String, title: String, value: String?, name: String?, unit: String, note: String? }
    let year: Int, passages: Int, pages: [Page], quartiers: [String], stickers: [Passport.Sticker], shareText: String?
    init?(_ b: [String: Any]) {
        guard b["signedIn"] as? Bool == true, let year = b["year"] as? Int else { return nil }
        self.year = year; passages = b["passages"] as? Int ?? 0
        pages = b.list("screens").compactMap { s in s.text("id").map { Page(id: $0, title: s.text("title") ?? "", value: (s["value"] as? Int).map(String.init), name: s.text("name"), unit: s.text("unit") ?? "", note: s.text("note")) } }
        quartiers = (b["quartiers"] as? [Any] ?? []).compactMap { $0 as? String }
        stickers = Passport.stickers(b); shareText = b.text("shareText")
    }
}

/// Une date du journal, à sa précision.
enum Jour {
    private static let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    private static let short = ["janv.", "févr.", "mars", "avril", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
    private static func parts(_ day: String?) -> [Int]? {
        let p = (day ?? "").split(separator: "-").compactMap { Int($0) }
        return p.count >= 2 && 1...12 ~= p[1] && (p.count == 2 || 1...31 ~= p[2]) ? p : nil
    }
    /// « 26 décembre 2026 », « décembre 2026 », « 1er mai 2026 », « Sans date ».
    static func full(_ day: String?) -> String {
        guard let p = parts(day) else { return "Sans date" }
        let month = "\(months[p[1] - 1]) \(p[0])"
        return p.count > 2 ? "\(p[2] == 1 ? "1er" : "\(p[2])") \(month)" : month
    }
    /// Quand le passeport a été lu : « aujourd’hui à 11 h », « hier à 18 h 30 », « le 26 décembre à 9 h ».
    static func read(_ date: Date, now: Date) -> String {
        let calendar = Cafe.calendar, at = calendar.dateComponents([.hour, .minute], from: date)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return (days == 0 ? "aujourd’hui" : days == 1 ? "hier" : "le \(Heure.day(date, now: now))") + " à\u{00A0}\(Heure.label(at.hour! * 60 + at.minute!))"
    }
    /// Le titre d'un mois du journal.
    static func month(_ key: String) -> String? { parts(key).map { "\(months[$0[1] - 1]) \($0[0])" } }
    /// Les trois lignes d'un cachet : jour, mois, année.
    static func cachet(_ day: String?) -> (day: String?, month: String, year: String) {
        guard let p = parts(day) else { return (nil, "sans", "date") }
        return (p.count > 2 ? "\(p[2])" : nil, short[p[1] - 1], "\(p[0])")
    }
}

/// Le cachet d'un passage : la matrice, l'encre et l'angle du site, tirés du même identifiant (src/lib/visit-stamps.ts). Le passage garde donc le
/// même cachet sur le site, dans le journal et sur la feuille du tampon. Le statut n'y change rien : l'encre plus ou moins sèche, elle, vient d'Encre.
struct Cachet: Equatable {
    enum Ink: Int { case tomate, cobalt, espresso }
    enum Frame: Int, CaseIterable { case oval, ticket, arch, box, flag, roundrect, lozenge, postmark, octagon, circular }
    let frame: Frame, ink: Ink, tilt: Double
    init(_ id: String) {
        let hash = id.unicodeScalars.reduce(UInt32(2_166_136_261)) { ($0 ^ $1.value) &* 16_777_619 }
        let kit: [(Ink, Int)] = [(.tomate, -5), (.espresso, 3), (.cobalt, -2), (.espresso, 4), (.cobalt, -3), (.tomate, 2), (.cobalt, -4), (.espresso, 5), (.tomate, -2), (.cobalt, 3)]
        let i = Int(hash % 10)
        frame = Frame(rawValue: i)!; ink = kit[i].0
        tilt = Double(kit[i].1 + Int((hash >> 8) % 3) - 1)
    }
    /// L'angle d'un sticker collé : toujours le même pour le même sticker (BadgeStamp.astro).
    static func tilt(sticker id: String) -> Double { Double(Int(id.unicodeScalars.reduce(UInt32(2_166_136_261)) { ($0 ^ $1.value) &* 16_777_619 } % 13) - 6) }
}

/// Comment l'encre a pris : toujours pareil pour le même passage. Des fractions du côté du cachet ; InkMask les dessine.
struct Encre: Equatable {
    struct Worn: Equatable { let x, y, r, lost: Double }
    struct Dot: Equatable { let x, y, r: Double }
    /// Le côté où le tampon a appuyé, en radians, et ce qui reste d'encre à l'opposé.
    let lean: Double, light: Double
    let worn: [Worn], dots: [Dot]
    /// `pale` : une visite notée, sans confirmation. Un tampon presque à sec.
    init(_ id: String, pale: Bool = false) {
        var seed = id.unicodeScalars.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1.value)) &* 1_099_511_628_211 }
        func next(_ from: Double, _ to: Double) -> Double { // splitmix64
            seed &+= 0x9E37_79B9_7F4A_7C15
            var z = seed
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; z ^= z >> 31
            return from + (to - from) * Double(z >> 11) / Double(1 << 53)
        }
        lean = next(0, 2 * .pi); light = pale ? 0.55 : 0.78
        worn = (0..<(pale ? 9 : 5)).map { _ in Worn(x: next(0, 1), y: next(0, 1), r: next(0.08, 0.2), lost: pale ? next(0.4, 0.75) : next(0.25, 0.55)) }
        dots = (0..<(pale ? 150 : 90)).map { _ in Dot(x: next(0, 1), y: next(0, 1), r: next(0.002, 0.009)) }
    }
}

/// Les pages du passeport : la première garde une place pour le prochain tampon, les autres sont pleines. Sur chacune, du plus ancien au plus récent.
enum Folio {
    /// La page à l'écran, et celle qu'on a demandée. Une seule tourne à la fois : les touchers venus pendant ce temps se rattrapent à l'arrivée.
    struct Turn: Equatable {
        private(set) var shown: Int
        private(set) var busy = false
        init(_ shown: Int) { self.shown = shown }
        /// La page vers laquelle tourner maintenant, ou nil : elle y est déjà, ou une autre tourne encore.
        mutating func go(to wanted: Int, of count: Int) -> Int? {
            let page = max(0, min(wanted, count - 1))
            guard !busy, page != shown else { return nil }
            shown = page; busy = true
            return page
        }
        /// La page que découvre un doigt parti vers la droite (les plus anciennes) ou vers la gauche ; nil : il n'y en a pas, ou une autre tourne.
        func under(finger dx: Double, of count: Int) -> Int? {
            let page = shown + (dx > 0 ? 1 : -1)
            return !busy && dx != 0 && 0..<count ~= page ? page : nil
        }
        /// Le doigt a pris la page.
        mutating func grab() { busy = true }
        mutating func land(on page: Int) { shown = page; busy = false }
    }
    static let places = 6
    /// Une page plus loin ou plus près, depuis celle qu'on voit : si le livre a raccourci, `at` peut être resté au-delà.
    static func step(_ at: Int, _ by: Int, of count: Int) -> Int { max(0, min(min(at, count - 1) + by, count - 1)) }
    static func pages(_ visits: [Passport.Visit]) -> [[Passport.Visit]] {
        var rest = visits[...], out = [Array(rest.prefix(places - 1).reversed())]
        rest = rest.dropFirst(places - 1)
        while !rest.isEmpty { out.append(rest.prefix(places).reversed()); rest = rest.dropFirst(places) }
        return out
    }
    /// « octobre à décembre 2026 », « décembre 2025 à janvier 2026 », « décembre 2026 » ; sans date : nil.
    static func span(_ page: [Passport.Visit]) -> String? {
        let keys = page.compactMap { $0.day.map { String($0.prefix(7)) } }
        guard let first = keys.min(), let last = keys.max(), let a = Jour.month(first), let b = Jour.month(last) else { return nil }
        if first == last { return b }
        return (first.prefix(4) == last.prefix(4) ? String(a.split(separator: " ")[0]) : a) + " à " + b
    }
}

/// « 1 passage », « 2 passages » : le singulier vaut pour zéro, comme en français.
/// Le nombre et son mot ne se séparent pas en fin de ligne.
func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted(.number.locale(Locale(identifier: "fr_BE"))))\u{00A0}\(n < 2 ? one : many)" }
