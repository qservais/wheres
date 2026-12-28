import SwiftUI

// Le vrai Router+Shell.swift avec un faux routeur, sur le Mac (README.md) : où mène un lien touché dans un écran natif, d'où l'on revient, et à qui
// sont les cafés visités. nav-test prouve les règles de Nav ; ici, le chemin entier depuis `visit`.
enum Haptic { static func action() {}; static func choice() {} }
enum Perf { static func mark(_ s: String) {} }
enum Debug { static func dump(_ s: String) {} }
enum UIAccessibility { enum Notification { case screenChanged }; static func post(notification: Notification, argument: Any?) {} }

@MainActor final class AppRouter {
    enum Sheet { case choose; var id: String { "visite" } }
    struct Asked { let route: CafeRoute, what: CafeAsk }
    struct Answer { let status: Int, body: [String: Any] }
    final class Dock { func open() {} }
    final class Store { func learn(_ h: Any) {} }
    final class Stage { var owner: WebPage?, turn = 0, following = false, ys: [Int: Double] = [:] }
    final class PassportModel { var life = 0; func outdated() {}; func shown() {}; var aheads = 0; func ahead() { aheads += 1 } }
    final class ShopModel { var counter: String?; func ahead() async {}; func reopen(_ id: String) async {} }
    final class Web { struct V { struct Scroll { let contentOffset = CGPoint.zero }; let scrollView = Scroll() }; let webView: V? = nil }
    var nav = Nav(), sheet: Sheet?, wish: Wish?, filter = ExploreFilter(), toTop = 0, asked: Asked?, origin: [CafeRoute: URL] = [:], opened: Set<AppTab> = []
    var signedIn: Bool? = true, woffees: Int?, initial: String?, activeAt = Date.distantPast, routed = false
    var primed: Int?
    let dock = Dock(), store = Store(), stage = Stage(), passport = PassportModel(), shop = ShopModel(), web = Web(), map = MapModel()
    var path: [Screen] { nav.path }
    var said: [String] = [], written: [Writing] = [], logins = 0
    /// Ce que la page répond, et ce qui arrive pendant qu'elle répond.
    var reply: [String: Any]?, during: () -> Void = {}
    func cafe(_ r: CafeRoute) -> Cafe? { nil }
    func stamp(_ c: Cafe) {}
    func stampNearby() {}
    func show(_ s: Sheet) { sheet = s }
    /// L'écran se ferme : la suite attend `closed`.
    var closed: () -> Void = {}
    var routeAsk = 0
    func afterClose(_ then: @escaping () -> Void) { closed = then }
    func say(_ s: String) { said.append(s) }
    func write(_ w: Writing, again: Bool = false) { written.append(w) }
    func openLogin(_ l: LoginLink, follow: Bool) { logins += 1 }
    func learned(signedIn: Bool?) {}
    func doubtMembers() {}
    func reopenStamp(_ c: Cafe) {}
    func relay(_ p: String) async -> Answer? { nil }
    func call(_ js: String, arguments: [String: Any]) async -> [String: Any]? { await Task.yield(); during(); return reply }
}

@main struct RouteurTest {
    static let hours = Screen.club(.text(.hours, anchor: nil))
    /// Le texte « Horaires » ouvert depuis la Carte, et le lien `href` touché dedans, tel que l'écran le rend (TextPageView).
    @MainActor static func touch(_ href: String) throws -> AppRouter {
        let page = try JSONDecoder().decode(TextPage.self, from: Data(#"{"title":"Horaires","blocks":[{"type":"text","spans":[{"text":"ici","href":"\#(href)"}]}]}"#.utf8))
        guard case .text(let spans)? = page.blocks[0].body, let to = spans[0].href else { fatalError("bloc") }
        let r = AppRouter(); _ = r.nav.tap(.map); r.nav.push(hours)
        r.visit(SitePath.url(to))
        precondition(r.path.allSatisfy { if case .web = $0 { false } else { true } }, "« Cette page n'existe pas dans l'app » : \(href)")
        return r
    }

    @MainActor static func main() async throws {
        ClubScreen.countries = ["belgique"]
        // Les racines s'ouvrent dans leur onglet, avec leurs filtres.
        for (href, tab) in [("/fr/", AppTab.home), ("/fr/explore/", .home), ("/fr/carte/", .map), ("/fr/passport/", .passport), ("/fr/boutique/", .shop)] {
            let r = try touch(href); precondition(r.nav.tab == tab && r.path.isEmpty, href)
        }
        let e = try touch("/fr/explore/?tag=matcha"); precondition(!e.filter.isEmpty, "le filtre du lien arrive à l'Accueil")
        // Une fiche, une autre page : posées sur le texte, le retour y ramène.
        for (href, top) in [("/fr/belgique/liege/cafe-exemple/", Screen.cafe(CafeRoute(city: "liege", slug: "cafe-exemple"))), ("/fr/methode/", .club(.text(.method, anchor: nil))), ("/fr/profil/", .me(.me))] {
            let r = try touch(href); precondition(r.nav.tab == .map && r.path == [hours, top], href)
            r.nav.path.removeLast(); precondition(r.path == [hours], "le retour rend le texte")
        }
        let r = try touch("/fr/methode/"); r.visit(SitePath.url("/fr/methode/horaires/")); precondition(r.path == [hours], "la page juste dessous est un retour")
        // Les gestes et la connexion ne sont pas des pages.
        let w = try touch("/fr/contribuer/"); precondition(w.written.count == 1 && w.path == [hours])
        let l = try touch("/fr/connexion/"); precondition(l.logins == 1 && l.path == [hours])

        // Un lien ou une notification pendant que le bon est au comptoir : cet écran part d'abord, puis le lien s'ouvre. Il ne reste pas dessous.
        let c = AppRouter(); c.shop.counter = "BON"; c.visit(SitePath.url("/fr/contribuer/"))
        precondition(c.shop.counter == nil && c.written.isEmpty, "rien ne se présente pendant que l'autre se ferme")
        c.closed(); precondition(c.written.count == 1, "la feuille demandée s'ouvre ensuite")

        c.shop.counter = "BON"; c.visit(SitePath.url("/fr/contribuer/")); c.visit(SitePath.url("/fr/belgique/liege/essai/")); let here = c.nav; c.closed()
        precondition(c.nav == here && c.written.count == 1, "deux liens coup sur coup : le premier n'arrive pas par-dessus le second")

        // Les cafés visités ne sont rendus qu'au membre qui les a demandés.
        r.reply = ["ids": ["A"]]
        var ids = await r.visitedCafes(); precondition(ids == ["A"])
        r.during = { r.passport.life += 1 }
        ids = await r.visitedCafes(); precondition(ids == nil, "la réponse d'un autre membre se jette")

        // Passeport et Boutique lus d'avance : jamais pour un invité, une fois par membre.
        r.signedIn = false; r.prime(); precondition(r.passport.aheads == 0)
        r.signedIn = true; r.prime(); r.prime(); precondition(r.passport.aheads == 1)
        r.passport.life += 1; r.prime(); precondition(r.passport.aheads == 2, "un autre membre : on relit")
        print("routeur : ok")
    }
}
