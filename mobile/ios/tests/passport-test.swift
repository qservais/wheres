import Foundation

// Le Passeport natif, sans simulateur (README.md). Membres, cafés et passages inventés.
@main struct PassportTest {
    static func sticker(_ id: String, seen: Bool = true) -> [String: Any] { ["id": id, "name": String(id.split(separator: ":").last!).capitalized, "description": "Test.", "family": id.hasPrefix("quartier:") ? "quartier" : "ville", "art": "/brand/stickers/png/02-bronze-5.png", "seen": seen, "awardedOn": "2026-11-02"] }
    static func goal(_ id: String, _ now: Int, _ target: Int) -> [String: Any] { ["id": id, "name": String(id.split(separator: ":").last!), "family": id.hasPrefix("quartier:") ? "quartier" : "ville", "current": now, "target": target, "href": "/fr/belgique/liege/"] }
    static let cafe: [String: Any] = ["id": "01A", "slug": "cafe-test", "name": "Café Test (Centre)", "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique"]
    static func body(pending: Bool = false, stickers: [[String: Any]] = []) -> [String: Any] {
        ["signedIn": true, "woffees": 370, "counts": ["cafes": 12, "cities": 1, "stickers": 10], "pending": pending, "activeCity": "liege",
         "cities": [["slug": "liege", "name": "Liège", "countrySlug": "belgique", "cafes": 12, "discovered": true, "complete": false, "progress": ["current": 12, "target": 37, "hint": "Encore 25 cafés à découvrir."], "stamp": "/brand/city-stamps/png/liege.png"], ["name": "sans slug"]] as [Any],
         "recent": [["id": "01V", "day": "2026-12-26", "status": "confirmed", "cafe": cafe], ["id": "abîmé"]],
         "stickers": stickers, "goals": [goal("quartier:liege:outremeuse", 2, 5), goal("or:liege", 12, 19), goal("quartier:namur:centre", 1, 3)],
         "next": ["id": "or:liege", "text": "Plus que 7 cafés"], "streak": ["weeks": 3, "best": 5, "joker": false, "thisWeek": true]]
    }
    static func ok(_ b: [String: Any]) -> SiteAnswer { SiteAnswer(status: 200, body: b) }

    static func main() {
        lecture(); prochain(); etats(); demande(); revelation(); encre(); pages(); journal(); adresses(); dates(); bilans()
        print("passeport natif : ok")
    }

    static func lecture() {
        let p = Passport(body(stickers: [sticker("quartier:liege:guillemins"), ["id": "sans nom"], sticker("bronze:liege")]))!
        precondition(p.woffees == 370 && p.stickerCount == 10 && p.cities.count == 1 && p.active?.progress?.target == 37 && p.recent.count == 1 && p.stickers.count == 2, "les chiffres du serveur ; un élément abîmé s'ignore seul")
        precondition(p.next?.goal.current == 12 && p.next?.text == "Plus que 7 cafés" && p.recent[0].place.shortName == "Café Test" && p.recent[0].place.path == "/fr/belgique/liege/cafe-test/")
        precondition(p.districts(of: "liege").map(\.id) == ["quartier:liege:guillemins", "quartier:liege:outremeuse"], "les quartiers de cette ville seulement, à leur place")
        precondition(p.goalGroups.map(\.id) == ["ville", "quartier"], "les thèmes dans l'ordre de la planche")
        precondition(Passport(["signedIn": false]) == nil && Passport(["error": "indisponible"]) == nil)
    }

    /// Le prochain sticker : la même phrase à l'Accueil et au Passeport.
    static func prochain() {
        func said(_ id: String, _ name: String, _ now: Int, _ target: Int, _ text: String) -> String { Passport.Goal(id: id, name: name, text: "", family: "ville", art: nil, current: now, target: target, href: nil).phrase(text) }
        let site = "Encore 7 pour Liège · Carnet complet."
        precondition(said("carnet-complet:liege", "Liège · Carnet complet", 1, 8, site) == "Encore 7\u{00A0}quartiers à finir pour le sticker Carnet\u{00A0}complet.", "des quartiers, pas des cafés ; la ville est déjà au-dessus")
        precondition(said("carnet-complet:liege", "Carnet complet", 7, 8, "Plus qu’un pas pour Liège · Carnet complet.") == "Plus qu’un quartier à finir pour le sticker Carnet\u{00A0}complet.")
        precondition(said("legend:liege", "Local Legend", 12, 19, "Encore 7 pour Liège · Local Legend.") == "Encore 7 pour Local Legend, à\u{00A0}Liège.", "le point médian ne reste pas seul")
        let or = "Plus que 7 cafés à Liège pour décrocher le sticker Or\u{00A0}!"
        precondition(said("or:liege", "Or", 12, 19, or) == or && said("x", "X", 1, 2, "Encore 1 pour · .") == "Encore 1 pour · .", "une phrase déjà claire ne change pas")
    }

    static func etats() {
        var s = Heard<Passport>()
        s.hear(SiteAnswer(status: 503, body: ["error": "indisponible"]), Passport.init); precondition(s.shown == .failed, "une panne n'est pas un invité")
        s.retrying(); precondition(s.shown == .waiting)
        s.hear(ok(body()), Passport.init); precondition(s.value != nil && !s.late)
        for a in [nil, SiteAnswer(status: 503), SiteAnswer(status: 500, body: ["signedIn": false]), ok([:])] { s.hear(a, Passport.init); precondition(s.value != nil && s.late, "panne, silence ou réponse illisible : on garde ce qu'on montrait, et on le dit") }
        s.retrying(); precondition(s.value != nil)
        s.hear(ok(["signedIn": false]), Passport.init); precondition(s.shown == .guest && !s.late, "seul un 200 le dit")
        s.hear(nil, Passport.init); precondition(s.shown == .guest, "un silence ne change pas un invité en panne")
        // La date de lecture : celle de la dernière réussite, jamais celle d'une panne.
        let lu = ISO8601DateFormatter().date(from: "2026-12-28T10:00:00Z")!
        var d = Heard<Passport>()
        d.hear(nil, at: lu, Passport.init); precondition(d.readAt == nil)
        d.hear(ok(body()), at: lu, Passport.init); d.hear(nil, at: lu.addingTimeInterval(3600), Passport.init)
        precondition(d.late && d.readAt == lu, "une panne ne rajeunit pas ce qu'on montre")
        d.hear(ok(body()), at: lu.addingTimeInterval(7200), Passport.init); precondition(!d.late && d.readAt == lu.addingTimeInterval(7200))
        d.hear(ok(["signedIn": false]), at: lu, Passport.init); precondition(d.readAt == nil)
        precondition(Jour.read(lu, now: lu.addingTimeInterval(60)) == "aujourd’hui à\u{00A0}\(Heure.label(660))" && Jour.read(lu, now: lu.addingTimeInterval(13 * 3600)) == "hier à\u{00A0}\(Heure.label(660))", "le jour change à minuit, à Bruxelles")
        precondition(Jour.read(lu, now: lu.addingTimeInterval(3 * 86400)) == "le 28 décembre à\u{00A0}\(Heure.label(660))" && Jour.read(lu, now: lu.addingTimeInterval(9 * 86400)).hasPrefix("le 28 décembre 2026"))
    }

    static func demande() {
        let t = Date(timeIntervalSince1970: 0)
        var c = Claim()
        precondition(!c.start(pending: false, now: t), "rien en attente : rien ne part")
        precondition(c.start(pending: true, now: t) && !c.start(pending: true, now: t), "une demande à la fois")
        precondition(c.hear(ok(["signedIn": true, "stickers": [sticker("bronze:liege")]]), now: t) == .reveal(Passport.stickers(["stickers": [sticker("bronze:liege")]])))
        precondition(c.start(pending: true, now: t) && c.hear(nil, now: t) == .compare, "réponse perdue : le Passeport relu tranche")
        precondition(c.start(pending: true, now: t) && c.hear(SiteAnswer(status: 503), now: t) == .nothing)
        precondition(!c.start(pending: true, now: t), "jamais sans fin")
        c.opened()
        precondition(c.start(pending: true, now: t) && c.hear(SiteAnswer(status: 429, retryAfter: 60), now: t) == .wait(60))
        c.opened()
        precondition(!c.start(pending: true, now: t.addingTimeInterval(59)) && c.start(pending: true, now: t.addingTimeInterval(60)), "Retry-After tient, même si l'écran se rouvre")
        precondition(c.hear(SiteAnswer(status: 429), now: t) == .wait(60), "sans délai lisible : une minute")
    }

    static func revelation() {
        let a = Passport.stickers(["stickers": [sticker("a")]])[0], neuf = Passport.stickers(["stickers": [sticker("b", seen: false)]])[0]
        var r = Reveal()
        r.add([a, a]); r.settle(with: [a, neuf])
        precondition(r.queue.map(\.id) == ["a", "b"] && r.shown([a, neuf]).isEmpty, "d'abord collé, ensuite dans la collection")
        _ = r.take(); precondition(!r.owed && r.shown([a, neuf]) == [a])
        _ = r.take(); precondition(r.owed && r.shown([a, neuf]) == [a, neuf], "le site doit l'apprendre")
        r.add([a]); r.settle(with: [a, neuf]); precondition(r.queue.isEmpty && r.owed, "jamais deux fois, même si le site ne l'a pas encore appris")
        let vu = Passport.stickers(["stickers": [sticker("b")]])[0]
        r.settle(with: [a, vu]); precondition(!r.owed)
        var web = Reveal(); web.add([neuf]); web.settle(with: [vu]); precondition(web.queue.isEmpty, "vu sur le site entre-temps")
        var ticket = Reveal(); ticket.add([a]); ticket.skip(["a"]); ticket.add([a]); precondition(ticket.queue.isEmpty, "montré par le ticket du site")
        var stamp = Reveal(); stamp.expect(["a", "z"]); precondition(stamp.shown([a]).isEmpty)
        stamp.settle(with: [a, vu]); precondition(stamp.queue.map(\.id) == ["a"], "gagné par un tampon : collé à la prochaine lecture du Passeport")
        var sheet = Reveal(); sheet.expect(["b"]); sheet.settle(with: [a, neuf]); sheet.add([a])
        sheet.take("z"); sheet.take("a"); precondition(sheet.queue.map(\.id) == ["b"] && !sheet.owed, "collé par son nom, sans toucher aux autres")
        sheet.take("b"); sheet.settle(with: [a, neuf]); precondition(sheet.queue.isEmpty && sheet.owed && sheet.shown([neuf]) == [neuf], "collé sur la feuille du tampon : le Passeport ne le rejoue pas, le site l'apprendra")
        _ = stamp.take(); stamp.settle(with: [a, vu]); precondition(stamp.take() == nil && stamp.shown([a, vu]).count == 2)
    }

    /// L'encre d'un passage est toujours la même, et reste dans son cachet ; une visite notée en prend moins.
    static func encre() {
        let a = Encre("01V"), b = Encre("01W"), pale = Encre("01V", pale: true)
        precondition(a == Encre("01V") && a != b && a != pale)
        precondition(a.dots.allSatisfy { 0...1 ~= $0.x && 0...1 ~= $0.y && $0.r > 0 && $0.r < 0.01 } && a.worn.allSatisfy { 0...1 ~= $0.lost && $0.r <= 0.2 }, "la date reste lisible")
        precondition(pale.light < a.light && pale.dots.count > a.dots.count && pale.worn.count > a.worn.count)
    }
    /// Les pages : la place du prochain sur la première, six passages sur les autres, du plus ancien au plus récent.
    static func pages() {
        let v = { (i: Int, day: String?) in var j: [String: Any] = ["id": "\(i)", "status": "confirmed", "cafe": cafe]; j["day"] = day; return Passport.Visit(j)! }
        let all = (0..<13).map { v($0, "2026-12-\(28 - $0)") }, p = Folio.pages(all)
        precondition(p.map(\.count) == [5, 6, 2] && p[0].map(\.id) == ["4", "3", "2", "1", "0"] && p[1].first?.id == "10" && p[2].map(\.id) == ["12", "11"])
        precondition(Folio.pages([]).map(\.count) == [0] && Folio.pages(Array(all.prefix(5))).count == 1, "une page vierge, jamais zéro page")
        precondition(Folio.span([v(1, "2026-10-02"), v(2, "2026-12")]) == "octobre à décembre 2026" && Folio.span([v(1, "2025-12-30"), v(2, "2026-01-02"), v(3, nil)]) == "décembre 2025 à janvier 2026")
        precondition(Folio.span([v(1, "2026-12-01")]) == "décembre 2026" && Folio.span([v(1, nil)]) == nil)
    }

    static func journal() {
        let visit = { (id: String, day: String?) -> [String: Any] in var v: [String: Any] = ["id": id, "status": "declared", "cafe": cafe, "note": "", "photo": "https://ailleurs.test/x"]; v["day"] = day; return v }
        var log = Log(["signedIn": true, "total": 4, "next": "suite+1", "passages": [visit("1", "2026-12-26"), visit("2", "2026-12")], "filters": ["cities": [["id": "01L", "name": "Liège"]], "years": [2026]],
                       "cafes": [cafe.merging(["passages": 2, "lastDay": "2026-12-26"]) { $1 }, cafe.merging(["id": "01B", "name": "Bistrot Test", "passages": 5]) { $1 }]])!
        precondition(log.visits[0].note == nil && log.visits[0].photo == nil, "une photo ne vient que de sa route")
        log.append(Log(["signedIn": true, "total": 4, "passages": [visit("2", "2026-12"), visit("3", nil), visit("4", nil)]])!, after: "suite+1")
        precondition(log.visits.map(\.id) == ["1", "2", "3", "4"] && log.next == nil && log.months.map(\.title) == ["décembre 2026", "Souvenirs sans date"])
        let had = log; log.append(had, after: "suite+1"); precondition(log == had, "une tranche en retard s'ignore")
        precondition(log.choices!.years == ["2026"] && log.choices!.album(often: false).map(\.id) == ["01A", "01B"] && log.choices!.album(often: true).map(\.id) == ["01B", "01A"])
        precondition(Log(["signedIn": false]) == nil && Log(["error": "x"]) == nil)
        let f = JournalFilter(city: "01L", year: "2026")
        precondition(f.api(after: "a+b/c=") == "/api/me/journal/?ville=01L&annee=2026&apres=a%2Bb/c%3D" || f.api(after: "a+b/c=") == "/api/me/journal/?ville=01L&annee=2026&apres=a%2Bb/c=", f.api(after: "a+b/c="))
        precondition(JournalFilter().api() == "/api/me/journal/")
    }

    static func adresses() {
        precondition(PassportScreen("/fr/passport/journal/?vue=cafes&tri=visites") == .journal(JournalFilter(cafes: true, often: true)))
        precondition(PassportScreen("/fr/passport/journal/?ville=liege&statut=declared#v-01V") == .journal(JournalFilter(city: "liege", status: "declared")))
        precondition(PassportScreen("/fr/passport/planche/?filtre=a-gagner") == .board(.toWin) && PassportScreen("/fr/passport/planche") == .board(.all))
        precondition(PassportScreen("/fr/passport/mois/?m=2026-11") == .month("2026-11") && PassportScreen("/fr/passport/annee/") == .year)
        precondition(PassportScreen("/fr/passport/document/#identite") == .document && PassportScreen("/fr/passport/remplir/?ville=namur") == .fill("namur") && PassportScreen("/fr/passport/remplir/?souvenirs=2&woffees=10#haut") == .fill(nil) && PassportScreen("/fr/passport/document/?x=1") == .document && PassportScreen.fill("namur").bare == .fill(nil) && PassportScreen.city("namur").bare == .city(nil))
        precondition(PassportScreen("/fr/passport/#historique") == .journal(JournalFilter()))
        for path in ["/fr/passport/journal/?passage=01V#edition", "/fr/passport/journal/?erreur=date&apres=x"] { precondition(PassportScreen(path) == .journal(JournalFilter()), "le reste de l'adresse s'ignore") }
        precondition(PassportScreen("/fr/passport/planche/#autre") == .board(.all))
        for web in ["/fr/passport/", "/fr/passport/portefeuille/", "/fr/boutique/"] {
            precondition(PassportScreen(web) == nil, "\(web) : page du site ou racine")
        }
        precondition(PassportScreen.journal(JournalFilter(cafe: "01A")).bare == .journal(JournalFilter()), "rien de ce que le membre cherchait ne s'écrit")
    }

    static func dates() {
        // Les gains nommés dans la réponse du tampon : présents, absents, incomplets, sans dessin.
        let one: [String: Any] = ["id": "un", "name": "Un", "description": "Test.", "family": "ville", "art": NSNull(), "seen": true]
        let got = Passport.gains(["newBadges": ["un"], "stickers": [one]])
        precondition(got?.count == 1 && got?[0].art == nil && got?[0].seen == true && got?[0].name == "Un")
        precondition(Passport.gains(["newBadges": ["un"]]) == nil && Passport.gains(["newBadges": ["un", "deux"], "stickers": [one]]) == nil, "pas tous là : le Passeport se relit")
        precondition(Passport.gains(["newBadges": [String](), "stickers": [Any]()]) == [])
        precondition(Passport.said(got!) == "Sticker gagné\u{00A0}: Un" && Passport.said(got! + got!) == "Stickers gagnés\u{00A0}: Un, Un")
        // Deux touchers rapides sur la flèche : la page finit de tourner, puis rejoint celle de la légende.
        var turn = Folio.Turn(0)
        precondition(turn.go(to: 1, of: 4) == 1 && turn.go(to: 2, of: 4) == nil && turn.shown == 1)
        turn.land(on: 1); precondition(turn.go(to: 2, of: 4) == 2)
        turn.land(on: 2); precondition(turn.go(to: 2, of: 4) == nil && !turn.busy && turn.go(to: 9, of: 4) == 3)
        turn.land(on: 3); turn.grab(); precondition(turn.go(to: 0, of: 4) == nil, "le doigt tient la page"); turn.land(on: 3); precondition(turn.go(to: 0, of: 4) == 0)
        // Au bout du livre, le doigt ne prend rien : tirer vers une page absente ferait planter l'app.
        precondition(Folio.Turn(0).under(finger: -300, of: 4) == nil && Folio.Turn(0).under(finger: 300, of: 4) == 1 && Folio.Turn(0).under(finger: 300, of: 1) == nil)
        precondition(Folio.Turn(3).under(finger: 300, of: 4) == nil && Folio.Turn(3).under(finger: -300, of: 4) == 2)
        var held = Folio.Turn(1); held.grab(); precondition(held.under(finger: 300, of: 4) == nil, "une page à la fois")
        precondition(Folio.step(2, -1, of: 2) == 0, "trois pages, la dernière disparaît : un seul toucher suffit")
        precondition(Folio.step(0, 1, of: 3) == 1 && Folio.step(2, 1, of: 3) == 2 && Folio.step(0, -1, of: 3) == 0 && Folio.step(5, 1, of: 1) == 0)
        var shock = Premier(); precondition(shock.come() && !shock.come(), "un seul choc")
        precondition(Jour.full("2026-05-01") == "1er mai 2026" && Jour.full("2026-12") == "décembre 2026" && Jour.full(nil) == "Sans date" && Jour.full("2026-13-01") == "Sans date" && Jour.full("2026-02-") == "février 2026")
        precondition(Jour.cachet("2026-12-26") == ("26", "déc.", "2026") && Jour.cachet("2026-08").day == nil)
        // Valeurs de getStamp (src/lib/visit-stamps.ts).
        for (id, frame, ink, tilt) in [("01VISITE", Cachet.Frame.octagon, Cachet.Ink.tomate, -1.0), ("01DEMO07", .lozenge, .cobalt, -4), ("é☕", .box, .espresso, 3)] {
            let c = Cachet(id); precondition(c.frame == frame && c.ink == ink && c.tilt == tilt, "le cachet du site : \(id)")
        }
    }

    static func bilans() {
        let m = MonthRecap(["signedIn": true, "off": false, "month": "2026-12", "label": "décembre 2026", "current": true, "previous": "2026-11", "passages": 13, "figures": [["value": 13, "unit": "passages"]], "lines": [["id": "boisson", "title": "Ta boisson du mois", "name": "Flat white"]], "shareText": "Mon mois"])!
        precondition(m.figures == [MonthRecap.Figure(value: "13", unit: "passages")] && m.lines.count == 1 && m.next == nil)
        precondition(MonthRecap(["signedIn": true, "off": true])!.off && MonthRecap(["signedIn": true]) == nil && MonthRecap(["signedIn": false]) == nil)
        let y = YearRecap(["signedIn": true, "year": 2026, "passages": 36, "quartiers": ["Centre"], "stickers": [sticker("a")], "screens": [["id": "cafes", "title": "Tes cafés", "value": 12, "unit": "cafés différents"], ["id": "boisson", "value": NSNull(), "name": "Flat white", "unit": "notée 6 fois"]]])!
        precondition(y.pages.map(\.value) == ["12", nil] && y.pages[1].name == "Flat white" && y.stickers.count == 1)
    }
}
