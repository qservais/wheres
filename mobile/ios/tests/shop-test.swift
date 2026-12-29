import Foundation

// La Boutique : ce que dit le site, chaque refus de ses trois écritures (src/pages/api/shop/), et une réponse perdue qui ne débite jamais deux fois.
@main struct ShopTest {
    static let now = Heure.date("2026-12-28")!
    static func read<T: Decodable>(_ json: String) -> T { try! JSONDecoder().decode(T.self, from: Data(json.utf8)) }
    static func answer(_ status: Int, _ body: [String: Any] = [:]) -> (status: Int, body: [String: Any])? { (status, body) }

    static let cafe = #""cafe":{"id":"C","slug":"essai","name":"Café Exemple","address":"Rue de l’Exemple 1","citySlug":"liege"}"#
    static func offer(_ state: String, _ more: String = #""lastDay":null,"validityDays":30,"cooldownDays":30,"once":false,"againOn":null,"missing":0,"bons":[],"sticker":null"#) -> String {
        #"{"id":"O-\#(state)","title":"Un filtre offert","description":null,"price":130,"stock":3,"state":"\#(state)",\#(more),\#(cafe)}"#
    }
    static func bon(_ id: String, _ state: String, lastDay: String = "null", used: String = "null", more: String = "") -> String {
        #"{"id":"\#(id)","offerId":"O","title":"Un filtre offert","state":"\#(state)","counter":false,"lastDay":\#(lastDay),"usedOn":\#(used),"url":"/fr/passport/portefeuille/#bon-\#(id)",\#(cafe)\#(more)}"#
    }

    static func main() async { lecture(); adresses(); vitrine(); coupons(); codes(); cles(); refus(); await perdues(); print("Boutique : ok") }

    static func lecture() {
        let shop: Shop = read(#"{"signedIn":true,"woffees":370,"rules":[{"woffees":30,"label":"Visite"}],"rulesNote":"n","bons":[\#(bon("A", "active", lastDay: "\"2026-12-28\"")),\#(bon("B", "used", used: "\"2026-12-24\"")),\#(bon("C", "expired", lastDay: "\"2026-12-01\""))],"sections":[{"id":"serie","title":"Série du mois","intro":"i","items":[{"id":"S","name":"Turbo","line":null,"price":300,"art":null,"requires":"Doppio","state":"locked","missing":0},{"id":"N","name":"Neuf","line":"l","price":1,"art":"/a.png","requires":null,"state":"un_etat_de_demain","missing":0}]}],"offers":[\#(offer("available")),\#(offer("later", #""lastDay":null,"validityDays":1,"cooldownDays":1,"once":false,"againOn":"2027-01-15","missing":0,"bons":[],"sticker":null"#)),\#(offer("missing", #""lastDay":"2027-02-01","validityDays":null,"cooldownDays":null,"once":true,"againOn":null,"missing":230,"bons":[],"sticker":{"name":"Chez Personne","art":"/s.png","owned":false}"#)),\#(offer("held")),\#(offer("once_done")),\#(offer("sold_out")),\#(offer("guest"))]}"#)
        precondition(shop.usable(on: "2026-12-28").map(\.id) == ["A"] && shop.usable(on: "2026-12-29").isEmpty, "le dernier jour est compris ; passé minuit, le bon n'est plus à utiliser")
        precondition(shop.bons.map { $0.said(now: now) } == ["Se termine aujourd’hui", "Utilisé le 24\u{00A0}décembre", "Expiré le 1er\u{00A0}décembre"], "\(shop.bons.map { $0.said(now: now) })")
        func why(_ id: String) -> String? { shop.item(id)!.why(now: now) }
        precondition(why("O-available") == nil && why("O-guest") == nil, "échangeable, ou il suffit de se connecter")
        precondition(why("O-later") == "Disponible à nouveau le 15\u{00A0}janvier 2027" && why("O-missing") == "Il te manque 230 woffees")
        precondition(why("O-held") == "Tu as déjà un bon à utiliser pour cette offre." && why("O-once_done") == "Tu as déjà pris cette offre." && why("O-sold_out") == "Stock épuisé")
        precondition(why("S") == "Obtiens d’abord Doppio." && shop.item("N")!.state == .unknown && why("N") != nil, "un état inconnu n'ouvre jamais un échange")
        guard case .offer(let short)? = shop.item("O-later"), case .offer(let once)? = shop.item("O-missing") else { preconditionFailure() }
        precondition(short.conditions(now: now) == ["Un bon sert une seule fois, chez Café Exemple, rue de l’Exemple 1.", "Tu as 1 jour après l’échange pour l’utiliser. Passé ce délai, les woffees ne sont pas rendus.", "Un seul bon à la fois. 1 jour après l’échange, tu pourras en reprendre un."], "\(short.conditions(now: now))")
        precondition(once.conditions(now: now).suffix(2) == ["Valable jusqu’au 1er\u{00A0}février 2027.", "Une seule fois par membre."])
    }

    /// Dans une phrase, la voie perd sa capitale, un nom propre la garde, et un trait d'union ne se coupe pas.
    static func adresses() {
        func inline(_ address: String) -> String { let p: Shop.Place = read(#"{"id":"C","slug":"essai","name":"n","address":"\#(address)","citySlug":"liege"}"#); return p.inline }
        precondition(inline("Rue Saint-Exemple 12") == "rue Saint\u{2011}Exemple 12" && inline("Exemplestraat 3") == "Exemplestraat 3" && inline("Placette 1") == "Placette 1" && inline("") == "")
    }

    /// Un seul bon en tête, le premier qui expire ; et l'ordre de la série : ce qu'on peut s'offrir d'abord.
    static func vitrine() {
        func shop(_ bons: String) -> Shop { read(#"{"signedIn":true,"woffees":370,"rules":[],"rulesNote":"n","bons":[\#(bons)],"sections":[],"offers":[]}"#) }
        // Le gain du premier tampon : la phrase du site, ou rien devant un site d'avant ce champ.
        precondition(shop("").firstStamp == nil)
        let told: Shop = read(#"{"signedIn":false,"woffees":null,"rules":[],"rulesNote":"n","firstStamp":{"woffees":130,"line":"Ton premier tampon rapporte 130 woffees."},"bons":[],"sections":[],"offers":[]}"#)
        precondition(told.firstStamp == Shop.FirstStamp(woffees: 130, line: "Ton premier tampon rapporte 130 woffees."))
        let some = shop([bon("SANS", "active"), bon("TARD", "active", lastDay: "\"2027-02-01\""), bon("TOT", "active", lastDay: "\"2027-01-05\""), bon("PASSE", "active", lastDay: "\"2026-12-27\"")].joined(separator: ","))
        precondition(some.next(on: "2026-12-28")?.id == "TOT" && some.next(on: "2027-01-06")?.id == "TARD" && some.next(on: "2027-03-01")?.id == "SANS", "sans date limite : il attend")
        precondition(some.usable(on: "2026-12-28").map(\.id) == ["TOT", "TARD", "SANS"], "« Mes bons » suit le même ordre")
        precondition(shop(bon("P", "used")).next(on: "2026-12-28") == nil)
        // « Expire en premier » : seulement s'il y a un choix, et un dernier jour qui tranche.
        precondition(some.pressing(on: "2026-12-28") == "TOT" && some.pressing(on: "2027-01-06") == "TARD" && some.pressing(on: "2027-03-01") == nil, "l'échéance met un bon devant, jamais un bon seul")
        let tie = shop([bon("UN", "active", lastDay: "\"2027-01-05\""), bon("DEUX", "active", lastDay: "\"2027-01-05\"")].joined(separator: ","))
        precondition(tie.pressing(on: "2026-12-28") == nil && shop([bon("X", "active"), bon("Y", "active")].joined(separator: ",")).pressing(on: "2026-12-28") == nil && shop(bon("Z", "active", lastDay: "\"2027-01-05\"")).pressing(on: "2026-12-28") == nil, "à égalité ou sans date, aucun n'est dit premier")
        func sticker(_ id: String, _ state: String, _ missing: Int = 0) -> Shop.Sticker { read(#"{"id":"\#(id)","name":"\#(id)","art":"/a.webp","price":120,"state":"\#(state)","missing":\#(missing),"line":null,"requires":\#(state == "locked" ? "\"Doppio\"" : "null")}"#) }
        let serie = [sticker("eu", "owned"), sticker("verrou", "locked"), sticker("cher", "missing", 200), sticker("la", "available"), sticker("presque", "missing", 20)]
        precondition(Shop.window(serie) == ["la", "presque", "cher", "verrou", "eu"], "\(Shop.window(serie))")
        precondition(serie.map { Shop.Item.sticker($0).short(now: now) } == ["Obtenu", "Après Doppio", "Il manque 200", nil, "Il manque 20"])
    }

    /// Au talon d'un coupon : rien sur une offre qu'on peut échanger, sinon la raison, assez courte pour y tenir. Une date de fin ne cache jamais ce qui bloque.
    static func coupons() {
        func note(_ state: String, _ day: String = "null") -> String? {
            let o: Shop.Offer = read(offer(state, #""lastDay":\#(day),"validityDays":30,"cooldownDays":30,"once":false,"againOn":"2027-01-15","missing":230,"bons":[],"sticker":null"#))
            return Shop.note(o, now: now)
        }
        precondition(note("available") == nil && note("guest") == nil && note("available", "\"2027-02-01\"") == "Jusqu’au 1er\u{00A0}février 2027")
        let end = "\"2027-02-01\""
        precondition(["held", "once_done", "sold_out", "missing", "later"].map { note($0, end) } == ["Bon à utiliser", "Déjà pris", "Stock épuisé", "Il te manque 230 woffees", "Disponible à nouveau le 15\u{00A0}janvier 2027"])
        precondition(note("demain") != nil, "un état inconnu se dit bloqué")
    }

    /// Le code n'existe que pour un bon actif, et ne se retrouve ni dans une description ni dans la liste.
    static func codes() {
        let more = #","description":"Au comptoir.","gotOn":"2026-12-20","code":"TEST-CAFE""#
        let open: BonOuvert.Reponse = read(#"{"signedIn":true,"bon":\#(bon("A", "active", more: more))}"#), used: BonOuvert.Reponse = read(#"{"bon":\#(bon("A", "used", more: more))}"#), none: BonOuvert.Reponse = read(#"{"signedIn":true,"bon":null}"#)
        precondition(open.bon?.code == "TEST-CAFE" && open.bon?.about == "Au comptoir." && used.bon?.code == nil && none.bon == nil)
        precondition(!"\(open.bon!)".contains("TEST") && !String(reflecting: open.bon!).contains("TEST") && !String(describing: open).contains("TEST"), "un journal ne peut pas le dire")
        precondition(!((open.bon! as Any) is Encodable) && !((open.bon!.bon as Any) is Encodable), "il ne s'écrit nulle part")
        precondition(BonOuvert.spelled("TEST-22") == "T, E, S, T, 2, 2")
    }

    static func cles() {
        var i = Intentions()
        let key = i.key(for: "A", now: now)
        precondition(key.range(of: "^[0-7][0-9A-HJKMNP-TV-Z]{25}$", options: .regularExpression) != nil, key)
        precondition(i.key(for: "A") == key && i.key(for: "B") != key, "une intention, une clé, gardée d'un essai à l'autre")
        i.settled("A")
        precondition(i.key(for: "A") != key, "l'échange suivant est une autre intention")
        precondition(Intentions.ulid(Date(timeIntervalSince1970: 1_469_918_176.385)).hasPrefix("01ARYZ6S41"), "le temps, comme dans la norme")
    }

    static func refus() {
        func reply(_ a: (status: Int, body: [String: Any])?) -> Exchange.Reply { .init(a, proof: ("id", "K")) }
        precondition(reply(answer(200, ["id": "K", "balance": 240])) == .done)
        precondition(reply(answer(200)) == .lost && reply(answer(200, ["id": "AUTRE"])) == .lost, "une réussite sans preuve reste un doute")
        precondition(reply(answer(401)) == .guest && reply(answer(429)) == .slow)
        for (status, text) in [(404, "Offre indisponible."), (409, "Tu as déjà un bon à utiliser pour cette offre."), (409, "Tu as déjà pris cette offre."), (409, "Disponible à nouveau le 15 janvier 2027."), (409, "Stock épuisé."), (422, "Solde de woffees insuffisant."),
                               (404, "Sticker indisponible."), (409, "Ce sticker est déjà dans ta collection."), (409, "Obtiens d’abord Doppio."), (404, "Bon introuvable."), (403, "C’est le café qui valide ce bon, avec son code."), (409, "Bon expiré.")] {
            precondition(reply(answer(status, ["error": text])) == .refused(text), text)
        }
        precondition(reply(answer(400)) == .refused("Impossible pour le moment. Réessaie."), "« offerId requis » ne se montre pas")
        for a in [nil, answer(503, ["error": "indisponible"]), answer(500), answer(302)] { precondition(reply(a) == .lost, "une panne laisse le doute") }
        for o in [Exchange.Outcome.done, .guest] { precondition(o.said == nil && o.saidOfUse == nil) }
        for o in [Exchange.Outcome.refused("x"), .slow, .notDone, .unknown] { precondition(o.said != nil && o.saidOfUse != nil) }
    }

    /// Un petit site : il écrit une fois par clé, et perd les réponses qu'on lui dit de perdre.
    @MainActor static func perdues() async {
        var balance = 370, bons: Set<String> = [], up = true
        func redeem(_ key: String, lose: Bool) -> Exchange.Reply {
            if bons.insert(key).inserted { balance -= 130 }
            return Exchange.Reply(lose ? nil : answer(200, ["id": key]), proof: ("id", key))
        }
        var i = Intentions(), key = i.key(for: "A")
        var out = await Exchange.run(send: { redeem(key, lose: true) }, landed: { up ? bons.contains(key) : nil })
        precondition(out == .done && balance == 240, "réponse perdue, écriture faite : la relecture le voit")
        i.settled("A"); key = i.key(for: "A"); up = false
        out = await Exchange.run(send: { redeem(key, lose: true) }, landed: { up ? bons.contains(key) : nil })
        precondition(out == .unknown && balance == 110, "ni réponse ni relecture : on ne sait pas, et on le dit")
        key = i.key(for: "A"); up = true
        out = await Exchange.run(send: { redeem(key, lose: false) }, landed: { bons.contains(key) })
        precondition(out == .done && balance == 110, "réessayer avec la même clé : le même bon, sans second débit")
        out = await Exchange.run(send: { .lost }, landed: { false })
        precondition(out == .notDone, "rien n'est parti")
        out = await Exchange.run(send: { .refused("Ce sticker est déjà dans ta collection.") }, landed: { true })
        precondition(out == .done, "« déjà » après un essai perdu : c'était le nôtre")
        out = await Exchange.run(send: { .refused("Stock épuisé.") }, landed: { false })
        precondition(out == .refused("Stock épuisé."))
        out = await Exchange.run(send: { .refused("Stock épuisé.") }, landed: { nil })
        precondition(out == .refused("Stock épuisé."), "un refus est sûr, même sans relecture")
        for reply in [Exchange.Reply.guest, .slow] {
            var read = false
            out = await Exchange.run(send: { reply }, landed: { read = true; return nil })
            precondition(!read && out == (reply == .guest ? .guest : .slow), "arrêté avant toute écriture : rien à relire")
        }
    }
}
