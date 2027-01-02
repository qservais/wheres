import Foundation

// Membres, classement, villes, textes, espace gérant et Gestion : les adresses, ce qu'une réponse du site change, et ce qui part vers lui.
// Depuis mobile/ : swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Club,Manage}.swift ios/tests/club-test.swift -o /tmp/club-test && /tmp/club-test

@main struct ClubTest {
    static func main() {
        adresses(); reponses(); membre(); couronnes(); classement(); textes(); ouverts(); semaine(); gerant(); gestion(); essais(); latest(); faitDeVille(); avisRepondu()
        print("club, textes, gérant et Gestion : ok")
    }

    static func adresses() {
        let kawa = CafeRoute(city: "liege", slug: "kawa")
        precondition(["https://www.exemple.be/fr/cafe", "http://facebook.com/cafe.7/", "+32 4 000 00 00", "cafe.exemple"].map(OwnerCafe.short) == ["exemple.be/fr/cafe", "facebook.com/cafe.7", "+32 4 000 00 00", "cafe.exemple"])
        precondition(ClubScreen("/fr/belgique/liege/") == nil, "sans la liste des cafés, aucun pays n'est connu")
        ClubScreen.countries = ["belgique", "france"]
        for (path, screen) in [
            ("/fr/membres/lea-cafe/", ClubScreen.member("lea-cafe")), ("/fr/classement/", .ranking(RankingFilter())), ("/fr/classement/?periode=mois", .ranking(RankingFilter(month: true))),
            ("/fr/methode/", .text(.method, anchor: nil)), ("/fr/methode/horaires/", .text(.hours, anchor: nil)), ("/fr/confidentialite/", .text(.privacy, anchor: nil)),
            ("/fr/belgique/liege/", .city("liege")), ("/fr/belgique/liege/quartier/carre/", .theme(city: "liege", path: "quartier/carre")), ("/fr/belgique/liege/cafes/brunch/?dabord=mapa,slow-now", .theme(city: "liege", path: "cafes/brunch", first: ["mapa", "slow-now"])),
            ("/fr/proprietaire/", .owner), ("/fr/proprietaire/01CAFE/", .managed("01CAFE")),
            ("/fr/profil/gestion/contributions/", .queue(QueueFilter())), ("/fr/profil/gestion/contributions/01X/", .proposal("01X")), ("/fr/profil/gestion/historique/", .decisions),
            ("/fr/france/lille/", .city("lille")), ("/fr/belgique/liege/selections/01X/", .theme(city: "liege", path: "selections/01X")), ("/fr/france/lille/cafes/ouverts-aujourdhui/?jour=2026-12-29", .openDay(city: "lille", day: "2026-12-29")),
            ("/fr/membres/lea-cafe/?utm_source=x", .member("lea-cafe")), ("/fr/conditions/?fbclid=x#donnees", .text(.terms, anchor: "donnees")), ("/fr/proprietaire/01CAFE/?ok=1", .managed("01CAFE")), ("/fr/belgique/liege/?utm_source=x", .city("liege")),
        ] { precondition(ClubScreen(path) == screen, "\(path) : \(String(describing: ClubScreen(path)))") }
        precondition(ClubScreen.lead(["a", "b", "c", "d"], with: ["d", "inconnu", "b"]) { $0 } == ["d", "b", "a", "c"], "les adresses de l'Accueil d'abord")
        let before = Data(#"{"theme":{"city":"liege","path":"cafes/brunch"}}"#.utf8) // une pile gardée par la version d'avant
        precondition(try! JSONDecoder().decode(ClubScreen.self, from: before) == .theme(city: "liege", path: "cafes/brunch"))
        precondition(ClubScreen.theme(city: "l", path: "p", first: ["a"]).same(as: .theme(city: "l", path: "p")))
        precondition(ClubScreen("/fr/contribuer/") == nil && ClubScreen("/fr/belgique/liege/kawa/") == nil, "le reste n'est pas à nous")
        for path in ["/fr/suisse/geneve/", "/fr/passport/document/"] { precondition(ClubScreen(path) == nil, "pays inconnu, page sans écran ou filtre que l'app n'a pas : \(path)") }
        precondition(ClubScreen.ranking(RankingFilter(month: true)).same(as: .ranking(RankingFilter(city: "liege"))) && !ClubScreen.member("a").same(as: .member("b")), "un filtre garde l'écran, un autre membre en ouvre un autre")
        for mine in [ClubScreen.member("a"), .ranking(RankingFilter()), .owner, .managed("x"), .claim(kawa), .queue(QueueFilter()), .proposal("x"), .decisions] { precondition(Screen.club(mine).isMembers, "\(mine) nomme quelqu'un ou dépend de lui : jamais gardé") }
        for open in [ClubScreen.text(.privacy, anchor: nil), .city("liege"), .openDay(city: "liege", day: nil)] { precondition(!Screen.club(open).isMembers) }
        var n = Nav(); n.push(.club(.city("liege"))); n.push(.club(.queue(QueueFilter()))); n.push(.club(.proposal("x")))
        _ = n.tap(.map); n.dropOthersPages() // l'écran affiché, lui, s'efface sur place (Desk.forget)
        precondition(n[.home] == [.club(.city("liege"))], "au changement de membre, la Gestion quitte la pile")
    }

    static func reponses() {
        precondition(Lu(status: 401) == .guest && Lu(status: 403) == .absent && Lu(status: 404) == .absent && Lu(status: 503) == .heard, "une panne n'est ni une déconnexion ni un refus")
        precondition(Sent(nil) == .unknown && Sent(SiteAnswer(status: 503, body: ["error": "indisponible"])) == .unknown, "sans réponse, on ne dit rien de fait")
        precondition(Sent(SiteAnswer(status: 201, body: [:])) == .done && Sent(SiteAnswer(status: 401, body: [:])) == .signIn)
        precondition(Sent(SiteAnswer(status: 403, body: ["error": "confirmer", "message": "Reconnecte-toi."])) == .confirm("Reconnecte-toi."))
        precondition(Sent(SiteAnswer(status: 422, body: ["error": "Date invalide."])) == .refused("Date invalide."))
        if case .refused(let t) = Sent(SiteAnswer(status: 404, body: ["error": "not_found"])) { precondition(!t.contains("_"), "jamais un code à l'écran") } else { preconditionFailure() }
        if case .refused = Sent(SiteAnswer(status: 403, body: [:])) {} else { preconditionFailure("un 403 en texte simple est un refus") }
        if case .refused = Sent(SiteAnswer(status: 302, body: [:])) {} else { preconditionFailure("une redirection n'est pas un succès") }
    }

    static func membre() {
        let body: [String: Any] = ["signedIn": false, "handle": "lea", "rank": NSNull(), "cafes": 3, "stickerCount": 1, "friend": ["state": "in", "id": "01D"], "sees": "…", "crowns": [], "visas": [["slug": "liege", "name": "Liège", "countryName": "Belgique", "cafes": 3, "complete": false, "stamp": NSNull()]], "stickers": [], "stamps": [], "reviews": []]
        let m: ClubMember? = decoded(body)
        precondition(m?.friend?.state == .in && m?.friend?.id == "01D" && m?.rank == nil && m?.visas.first?.stamp == nil)
        var guest = body; guest["friend"] = NSNull()
        precondition((decoded(guest) as ClubMember?)?.friend == nil, "invité : pas d'amitié à montrer")
        precondition((decoded(["handle": "x"]) as ClubMember?) == nil, "une réponse incomplète est une panne, pas une page vide")
    }

    static func couronnes() {
        let m: MyCrowns? = decoded(["signedIn": true, "listed": true, "hasHandle": true, "crowns": [["name": "Kawa", "address": "Rue 1", "cityName": "Liège", "url": "/fr/belgique/liege/kawa/", "art": NSNull()]]])
        precondition(m?.listed == true && m?.crowns.first?.name == "Kawa" && m?.crowns.first?.art == nil)
        let out = { (handle: Bool) in (decoded(["signedIn": true, "listed": false, "hasHandle": handle, "crowns": []]) as MyCrowns?)?.missing }
        precondition(out(false) == "Choisis un pseudo dans les réglages pour participer.", "sans pseudo, ni classement ni profil public à proposer")
        precondition(out(true) == "Pour porter une couronne, participe au classement ou rends ton profil public.")
        precondition((decoded(["signedIn": false]) as MyCrowns?) == nil, "un invité n'a pas de couronnes à lire")
    }

    static func classement() {
        precondition(Ranking.Next(handle: "max", cafes: 1, passes: true).said == "Plus qu’un\u{00A0}café pour passer devant max" && Ranking.Next(handle: "max", cafes: 2, passes: false).said == "Plus que 2\u{00A0}cafés pour rejoindre max")
        precondition(RankingFilter().api == "/api/leaderboard/" && RankingFilter(city: "liege").api == "/api/leaderboard/?ville=liege", RankingFilter(city: "liege").api)
    }

    static func textes() {
        let json = #"{"title":"T","updated":null,"blocks":[{"type":"heading","id":"a","spans":[{"text":"H"}]},{"type":"text","spans":[{"text":"a","href":"/fr/methode/"}]},{"type":"list","items":[[{"text":"un"}],[{"text":"deux"}]]},{"type":"table","caption":"C","head":[],"rows":[[[{"text":"Mardi"}],[{"text":"Fermé"}]]]},{"type":"consent"},{"type":"inconnu","x":1}]}"#
        let page = try! JSONDecoder().decode(TextPage.self, from: Data(json.utf8)), bodies = page.blocks.map(\.body)
        precondition(bodies.count == 6 && bodies.dropLast().allSatisfy { $0 != nil } && bodies[5] == nil, "les cinq blocs du site se lisent ; un inconnu se saute sans casser la page")
        guard case .heading(let h)? = bodies[0], case .text(let t)? = bodies[1], case .list(let l)? = bodies[2], case .table(let caption, _, let rows)? = bodies[3], case .consent? = bodies[4] else { preconditionFailure("\(bodies)") }
        precondition(h.first?.text == "H" && t.first?.href == "/fr/methode/" && l.count == 2 && caption == "C" && rows[0][1][0].text == "Fermé")
    }

    static func cafe(_ id: String, _ hours: String, exceptions: String = "[]") -> Cafe {
        try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"\#(id)","slug":"\#(id)","name":"\#(id)","citySlug":"liege","countrySlug":"belgique","address":"rue","lat":50.6,"lon":5.5,"status":"published","hours":\#(hours),"exceptions":\#(exceptions)}"#.utf8))
    }
    static func ouverts() {
        let monday = Heure.date("2026-06-15")! // lundi, midi
        let tout = (0..<7).map { #"{"weekday":\#($0),"opens":"08:00","closes":"18:00"}"# }.joined(separator: ",")
        let ouvert = cafe("a", "[\(tout)]"), tard = cafe("b", #"[{"weekday":0,"opens":"14:00","closes":"18:00"}]"#), ferme = cafe("c", #"[{"weekday":1,"opens":"08:00","closes":"18:00"}]"#), vide = cafe("d", "[]")
        let matin = cafe("e", #"[{"weekday":0,"opens":"07:00","closes":"11:00"}]"#)
        precondition([ouvert, tard, ferme, vide, matin].map { OpenDay.row($0, on: monday, now: monday).group } == [.now, .later, .closed, .unsure, .closed], "sans horaires : à confirmer, jamais fermé")
        precondition(OpenDay.row(ouvert, on: monday, now: Heure.date("2026-06-15")!.addingTimeInterval(5 * 3600 + 45 * 60)).text == "Ferme dans 15 min", "jamais « Ouvert Ferme »")
        precondition(OpenDay.Group.now.title(saved: true) == "Ouverts selon l’horaire" && OpenDay.Group.now.title(saved: false) == "Ouverts maintenant", "hors ligne : jamais « maintenant »")
        precondition(OpenDay.groups([ouvert, tard, ferme, vide], on: OpenDay.days(from: monday)[1], now: monday).map(\.group) == [.open, .unsure, .closed], "demain n'a pas de « maintenant »")
        precondition(TourStart.warning([ouvert, tard, vide], seen: [], now: monday) == nil, "ouvrir plus tard, ou ne pas savoir, n'alerte pas")
        precondition(TourStart.warning([ouvert, ferme], seen: [], now: monday)?.hasPrefix("Une adresse du tour est fermée") == true)
        precondition(TourStart.warning([ouvert, ferme], seen: ["c"], now: monday) == nil, "une adresse déjà visitée ne compte plus")
        precondition(TourStart.warning([ouvert, ferme, matin], seen: ["a"], now: monday)?.hasPrefix("Toutes les adresses") == true)
        // Férié sans annonce : « à confirmer », et la nuit qui le suit aussi.
        let nuit = cafe("n", #"[{"weekday":4,"opens":"18:00","closes":"02:00"}]"#, exceptions: #"[{"date":"2026-12-25","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#)
        let apres = Cafe.calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 1))!
        precondition(OpenDay.row(nuit, on: apres, now: apres).group == .unsure, "le créneau de la veille court peut-être encore")
        let ete = Heure.date("2026-06-15")!, jours = OpenDay.days(from: ete)
        precondition(jours.count == 8 && Heure.key(jours[7]) == "2026-07-21", "\(jours.map { Heure.key($0) })")
        precondition(OpenDay.row(ouvert, on: jours[7], now: ete).group == .unsure, "au-delà de trente jours, la liste du site ne dit rien du férié")
        precondition(OpenDay.row(cafe("o", "[\(tout)]", exceptions: #"[{"date":"2026-07-21","closed":false,"opens":"09:00","closes":"12:00"}]"#), on: jours[7], now: ete).group == .open, "une annonce du café l'emporte")
        precondition(["2026-04-06", "2026-05-14", "2026-05-25", "2027-03-29", "2027-01-01"].allSatisfy { Feries.name(Heure.date($0)!, country: "belgique") != nil } && Feries.name(Heure.date("2026-04-05")!, country: "belgique") == nil)
        // Le calendrier du pays de la ville : ni 21 juillet à Maastricht, ni férié inventé à New York.
        let ferie = { (day: String, country: String) in Feries.name(Heure.date(day)!, country: country) }
        precondition(ferie("2026-07-21", "belgique") == "Fête nationale" && ferie("2026-07-21", "pays-bas") == nil && ferie("2026-04-27", "belgique") == nil)
        precondition(ferie("2026-04-27", "pays-bas") == "Fête du Roi" && ferie("2025-04-26", "pays-bas") == "Fête du Roi" && ferie("2025-04-27", "pays-bas") == nil && ferie("2026-05-14", "pays-bas") == "Ascension")
        precondition(["2026-12-25", "2026-07-21", "2026-05-14"].allSatisfy { ferie($0, "pays-exemple") == nil })
        precondition(TourStart.length(847) == "850\u{00A0}m" && TourStart.length(1234) == "1,2\u{00A0}km")
    }

    static func semaine() {
        func h(_ d: Int, _ o: String, _ c: String) -> OwnerCafe.Hours { OwnerCafe.Hours(weekday: d, opens: o, closes: c) }
        let old = Week([h(0, "14:00", "18:00"), h(0, "08:00", "12:00"), h(5, "18:00", "02:00")])
        let sent = Dictionary(old.fields, uniquingKeysWith: { a, _ in a })
        precondition(sent["opens-0"] == "08:00" && sent["closes-0-2"] == "18:00" && sent["closed-1"] == "on" && sent["closes-5"] == "02:00", "\(sent)")
        precondition((0..<7).allSatisfy { sent["closed-\($0)"] != nil || sent["opens-\($0)"] != nil }, "les sept jours partent toujours")
        precondition(Week([]).fields.isEmpty && Week([]).problem != nil, "une fiche sans horaires ne part pas « fermée » toute la semaine")
        var new = old; new.days[1] = [Slot(opens: 480, closes: 480)]
        precondition(new.problem != nil && new.fields.isEmpty && new.changed(1, from: old) && !new.changed(0, from: old))
        precondition(Slot.problem([Slot(opens: 480, closes: 800), Slot(opens: 780, closes: 1000)]) != nil && Slot.problem([Slot(opens: 480, closes: 720), Slot(opens: 1080, closes: 60)]) == nil, "seul le dernier créneau passe minuit")
        precondition(Slot.problem([Slot(opens: 1080, closes: 60), Slot(opens: 1200, closes: 1300)]) != nil)
        precondition(old.moved(since: old) == nil && new.moved(since: old)?.contains("mardi (") == true && new.moved(since: old)?.contains("lundi") == false, "dit ce qui a bougé en ligne, et rien d'autre")
        new.days[1] = [Slot(), Slot(), Slot()]
        precondition(new.fields.isEmpty, "un troisième créneau n'est jamais perdu en silence")
    }

    static func gerant() {
        let c = OwnerCafe.Facts(id: "1", name: "Kawa", address: "rue 1", website: "https://k.be", phone: nil, instagram: nil, facebook: nil, url: "/")
        let old = OwnerInfos(c); var new = old
        precondition(new.fields(since: old).isEmpty, "rien n'a changé, rien ne part")
        new.website = ""; new.phone = " 04 "
        precondition(old.moved(since: old) == nil && new.moved(since: old)?.contains("site (effacé)") == true)
        precondition(new.fields(since: old).map(\.0) == ["section", "phone", "website"] && new.fields(since: old)[1].1 == "04", "vide efface, absent ne change rien")
        new.name = " "
        precondition(new.problem != nil)
        precondition(VoucherCode.clean("k7mz3qxa99") == "K7MZ-3QXA" && VoucherCode.isWhole("K7MZ-3QXA") && !VoucherCode.isWhole("K7MZ-3Q") && VoucherCode.clean("k7mz") == "K7MZ")
    }

    static func proposal(_ value: String, twins: String = "[]", manager: Bool = false) -> GestionCase {
        let json = #"{"id":"P","name":"Kawa","kindLabel":"x","status":"pending","statusLabel":"x","receivedAt":"2026-12-20T10:00:00.000Z","cafe":{"id":"1","name":"Kawa","address":"rue","postalCode":null,"status":"published","city":"Liège","url":"/","hours":[{"weekday":2,"opens":"09:00","closes":"17:00"}]},"author":{"accepted":2},"photo":null,"stale":false,"says":null,"rows":[],"text":null,"value":\#(value),"near":[],"twins":\#(twins),"history":[],"source":null,"memberReason":null,"decision":{"confirm":false,"blocked":null,"warning":null,"managerMustKnow":\#(manager),"undoNote":null,"actions":["accept","futur","refuse"]},"next":null}"#
        return try! JSONDecoder().decode(GestionCase.self, from: Data(json.utf8))
    }
    static func essais() {
        let a = Fault("Écris ta réponse.", at: "Ta réponse"), b = Fault("Écris ta réponse.", at: "Ta réponse"), same = a
        precondition(a != b && a == same, "la même erreur touchée deux fois se redit ; la même valeur, non")
        let old = SpecialDay(day: "2026-12-28"); var new = old
        precondition(new == old && new.problem != nil)
        new.day = "2027-01-01"; precondition(new != old, "la date choisie seule est une modification")
        new.closed = true; precondition(new.problem == nil && new.fields.map(\.0) == ["section", "date", "closed"])
        new.closed = false; new.note = "Nouvel an"; precondition(new.fields.map { "\($0.0)=\($0.1)" } == ["section=exception", "date=2027-01-01", "opens=08:00", "closes=18:00", "note=Nouvel an"], "\(new.fields)")
    }
    static func avisRepondu() {
        var o = try! JSONDecoder().decode(OwnerCafe.self, from: Data(#"{"cafe":{"id":"1","name":"","address":"","url":"/"},"pending":{"photos":0},"hours":[],"exceptions":[],"reviews":[{"id":"a","author":"","body":""},{"id":"b","author":"","body":""}]}"#.utf8))
        o.answered("a", "Merci"); o.answered("inconnu", "x")
        precondition(o.reviews.map(\.reply) == ["Merci", nil], "l'avis répondu quitte la liste sans attendre une relecture")
    }
    static func faitDeVille() {
        func page(_ kind: String, _ slug: String, _ ids: [String]) -> String { #"{"kind":"\#(kind)","slug":"\#(slug)","url":"/","label":"","title":"","intro":"","tourMeters":null,"sticker":null,"faq":[],"cafes":[\#(ids.map { #"{"id":"\#($0)","name":"","fact":"","note":null,"hours":null}"# }.joined(separator: ","))]}"# }
        let g = try! JSONDecoder().decode(CityGuide.self, from: Data(#"{"slug":"liege","name":"Liège","countryName":"","url":"/","cafeCount":4,"intro":[],"method":[],"faq":[],"pages":[\#(page("quartier", "a", ["1", "2"])),\#(page("cafes", "brunch", ["2", "3"]))]}"#.utf8))
        let seen: Set<String> = ["1", "2", "ailleurs"], quartier = g.pages(.quartier)[0].cafes.filter { seen.contains($0.id) }.count
        precondition(g.visited(seen) == 2 && quartier == 2, "la tête et les quartiers comptent dans le même guide, sans la liste de l'Accueil")
        precondition(g.visited([]) == 0 && g.visited(["1", "2", "3"]) == 3)
    }
    static func latest() {
        func sticker(_ id: String, _ day: String, seen: Bool = true, art: String = "/x.png") -> [String: Any] { ["id": id, "name": id, "seen": seen, "awardedOn": day, "art": art] }
        let p = Passport(["signedIn": true, "counts": [String: Any](), "cities": [[String: Any]](), "stickers": [sticker("a", "2026-10-01"), sticker("neuf", "2026-12-27", seen: false), sticker("b", "2026-12-01"), sticker("nu", "2026-12-20", art: ""), sticker("c", "2026-11-01"), sticker("d", "2026-09-01")]])!
        precondition(p.latest.map(\.id) == ["b", "c", "a"], "les plus récents, jamais un sticker qui reste à découvrir")
    }
    static func gestion() {
        let twins = #"[{"id":"T1","same":true,"open":true,"says":"a","at":"2026-12-20T10:00:00.000Z","photo":null},{"id":"T2","same":false,"open":false,"says":"b","at":"2026-12-20T10:00:00.000Z","photo":null}]"#
        let hours = proposal(#"{"kind":"hours","days":{"0":[{"opens":"08:00","closes":"12:00"}],"1":[],"2":null}}"#, twins: twins, manager: true)
        precondition(hours.decision.actions == [.accept, .refuse], "une action inconnue ne casse rien, et ne s'affiche pas")
        var fix = Correction(hours)
        precondition(fix.unknown == [2] && fix.problem?.contains("mercredi") == true, "un jour que le membre dit faux se remplit avant d'envoyer")
        fix.set(2, [Slot(opens: 600, closes: 720), Slot(opens: 780, closes: 1080)])
        precondition(fix.problem == nil && fix.fields.map { "\($0.0)=\($0.1)" } == ["jour=0", "j0=open", "j0-o1=08:00", "j0-c1=12:00", "jour=1", "j1=closed", "jour=2", "j2=open", "j2-o1=10:00", "j2-c1=12:00", "j2-o2=13:00", "j2-c2=18:00", "j2-deux=oui"], "\(fix.fields)")

        var ok = GestionVerdict(.accept, hours)
        precondition(ok.problem != nil && ok.twins.isEmpty && ok.openTwins.map(\.id) == ["T1"], "rien n'est coché d'avance, un signalement réglé ne se règle plus")
        ok.source = "appelé"; precondition(ok.problem?.contains("gérant") == true)
        ok.managerKnows = true; ok.twins = ["T1", "T2"]
        precondition(ok.problem == nil && ok.fields.map { "\($0.0)=\($0.1)" } == ["id=P", "action=accept", "source=appelé", "gerant=oui", "avec=T1"], "\(ok.fields)")
        precondition(GestionVerdict(.accept, hours).faulty?.at == GestionVerdict.askSource && GestionVerdict(.refuse, hours).faulty?.at == GestionVerdict.askReason, "ce qui manque se dit à son champ")
        var no = GestionVerdict(.refuse, hours); precondition(no.problem != nil); no.reason = "Faux"
        precondition(no.problem == nil && no.fields.contains { $0 == ("raison", "Faux") } && !no.fields.contains { $0.0 == "gerant" })
        // Reprise après une reconnexion : le texte reste ; un signalement disparu, ou une fiche changée, ne se reprend pas.
        ok.fix = fix
        precondition(ok.again(hours) == ok)
        precondition(ok.lost(to: .refuse) && !ok.lost(to: ok.act) && !GestionVerdict(.accept, hours).lost(to: .refuse), "une autre décision ne vide pas un brouillon sans demander")
        precondition(ok.again(hours).touched && !GestionVerdict(.accept, hours).touched, "repris après une reconnexion, le texte se protège encore")
        let sans = ok.again(proposal(#"{"kind":"hours","days":{"0":[]}}"#, manager: true))
        precondition(sans.source == "appelé" && sans.managerKnows && sans.twins.isEmpty && sans.fix == Correction(sans.about))
        precondition(GestionVerdict(.duplicate, hours).problem != nil && GestionVerdict(.undo, proposal(#"{"kind":"photo","use":"gallery","credit":"L"}"#, manager: true)).problem == nil)

        let close = Correction(proposal(#"{"kind":"closure","state":"temporary","from":"2026-12-20","to":"2026-12-10"}"#))
        precondition(close.problem != nil && close.fields.map(\.0) == ["etat", "du", "au"])
        precondition(Correction(proposal(#"{"kind":"attribute","attribute":"wifi","value":"no"}"#)).fields.map(\.1) == ["wifi", "no"])
        precondition(Moment.said("2026-12-20T10:05:00.000Z", now: Heure.date("2026-12-28")!) == "20 décembre, 11h05", "à l'heure de Bruxelles")
    }
}
