import SwiftUI
import UIKit

/// La V3 : les gestes de la navigation. Les règles sont dans Nav (Shared/Nav.swift), prouvées sans simulateur.
extension AppRouter {
    func isNativeCafe(_ r: CafeRoute) -> Bool { store.cafe(r) != nil || store.knownDetail(r) != nil || store.cafes.contains { $0.citySlug == r.city } }

    // MARK: Onglets et tampon

    func choose(_ tab: AppTab) {
        Perf.mark("onglet \(tab.title)")
        Haptic.choice()
        if nav.tap(tab) == .top { dock.open(); toTop += 1 }
    }

    /// Le tampon de la barre : une action, sur place. Sur une fiche, son café ; ailleurs, les cafés à portée ou le choix du café.
    func stampHere() {
        if case .cafe(let route) = StampTarget.resolve(top: path.last, status: { self.cafe($0)?.status }), let cafe = cafe(route) { return stamp(cafe) }
        Haptic.action()
        stampNearby()
    }

    /// Le choix du café, par-dessus l'écran affiché. Une feuille déjà là se ferme d'abord.
    func chooseCafe() {
        guard sheet != nil else { sheet = .choose; return }
        sheet = nil
        Task { try? await Task.sleep(nanoseconds: 500_000_000); if sheet == nil { sheet = .choose } }
    }

    // MARK: Adresses

    func shellRoute(_ url: URL, fromWeb: Bool) {
        guard let path = SitePath.of(url) else { return }
        if case .cafe(let route) = SiteLink(url) { origin[route] = url }
        if case .explore(let wanted?) = SiteLink(url) { filter = wanted }
        if case .map(let wanted?) = SiteLink(url) { filter = wanted; map.refit = true } // le même contexte que sur le site : ses filtres, et ce qu'ils donnent à l'écran
        // « Je suis sur place » (raccourci de l'icône) est un geste, pas une page.
        if !fromWeb, SitePath.page(path) == "/fr/passport", path.contains("scan=1") { return stampHere() }
        let was = nav
        if fromWeb { nav.follow(path, native: isNativeCafe) } else { nav.open(path, native: isNativeCafe) }
        // Une racine rouverte sur une autre adresse (« /fr/carte/?q=… ») : même écran, la page doit y aller.
        if nav.page == was.page, let page = nav.page, nav.address(page) != was.address(page) { stage.show(page, at: nav.address(page)) }
    }

    /// Un lien rendu par une page du site : touché, ouvert par la page, ou une notification que le site relaie (Nav.touch).
    func touched(_ url: URL, byHand: Bool, turn: Int?) {
        switch nav.touch(byHand: byHand, sinceActive: Date().timeIntervalSince(activeAt), from: stage.owner, turn: turn, now: stage.turn) {
        case .stale: Perf.mark("lien périmé")
        case .direct: shellRoute(url, fromWeb: false)
        case .follow: shellRoute(url, fromWeb: true)
        }
    }

    /// Une page du site par-dessus l'écran affiché : À visiter, Moi, le journal, un ticket.
    func visit(_ url: URL) { if let path = SitePath.of(url) { nav.push(site: path) } }

    /// L'écran affiché a changé, d'où que ça vienne : la webview suit.
    func shellMoved(from old: Nav) {
        if nav.tab != old.tab, !opened.contains(nav.tab) { opened.insert(nav.tab) }
        if wish != nil, !stage.following, !nav.signingIn { wish = nil } // l'invité est parti sans se connecter : rien ne se rejouera plus tard
        if nav.page != nil, nav.page != old.page { doubtMembers() } // avant le geste de retour, qui laisse déjà voir la fiche dessous
        if let page = nav.page, page != old.page { stage.show(page, at: nav.address(page)) }
        stage.hush()
        if old.page != nil, nav.page == nil { passport.outdated() } else { passport.shown() } // une page du site a pu changer ce qu'il montre
        if nav.path != old.path || nav.tab != old.tab { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        Debug.dump("nav")
    }

    // MARK: Connexion

    /// La connexion du site, posée sur l'écran d'où l'on vient. Elle revient à cette adresse, l'app la retire de la pile et reprend l'action.
    /// Tampon demandé hors d'une fiche (Accueil, Carte) : la fiche se pose d'abord, dans l'onglet d'où l'on vient ; la reprise se fait sur elle.
    func shellSignIn(_ wanted: Wish) {
        learned(signedIn: false) // session expirée : le départ du membre se règle avant l'intention, qu'il effacerait sinon à l'arrivée de la page
        if case .stamp(let cafe) = wanted { nav.path = Stack.onTop(.cafe(cafe.route), in: nav.path) }
        let back = if case .exchange = wanted { "/fr/boutique/" } else if nav.path.last?.cafe != nil, let cafe = wanted.cafe { cafe.url.path + "/" } else { nav.page.map(nav.address) ?? "/fr/explore/" }
        var login = URLComponents(url: Site.base.appendingPathComponent("fr/connexion/"), resolvingAgainstBaseURL: false)
        login?.queryItems = [URLQueryItem(name: "next", value: back.replacingOccurrences(of: "//", with: "/"))]
        guard let url = login?.url else { return }
        visit(url)
        wish = wanted
    }

    /// Connecté : la connexion a quitté la pile. Le tampon rouvre sa feuille, l'échange la sienne ; le signet, c'est la fiche qui le pose (CafeView).
    func signedInAgain() {
        switch wish {
        case .stamp(let cafe): wish = nil; reopenStamp(cafe)
        case .exchange(let id): wish = nil; Task { await shop.reopen(id) }
        case .favorite, nil: break
        }
    }

    /// Le haut des racines : solde et initiale (GET /api/me/). Route absente (site pas encore à jour) ou muette : rien ne change, le solde reste
    /// celui que la page affiche.
    func readMe() async {
        let life = passport.life, before = woffees
        guard signedIn == true, let answer = await relay("/api/me/"), answer.status == 200, life == passport.life else { return } // tard, d'un autre compte : rien
        let me = answer.body
        learned(signedIn: me["signedIn"] as? Bool)
        guard signedIn == true else { return }
        if let n = me["woffees"] as? Int, n != woffees, woffees == before { woffees = n } // un solde plus récent est arrivé entre-temps : il reste
        if let s = me["initial"] as? String, let first = s.first.map(String.init), first != initial { initial = first }
    }

    /// Les cafés où le membre est déjà passé, pour les ronds Tomate de la Carte (GET /api/me/journal/). Seuls leurs identifiants passent le pont.
    /// nil : pas de réponse, rien ne change.
    func visitedCafes() async -> Set<String>? {
        let out = await call("""
        try { const r = await fetch('/api/me/journal/', { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) }); if (!r.ok) return null; const j = await r.json(); return { ids: (j.cafes || []).map((c) => c.id) }; } catch (e) { return null; }
        """, arguments: [:])
        return (out?["ids"] as? [String]).map(Set.init)
    }

    // MARK: Garder

    private static let key = "wc.v3.resume"
    func keep(top: String?) {
        if let page = nav.page, page == stage.owner, let y = web.webView?.scrollView.contentOffset.y { stage.ys[page.id] = Double(y) }
        let saved = Resume(nav: nav, filter: filter, top: top, ys: stage.ys, savedAt: Date(), map: map.context).clean // ni jeton ni membre sur le disque
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.key)
    }
    /// Rend la rangée d'Accueil à remettre en haut.
    func restore() -> String? {
        guard let data = UserDefaults.standard.data(forKey: Self.key) else { return nil }
        guard let read = try? JSONDecoder().decode(Resume.self, from: data) else { UserDefaults.standard.removeObject(forKey: Self.key); return nil }
        UserDefaults.standard.set(try? JSONEncoder().encode(read.clean), forKey: Self.key) // un état écrit par une version d'avant pouvait garder un jeton
        let saved = read.at(Date())
        if !routed { opened.insert(saved.nav.tab); stage.ys = saved.ys; nav = saved.nav } // un lien a déjà décidé de l'écran…
        else if !filter.isEmpty { return nil } // … et peut-être des cafés à montrer
        filter = saved.filter
        map.restore(saved.map)
        return saved.top
    }
}
