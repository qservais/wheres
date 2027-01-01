import SwiftUI

/// La V3 : les gestes de la navigation. Les règles sont dans Nav (Shared/Nav.swift), prouvées sans simulateur.
extension AppRouter {
    /// Sous un pays du guide, une adresse de cette forme est toujours un café (SiteLink) : dans la liste ou non, sa fiche se lit par son détail.
    func isNativeCafe(_ r: CafeRoute) -> Bool { true }

    // MARK: Onglets et tampon

    func choose(_ tab: AppTab) {
        Perf.mark("onglet \(tab.title)")
        Haptic.choice()
        if nav.tap(tab) == .top { dock.open(); toTop += 1 }
    }

    /// La pastille lâchée sur un autre onglet : elle a déjà dit son arrivée sous le doigt. Lâchée sur le sien, rien ne se dépile.
    func slide(to tab: AppTab) {
        guard tab != nav.tab else { return }
        Perf.mark("onglet \(tab.title)")
        _ = nav.tap(tab)
    }

    /// Le tampon de la barre : une action, sur place. Sur une fiche, son café ; ailleurs, les cafés à portée ou le choix du café.
    func stampHere() {
        if case .cafe(let route) = StampTarget.resolve(top: path.last, status: { self.cafe($0)?.status }), let cafe = cafe(route) { return stamp(cafe) }
        Haptic.action()
        stampNearby()
    }

    /// Le choix du café, par-dessus l'écran affiché. Une feuille déjà là se ferme d'abord.
    func chooseCafe() { show(.choose) }

    // MARK: Adresses

    func shellRoute(_ url: URL, fromWeb: Bool) {
        guard let path = SitePath.of(url) else { return }
        // Ce qui couvre l'écran part d'abord : une page ouverte sous une photo ou sous le comptoir ne se verrait pas. Un envoi en cours et son ticket gardent leur
        // feuille, comme un texte commencé : la demande attend qu'on la ferme.
        afterClose { self.follow(url, path, fromWeb: fromWeb) }
    }
    private func follow(_ url: URL, _ path: String, fromWeb: Bool) {
        if let login = LoginLink(path) { return openLogin(login, follow: true) }
        if let what = Writing(path) { return write(what) }
        if let route = SitePath.cafe(path) { origin[route] = url; asked = CafeAsk(path).map { Asked(route: route, what: $0) } }
        accueil.follow(URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems?.first { $0.name == "ville" }?.value)
        if case .explore(let wanted?) = SiteLink(url) { filter = wanted }
        if SitePath.root(path) == .home || SitePath.root(path) == .map, let note = SiteLink.unserved(url) { say(note) }
        if case .map(let wanted?) = SiteLink(url) { filter = wanted; map.refit = true } // le même contexte que sur le site : ses filtres, et ce qu'ils donnent à l'écran
        // « Je suis sur place » (raccourci de l'icône) est un geste, pas une page.
        if !fromWeb, SitePath.page(path) == "/fr/passport", path.contains("scan=1") { return stampHere() }
        if fromWeb { nav.follow(path, native: isNativeCafe) } else { nav.open(path, native: isNativeCafe) }
    }

    /// Un lien rendu par une page du site : touché, ouvert par la page, ou une notification que le site relaie (Nav.touch).
    func touched(_ url: URL, byHand: Bool, turn: Int?) {
        switch nav.touch(byHand: byHand, sinceActive: Date().timeIntervalSince(activeAt), from: stage.owner, turn: turn, now: stage.turn) {
        case .stale: Perf.mark("lien périmé")
        case .direct: shellRoute(url, fromWeb: false)
        case .follow: shellRoute(url, fromWeb: true)
        }
    }

    /// Un lien du site touché dans un écran natif. Même chemin que les autres : une racine d'onglet, une fiche ou une page peut s'y trouver.
    func visit(_ url: URL) { shellRoute(url, fromWeb: true) }

    /// L'écran affiché a changé, d'où que ça vienne : la webview suit.
    func shellMoved(from old: Nav) {
        if nav.tab != old.tab, !opened.contains(nav.tab) { opened.insert(nav.tab) }
        if wish != nil, !stage.following, !nav.signingIn { wish = nil } // l'invité est parti sans se connecter : rien ne se rejouera plus tard
        if nav.page != nil, nav.page != old.page { doubtMembers() } // avant le geste de retour, qui laisse déjà voir la fiche dessous
        if old.page != nil, nav.page == nil { passport.outdated() } else { passport.shown() } // une page du site a pu changer ce qu'il montre
        if nav.path != old.path || nav.tab != old.tab { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        Debug.dump("nav")
    }

    // MARK: Connexion

    /// La connexion, posée sur l'écran d'où l'on vient ; l'action reprend dessus (signedInAgain).
    /// Tampon demandé hors d'une fiche (Accueil, Carte) : la feuille monte seule, son café gardé dans l'intention ; celle du tampon la remplace.
    /// L'app fermée pendant qu'il lit son code dans Mail : `keep` a posé la fiche de ce café, elle revient.
    func shellSignIn(_ wanted: Wish) {
        learned(signedIn: false) // session expirée : le départ du membre se règle avant l'intention, qu'il effacerait sinon à l'arrivée de la page
        openLogin(.sheet(next: nil), follow: false)
        wish = wanted
    }

    /// Connecté. Le tampon rouvre sa feuille, l'échange la sienne ; le signet, c'est la fiche qui le pose (CafeView).
    func signedInAgain() {
        switch wish {
        case .stamp(let cafe): wish = nil; reopenStamp(cafe)
        case .exchange(let id): wish = nil; Task { await shop.reopen(id) }
        case .write(let what): wish = nil; write(what, again: true)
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
        // Celle du nom public, comme sur le site ; `null` : pas de nom, la casquette. Un site d'avant ce champ ne donne que `initial`.
        if let s = me["headerInitial"] is NSNull ? "" : me["headerInitial"] as? String ?? me["initial"] as? String, String(s.prefix(1)) != initial { initial = String(s.prefix(1)) }
    }

    /// Le Passeport et la Boutique se lisent d'avance, une fois par membre : ouverts, ils ont déjà leur page. Une lecture seulement : ni demande de
    /// sticker, ni échange.
    func prime() {
        guard signedIn == true, primed != passport.life else { return }
        primed = passport.life
        passport.ahead()
        Task { await shop.ahead() }
    }

    /// Les cafés où le membre est déjà passé, pour les ronds Tomate de la Carte (GET /api/me/journal/). Seuls leurs identifiants passent le pont.
    /// nil : pas de réponse, ou le membre a changé entre-temps ; rien ne change.
    func visitedCafes() async -> Set<String>? {
        let life = passport.life
        let out = await call("""
        try { const r = await fetch('/api/me/journal/', { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) }); if (!r.ok) return null; const j = await r.json(); return { ids: (j.cafes || []).map((c) => c.id) }; } catch (e) { return null; }
        """, arguments: [:])
        guard life == passport.life else { return nil }
        return (out?["ids"] as? [String]).map(Set.init)
    }

    // MARK: Garder

    private static let key = "wc.v3.resume"
    func keep(top: String?) {
        if let page = nav.page, page == stage.owner, let y = web.webView?.scrollView.contentOffset.y { stage.ys[page.id] = Double(y) }
        var nav = nav
        if case .stamp(let cafe) = wish { nav.path = Stack.onTop(.cafe(cafe.route), in: nav.path) } // l'intention ne s'écrit pas, son café si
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
