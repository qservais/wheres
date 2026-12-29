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

    /// `tampons` : le nombre de pages de tampons connues (Folio.pages). Il y en a toujours une, celle du prochain.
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
