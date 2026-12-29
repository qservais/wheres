import Foundation

// « Ma planche », sans simulateur (README.md). Stickers inventés, aucun secret réel.
@main struct PlancheTest {
    static func sticker(_ id: String, _ name: String, _ family: String, _ day: String? = nil, art: String? = "/brand/stickers/png/x.png") -> [String: Any] {
        ["id": id, "name": name, "family": family, "awardedOn": day as Any? ?? NSNull(), "art": art as Any? ?? NSNull()]
    }
    static func goal(_ id: String, _ name: String, _ family: String, href: String? = nil, art: String? = nil, _ current: Int = 1, of target: Int = 5) -> [String: Any] {
        ["id": id, "name": name, "family": family, "current": current, "target": target, "href": href as Any? ?? NSNull(), "art": art as Any? ?? NSNull()]
    }
    static func passport(_ stickers: [[String: Any]], _ goals: [[String: Any]]) -> Passport {
        Passport(["signedIn": true, "counts": ["cafes": 3, "stickers": stickers.count], "cities": [[String: Any]](), "stickers": stickers, "goals": goals])!
    }
    static func album(_ stickers: [[String: Any]], _ goals: [[String: Any]] = []) -> PlancheAlbum { let p = passport(stickers, goals); return PlancheAlbum(p, stickers: p.stickers) }
    static func names(_ a: PlancheAlbum, _ family: String) -> [String] { a.families.first { $0.id == family }?.slots.map(\.name) ?? [] }

    static func main() {
        familles(); place(); rangees(); secrets(); partenaires(); dernier(); proche(); vues(); mots()
        print("planche : ok")
    }

    static func familles() {
        let all = ["partenaires", "boutique", "secret", "nouvelle", "eclaireurs", "bienvenue", "avis", "habitudes", "voyage", "theme", "quartier", "ville"].map { f in
            sticker(f == "partenaires" ? "boutique:partenaire-x" : f, f, f == "partenaires" ? "boutique" : f)
        }
        let a = album(all)
        precondition(a.families.map(\.id) == ["quartier", "ville", "theme", "voyage", "habitudes", "avis", "bienvenue", "eclaireurs", "autres", "secret", "boutique", "partenaires"], "l'ordre des familles")
        precondition(a.families.first?.title == "Quartiers" && a.families[8].title == "Autres", "une famille inconnue ne se perd pas, sans titre inventé")
        precondition(album([], []).families.isEmpty && album([], []).blank && !album([], []).open)
        precondition(album([sticker("a", "A", "")]).families.map(\.id) == ["autres"], "sans famille")
    }

    static func place() {
        let rest = [goal("q:b", "Boverie", "quartier"), goal("q:e", "Étangs", "quartier"), goal("q:g", "Guillemins", "quartier")]
        let before = album([sticker("q:c", "centre", "quartier")], rest)
        let after = album([sticker("q:e", "Étangs", "quartier"), sticker("q:c", "centre", "quartier")], [rest[0], rest[2]])
        precondition(names(before, "quartier") == ["Boverie", "centre", "Étangs", "Guillemins"], "l'alphabet, sans accents ni majuscules")
        precondition(names(before, "quartier") == names(after, "quartier"), "la place ne bouge pas au gain")
        precondition(before.families[0].tally == .init(held: 1, all: 4) && after.families[0].tally == .init(held: 2, all: 4))
        let twins = [goal("z", "Même", "avis"), goal("a", "même", "avis")]
        precondition(album([], twins).families[0].slots.map(\.id) == ["a", "z"] && album([], twins.reversed()).families[0].slots.map(\.id) == ["a", "z"], "à nom égal, toujours le même ordre")
        // Encore proposé comme objectif alors qu'il est gagné : une seule fois, collé.
        let twice = album([sticker("q:b", "Boverie", "quartier")], rest)
        precondition(twice.families[0].slots.filter { $0.id == "q:b" }.map(\.isHeld) == [true])
    }

    static func rangees() {
        precondition(PlancheAlbum.rows(0, flip: false).isEmpty && PlancheAlbum.rows(1, flip: false).map(\.places.count) == [1])
        func sizes(_ n: Int) -> [Int] { PlancheAlbum.rows(n, flip: false).map(\.places.count) }
        precondition(sizes(2) == [2] && sizes(3) == [3] && sizes(4) == [2, 2] && sizes(5) == [2, 3] && sizes(6) == [2, 2, 2] && sizes(7) == [2, 3, 2])
        for n in 2...60 {
            for flip in [false, true] {
                let rows = PlancheAlbum.rows(n, flip: flip)
                precondition(rows.flatMap(\.places).map(\.id) == Array(0..<n), "chaque sticker une fois, dans l'ordre")
                precondition(rows.allSatisfy { 2...3 ~= $0.places.count }, "aucun sticker seul")
                precondition(rows.allSatisfy { $0.places.reduce(0) { $0 + $1.share } * 1.17 < 1 }, "la rangée tient, même avec les dessins les plus larges")
            }
        }
        precondition(PlancheAlbum.rows(2, flip: false)[0].places[0].share > PlancheAlbum.rows(2, flip: true)[0].places[0].share, "le grand change de côté")
    }

    static func secrets() {
        // L'API n'en donne jamais comme objectif ; si elle le faisait un jour, la planche n'en dirait rien.
        let leak = album([sticker("a", "A", "avis")], [goal("s1", "Fuite", "secret"), goal("s2", "Fuite", "avis", art: "/api/me/secrets/s2.png")])
        precondition(leak.families.map(\.id) == ["avis"] && leak.families[0].slots.map(\.id) == ["a"] && !leak.open, "un secret pas obtenu n'a pas de place")
        precondition(leak.families[0].tally == .init(held: 1, all: 1), "et il ne compte pas")
        let won = album([sticker("s1", "Trouvé", "secret", art: "/api/me/secrets/s1.png")])
        precondition(won.families.map(\.id) == ["secret"] && won.families[0].tally == nil, "obtenu : sa famille, sans aucun « x/y »")
        // Gagné, pas encore révélé : ni collé, ni annoncé.
        let p = passport([sticker("s1", "Trouvé", "secret"), sticker("b", "B", "avis")], [goal("b", "B", "avis")])
        let waiting = PlancheAlbum(p, stickers: [])
        precondition(waiting.families.isEmpty && waiting.newest == nil && waiting.blank)
    }

    static func partenaires() {
        let a = album([sticker("partenaire-yosh", "Yosh", "boutique"), sticker("boutique:partenaire-kawa", "Kawa", "boutique"), sticker("boutique:solo", "Solo", "boutique")])
        precondition(names(a, "partenaires") == ["Kawa", "Yosh"] && names(a, "boutique") == ["Solo"], "les deux formes de partenaire")
        precondition(a.families.allSatisfy { $0.tally == nil })
    }

    static func dernier() {
        precondition(album([sticker("a", "A", "avis", "2026-11-02"), sticker("b", "B", "avis", "2026-12-01"), sticker("c", "C", "avis")]).newest?.id == "b")
        precondition(album([sticker("a", "A", "avis", "2026-12-01"), sticker("b", "B", "avis", "2026-12-01")]).newest?.id == "a", "le même jour : le premier reçu")
        precondition(album([sticker("a", "A", "avis"), sticker("b", "B", "avis")]).newest?.id == "a", "sans date")
    }

    /// Ce que « À gagner » montre en tête : l'objectif public le plus avancé, jamais le dernier sticker collé.
    static func proche() {
        let held = [sticker("a", "A", "avis", "2026-12-01")]
        let a = album(held, [goal("lent", "Lent", "ville", 1, of: 10), goal("presque", "Presque", "quartier", 4, of: 5), goal("moitie", "Moitié", "avis", 1, of: 2)])
        precondition(a.nearest?.id == "presque" && a.nearest?.fraction == "4/5" && a.newest?.id == "a", "la plus grande part faite")
        precondition(album(held, [goal("grand", "Grand", "ville", 5, of: 10), goal("petit", "Petit", "ville", 1, of: 2)]).nearest?.id == "petit", "à part égale, le moins de pas")
        let twins = [goal("z", "Zoé", "ville", 0, of: 3), goal("b", "Éa", "ville", 0, of: 3)]
        precondition(album(held, twins).nearest?.id == "b" && album(held, twins.reversed()).nearest?.id == "b", "puis l'alphabet : toujours le même")
        precondition(album(held).nearest == nil && album(held, [goal("vide", "Vide", "ville", 0, of: 0), goal("plein", "Plein", "ville", 5, of: 5)]).nearest == nil, "ni sans nombre, ni déjà plein")
        // Un secret qui fuirait serait le plus avancé : il n'est jamais montré, ni son compte.
        let leak = album(held, [goal("s", "Fuite", "secret", 9, of: 10), goal("t", "Fuite", "avis", art: "/api/me/secrets/t.png", 9, of: 10), goal("v", "Ville", "ville", 1, of: 10)])
        precondition(leak.nearest?.id == "v", "un secret n'est jamais l'objectif en tête")
        precondition(album(held, [goal("a", "A", "avis", 4, of: 5)]).nearest == nil, "déjà collé : plus un objectif")
    }

    static func vues() {
        let a = album([sticker("a", "A", "avis"), sticker("s", "S", "boutique")], [goal("b", "B", "avis"), goal("v", "V", "ville")])
        precondition(a.shown(.all) == a.families)
        precondition(a.shown(.held).map(\.id) == ["avis", "boutique"] && a.shown(.held).allSatisfy { $0.slots.allSatisfy(\.isHeld) })
        precondition(a.shown(.toWin).map(\.id) == ["ville", "avis"] && a.shown(.toWin).allSatisfy { !$0.slots.contains(where: \.isHeld) })
        precondition(a.shown(.toWin)[1].tally == .init(held: 1, all: 2), "le compte reste celui de la famille")
    }

    static func mots() {
        func words(_ day: String?) -> String? { album([sticker("a", "A", "avis", day)]).newest?.obtained }
        precondition(words("2026-11-02") == "Obtenu le 2 novembre 2026" && words("2026-11") == "Obtenu en novembre 2026" && words(nil) == nil && words("hier") == nil)
        let g = passport([], [goal("a", "A", "avis", href: "/fr/belgique/liege/?nonvisites=1#toutes"), goal("b", "B", "avis", href: "/fr/explore/"), goal("c", "C", "avis")]).goals
        precondition(g.map(\.step) == ["Voir les cafés qui comptent", "Explorer", nil])
        precondition(g[0].spoken == "1 sur 5, encore 4" && Passport.Slot.toWin(g[0]).onBoard == "A, à gagner, 1 sur 5")
    }
}
