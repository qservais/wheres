import Foundation

// Le livret du Passeport : ses feuilles, leur ordre et leurs intercalaires, sans interface (mobile/ios/tests/livret-test.swift).

/// Une feuille du livret. Elle se reconnaît à ce qu'elle est, jamais à son numéro : des tampons lus après coup ne déplacent pas celle qu'on lit.
enum Feuille: Hashable, Identifiable {
    /// La ville en cours, par son slug ; vide : le passeport est encore vierge.
    case ville(String)
    case quartiers(String, Int)
    /// 0 : la page du prochain tampon, puis les plus anciennes.
    case tampons(Int)
    case semaine
    case villes(Int)

    var id: Self { self }
    var onglet: Onglet {
        switch self {
        case .ville, .quartiers: .ville
        case .tampons: .tampons
        case .semaine: .semaine
        case .villes: .villes
        }
    }
    /// Son rang parmi les siennes.
    fileprivate var rang: Int {
        switch self {
        case .ville, .semaine: 0
        case .quartiers(_, let i), .tampons(let i), .villes(let i): i
        }
    }
}

/// Un intercalaire. Les quartiers se lisent sous celui de leur ville.
enum Onglet: Hashable, CaseIterable { case ville, tampons, semaine, villes }

struct Livret: Equatable {
    static let quartiersParPage = 6, villesParPage = 3
    let feuilles: [Feuille]

    /// `tampons` : le nombre de pages de tampons connues (`parMois`). Il y en a toujours une, celle du prochain.
    init(_ p: Passport, tampons: Int) {
        let slug = p.active?.slug ?? ""
        var out = [Feuille.ville(slug)]
        if !slug.isEmpty { out += (0..<Self.pages(p.districts(of: slug).count, Self.quartiersParPage)).map { .quartiers(slug, $0) } }
        out += (0..<max(1, tampons)).map { .tampons($0) }
        if p.streak != nil || p.quest != nil { out.append(.semaine) }
        if p.cities.contains(where: { $0.slug != slug }) { out += (0..<Self.pages(p.cities.count, Self.villesParPage)).map { .villes($0) } }
        feuilles = out
    }

    var onglets: [Onglet] { Onglet.allCases.filter { first(of: $0) != nil } }
    func first(of onglet: Onglet) -> Feuille? { feuilles.first { $0.onglet == onglet } }

    /// La page à garder quand le livret change. Disparue, la plus proche sous le même intercalaire ; à défaut, la première. Fermé, il le reste.
    func keep(_ old: Feuille?) -> Feuille? {
        guard let old, !feuilles.contains(old) else { return old }
        let same = feuilles.filter { $0.onglet == old.onglet }
        return same.last { $0.rang <= old.rang } ?? same.first ?? feuilles.first
    }

    static func pages(_ count: Int, _ size: Int) -> Int { (max(0, count) + size - 1) / size }
    /// Ce qui tient sur la page `i`.
    static func slice<Item>(_ all: [Item], _ i: Int, _ size: Int) -> [Item] { i < 0 ? [] : Array(all.dropFirst(i * size).prefix(size)) }

    /// Partage en pages égales : huit quartiers font quatre et quatre, jamais six et deux perdus sur une feuille.
    static func part<Item>(_ all: [Item], _ i: Int, _ size: Int) -> (items: [Item], full: Int) {
        let n = pages(all.count, size), full = n > 0 ? (all.count + n - 1) / n : 0
        return (slice(all, i, full), full)
    }

    /// La case du prochain palier dans la ville affichée. Le prochain sticker est ailleurs, ou n'est pas un palier : aucune case.
    static func palier(_ goal: Passport.Goal?, in city: String) -> Int? {
        guard let goal, !city.isEmpty else { return nil }
        return ["bronze:", "argent:", "or:"].contains { goal.id == $0 + city } ? goal.target : nil
    }

    /// Les mois d'une page, sans l'année en cours : « décembre », « octobre à décembre », « décembre 2025 à janvier 2026 ».
    static func mois(_ page: [Passport.Visit], year: Int) -> String? {
        guard let span = Folio.span(page) else { return nil }
        let end = " \(year)", short = span.hasSuffix(end) ? String(span.dropLast(end.count)) : span
        return short.contains { $0.isNumber } ? span : short
    }

    // MARK: Les tampons, mois par mois

    private static func cle(_ v: Passport.Visit) -> String { String((v.day ?? "").prefix(7)) }
    /// Les pages de tampons : une page ne mélange jamais deux mois. La première garde une place pour le prochain ; sur chacune, du plus ancien au
    /// plus récent. `visits` arrive du plus récent au plus ancien, comme le site le donne. Jamais zéro page.
    static func parMois(_ visits: [Passport.Visit]) -> [[Passport.Visit]] {
        var out: [[Passport.Visit]] = [], month: [Passport.Visit] = []
        func close() {
            var rest = month[...]
            while !rest.isEmpty {
                let room = out.isEmpty ? Folio.places - 1 : Folio.places
                out.append(rest.prefix(room).reversed()); rest = rest.dropFirst(room)
            }
            month = []
        }
        for v in visits {
            if let last = month.last, cle(last) != cle(v) { close() }
            month.append(v)
        }
        close()
        return out.isEmpty ? [[]] : out
    }

    /// Où l'on est dans les tampons : le mois, et la page parmi celles de ce mois. C'est le pied de la page, à la place du numéro de la feuille.
    struct Repere: Equatable {
        /// « décembre », « décembre 2025 » ; nil : des passages sans date, ou aucun passage.
        let mois: String?
        let part: Int
        /// Combien de pages ce mois occupe ; nil tant que la suite se lit encore.
        let of: Int?
        /// Aucun passage : la page n'attend que le premier tampon.
        var blank = false
        /// « Décembre · 1/3 », « Décembre », « Octobre, suite », « Sans date » ; vierge : `empty`.
        func label(empty: String) -> String {
            if blank { return empty }
            let name = mois.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Sans date"
            if let of { return of > 1 ? "\(name) · \(part)/\(of)" : name }
            return part > 1 ? "\(name), suite" : name
        }
    }
    /// `complete` : le journal est lu jusqu'au bout. Sinon le mois le plus ancien peut encore grandir, et son total ne se dit pas.
    static func repere(_ pages: [[Passport.Visit]], _ i: Int, year: Int, complete: Bool) -> Repere {
        guard pages.indices.contains(i), let key = pages[i].first.map(cle) else { return Repere(mois: nil, part: 1, of: nil, blank: true) }
        let same = { (n: Int) in pages[n].first.map(cle) == key }
        var from = i, to = i
        while from > 0, same(from - 1) { from -= 1 }
        while to < pages.count - 1, same(to + 1) { to += 1 }
        return Repere(mois: mois(pages[i], year: year), part: i - from + 1, of: complete || to < pages.count - 1 ? to - from + 1 : nil)
    }

    // MARK: Les quartiers

    /// Combien de quartiers de cette ville sont finis, sur combien : l'unité de la page des quartiers, dite dès la page de la ville.
    static func quartiers(_ p: Passport, in city: String) -> (done: Int, of: Int) {
        let slots = p.districts(of: city)
        return (slots.filter { if case .held = $0 { true } else { false } }.count, slots.count)
    }
    /// La prochaine sortie : le quartier le plus près d'être fini. Celui que le site vise déjà passe devant ; sinon le moins de cafés manquants,
    /// puis le plus avancé, puis l'alphabet. Les comptes sont ceux du site : rien n'est calculé ici, on choisit seulement lequel montrer.
    static func proche(_ p: Passport, in city: String) -> Passport.Goal? {
        let open = p.goals.filter { $0.id.hasPrefix("quartier:\(city):") && $0.target > $0.current }
        if let aimed = p.next?.goal, open.contains(aimed) { return aimed }
        return open.min { a, b in (a.target - a.current, -a.share, a.name) < (b.target - b.current, -b.share, b.name) }
    }
    /// La liste des cafés qui manquent à ce quartier, d'après le lien que le site donne à l'objectif (`?q=Le+Carré&nonvisites=1`). Le « + » d'un
    /// formulaire y vaut une espace. nil : le lien ne filtre pas sur un quartier, et le bouton ne le promet pas.
    static func manquants(_ goal: Passport.Goal, path: String) -> String? {
        guard let href = goal.href, let items = URLComponents(string: href.replacingOccurrences(of: "+", with: "%20"))?.queryItems,
              let q = items.first(where: { $0.name == "q" })?.value, !q.isEmpty, items.contains(where: { $0.name == "nonvisites" && $0.value == "1" }) else { return nil }
        var c = URLComponents()
        c.path = path
        c.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "nonvisites", value: "1")]
        c.fragment = "toutes"
        return c.string
    }
    /// Le tout premier passage du membre, quand le passeport n'en compte qu'un : la page de la ville le montre.
    static func premier(_ p: Passport, in city: String) -> Passport.Visit? {
        guard p.cafes == 1, p.recent.count == 1, let v = p.recent.first, v.place.city == city else { return nil }
        return v
    }

    private static let days = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
    /// Le jour d'un passage, comme on le dit : « Aujourd’hui », « Hier », « Samedi », puis « 12 déc. ».
    static func quand(_ day: String?, now: Date) -> String {
        let p = (day ?? "").split(separator: "-").compactMap { Int($0) }, print = Jour.cachet(day)
        guard p.count == 3, let number = print.day, let date = Cafe.calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else {
            return p.count == 2 ? Jour.full(day).prefix(1).uppercased() + Jour.full(day).dropFirst() : "Sans date"
        }
        let ago = Cafe.calendar.dateComponents([.day], from: date, to: Cafe.calendar.startOfDay(for: now)).day ?? 99
        switch ago {
        case 0: return "Aujourd’hui"
        case 1: return "Hier"
        case 2...6: return days[Cafe.calendar.component(.weekday, from: date) - 1].capitalized
        default: return "\(number) \(print.month)"
        }
    }
}
