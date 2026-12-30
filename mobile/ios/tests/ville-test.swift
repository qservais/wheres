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
    var initial: String?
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
        let s = String(path.split(separator: "=")[1].prefix { $0 != "&" })
        await API.pass("moi-" + s)
        return SiteAnswer(status: 200, body: ["city": s, "day": API.day, "front": "magazine", "firstName": s])
    }
    func write(_ r: Route, by: String?, _ f: [String: String], stales: Bool) async -> SiteAnswer? { nil }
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
        func clean() { ["wc.ville", "wc.villes.vues"].forEach(d.removeObject); ["villes", "accueil-liege", "accueil-namur", "accueil-maastricht"].forEach { try? FileManager.default.removeItem(at: caches.appendingPathComponent($0 + ".json")) } }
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
        API.zone = nil; API.day = Parution.key(Date()); await m.refresh()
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
        print("ok : villes et réponses tardives")
    }
}
