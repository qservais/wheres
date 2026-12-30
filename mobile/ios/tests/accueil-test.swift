import Foundation

// L'Accueil : le contrat lu, la ville gardée, la une de repli, « À deux pas » et les tris.

@main enum AccueilTest {
    static func cafe(_ id: String, _ name: String, lat: Double = 50.64, lon: Double = 5.57, likes: Int = 0, visites: Int = 0, status: String = "published", tags: String = "", closes: String = "18:00") -> Cafe {
        let days = (0..<7).map { #"{"weekday":\#($0),"opens":"08:00","closes":"\#(closes)"}"# }.joined(separator: ",")
        return try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"\#(id)","status":"\#(status)","slug":"\#(id)","name":"\#(name)","address":"Rue 1","lat":\#(lat),"lon":\#(lon),"citySlug":"liege","countrySlug":"belgique","hours":[\#(days)],"exceptions":[],"tags":[\#(tags)],"photo":{"url":"/p.webp"},"likes":\#(likes),"visites":\#(visites)}"#.utf8))
    }
    static func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    static func json(_ s: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any] }

    /// Le jour, le numéro et la une suivent la ville consultée, quelle que soit l'heure du téléphone.
    static func fuseaux() {
        NSTimeZone.default = TimeZone(identifier: "Europe/Brussels")!
        let page = { (zone: String, until: String) in
            try! JSONDecoder().decode(Accueil.Edition.self, from: Data(#"{"city":{"slug":"x","name":"X","countrySlug":"u","countryName":"U","lat":1,"lon":1,"cafeCount":3\#(zone)},"day":"2027-01-03","issue":53,"covers":[],"until":\#(until)}"#.utf8))
        }
        let ny = #","timezone":"America/New_York""#, tokyo = #","timezone":"Asia/Tokyo""#
        // Le dimanche 3 janvier commence à 15 h la veille (UTC) à Tokyo, à 23 h à Bruxelles, à 5 h à New York, et dure 24 h.
        for (zone, start) in [(tokyo, "2027-01-02T15:00:00Z"), (ny, "2027-01-03T05:00:00Z"), ("", "2027-01-02T23:00:00Z"), (#","timezone":null"#, "2027-01-02T23:00:00Z"), (#","timezone":7"#, "2027-01-02T23:00:00Z"), (#","timezone":"Mars/Olympus""#, "2027-01-02T23:00:00Z")] {
            let e = page(zone, "null"), s = at(start), cal = Cafe.calendar(in: e.city.timezone)
            precondition(e.isOld(at: s - 1) && !e.isOld(at: s) && !e.isOld(at: s + 86399) && e.isOld(at: s + 86400), "minuit de la ville : \(zone)")
            precondition(Parution.number(s, in: cal) == Parution.number(s - 1, in: cal) + 1 && Parution.issue(s + 86399, in: cal) == 53 && Parution.issue(s + 86400, in: cal) == 1, "jour et numéro : \(zone)")
            precondition((try! JSONDecoder().decode(Accueil.Edition.self, from: JSONEncoder().encode(e))) == e)
            var m = Accueil.Mine(json(#"{"city":"x","day":"2027-01-03","front":"dhab","suggestion":{"usual":{"cafe":"a","reason":"r"}}}"#))!; m.timezone = e.city.timezone
            let front = { (d: Date) in Accueil.front(escale: false, near: false, mine: m, now: d) { _ in true } }
            precondition(m.isOld(at: s - 1) && !m.isOld(at: s) && m.isOld(at: s + 86400) && front(s - 1) == .magazine && front(s) == .dhab && front(s + 86400) == .magazine, "membre : \(zone)")
            // La une de repli tourne au même minuit.
            let all = (0..<9).map { n in var c = cafe("c\(n)", "Café \(n)"); c.timezone = e.city.timezone; return c }, une = { (d: Date) in Accueil.fallback(all, now: d) }
            precondition(une(s).covers == une(s + 86399).covers && une(s - 1).covers != une(s).covers && une(s + 86399).issue == 53 && une(s + 86400).issue == 1, "repli : \(zone)")
        }
        // La fin d'une sélection est un instant : la même partout, en plein jour de la ville.
        let fin = at("2027-01-03T13:00:00Z")
        for zone in [ny, tokyo, ""] { let e = page(zone, #""2027-01-03T13:00:00.000Z""#); precondition(!e.isOld(at: fin - 1) && e.isOld(at: fin)) }
        // « À deux pas » : ouvert à l'heure du café. 14 h UTC : 9 h à New York, 23 h à Tokyo.
        let near = [Accueil.Near(cafe: "a", bon: false, ends: nil)], now = at("2026-12-29T14:00:00Z")
        let hit = { (zone: String) in var c = cafe("a", "A"); c.timezone = zone; return Accueil.nearest(near, in: [c], lat: 50.64, lon: 5.57, readAt: now, now: now)?.cafe.id }
        precondition(hit("America/New_York") == "a" && hit("Asia/Tokyo") == nil)
    }

    static func main() {
        // La ville
        let villes = ["liege", "namur"].map { Ville(slug: $0, name: $0, countrySlug: "belgique", countryName: "Belgique", lat: 50, lon: 5, cafeCount: 3) }
        precondition(Ville.pick("namur", known: villes) == ("namur", false) && Ville.pick(nil, known: villes) == ("liege", false))
        precondition(Ville.pick("gand", known: villes) == ("liege", true), "une ville disparue se dit")
        precondition(Ville.pick("gand", known: []) == ("gand", false), "sans la liste, on ne juge pas")

        // L'édition publique, et ce qui la périme
        let ville = #"{"slug":"namur","name":"Namur","countrySlug":"belgique","countryName":"Belgique","lat":50.4,"lon":4.8,"timezone":"Europe/Brussels","cafeCount":4,"url":"/fr/belgique/namur/","stamp":null,"map":null}"#
        let sel = #"{"id":"s1","theme":"brunch","title":"T","intro":"I","featured":true,"cafes":["a","b"],"count":3,"url":null,"until":"2026-12-30T12:00:00.000Z"}"#
        let edition = try! JSONDecoder().decode(Accueil.Edition.self, from: Data(#"{"v":1,"city":\#(ville),"day":"2026-12-30","issue":53,"covers":[{"cafe":"a","angle":"Une terrasse"}],"selection":\#(sel),"quartier":null,"until":"2026-12-30T12:00:00.000Z"}"#.utf8))
        precondition(!edition.isOld(at: at("2026-12-30T11:59:00Z")) && edition.isOld(at: at("2026-12-30T12:00:00Z")), "la borne est exclue")
        precondition(edition.isOld(at: at("2026-12-30T23:30:00Z")), "après minuit à Bruxelles, un autre jour")
        precondition(edition.selection!.holds(at: at("2026-12-30T11:59:00Z")) && !edition.selection!.holds(at: at("2026-12-30T12:00:00Z")))
        // Sans sélection écrite à la main, le site en compose une : ni identifiant, ni chapeau, ni liste. La page entière se lisait mal.
        let auto = #"{"id":null,"theme":"specialite","title":"T","intro":null,"featured":false,"cafes":["a","b"],"count":13,"url":"/fr/x/","list":null,"pose":"16-approved","until":null}"#
        let composed = try! JSONDecoder().decode(Accueil.Edition.self, from: Data(#"{"v":1,"city":\#(ville),"day":"2026-12-30","issue":53,"covers":[],"selection":\#(auto),"quartier":null,"until":null}"#.utf8))
        precondition(composed.selection?.id == nil && composed.selection?.count == 13)
        let kept = try! JSONDecoder().decode(Accueil.Edition.self, from: JSONEncoder().encode(edition))
        precondition(kept == edition, "la copie du téléphone rend la même édition")

        // Le membre
        let mine = { (more: String) in Accueil.Mine(json(#"{"signedIn":true,"v":1,"city":"liege","day":"2026-12-30","progress":{"visited":11,"total":38},"nearby":[],"selection":null,"quartier":null,"until":null,\#(more)}"#)) }
        let usual = #""usual":{"cafe":"a","reason":"r","line":"Ton café du mercredi matin.","drink":null,"closed":false}"#
        let dhab = mine(#""front":"dhab","firstName":"Lou","suggestion":{\#(usual),"different":null,"surprise":{"cafe":"b","reason":"r"}},"reminder":{"kind":"objectif","id":"quartier:liege:centre","name":"Centre","left":1,"current":4,"target":5,"sticker":null,"cafe":"c"}"#)!
        precondition(dhab.front == .dhab && dhab.suggestion?.different == nil && dhab.suggestion?.surprise?.cafe == "b" && dhab.progress?.visited == 11)
        precondition(dhab.reminder == .goal(id: "quartier:liege:centre", name: "Centre", left: 1, sticker: nil, cafe: "c"))
        precondition(mine(#""front":"dhab","suggestion":null"#)!.front == .magazine && mine(#""front":"carnet","stamp":null"#)!.front == .magazine, "une une vide cède au magazine")
        precondition(mine(#""front":"fete","reminder":{"kind":"inconnu"}"#)!.reminder == nil && mine(#""front":"fete""#)!.front == .magazine, "l'inconnu ne casse rien")
        precondition(mine(#""front":"magazine","reminder":{"kind":"bon","id":"b","title":"Un café offert","cafeName":"Grain","endsAt":"2027-01-02T23:00:00.000Z"}"#)!.reminder == .bon(id: "b", title: "Un café offert", cafe: "Grain", last: at("2027-01-02T22:59:59Z")))
        let bon = mine(#""front":"magazine","reminder":{"kind":"bon","id":"b","title":"t","cafeName":"Grain","endsAt":"2027-01-02T23:00:00.000Z"}"#)!
        precondition(bon.valid(at: at("2027-01-02T22:59:59Z")).reminder != nil && bon.valid(at: at("2027-01-02T23:00:00Z")).reminder == nil, "un bon fini ne se rappelle plus")
        if case .bon(_, _, _, let last)? = mine(#""front":"magazine","reminder":{"kind":"bon","id":"b","title":"t","cafeName":"Grain","endsAt":"2027-01-02T23:00:00.000Z","lastDay":"2027-01-02"}"#)!.reminder { precondition(Parution.key(last) == "2027-01-02") } else { preconditionFailure("bon attendu") }
        precondition(mine(#""front":"magazine","reminder":{"kind":"premier","woffees":80}"#)!.reminder == .first(woffees: 80))

        // La une de repli : stable dans la journée, une autre le lendemain, un café du guide
        let all = (0..<9).map { cafe("c\($0)", "Café \($0)") }, day = at("2026-12-30T08:00:00Z")
        let front = Accueil.magazine(all, now: day).map(\.id)
        precondition(Set(front).count == 9 && front == Accueil.magazine(all.reversed(), now: at("2026-12-30T20:00:00Z")).map(\.id))
        precondition(front[0] != Accueil.magazine(all, now: at("2026-12-31T08:00:00Z"))[0].id)
        precondition(Accueil.mix("a") == 0xe40c_292c && Accueil.fallback([], now: day).covers.isEmpty && Parution.issue(day) == 53 && Parution.issue(at("2027-01-04T08:00:00Z")) == 1)
        precondition(Accueil.angle(cafe("a", "A", tags: #""brunch","matcha""#)) == "On y sert du matcha" && Accueil.angle(all[0]) == "Dans le guide")

        // À deux pas : 300 m, ouvert pour sûr, bon d'abord, position de moins de cinq minutes
        let noon = at("2026-12-29T11:00:00Z"), step = 1 / 111_195.0 // un mètre de latitude
        let spots = [cafe("loin", "Loin", lat: 50.64 + 301 * step), cafe("bord", "Bord", lat: 50.64 + 299 * step), cafe("pres", "Près", lat: 50.64 + 50 * step), cafe("ferme", "Fermé", closes: "09:00"), cafe("bientot", "Bientôt", closes: "12:20")]
        let near = { (ids: [String], bon: Set<String>, ends: Date?) in ids.map { Accueil.Near(cafe: $0, bon: bon.contains($0), ends: bon.contains($0) ? ends.map(Accueil.Moment.init) : nil) } }
        let ask = { (n: [Accueil.Near], age: Double) in Accueil.nearest(n, in: spots, lat: 50.64, lon: 5.57, readAt: noon.addingTimeInterval(-age), now: noon)?.cafe.id }
        precondition(ask(near(["loin"], [], nil), 0) == nil && ask(near(["bord"], [], nil), 0) == "bord")
        precondition(ask(near(["bord", "pres"], [], nil), 0) == "pres" && ask(near(["bord", "pres"], ["bord"], nil), 0) == "bord", "un bon passe devant")
        precondition(ask(near(["bord", "pres"], ["bord"], noon), 0) == "pres", "un bon fini ne compte plus")
        let both = Accueil.Near(cafe: "pres", bon: true, ends: .init(noon), saved: true)
        precondition(both.at(noon - 1) == both && both.at(noon) == Accueil.Near(cafe: "pres", bon: false, ends: nil, saved: true), "le bon fini, l'adresse à visiter reste")
        precondition(ask([both], 0) == "pres" && mine(#""front":"magazine","hidden":true"#)!.hidden == true && mine(#""front":"magazine""#)!.hidden == nil)
        precondition(ask(near(["ferme", "bientot", "ailleurs"], [], nil), 0) == nil && ask(near(["pres"], [], nil), 301) == nil && ask(near(["pres"], [], nil), 300) == "pres")
        var kept2 = spots; for i in kept2.indices { kept2[i].stale = true }
        precondition(Accueil.nearest(near(["pres"], [], nil), in: kept2, lat: 50.64, lon: 5.57, readAt: noon, now: noon) == nil, "un horaire enregistré n'affirme rien")

        // Les tris
        let list = [cafe("z", "Zinc", likes: 2, visites: 1), cafe("e", "Équilibre", likes: 2, visites: 5), cafe("a", "Arabica", likes: 0, visites: 5)]
        let order = { (t: Tri) in t.sorted(list, mine: ["a": 1, "z": 4]) { $0.id == "e" ? 10 : $0.id == "z" ? 20 : nil }.map(\.id).joined() }
        precondition(order(.name) == "aez" && order(.likes) == "eza" && order(.visites) == "aez" && order(.mine) == "zae" && order(.near) == "eza")

        // Au hasard : d'abord ce que le membre n'a pas vu
        var some = list; some[0].unvisited = false; some[1].unvisited = true; some[2].unvisited = false
        // La une : escale, tout près, carnet, comme d'hab, magazine. Hier et un café disparu cèdent au magazine.
        let today = at("2026-12-30T10:00:00Z"), later = at("2026-12-31T10:00:00Z")
        let habit = mine(#""front":"dhab","suggestion":{"usual":{"cafe":"a","reason":"r"}}"#)!
        precondition(habit.front == .dhab)
        let une = { (escale: Bool, near: Bool, m: Accueil.Mine?, now: Date, known: Bool) in Accueil.front(escale: escale, near: near, mine: m, now: now) { _ in known } }
        precondition(une(true, true, habit, today, true) == .escale && une(false, true, habit, today, true) == nil && une(false, false, habit, today, true) == .dhab)
        precondition(une(false, false, habit, today, false) == .magazine && une(false, false, habit, later, true) == .magazine && une(false, false, nil, today, true) == .magazine)
        // Un ordre qui dépend du membre ou de la position ne se garde pas.
        var kept3 = ExploreFilter(); kept3.tri = .mine; precondition(kept3.saved.tri == nil); kept3.tri = .likes; precondition(kept3.saved.tri == .likes)
        precondition(Accueil.random(some) { $0.count == 1 ? $0[0] : nil }?.id == "e")
        some[1].unvisited = false
        precondition(Accueil.random(some) { $0.count == 3 ? $0[0] : nil } != nil && Accueil.random([]) == nil)
        fuseaux()
        print("ok")
    }
}
