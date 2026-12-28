import SwiftUI

// Le vrai ShopModel avec un faux routeur, sur le Mac (README.md) : ce qui débite, ce qui s'oublie, et quel bon répond.
enum Haptic { static func action() {}; static func success() {} }
@MainActor final class FakePassport { func outdated() {} }

@MainActor final class AppRouter: ObservableObject {
    enum Sheet { case exchange(String); var id: String { switch self { case .exchange(let id): "echange-\(id)" } } }
    enum SiteAPI { case redeem, sticker, used }
    var nav = Nav(), sheet: Sheet?, woffees: Int?, who: String? = "MEMBRE-A", said: [String] = [], rereads = 0
    var path: [Screen] { nav.path }
    let passport = FakePassport()
    /// Ce que le site répond, dans l'ordre ; la dernière réponse reste.
    var reads: [String: [(status: Int, body: [String: Any])?]] = [:]
    var writes: [(status: Int, body: [String: Any])?] = []
    var sent: [[String: String]] = [], authors: [String?] = []
    var onLearned: (Bool?) -> Void = { _ in }
    func read(_ path: String) async -> (status: Int, body: [String: Any])? {
        await Task.yield()
        guard var queue = reads[path], !queue.isEmpty else { return nil }
        let a = queue.removeFirst(); if !queue.isEmpty { reads[path] = queue }
        return a
    }
    func write(_ api: SiteAPI, by author: String?, _ form: [String: String]) async -> (status: Int, body: [String: Any])? {
        authors.append(author); sent.append(form); await Task.yield()
        guard let a = writes.isEmpty ? nil : writes.removeFirst() else { return nil }
        return a.status == 200 ? (200, a.body.merging(["id": form["key"] ?? form["bon"] ?? ""]) { x, _ in x }) : a
    }
    func siteBack() async -> Bool { true }
    func learned(signedIn: Bool?) { onLearned(signedIn) }
    func reread() { rereads += 1 }
    func say(_ text: String) { said.append(text) }
    func choose(_ tab: AppTab) { _ = nav.tap(tab) }
}

@main struct ShopModelTest {
    static let shopPath = "/api/me/shop/"
    static let cafe: [String: Any] = ["id": "C", "slug": "essai", "name": "Café Exemple", "address": "Rue de l’Exemple 1", "citySlug": "liege"]
    static func bon(_ id: String, _ state: String = "active", code: String? = nil) -> [String: Any] {
        ["id": id, "title": "Un café", "state": state, "counter": true, "cafe": cafe, "code": code as Any? ?? NSNull()]
    }
    static func one(_ id: String, _ state: String = "active") -> (status: Int, body: [String: Any]) { (200, ["signedIn": true, "bon": bon(id, state, code: "CODE-\(id)")]) }
    static func shop(_ bons: [String] = []) -> (status: Int, body: [String: Any]) {
        (200, ["signedIn": true, "woffees": 500, "rules": [Any](), "rulesNote": "", "bons": bons.map { bon($0) }, "sections": [Any](),
               "offers": [["id": "O", "title": "Un café", "price": 100, "stock": 9, "missing": 0, "once": false, "state": "available", "bons": bons, "cafe": cafe] as [String: Any]]])
    }
    @MainActor static func make() async -> (AppRouter, ShopModel, Shop.Item) {
        let r = AppRouter(); _ = r.nav.tap(.shop)
        let m = ShopModel(router: r)
        r.reads[shopPath] = [shop()]
        await m.follow()
        return (r, m, m.shop!.item("O")!)
    }
    @MainActor static func wait(_ what: String, _ done: () -> Bool) async { for _ in 0..<400 where !done() { try? await Task.sleep(nanoseconds: 5_000_000) }; precondition(done(), what) }

    @MainActor static func main() async {
        // Un débit incertain, puis la session expirée : après connexion, Mes bons ; jamais la feuille, qui enverrait une clé neuve.
        var (r, m, item) = await make()
        r.sheet = .exchange("O"); r.reads[shopPath] = [(503, [:])]; r.writes = [nil, (401, [:])]
        var out = await m.exchange(item)
        precondition(out?.outcome == .unknown)
        out = await m.exchange(item)
        precondition(r.authors.allSatisfy { $0 == "MEMBRE-A" })
        precondition(out?.outcome == .guest && r.sent[0]["key"] == r.sent[1]["key"], "le même échange, la même clé")
        r.sheet = nil; m.forget(); r.reads[shopPath] = [shop(["BON"])]
        await m.reopen("O")
        precondition(r.sheet == nil && r.path == [.shop(.bons)] && m.unsure, "un débit incertain mène à Mes bons, et l'écran dit pourquoi")
        r.nav.path = []; await m.reopen("O")
        precondition(r.sheet?.id == "echange-O", "une fois vérifié, l'échange redevient ordinaire")

        // La session tombe pendant la relecture : `exchange` ne rend rien, le doute reste.
        (r, m, item) = await make()
        r.sheet = .exchange("O"); r.writes = [nil]; r.reads[shopPath] = [(200, shopGuest)]
        r.onLearned = { if $0 == false { m.forget() } }
        out = await m.exchange(item)
        precondition(out == nil); r.onLearned = { _ in }; r.sheet = nil; r.reads[shopPath] = [shop()]
        await m.reopen("O")
        precondition(r.sheet == nil && r.path == [.shop(.bons)], "le doute tient même quand la relecture dit invité")

        // Reconnecté par Moi, la feuille s'ouvre à la main : la confirmation n'envoie rien, Mes bons d'abord. Vus, l'échange redevient ordinaire.
        for who in ["MEMBRE-A", nil] {
            (r, m, item) = await make()
            r.sheet = .exchange("O"); r.writes = [nil]; r.reads[shopPath] = [(503, [:])]
            _ = await m.exchange(item)
            r.sheet = nil; m.forget(); r.who = who; r.reads[shopPath] = [shop(["BON"])]; await m.follow()
            r.sheet = .exchange("O"); r.writes = [(200, [:])]
            out = await m.exchange(item)
            precondition(out == nil && r.sent.count == 1 && r.sheet == nil && r.path == [.shop(.bons)] && m.unsure && m.busy == nil, "pas de clé neuve sur un débit incertain")
            r.sheet = .exchange("O"); out = await m.exchange(item)
            precondition(r.sent.count == 2 && r.sent[1]["key"] != r.sent[0]["key"])
        }

        // Session expirée sans débit incertain : la feuille se rouvre.
        (r, m, item) = await make()
        r.sheet = .exchange("O"); r.writes = [(401, [:])]
        _ = await m.exchange(item); r.sheet = nil; m.forget()
        await m.reopen("O")
        precondition(r.sheet?.id == "echange-O" && r.path.isEmpty && !m.unsure)

        // Un autre membre se connecte : ni clé, ni doute, ni bon du précédent.
        (r, m, item) = await make()
        r.sheet = .exchange("O"); r.writes = [nil]; r.reads[shopPath] = [(503, [:])]
        _ = await m.exchange(item)
        r.sheet = nil; m.forget(); r.who = "MEMBRE-B"
        precondition(m.shop == nil && m.bon == nil && m.busy == nil, "rien du précédent")
        r.reads[shopPath] = [shop()]
        await m.reopen("O")
        precondition(r.sheet?.id == "echange-O" && !m.unsure, "le doute du précédent ne le regarde pas")
        r.writes = [(200, [:])]; _ = await m.exchange(item)
        precondition(r.sent.last!["key"] != r.sent[0]["key"], "jamais la clé d'un autre")
        r.who = "MEMBRE-A"; m.forget(); let before = r.sent.count
        out = await m.exchange(item)
        precondition(out == nil && r.sent.count == before && m.unsure, "l'échange d'un autre n'efface pas le doute du premier")

        // Du bon A au bon B : l'écran de A se ferme après l'arrivée de B, et ne ferme que le sien.
        (r, m, item) = await make()
        r.reads["/api/me/bons/A/"] = [one("A")]; r.reads["/api/me/bons/B/"] = [one("B")]
        await m.present("A"); precondition(m.bon?.code == "CODE-A")
        await m.present("B"); m.close("A")
        precondition(m.bon?.bon.id == "B" && m.bon?.code == "CODE-B", "le bon affiché reste celui de son écran")
        m.close("B"); precondition(m.bon == nil)

        // Déclaré utilisé, puis relecture en échec : le code est déjà parti.
        await m.present("A")
        r.reads["/api/me/bons/A/"] = [(503, [:])]; r.reads[shopPath] = [(503, [:])]; r.writes = [(200, [:])]
        let used = await m.use("A")
        precondition(used == .done && m.bon?.code == nil && m.bon?.bon.usable(on: "2026-01-01") == false, "le code s'oublie dès que le site l'a noté")

        // « Réessayer » garde la panne à l'écran jusqu'à la réponse.
        (r, m, item) = await make()
        r.reads[shopPath] = [(503, [:])]; r.rereads += 1
        let task = Task { [m] in await m.follow() }
        await wait("panne") { m.failed }; task.cancel()
        m.retry(); precondition(m.failed && r.rereads == 2, "le bandeau reste tant que le site n'a pas répondu")
        print("modèle de la Boutique : ok")
    }
    static var shopGuest: [String: Any] { var b = shop().body; b["signedIn"] = false; return b }
}
