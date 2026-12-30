import SwiftUI

// Le vrai Router+Shell.swift avec un faux routeur, sur le Mac (README.md) : où mène un lien touché dans un écran natif, d'où l'on revient, et à qui
// sont les cafés visités. nav-test prouve les règles de Nav ; ici, le chemin entier depuis `visit`.
enum Haptic { static func action() {}; static func choice() {} }
enum Perf { static func mark(_ s: String) {} }
enum Debug { static func dump(_ s: String) {} }
enum UIAccessibility { enum Notification { case screenChanged }; static func post(notification: Notification, argument: Any?) {} }

@MainActor final class AppRouter: Presenter {
    var covers = Covers()
    func leaving(_ done: @escaping @MainActor () -> Void) -> Bool { false }
    enum Sheet: RouterSheet { case choose; var own: Bool { false }; var id: String { "visite" } }
    struct Asked { let route: CafeRoute, what: CafeAsk }
    struct Answer { let status: Int, body: [String: Any] }
    final class Dock { func open() {} }
    final class Accueil { var mine: Int?; var city: String?; func follow(_ c: String?) { city = c ?? city } }
    final class Store { func learn(_ h: Any) {} }
    final class Stage { var owner: WebPage?, turn = 0, following = false, ys: [Int: Double] = [:] }
    final class PassportModel { var life = 0; func outdated() {}; func shown() {}; var aheads = 0; func ahead() { aheads += 1 } }
    final class ShopModel { var counter: String?; func ahead() async {}; func reopen(_ id: String) async {} }
    final class Web { struct V { struct Scroll { let contentOffset = CGPoint.zero }; let scrollView = Scroll() }; let webView: V? = nil }
    var nav = Nav(), sheet: Sheet?, wish: Wish?, filter = ExploreFilter(), toTop = 0, asked: Asked?, origin: [CafeRoute: URL] = [:], opened: Set<AppTab> = []
    var signedIn: Bool? = true, woffees: Int?, initial: String?, activeAt = Date.distantPast, routed = false
    var primed: Int?
    let accueil = Accueil(), dock = Dock(), store = Store(), stage = Stage(), passport = PassportModel(), shop = ShopModel(), web = Web(), map = MapModel()
    var path: [Screen] { nav.path }
    var said: [String] = [], written: [Writing] = [], logins = 0
    /// Ce que la page répond, et ce qui arrive pendant qu'elle répond.
    var reply: [String: Any]?, during: () -> Void = {}
    func cafe(_ r: CafeRoute) -> Cafe? { nil }
    func stamp(_ c: Cafe) {}
    var nearby = 0
    func stampNearby() { nearby += 1 }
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
            let r = try touch(href); precondition(r.nav.tab == tab && r.path == (href == "/fr/explore/" ? [.catalogue] : []), href)
        }
        let e = try touch("/fr/explore/?tag=matcha"); precondition(!e.filter.isEmpty, "le filtre du lien arrive au catalogue"); precondition(e.path == [.catalogue])
        // La pastille lâchée sur un autre onglet y va ; sur le sien, la pile reste.
        e.slide(to: .home); precondition(e.path == [.catalogue]); e.slide(to: .shop); precondition(e.nav.tab == .shop && e.path.isEmpty)
        e.slide(to: .home); precondition(e.path == [.catalogue], "l'onglet tel qu'on l'a laissé")
        // Une fiche, une autre page : posées sur le texte, le retour y ramène.
        for (href, top) in [("/fr/belgique/liege/cafe-exemple/", Screen.cafe(CafeRoute(city: "liege", slug: "cafe-exemple"))), ("/fr/methode/", .club(.text(.method, anchor: nil))), ("/fr/profil/", .me(.me))] {
            let r = try touch(href); precondition(r.nav.tab == .map && r.path == [hours, top], href)
            r.nav.path.removeLast(); precondition(r.path == [hours], "le retour rend le texte")
        }
        let r = try touch("/fr/methode/"); r.visit(SitePath.url("/fr/methode/horaires/")); precondition(r.path == [hours], "la page juste dessous est un retour")
        // Les gestes et la connexion ne sont pas des pages.
        let w = try touch("/fr/contribuer/"); precondition(w.written.count == 1 && w.path == [hours])
        let l = try touch("/fr/connexion/"); precondition(l.logins == 1 && l.path == [hours])

        // Un lien ou une notification sous un écran qui couvre (le comptoir, une photo en grand) : cet écran part d'abord, puis le lien s'ouvre, une fois.
        let c = AppRouter(), fiche = SitePath.url("/fr/belgique/liege/essai/"), start = c.nav; var closes = 0
        c.covers.opened("comptoir") { closes += 1 }; c.visit(SitePath.url("/fr/contribuer/"))
        precondition(closes == 1 && c.written.isEmpty, "rien ne se présente pendant que l'autre se ferme")
        c.uncovered("comptoir"); c.uncovered("comptoir"); precondition(c.written.count == 1, "la feuille demandée s'ouvre ensuite, une seule fois")
        c.covers.opened("photo") { closes += 1 }; c.visit(SitePath.url("/fr/contribuer/")); c.visit(fiche)
        precondition(c.nav == start, "pas de page sous la photo"); c.uncovered("photo")
        precondition(c.written.count == 1 && c.path == [.cafe(CafeRoute(city: "liege", slug: "essai"))], "de deux liens coup sur coup, le dernier gagne")
        // Une réponse commencée dans la page du gérant : le lien, d'une notification ou du site, attend que son texte parte. Sans texte, la feuille se ferme et il s'ouvre.
        for href in ["/fr/profil/", "/fr/proprietaire/", "/fr/conditions/", "/fr/belgique/liege/essai/"] { for fromWeb in [false, true] { for keeps in [true, false] {
            let k = AppRouter(); var shut = 0; _ = k.nav.tap(.map); k.nav.push(hours); let before = k.nav
            k.covers.opened("réponse", keeps: keeps) { shut += 1 }; k.shellRoute(SitePath.url(href), fromWeb: fromWeb)
            precondition(k.nav == before && shut == (keeps ? 0 : 1), "la page qui porte la feuille ne bouge pas, et un texte commencé ne se ferme pas : \(href)")
            k.uncovered("réponse"); precondition(k.nav != before && shut == (keeps ? 0 : 1), "puis le lien s'ouvre : \(href)")
        } } }
        // Un tampon ou un texte en cours d'envoi garde sa feuille, et son ticket jusqu'à ce qu'on le ferme. L'échec la libère sans la fermer.
        for href in ["/fr/contribuer/", "/fr/connexion/", "/fr/passport/?scan=1", "/fr/belgique/liege/essai/"] { for ticket in [true, false] {
            let t = AppRouter(); let before = t.nav; t.sheet = .choose; t.covers.opened(Covers.sheet); t.covers.keeps(Covers.sheet, true)
            t.shellRoute(SitePath.url(href), fromWeb: false)
            let idle = { t.sheet != nil && t.nav == before && t.written.isEmpty && t.logins == 0 && t.nearby == 0 }
            precondition(idle(), "l'envoi garde sa feuille : \(href)")
            if !ticket { t.covers.keeps(Covers.sheet, false); precondition(idle(), "l'erreur reste lisible : \(href)") }
            t.sheet = nil; t.uncovered(Covers.sheet); t.uncovered(Covers.sheet)
            precondition(t.written.count + t.logins + t.nearby + t.path.count == 1, "puis la demande s'ouvre, une fois : \(href)")
        } }

        // Un lien vers une autre ville emmène la ville avec lui ; sans ville, elle ne bouge pas.
        let v = AppRouter(); v.shellRoute(SitePath.url("/fr/explore/?ville=namur"), fromWeb: false); precondition(v.accueil.city == "namur")
        v.shellRoute(SitePath.url("/fr/explore/"), fromWeb: false); precondition(v.accueil.city == "namur")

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
