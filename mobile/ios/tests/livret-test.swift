import Foundation

// Le livret du Passeport, sans simulateur (README.md). Membres, cafés et passages inventés.
@main struct LivretTest {
    static func city(_ slug: String) -> [String: Any] { ["slug": slug, "name": slug.capitalized, "countrySlug": "belgique", "cafes": 3, "discovered": true, "complete": false] }
    static func goal(_ id: String, _ target: Int = 5) -> [String: Any] { ["id": id, "name": id, "family": "ville", "current": 1, "target": target] }
    static func visit(_ id: String, _ day: String?) -> [String: Any] {
        ["id": id, "day": day as Any? ?? NSNull(), "status": "confirmed", "cafe": ["id": "01A", "slug": "cafe-test", "name": "Café Test", "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique"]]
    }
    static func passport(cities: [String] = ["liege"], active: String? = "liege", districts: Int = 0, next: [String: Any]? = nil, streak: Bool = false, quest: Bool = false) -> Passport {
        var b: [String: Any] = ["signedIn": true, "counts": ["cafes": 3, "cities": cities.count, "stickers": 0], "cities": cities.map(city)]
        b["goals"] = (0..<districts).map { goal("quartier:liege:q\($0)") } + (next.map { [$0] } ?? [])
        if let active { b["activeCity"] = active }
        if let next { b["next"] = ["id": next["id"]!, "text": "Encore un café."] }
        if streak { b["streak"] = ["weeks": 2, "best": 2, "joker": false, "thisWeek": true] }
        if quest { b["quest"] = ["label": "Une quête", "href": "/fr/", "cta": "Voir", "done": false, "woffees": 20] }
        return Passport(b)!
    }

    static func main() {
        ordre(); garder(); palier(); mots()
        print("livret : ok")
    }

    static func ordre() {
        let full = Livret(passport(cities: ["liege", "namur", "gand", "mons"], districts: 7, streak: true), tampons: 2)
        precondition(full.feuilles == [.ville("liege"), .quartiers("liege", 0), .quartiers("liege", 1), .tampons(0), .tampons(1), .semaine, .villes(0), .villes(1)], "l'ordre ; sept quartiers et quatre villes font deux pages")
        precondition(full.onglets == [.ville, .tampons, .semaine, .villes] && full.first(of: .ville) == .ville("liege") && Feuille.quartiers("liege", 1).onglet == .ville)
        let one = Livret(passport(), tampons: 1)
        precondition(one.feuilles == [.ville("liege"), .tampons(0)] && one.onglets == [.ville, .tampons], "une seule ville, ni série ni quête : deux feuilles")
        precondition(Livret(passport(quest: true), tampons: 1).feuilles.last == .semaine, "la quête suffit")
        precondition(Livret(passport(cities: [], active: nil), tampons: 0).feuilles == [.ville(""), .tampons(0)], "un nouveau membre a sa place libre")
        precondition(Livret(passport(cities: ["namur"], active: nil), tampons: 1).feuilles.last == .villes(0), "une ville qui n'est pas en cours reste atteignable")
        precondition(Livret.slice(Array(0..<7), 1, 6) == [6] && Livret.slice([1], 3, 6).isEmpty && Livret.pages(6, 6) == 1 && Livret.pages(0, 6) == 0)
    }

    static func garder() {
        let p = passport(streak: true), grown = Livret(p, tampons: 4), short = Livret(p, tampons: 2)
        precondition(grown.keep(.semaine) == .semaine && grown.keep(.tampons(1)) == .tampons(1), "une page de tampons en plus ne déplace personne")
        precondition(short.keep(.tampons(3)) == .tampons(1) && short.keep(.villes(0)) == .ville("liege"), "disparue : la plus proche, puis la première")
        precondition(Livret(passport(cities: ["liege", "namur"], active: "namur"), tampons: 1).keep(.quartiers("liege", 0)) == .ville("namur"), "la ville en cours a changé")
        precondition(short.keep(nil) == nil, "fermé, il le reste")
    }

    static func palier() {
        let here = passport(next: goal("or:liege", 19)).next?.goal
        precondition(Livret.palier(here, in: "liege") == 19 && Livret.palier(here, in: "namur") == nil && Livret.palier(here, in: "") == nil, "un palier d'une autre ville ne marque pas de case")
        precondition(Livret.palier(passport(next: goal("quartier:liege:centre")).next?.goal, in: "liege") == nil && Livret.palier(nil, in: "liege") == nil)
    }

    static func mots() {
        precondition(Livret.part(Array(0..<8), 0, 6).items == [0, 1, 2, 3] && Livret.part(Array(0..<8), 1, 6).items == [4, 5, 6, 7] && Livret.part([Int](), 0, 6).items.isEmpty)
        let page = { (days: [String?]) in days.enumerated().compactMap { Passport.Visit(visit("01V\($0)", $1)) } }
        precondition(Livret.mois(page(["2026-12-26", "2026-12-02"]), year: 2026) == "décembre" && Livret.mois(page(["2026-12-26", "2026-10-02"]), year: 2026) == "octobre à décembre")
        precondition(Livret.mois(page(["2026-01-05", "2025-12-02"]), year: 2026) == "décembre 2025 à janvier 2026" && Livret.mois(page(["2025-12-02"]), year: 2026) == "décembre 2025" && Livret.mois(page([nil]), year: 2026) == nil)
        let now = ISO8601DateFormatter().date(from: "2026-12-28T09:00:00Z")!
        let said = ["2026-12-28", "2026-12-27", "2026-12-26", "2026-12-22", "2026-12-21", "2026-10", nil].map { Livret.quand($0, now: now) }
        precondition(said == ["Aujourd’hui", "Hier", "Samedi", "Mardi", "21 déc.", "Octobre 2026", "Sans date"], "\(said)")
    }
}
