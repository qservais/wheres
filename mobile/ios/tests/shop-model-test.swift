import SwiftUI

// Le vrai ShopModel avec un faux routeur, sur le Mac (README.md) : ce qui débite, ce qui s'oublie, et quel bon répond.
enum Haptic { static func action() {}; static func success() {} }
@MainActor final class FakePassport { func outdated() {} }

@MainActor final class AppRouter: ObservableObject, Presenter {
    var covers = Covers()
    func leaving(_ done: @escaping @MainActor () -> Void) -> Bool { false }
    func held() {}
    enum Sheet: RouterSheet { case exchange(String); var own: Bool { true }; var id: String { switch self { case .exchange(let id): "echange-\(id)" } } }
    enum SiteAPI { case redeem, sticker, used }
    var nav = Nav(), sheet: Sheet?, woffees: Int?, who: String? = "MEMBRE-A", said: [String] = [], rereads = 0
    var path: [Screen] { nav.path }
    let passport = FakePassport()
    /// Ce que le site répond, dans l'ordre ; la dernière réponse reste.
    var reads: [String: [(status: Int, body: [String: Any])?]] = [:]
    var writes: [(status: Int, body: [String: Any])?] = []
    var sent: [[String: String]] = [], authors: [String?] = []
    var onWrite: () -> Void = {}
    var onLearned: (Bool?) -> Void = { _ in }
    func read(_ path: String) async -> (status: Int, body: [String: Any])? {
        await Task.yield()
        guard var queue = reads[path], !queue.isEmpty else { return nil }
        let a = queue.removeFirst(); if !queue.isEmpty { reads[path] = queue }
        return a
    }
    func write(_ api: SiteAPI, by author: String?, _ form: [String: String]) async -> (status: Int, body: [String: Any])? {
        authors.append(author); sent.append(form); await Task.yield(); onWrite()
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
    static func bon(_ id: String, _ state: String = "active", code: String? = nil, lastDay: String? = nil) -> [String: Any] {
        ["id": id, "title": "Un café", "state": state, "counter": true, "cafe": cafe, "code": code as Any? ?? NSNull(), "lastDay": lastDay as Any? ?? NSNull()]
    }
    static func one(_ id: String, _ state: String = "active", lastDay: String? = nil) -> (status: Int, body: [String: Any]) { (200, ["signedIn": true, "bon": bon(id, state, code: "CODE-\(id)", lastDay: lastDay)]) }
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

        // A puis B perdent leur réponse sur la même offre : chacun garde son doute.
        (r, m, item) = await make()
        r.reads[shopPath] = [(503, [:])]
        for who in ["MEMBRE-A", "MEMBRE-B"] { r.who = who; r.writes = [nil]; _ = await m.exchange(item); m.forget() }
        for who in ["MEMBRE-A", "MEMBRE-B"] {
            r.who = who; r.nav.path = []; m.unsure = false
            out = await m.exchange(item); precondition(out == nil && r.sent.count == 2 && m.unsure, "le doute de \(who) tient")
            m.forget()
        }

        // La session tombe pendant l'envoi : fait ou sans réponse, le doute reste ; refusé, rien n'a été débité.
        for (reply, doubt) in [((200, [:]), true), (nil, true), ((422, [:]), false), ((401, [:]), false)] as [((Int, [String: Any])?, Bool)] {
            (r, m, item) = await make()
            r.writes = [reply.map { (status: $0.0, body: $0.1) }]; r.onWrite = { [m] in m.forget() }
            out = await m.exchange(item); precondition(out == nil)
            r.onWrite = {}; r.writes = [(200, [:])]; r.reads[shopPath] = [shop()]
            out = await m.exchange(item)
            precondition(doubt ? out == nil && r.sent.count == 1 && m.unsure : out?.outcome == .done && r.sent.count == 2, "\(reply?.0 ?? 0)")
        }

        // Tranché, plus de doute : le même café s'échange encore, avec une autre clé.
        (r, m, item) = await make()
        r.writes = [(200, [:]), (200, [:])]
        for n in 1...2 { out = await m.exchange(item); precondition(out?.outcome == .done && r.sent.count == n) }
        precondition(r.sent[0]["key"] != r.sent[1]["key"])

        // Un refus ne lève pas le doute d'un premier envoi avec la même clé, quand la session tombe avec lui.
        (r, m, item) = await make()
        r.reads[shopPath] = [(503, [:])]; r.writes = [nil]; _ = await m.exchange(item)
        r.writes = [(422, [:])]; r.onWrite = { [m] in m.forget() }; _ = await m.exchange(item)
        r.onWrite = {}; out = await m.exchange(item)
        precondition(out == nil && r.sent.count == 2 && m.unsure)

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

        // Deux bons, A au comptoir. Le café le valide, l'app revient : la Boutique ne propose plus que B, l'écran garde A et dit qu'il a servi.
        (r, m, item) = await make()
        r.reads["/api/me/bons/A/"] = [one("A")]; r.reads["/api/me/bons/B/"] = [one("B")]; r.reads[shopPath] = [shop(["A", "B"])]
        await m.follow()
        m.counter = .init(id: m.shop!.next(on: "2026-12-28")!.id); await m.present(m.counter!.id)
        precondition(m.counter?.id == "A" && m.bon?.code == "CODE-A")
        r.reads["/api/me/bons/A/"] = [one("A", "used")]; r.reads[shopPath] = [shop(["B"])]
        r.rereads += 1; await m.follow(); await m.present(m.counter!.id)
        precondition(m.shop!.next(on: "2026-12-28")?.id == "B" && m.counter?.id == "A" && m.bon?.bon.id == "A" && m.bon?.code == nil && m.bon?.bon.state == "used", "le bon présenté ne change jamais")
        // Minuit passe sur un bon d'un seul jour : il reste à l'écran, sans son code.
        r.reads["/api/me/bons/A/"] = [one("A", lastDay: "2026-12-28")]; m.close(); await m.present("A")
        m.lapse(on: "2026-12-28"); precondition(m.bon?.code == "CODE-A", "son dernier jour est compris")
        m.lapse(on: "2026-12-29"); precondition(m.counter?.id == "A" && m.bon?.bon.id == "A" && m.bon?.code == nil, "expiré : le code quitte la mémoire")
        m.forget(); precondition(m.counter == nil && m.bon == nil, "un autre membre : l'écran se ferme")

        // La session finit pendant l'échange : la connexion ne s'ouvre que si la feuille est encore là ; fermée par un lien, un mot suffit.
        for open in [true, false] {
            let (r, m, item) = await make()
            r.sheet = .exchange("O"); r.writes = [(401, [:])]; r.onWrite = { if !open { r.sheet = nil } }
            let out = await m.exchange(item)
            precondition(open ? out?.outcome == .guest && r.said.isEmpty : out == nil && r.said == ["Reconnecte-toi pour continuer."], "la connexion suit la feuille")
        }

        // Échange confirmé, relecture ratée : solde, bon et offre changent ensemble.
        (r, m, item) = await make()
        r.reads[shopPath] = [(503, [:])]; r.writes = [(200, ["balance": 400])]
        out = await m.exchange(item)
        precondition(out?.outcome == .done && m.failed && r.woffees == 400 && m.shop?.woffees == 400, "un seul solde")
        precondition(m.shop?.bons.map(\.id) == [r.sent[0]["key"]!] && m.shop?.item("O")?.state == .held && m.shop?.next(on: "2026-12-28")?.said(now: Date()) == "À utiliser", "le bon est là, sans date inventée")
        r.reads[shopPath] = [shop([r.sent[0]["key"]!])]; r.rereads += 1; await m.follow()
        precondition(!m.failed && m.shop?.woffees == 500 && m.shop?.bons.count == 1, "la relecture fait foi")

        // Déclaré utilisé, puis relecture en échec : le code est déjà parti.
        r.reads["/api/me/bons/A/"] = [one("A")]; await m.present("A")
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
