import CoreLocation
import SwiftUI

// Le vrai AccueilModel avec un faux site, sur le Mac (README.md) : une réponse partie pour une ville quittée se jette, un choix perdu se dit.
enum Haptic { static func action() {}; static func choice() {} }
enum Motion { static let change = Animation.default }
enum UIAccessibility { static let isReduceMotionEnabled = true; enum Notification { case announcement }; static func post(notification: Notification, argument: Any?) {} }
enum Clock { static let fixed: Date? = nil; static func now() -> Date { Date() } }
enum MapCanvas { static let start = MapContext.Camera(lat: 50.64, lon: 5.57, zoom: 12) }

enum Trouble { static var now: (title: String, Void) { ("Pas de réseau", ()) } }
@MainActor enum API {
    nonisolated static let cityKey = "wc.ville"
    static var city: String { UserDefaults.standard.string(forKey: cityKey) ?? "liege" }
    static let base = URL(string: "https://essai.invalid")!
    static var day = Parution.key(Date())
    /// Le fuseau que le site donne aux villes ; nil : un site d'avant.
    static var zone: String?
    static var villes = ["liege", "namur", "maastricht"]
    /// Les réponses attendent qu'on les lâche, dans l'ordre voulu.
    static var held: Set<String> = [], waiting: Set<String> = [], lost: Set<String> = []
    static func ville(_ s: String) -> String { #"{"slug":"\#(s)","name":"\#(s)","countrySlug":"belgique","countryName":"Belgique","lat":50,"lon":5,"cafeCount":3\#(zone.map { #","timezone":"\#($0)""# } ?? "")}"# }
    static func pass(_ key: String) async { waiting.insert(key); while held.contains(key) { await Task.yield() } }
    static func get(_ url: URL) async throws -> Data {
        if url.path == "/api/villes.json" { return Data(#"{"cities":[\#(villes.map(ville).joined(separator: ","))]}"#.utf8) }
        let s = url.deletingPathExtension().lastPathComponent
        await pass(s)
        if lost.contains(s) { throw URLError(.fileDoesNotExist) }
        return Data(#"{"city":\#(ville(s)),"day":"\#(day)","issue":1,"covers":[{"cafe":"\#(s)","angle":"a"}]}"#.utf8)
    }
}

@MainActor final class AppRouter {
    static let shared = AppRouter()
    enum Sheet { case cities }
    enum Route { case dhab }
    final class Store {
        var cafes: [Cafe] = [], moves = 0
        func moved() { moves += 1 }
        func askPosition() async -> CLLocation? { nil }
        func meters(to: Cafe) -> Double? { nil }
        func cafe(_ r: CafeRoute) -> Cafe? { nil }
    }
    final class Passport { var life = 0 }
    let store = Store(), passport = Passport(), map = MapModel()
    var filter = ExploreFilter(), signedIn: Bool? = true, who: String?, place = 0, shown: [Sheet] = []
    /// Les réponses du membre, retenues par ville.
    func relay(_ path: String) async -> SiteAnswer? {
        if cut { return nil }
        let s = String(path.split(separator: "=")[1].prefix { $0 != "&" })
        await API.pass("moi-" + s)
        return SiteAnswer(status: 200, body: ["city": s, "day": API.day, "front": front, "hidden": hidden, "firstName": s, "suggestion": ["usual": ["cafe": s, "reason": "Ton café", "line": "Ton café du mardi", "drink": "flat white", "closed": false], "different": ["cafe": "autre", "reason": "Pas encore dans ton passeport. On y sert du matcha, comme tu en prends souvent"]], "progress": ["visited": 3, "total": 9], "stamp": ["visit": "visite1", "cafe": ["slug": s, "name": s], "time": "10:36", "first": true, "count": 1, "stickers": [["name": "secret"]]], "reminder": ["kind": "bon", "id": "b1", "title": "Un café", "cafeName": "Essai", "endsAt": "2099-01-01T00:00:00.000Z"], "nearby": [["cafe": s, "bon": true]]])
    }
    /// Sans réseau : aucune réponse.
    var cut = false
    var front = "dhab", hidden = false, up = false
    var sent: [(by: String?, form: [String: String])] = []
    func write(_ r: Route, by: String?, _ f: [String: String], stales: Bool) async -> SiteAnswer? { sent.append((by, f)); return up ? SiteAnswer(status: 200, body: [:]) : nil }
    func learned(signedIn s: Bool?) { signedIn = s }
    func show(_ s: Sheet) { shown.append(s) }
    func choose(_ t: AppTab) {}
    func say(_ text: String) {}
}
typealias ExploreStore = AppRouter.Store

@main struct VilleTest {
    @MainActor static func until(_ what: String, _ ok: () -> Bool) async {
        for _ in 0..<20_000 { if ok() { return }; await Task.yield() }
        preconditionFailure("jamais arrivé : \(what)")
    }
    @MainActor static func settle() async { for _ in 0..<500 { await Task.yield() } }

    @MainActor static func main() async {
        // Rien du Mac ni d'un essai d'avant : les villes choisies et les éditions gardées repartent de zéro.
        let d = UserDefaults.standard, caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        func clean() { ["wc.ville", "wc.villes.vues", "wc.accueil.membre"].forEach(d.removeObject); ["villes", "accueil-liege", "accueil-namur", "accueil-maastricht", "accueil-moi"].forEach { try? FileManager.default.removeItem(at: caches.appendingPathComponent($0 + ".json")) } }
        clean(); defer { clean() }
        let m = AccueilModel()
        await m.refresh()
        precondition(m.city == "liege" && m.many && m.edition?.city.slug == "liege" && m.mine?.firstName == "liege")

        // Namur, puis Liège avant que Namur ait répondu : ses réponses tardives ne remplacent rien, page et membre.
        API.held = ["namur", "moi-namur"]; API.waiting = []
        m.choose("namur")
        await until("Namur demandée") { API.waiting.contains("namur") }
        precondition(m.city == "namur" && m.mine == nil && m.edition == nil, "rien de Liège sous le nom de Namur")
        m.choose("liege")
        await until("Liège relue") { m.mine?.firstName == "liege" }
        API.held = []; await settle()
        precondition(m.city == "liege" && m.edition?.city.slug == "liege" && m.mine?.city == "liege", "la réponse tardive de Namur est jetée")

        // Même chose pour ce que dit le site au membre, seul en retard.
        API.held = ["moi-namur"]; API.waiting = []
        m.choose("namur")
        await until("Camille à Namur demandée") { API.waiting.contains("moi-namur") }
        m.choose("liege")
        await until("Liège relue") { m.mine?.firstName == "liege" }
        API.held = []; await settle()
        precondition(m.mine?.city == "liege")

        // Un autre compte pendant la lecture : la réponse du premier ne s'affiche pas au second.
        API.held = ["moi-liege"]; API.waiting = []
        let first = Task { await m.readMine() }
        await until("Camille à Liège demandée") { API.waiting.contains("moi-liege") }
        AppRouter.shared.passport.life += 1; m.forget()
        API.held = []; await first.value
        precondition(m.mine == nil, "la réponse d'un autre compte est jetée")
        await m.readMine()
        precondition(m.mine != nil && m.mine(on: Date().addingTimeInterval(2 * 86_400)) == nil, "hier ne se montre plus")

        // Première visite d'une ville : l'escale tient tant que la page n'a rien lu, puis s'efface à la relecture d'après.
        m.choose("maastricht")
        precondition(m.escale)
        await until("Maastricht lue") { m.mine?.firstName == "maastricht" }
        await m.refreshIfOld()
        precondition(m.escale, "lue il y a un instant : elle reste")
        API.day = "2020-01-01"; await m.refresh(); API.day = Parution.key(Date()) // sa page date
        precondition(m.escale)
        await m.refreshIfOld()
        precondition(!m.escale, "la page du jour reprend")
        m.choose("liege")
        await until("Liège relue") { m.mine?.firstName == "liege" }

        // Le jour du site est celui de la ville : à toute heure, une de ces deux-là n'a pas la date de Bruxelles.
        let zone = ["Pacific/Kiritimati", "Pacific/Midway"].first { Parution.key(Date(), in: Cafe.calendar(in: $0)) != Parution.key(Date()) }!
        API.zone = zone; API.day = Parution.key(Date(), in: Cafe.calendar(in: zone)); await m.refresh()
        precondition(m.calendar.timeZone.identifier == zone && m.mine?.timezone == zone && m.mine(on: Date()) != nil && m.edition?.isOld(at: Date()) == false && m.mine?.isOld(at: Date()) == false)
        API.zone = nil; API.day = Parution.key(Date()); await m.refresh(); await m.refresh() // la réponse du membre peut arriver avant l'édition, encore à l'ancien fuseau
        precondition(m.calendar == Cafe.calendar && m.mine(on: Date()) != nil, "sans fuseau : Bruxelles")

        // Une ville que le guide ne connaît pas ne se choisit pas.
        m.choose("atlantide"); m.follow("atlantide")
        precondition(m.city == "liege" && d.string(forKey: API.cityKey) == "liege")

        // Le site ne connaît plus la page : la une se tirera de la liste (Accueil.fallback), sans l'édition d'avant.
        API.lost = ["liege"]; await m.refresh()
        precondition(m.edition == nil && m.since == nil)
        API.lost = []

        // La ville choisie quitte le guide : le choix revient au visiteur, jamais à une ville prise pour lui.
        API.villes = ["namur", "maastricht"]
        await m.refresh()
        precondition(m.lost && AppRouter.shared.shown.count == 1, "la liste des villes s'ouvre")
        await m.refresh()
        precondition(m.lost && AppRouter.shared.shown.count == 1, "une seule fois")
        m.choose("namur")
        precondition(!m.lost && m.city == "namur")

        // La une du membre, gardée pour la journée : la même app relancée la montre sans attendre le site.
        API.villes = ["liege", "namur", "maastricht"]
        let file = caches.appendingPathComponent("accueil-moi.json"), router = AppRouter.shared
        func there() -> Bool { FileManager.default.fileExists(atPath: file.path) }
        m.forget(); d.set("liege", forKey: API.cityKey); d.set(true, forKey: "wc.accueil.membre")
        router.who = nil; router.signedIn = nil
        let cold = AccueilModel()
        precondition(cold.expected && cold.mine == nil && !cold.sure, "un membre était là, rien de gardé : le magazine, et sa une dès que le site répond")
        d.set(false, forKey: "wc.accueil.membre"); precondition(!AccueilModel().expected, "un invité n'attend rien"); d.set(true, forKey: "wc.accueil.membre")
        router.signedIn = true
        await m.refresh(); await until("Liège relue") { m.mine?.firstName == "liege" }
        precondition(!there(), "compte pas encore dit : rien ne s'écrit")
        router.who = "camille1"; m.heard("camille1")
        precondition(there(), "le compte est connu : elle se garde")
        let text = String(decoding: try! Data(contentsOf: file), as: UTF8.self)
        precondition(!text.contains("camille1") && !text.contains("reminder") && !text.contains("nearby") && !text.contains("b1") && !text.contains("matcha") && !text.contains("flat white"), "ni boisson, ni repère du compte, ni bon, ni adresses proches")
        let une = (try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any])["une"] as! [String: Any], ideas = une["suggestion"] as! [String: [String: Any]]
        precondition(Set(une.keys) == ["city", "day", "front", "hidden", "suggestion"], "la une, rien d'autre : \(une.keys)")
        precondition(ideas.allSatisfy { Set($0.value.keys) == ["cafe", "reason"] } && ideas["usual"]!["reason"] as? String == "Ton café du mardi", "un café et sa phrase")
        precondition(Set(Accueil.Mine.kept(["city": "liege", "day": "x", "front": "magazine", "firstName": "a", "cover": ["cafe": "c", "angle": "b"], "suggestion": ["usual": ["cafe": "c", "reason": "r"]]])!.keys) == ["city", "day", "front", "cover"], "le magazine ne dit pas qui")
        let gardee = Accueil.Mine.kept(["city": "liege", "day": "x", "front": "carnet", "firstName": "a", "reminder": ["kind": "bon"], "stamp": ["visit": "V", "time": "10:36", "drink": "latte"]])!
        precondition(Set(gardee.keys) == ["city", "day", "front", "stamp"] && Set((gardee["stamp"] as! [String: Any]).keys) == ["visit", "time"], "le ticket seul : ni prénom, ni bon, ni boisson")
        router.signedIn = nil; router.who = nil
        let again = AccueilModel()
        precondition(again.mine?.city == "liege" && again.mine?.firstName == nil && !again.sure && again.mine?.reminder == nil && again.mine?.nearby.isEmpty == true)
        again.tell("touche"); await settle()
        precondition(router.sent.isEmpty, "rien ne part avant que le site ait reconnu le membre")
        again.heard("camille1"); precondition(again.mine != nil && there(), "le même compte : elle reste")

        // Masquée sans réseau : le site l'apprend à la lecture suivante, une seule fois.
        router.signedIn = true; router.who = "camille1"; await m.readMine(); router.sent = []
        m.hide(); await until("envoi raté") { router.sent.count == 1 }; await settle()
        precondition(m.hidden, "elle reste masquée ici")
        router.up = true; await m.refreshIfOld(); await until("renvoi") { router.sent.count == 2 }
        router.hidden = true; await m.readMine(); await settle(); await m.refreshIfOld(); await settle()
        precondition(router.sent.count == 2 && router.sent[1].form.isEmpty, "renvoyée une fois")
        router.up = false; router.hidden = false; router.sent = []

        // « Dans ton carnet » garde son ticket pour la relance, et rien d'autre ; deux heures après le tampon, il s'efface.
        router.front = "carnet"; await m.readMine()
        let ticket = String(decoding: try! Data(contentsOf: file), as: UTF8.self)
        precondition(AccueilModel().mine?.stamp?.visit == "visite1" && !ticket.contains("firstName") && !ticket.contains("b1") && !ticket.contains("flat white") && !ticket.contains("camille1"), "le ticket revient sans attendre le site")
        var fini = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any], cafe = fini["une"] as! [String: Any], visite = cafe["stamp"] as! [String: Any]
        visite["until"] = "2020-01-01T00:00:00.000Z"; cafe["stamp"] = visite; fini["une"] = cafe
        try! JSONSerialization.data(withJSONObject: fini).write(to: file)
        precondition(AccueilModel().mine == nil && !there(), "les deux heures passées, plus de ticket")
        // Masquée sans réseau par l'un, relue par l'autre : rien ne part au nom du second.
        router.front = "dhab"; await m.readMine(); m.hide(); await settle(); router.sent = []; router.up = true
        let autre = AccueilModel(); router.who = "autre123"; await autre.readMine(); await settle()
        precondition(router.sent.isEmpty && !autre.hidden, "le masquage d'un autre")
        router.up = false; router.who = "camille1"; m.forget(); await m.readMine()
        router.front = "dhab"

        // Un autre compte, un invité, une déconnexion : plus rien, à l'écran ni sur le disque.
        again.heard("autre123"); precondition(again.mine == nil && !there(), "un autre compte")
        func keep() async { router.signedIn = true; router.who = "camille1"; await m.readMine(); precondition(there()) }
        await keep(); let guest = AccueilModel(); guest.heard(""); precondition(guest.mine == nil && !there(), "un invité")
        await keep(); m.forget(); precondition(m.mine == nil && !there(), "déconnexion, compte supprimé")

        // Le lendemain, elle s'efface ; dans une autre ville, elle ne se montre pas.
        await keep(); d.set("namur", forKey: API.cityKey)
        precondition(AccueilModel().mine == nil && there(), "la une de Liège ne se montre pas à Namur")
        d.set("liege", forKey: API.cityKey)
        try! Data(text.replacingOccurrences(of: API.day, with: "2020-01-01").utf8).write(to: file)
        precondition(AccueilModel().mine == nil && !there(), "celle d'hier s'efface")
        // Sans réseau : la ville change, minuit passe, le membre part ; la copie suit les mêmes règles.
        await keep(); router.cut = true
        m.choose("namur"); precondition(m.mine == nil && AccueilModel().mine == nil, "hors ligne, la une de Liège ne suit pas à Namur")
        m.choose("liege"); let loin = AccueilModel()
        precondition(loin.mine?.city == "liege", "hors ligne, revenue à Liège, elle se remontre")
        loin.heard("autre123"); precondition(loin.mine == nil && !there(), "hors ligne, un autre compte n'en voit rien")
        router.cut = false; await keep(); router.cut = true
        m.forget(); precondition(!there() && AccueilModel().mine == nil, "hors ligne, déconnecté : plus rien")
        router.cut = false; await keep(); router.cut = true
        try! Data(String(decoding: try! Data(contentsOf: file), as: UTF8.self).replacingOccurrences(of: API.day, with: "2020-01-01").utf8).write(to: file)
        router.signedIn = nil; let hier = AccueilModel(); await hier.readMine()
        precondition(hier.mine == nil && !there(), "hors ligne, celle d'hier s'efface")
        router.signedIn = true; router.cut = false
        // Une copie d'avant le 31/12/2026 disait le prénom : elle part.
        try! Data(text.replacingOccurrences(of: #""front":"#, with: #""firstName":"Lou","front":"#).utf8).write(to: file)
        precondition(AccueilModel().mine == nil && !there(), "une copie avec un prénom s'efface")
        try! Data("{".utf8).write(to: file)
        precondition(AccueilModel().mine == nil && !there(), "illisible : effacée")
        print("ok : villes et réponses tardives")
    }
}
