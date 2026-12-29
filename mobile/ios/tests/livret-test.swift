import Foundation

// Le livret du Passeport, sans simulateur (README.md). Membres, cafés et passages inventés.
@main struct LivretTest {
    static func city(_ slug: String) -> [String: Any] { ["slug": slug, "name": slug.capitalized, "countrySlug": "belgique", "cafes": 3, "discovered": true, "complete": false] }
    static func goal(_ id: String, _ target: Int = 5, now: Int = 1, href: String? = nil) -> [String: Any] {
        var g: [String: Any] = ["id": id, "name": id, "family": "ville", "current": now, "target": target]
        g["href"] = href
        return g
    }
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
        ordre(); garder(); palier(); mots(); mois(); sorties()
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

    /// Les tampons : un mois par page, la place du prochain sur la première, et le repère « Décembre · 1/3 ».
    static func mois() {
        let v = { (i: Int, day: String?) in Passport.Visit(visit("\(i)", day))! }
        // Huit en décembre, sept en novembre, un en octobre, un sans date : du plus récent au plus ancien.
        let all = (0..<8).map { v($0, "2026-12-\(28 - $0)") } + (8..<15).map { v($0, "2026-11-\(30 - $0)") } + [v(15, "2026-10"), v(16, nil)]
        let p = Livret.parMois(all)
        precondition(p.map(\.count) == [5, 3, 6, 1, 1, 1], "\(p.map(\.count))")
        precondition(p[0].map(\.id) == ["4", "3", "2", "1", "0"] && p[1].map(\.id) == ["7", "6", "5"] && p[2].first?.id == "13", "sur chaque page, du plus ancien au plus récent")
        precondition(p.allSatisfy { page in Set(page.map { String(($0.day ?? "").prefix(7)) }).count == 1 }, "une page ne mélange jamais deux mois")
        precondition(Livret.parMois([]) == [[]] && Livret.parMois(Array(all.prefix(5))).count == 1 && Livret.parMois(Array(all.prefix(6))).count == 2, "jamais zéro page ; cinq sur la première")
        let said = { (i: Int, done: Bool) in Livret.repere(p, i, year: 2026, complete: done).label(empty: "Mes tampons") }
        precondition((0..<6).map { said($0, true) } == ["Décembre · 1/2", "Décembre · 2/2", "Novembre · 1/2", "Novembre · 2/2", "Octobre", "Sans date"], "\((0..<6).map { said($0, true) })")
        // La suite se lit encore : le mois le plus ancien peut grandir, son total ne se dit pas. Les autres sont sûrs.
        let part = Array(p.prefix(4))
        precondition(Livret.repere(part, 0, year: 2026, complete: false).label(empty: "") == "Décembre · 1/2" && Livret.repere(part, 2, year: 2026, complete: false).label(empty: "") == "Novembre")
        precondition(Livret.repere(part, 3, year: 2026, complete: false).label(empty: "") == "Novembre, suite")
        precondition(Livret.repere([[]], 0, year: 2026, complete: false).label(empty: "Mes tampons") == "Mes tampons" && Livret.repere(p, 9, year: 2026, complete: true).blank)
        precondition(Livret.repere([[v(1, "2025-12-02")]], 0, year: 2026, complete: true).label(empty: "") == "Décembre 2025", "une autre année s'écrit")
    }

    /// La page de la ville : les quartiers finis, le quartier le plus près de l'être, ses cafés manquants, et le premier tampon.
    static func sorties() {
        let q = { (name: String, now: Int, target: Int) in goal("quartier:liege:\(name)", target, now: now, href: "/fr/belgique/liege/?q=Le+Carr%C3%A9&nonvisites=1#toutes") }
        var b: [String: Any] = ["signedIn": true, "counts": ["cafes": 6, "cities": 1, "stickers": 1], "cities": [city("liege")], "activeCity": "liege"]
        b["stickers"] = [["id": "quartier:liege:guillemins", "name": "Guillemins"], ["id": "quartier:namur:centre", "name": "Centre"]]
        b["goals"] = [q("centre", 4, 9), q("avroy", 1, 3), q("carre", 3, 4), q("longdoz", 0, 1), goal("quartier:namur:gare", 2, now: 1), goal("or:liege", 19, now: 6)]
        b["next"] = ["id": "or:liege", "text": "Plus que 13 cafés."]
        let p = Passport(b)!
        precondition(Livret.quartiers(p, in: "liege") == (1, 5) && Livret.quartiers(p, in: "gand") == (0, 0), "finis et total, dans cette ville seulement")
        precondition(Livret.proche(p, in: "liege")?.id == "quartier:liege:carre", "un café manquant : à égalité, le plus avancé (3 sur 4 avant 0 sur 1)")
        precondition(Livret.proche(p, in: "gand") == nil)
        b["next"] = ["id": "quartier:liege:centre", "text": "Encore 5."]
        precondition(Livret.proche(Passport(b)!, in: "liege")?.id == "quartier:liege:centre", "le quartier que le site vise passe devant")
        let near = Livret.proche(p, in: "liege")!
        precondition(Livret.manquants(near, path: "/fr/belgique/liege/") == "/fr/belgique/liege/?q=Le%20Carr%C3%A9&nonvisites=1#toutes", "\(Livret.manquants(near, path: "/fr/belgique/liege/") ?? "nil")")
        let plain = Passport.Goal(id: "x", name: "x", text: "", family: "", art: nil, current: 0, target: 1, href: "/fr/belgique/liege/?nonvisites=1#toutes")
        precondition(Livret.manquants(plain, path: "/fr/") == nil && Livret.manquants(Passport.Goal(id: "x", name: "x", text: "", family: "", art: nil, current: 0, target: 1, href: nil), path: "/fr/") == nil, "sans filtre de quartier, le bouton ne le promet pas")

        // Le premier tampon : un seul café, un seul passage, dans la ville affichée.
        var one: [String: Any] = ["signedIn": true, "counts": ["cafes": 1, "cities": 1, "stickers": 0], "cities": [city("liege")], "activeCity": "liege", "recent": [visit("01V", "2026-12-28")]]
        precondition(Livret.premier(Passport(one)!, in: "liege")?.id == "01V" && Livret.premier(Passport(one)!, in: "namur") == nil)
        one["counts"] = ["cafes": 2, "cities": 1, "stickers": 0]
        precondition(Livret.premier(Passport(one)!, in: "liege") == nil && Livret.premier(p, in: "liege") == nil, "au deuxième café, la page reprend son cours")
    }
}
