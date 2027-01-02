import CryptoKit
import Foundation

// La navigation de la V3, sans interface : quatre onglets, une pile chacun, et ce que veut dire une adresse du site.
// Prouvée en ligne de commande (mobile/ios/tests/nav-test.swift). L'écran, lui, est dans App/Shell/.

enum AppTab: String, Codable, CaseIterable {
    case home, map, passport, shop
    var title: String { switch self { case .home: "Accueil"; case .map: "Carte"; case .passport: "Passeport"; case .shop: "Boutique" } }
}

/// Une adresse du site, sans son origine : « /fr/carte/?q=matcha ».
enum SitePath {
    /// nil : ce n'est pas une page du site. Même frontière que la webview : https, l'hôte exact, le même port, sans identifiants.
    static func of(_ url: URL) -> String? {
        guard url.scheme == "https", url.host == Site.base.host, url.port == Site.base.port, url.user == nil, !url.path.hasPrefix("//") else { return nil }
        let c = URLComponents(url: url, resolvingAgainstBaseURL: true)
        guard let c else { return nil }
        let path = c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath
        let query = c.percentEncodedQuery.map { "?" + $0 } ?? "", anchor = c.percentEncodedFragment.map { "#" + $0 } ?? ""
        return path + query + anchor
    }
    static func url(_ path: String) -> URL { URL(string: Site.base.absoluteString + path) ?? Site.base }
    /// La page, sans ce qui la règle (`?`, `#`) ni sa barre finale.
    static func page(_ path: String) -> String { let p = path.prefix { $0 != "?" && $0 != "#" }; return p.count > 1 && p.hasSuffix("/") ? String(p.dropLast()) : String(p) }
    /// Ce que le site distingue : l'ancre ne change pas de page.
    static func sansAncre(_ path: String) -> String { let p = path.prefix { $0 != "#" }, q = p.drop { $0 != "?" }; return page(String(p)) + q }
    /// La connexion et ses allers-retours (lien magique, Google).
    static func isLogin(_ path: String) -> Bool { page(path) == "/fr/connexion" || path.hasPrefix("/api/auth/") }
    /// Ce qui ne s'écrit jamais sur le disque : une adresse qui porte un jeton (connexion, désabonnement), qui nomme un membre, ou qui dit quelque
    /// chose de celui-ci : les sous-pages du passeport (`?cafe=`, `#bon-…`), celles de Moi (`?ami=`), un ticket de visite.
    static func isPrivate(_ path: String) -> Bool {
        isLogin(path) || page(path) == "/fr/desabonnement" || ["/fr/membres/", "/fr/passport/", "/fr/profil/"].contains { page(path).hasPrefix($0) }
            || path.contains("ticket=") || path.contains("visite=")
    }
    /// La fiche que nomme une adresse, quels que soient ses paramètres : ils demandent un geste dessus (CafeAsk), jamais une autre page.
    static func cafe(_ path: String) -> CafeRoute? { if case .cafe(let r) = SiteLink(url(page(path) + "/")) { return r } else { return nil } }
    /// L'onglet dont cette adresse est la racine.
    static func root(_ path: String) -> AppTab? {
        let p = page(path)
        if p == "/fr" { return .home }
        if p.split(separator: "/").count == 3, case .explore = SiteLink(url(path)) { return .home } // une ville, filtrée
        if p == "/fr/explore" || p == "/fr/carte" { return SiteLink(url(String(path.prefix { $0 != "#" }))) == .web ? nil : p == "/fr/carte" ? .map : .home }
        if p == "/fr/passport" { return PassportScreen(path) == nil ? .passport : nil } // une ancre de l'ancien passeport mène à son écran
        if p == "/fr/boutique" { return ShopScreen(site: path) == nil ? .shop : nil } // « ?echange= » : le bon obtenu
        return nil
    }
    /// Dans l'onglet Accueil, tous les cafés et leurs filtres : /fr/explore/ ou une ville filtrée. La couverture, elle, est /fr/.
    static func catalogue(_ path: String) -> Bool { page(path) != "/fr" && root(path) == .home }
    /// Les ancres de l'ancien passeport qui mènent à une page du site : autant y aller tout droit (passport.astro).
    static func current(_ path: String) -> String {
        guard page(path) == "/fr/passport" else { return path }
        switch path.drop(while: { $0 != "#" }) {
        case "#woffees", "#releve": return "/fr/passport/portefeuille/" + path.drop { $0 != "#" }
        case "#couverture", "#identite": return "/fr/passport/document/" + path.drop { $0 != "#" }
        default: return path
        }
    }
}

extension MeScreen {
    /// L'écran natif d'une adresse, quels que soient ses paramètres et son ancre ; dans les réglages, elle choisit l'écran.
    init?(site path: String) {
        if SitePath.page(path) == "/fr/profil/parametres" {
            self = switch path.drop(while: { $0 != "#" }) { case "#identite": .identity; case "#bloques": .blocked; case "#prefs": .reminders; default: .settings }
            return
        }
        // `?ami=envoyee`, `?retrait=ok` : le site rend compte d'un geste fait chez lui. L'écran se relit, l'adresse n'annonce rien.
        guard path.hasPrefix("/fr/"), ShopScreen(site: path) == nil, let s = Self.allCases.first(where: { SitePath.page($0.rawValue) == SitePath.page(path) }) else { return nil }
        self = s
    }
}

extension ShopScreen {
    /// Les bons du portefeuille, ou l'un d'eux. Le reste du portefeuille est MeScreen.woffees.
    init?(site path: String) {
        var anchor = path.drop { $0 != "#" }.dropFirst()
        if SitePath.page(path) == "/fr/boutique" { // le site y revient après un échange : « ?echange=<id> »
            guard let got = URLComponents(string: path)?.queryItems?.first(where: { $0.name == "echange" })?.value else { return nil }
            anchor = "bon-\(got)"
        } else if SitePath.page(path) != "/fr/passport/portefeuille" { return nil }
        if anchor.hasPrefix("bon-") {
            let id = anchor.dropFirst(4) // il entre dans l'adresse d'une lecture : lettres, chiffres et tirets
            guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
            self = .bon(String(id))
        } else if anchor == "bons" { self = .bons } else { return nil }
    }
    var site: String { switch self { case .bons: "/fr/passport/portefeuille/#bons"; case .bon(let id): "/fr/passport/portefeuille/#bon-\(id)" } }
}

extension Screen {
    /// L'écran natif qui remplace une page du site, s'il y en a un.
    init?(site path: String) {
        if let s = MeScreen(site: path) { self = .me(s) } else if let s = ShopScreen(site: path) { self = .shop(s) } else if let s = PassportScreen(path) { self = .passport(s) } else if let s = ClubScreen(path) { self = .club(s) } else { return nil }
    }
    /// L'adresse du site que cet écran remplace.
    var site: String? { switch self { case .me(let s): s.rawValue; case .shop(let s): s.site; case .cafe, .list, .catalogue, .web, .passport, .club: nil } }
    /// Il montre ce qui est au membre, nomme quelqu'un, ou dépend de qui est connecté.
    var isMembers: Bool {
        switch self {
        case .cafe, .list, .catalogue, .web, .club(.text), .club(.city), .club(.theme), .club(.openDay): false
        case .me, .shop, .passport, .club: true
        }
    }
}

struct Nav: Codable, Equatable {
    private(set) var tab = AppTab.home
    private var stacks: [AppTab: [Screen]] = [:]
    /// Où en est chaque page du site ouverte : son adresse du moment (filtres, vue).
    fileprivate(set) var at: [Int: String] = [:]
    private var next = 1

    // MARK: Lire

    /// La pile de l'onglet affiché. L'écrire (retour du système, NavigationLink) oublie les pages qui en sont sorties.
    var path: [Screen] { get { self[tab] } set { self[tab] = newValue } }
    subscript(_ t: AppTab) -> [Screen] {
        get { stacks[t] ?? [] }
        set { stacks[t] = newValue; let kept = Set(pages.map(\.id)); at = at.filter { kept.contains($0.key) } }
    }
    /// Toutes les pages du site ouvertes, racines comprises.
    var pages: [WebPage] { AppTab.allCases.flatMap(pages(in:)) }
    func pages(in t: AppTab) -> [WebPage] { self[t].compactMap(Self.web) }
    /// Le membre a changé : dans les autres onglets, ses pages s'en vont et ce qui était dessus aussi. L'écran affiché reste.
    mutating func dropOthersPages() { for t in AppTab.allCases where t != tab { self[t] = Array(self[t].prefix { !$0.isMembers && Self.web($0) == nil }) } }
    /// La page du site affichée ; nil : l'écran du dessus est natif.
    var page: WebPage? { path.last.flatMap(Self.web) }
    func address(_ page: WebPage) -> String { at[page.id] ?? page.path }
    private static func web(_ s: Screen) -> WebPage? { if case .web(let p) = s { return p } else { return nil } }

    /// Cette adresse est-elle celle de cet écran ? `screen` nil : la racine de l'onglet.
    private func shows(_ screen: Screen?, _ path: String, in t: AppTab) -> Bool {
        switch screen {
        case .web(let p): return SitePath.page(address(p)) == SitePath.page(path)
        case .cafe(let r): return SitePath.cafe(path) == r
        case .list: return false
        case .catalogue: return t == .home && SitePath.catalogue(path)
        case .me, .shop: return Screen(site: path) == screen
        case .passport(let s): return s.same(as: PassportScreen(path))
        case .club(let s): return s.same(as: ClubScreen(path))
        case nil: return SitePath.root(path) == t && !SitePath.catalogue(path)
        }
    }

    // MARK: Gestes

    enum Tapped: Equatable { case switched, popped, top }
    /// Un onglet touché : on y va, tel qu'on l'a laissé. Déjà dessus : retour à sa racine, puis en haut.
    mutating func tap(_ t: AppTab) -> Tapped {
        if t != tab { tab = t; return .switched }
        if !path.isEmpty { path = []; return .popped }
        return .top
    }

    mutating func push(_ screen: Screen) { if path.last != screen { path.append(screen) } }
    /// Une adresse du site, à l'écran natif qui la remplace s'il y en a un.
    mutating func push(site path: String) { if let own = Screen(site: path) { push(own) } else { self.path.append(newPage(path)) } }
    private mutating func newPage(_ path: String) -> Screen { defer { next += 1 }; return .web(WebPage(id: next, path: path)) }

    /// Un lien touché dans l'app ou dans une page du site. `native` : ce café a une fiche native.
    /// L'écran d'où l'on vient est juste dessous : on y revient, on ne l'empile pas une seconde fois. La racine d'un onglet s'ouvre dans son onglet.
    mutating func follow(_ path: String, native: (CafeRoute) -> Bool) {
        let path = SitePath.current(path)
        if let t = SitePath.root(path) { return arrive(t, path) }
        if !self.path.isEmpty, shows(self.path.dropLast().last, path, in: tab) { self.path.removeLast(); refilter(path); return }
        if let r = SitePath.cafe(path), native(r) { push(.cafe(r)) } else if !shows(self.path.last, path, in: tab) { push(site: path) } else { refilter(path) }
    }
    /// L'écran déjà là, demandé avec d'autres filtres (« ?filtre=a-gagner ») : les siens cèdent la place. Une adresse nue les garde.
    private mutating func refilter(_ path: String) {
        if path.contains("?"), case .passport(let now) = self.path.last, let asked = PassportScreen(path), asked != now { self.path[self.path.count - 1] = .passport(asked) }
        if path.contains("?") || path.contains("#"), case .club(let now) = self.path.last, let asked = ClubScreen(path), asked != now { self.path[self.path.count - 1] = .club(asked) }
    }

    private mutating func arrive(_ t: AppTab, _ path: String) {
        tab = t
        self[t] = SitePath.catalogue(path) ? [.catalogue] : [] // Explorer du site : tous les cafés, l'Accueil dessous
    }

    /// Un lien reçu de l'extérieur (lien universel, raccourci, notification, widget) : le bon onglet, le bon parent, rien d'empilé sur ce qu'on
    /// regardait. Moi, la connexion et les pages sans onglet s'ouvrent dans l'onglet affiché.
    mutating func open(_ path: String, native: (CafeRoute) -> Bool) {
        let path = SitePath.current(path)
        if let r = SitePath.cafe(path), native(r) {
            tab = .home
            self[.home] = [.cafe(r)]
            return
        }
        // Le lien reçu par e-mail finit une connexion commencée ici : il prend la place de la page de connexion, l'écran d'origine reste dessous.
        if SitePath.isLogin(path) {
            if let page, !self.path.isEmpty, SitePath.isLogin(address(page)) { at[page.id] = path } else { push(site: path) }
            return
        }
        if let t = SitePath.root(path) { return arrive(t, path) }
        let (home, parents) = Self.place(path)
        let t = home ?? tab
        tab = t
        self[t] = []
        for p in parents + [path] { push(site: p) }
    }

    /// L'onglet et les parents d'une page ouverte sans provenance (table des routes, issue 219). `tab` nil : l'onglet affiché.
    static func place(_ path: String) -> (tab: AppTab?, parents: [String]) {
        let p = SitePath.page(path).split(separator: "/").map(String.init)
        guard p.first == "fr", p.count > 1 else { return (p.count == 1 ? .home : nil, []) }
        switch p[1] {
        case "carte": return (.map, [])
        case "boutique", "passport": // les bons se retrouvent depuis la Boutique, un bon depuis « Mes bons »
            switch ShopScreen(site: path) { case .bons: return (.shop, []); case .bon: return (.shop, [ShopScreen.bons.site]); case nil: return (p[1] == "boutique" ? .shop : .passport, []) }
        case "profil": return (nil, p.count > 2 ? ["/fr/profil/"] + (p[2] == "gestion" && p.count > 3 ? ["/fr/profil/gestion/"] : []) : [])
        case "proprietaire": return (nil, ["/fr/profil/"] + (p.count > 2 ? ["/fr/proprietaire/"] : []))
        case "conditions", "confidentialite", "mentions-legales", "methode", "contribuer", "desabonnement": return (nil, ["/fr/profil/"])
        case "connexion", "classement", "favorites", "membres": return (nil, [])
        default: return (.home, []) // pays, ville, quartier, thème
        }
    }

    // MARK: Ce que la page fait d'elle-même

    enum Moved: Equatable { case same, popped, pushed, replaced }
    /// La page affichée a changé d'adresse sans que l'app le demande : filtre, vue, formulaire, connexion réussie, script du site.
    /// `pushed` : une vraie navigation (pas un remplacement ni une redirection).
    mutating func moved(_ page: WebPage, to path: String, pushed: Bool, native: (CafeRoute) -> Bool) -> Moved {
        let old = address(page)
        // Passage corrigé sur le site : le journal natif, juste dessous, reprend.
        if page == self.page, PassportScreen(old) == nil, PassportScreen(path) != nil, shows(self.path.dropLast().last, path, in: tab) { self.path.removeLast(); return .popped }
        if SitePath.page(old) == SitePath.page(path) { if old != path { at[page.id] = path }; return .same }
        guard page == self.page else { at[page.id] = path; return .same } // elle n'est plus à l'écran : rien ne bouge sous les yeux
        // Connecté, ou revenu en arrière par la page : l'écran d'origine est juste dessous.
        if !self.path.isEmpty, shows(self.path.dropLast().last, path, in: tab) { self.path.removeLast(); return .popped }
        // Connecté depuis le Passeport : le site rend son journal, qui n'attribue rien à l'ouverture ; l'écran natif reprend (AppRouter.passportSignIn).
        if SitePath.isLogin(old), tab == .passport, PassportScreen(path) != nil { self.path.removeLast(); return .popped }
        // Connecté depuis le relevé ou un bon, dont l'adresse a pu perdre son ancre en route (lien par e-mail, Google) : c'est la même page.
        if SitePath.isLogin(old), let from = self.path.dropLast().last?.site, SitePath.page(from) == SitePath.page(path) { self.path.removeLast(); return .popped }
        // Connecté depuis l'Accueil ou le catalogue : le site rend l'un ou l'autre selon le lien ; celui d'où l'on vient reprend.
        if SitePath.isLogin(old), tab == .home, SitePath.root(path) == .home, let last = self.path.indices.last, last == 0 || self.path[last - 1] == .catalogue { self.path.removeLast(); return .popped }
        // Déconnecté, ou envoyé sur une racine : l'onglet de cette racine, et rien ne reste de la pile qu'on quitte. Une connexion n'emporte qu'elle.
        if let t = SitePath.root(path) {
            self.path = SitePath.isLogin(old) ? self.path.dropLast() : []
            arrive(t, path)
            return .replaced
        }
        let own: Screen? = if let r = SitePath.cafe(path), native(r) { .cafe(r) } else { Screen(site: path) }
        if self.path.isEmpty || (pushed && !SitePath.isLogin(old)) { // la racine d'un onglet ne devient jamais une autre page
            if let own { push(own) } else { push(site: path) }
            return .pushed
        }
        if let own { self.path[self.path.count - 1] = own } else { at[page.id] = path }
        return .replaced
    }
}

extension Nav {
    /// La page affichée est une connexion en cours : ce qu'on voulait faire avant attend encore.
    var signingIn: Bool { page.map { SitePath.isLogin(address($0)) } ?? false }
    /// Ce qui peut s'écrire sur le disque : sans les pages privées, d'origine ou du moment.
    var saved: Nav {
        var n = self
        for t in AppTab.allCases {
            n[t] = n[t].compactMap {
                switch $0 {
                case .web(let p) where SitePath.isPrivate(p.path) || SitePath.isPrivate(address(p)): nil
                case .shop(.bon): nil
                case .club where $0.isMembers: nil
                case .passport(let s): .passport(s.bare)
                default: $0
                }
            }
        }
        n.at = n.at.filter { !SitePath.isPrivate($0.value) }
        return n
    }
    /// Un lien touché dans la page `from`. L'app numérote chaque arrivée sur une page ; un lien d'un numéro passé, ou d'une page qui n'est plus à l'écran,
    /// est un toucher auquel le membre a renoncé. `turn` nil : la page vient de charger et ne connaît pas encore son numéro.
    func heeds(linkFrom from: WebPage?, turn: Int?, now: Int) -> Bool { from != nil && page == from && (turn ?? now) == now }

    enum Touch: Equatable { case follow, direct, stale }
    /// Ce que vaut un lien rendu par la page `from`. Au doigt : suivi, ou oublié si le membre est déjà ailleurs. Sans doigt, dans les deux secondes d'un
    /// retour dans l'app ou d'une page qui n'est pas à l'écran, c'est une notification que le site relaie : un lien direct, jamais ignoré.
    func touch(byHand: Bool, sinceActive: TimeInterval, from: WebPage?, turn: Int?, now: Int) -> Touch {
        if byHand { return heeds(linkFrom: from, turn: turn, now: now) ? .follow : .stale }
        return sinceActive <= 2 || from == nil || page != from ? .direct : .follow
    }
}

/// Ce qu'une adresse de fiche demande en plus de l'ouvrir. Le tampon ouvre sa feuille : il ne se pose jamais seul, et un QR n'y change rien.
enum CafeAsk: Equatable {
    case stamp, reviews, tab(FicheTab)
    init?(_ path: String) {
        guard SitePath.cafe(path) != nil, let c = URLComponents(string: path) else { return nil }
        let q = { (k: String) in c.queryItems?.first { $0.name == k }?.value }
        if q("tampon") == "1" || q("scan") == "1" { self = .stamp }
        else if ["visite", "ticket", "souvenirs"].contains(where: { q($0) != nil }) { self = .tab(.journal) } // le geste est déjà fait : le passage s'y lit
        else if c.fragment?.hasPrefix("avis") == true { self = .reviews }
        else if let tab = q("vue").flatMap(FicheTab.init) { self = .tab(tab) }
        else { return nil }
    }
}

/// Le café dont on parle.
struct Spot: Hashable { let id, name: String }

/// Une feuille d'écriture (App/Write/) : un geste sur l'écran affiché, jamais un écran de la pile.
enum Writing: Hashable {
    case visit(String), review(Spot), about(Spot, review: String, author: String), propose(cafe: String?, kind: String?, day: Int?)
    var id: String {
        switch self {
        case .visit(let v): "passage-\(v)"
        case .review(let s): "avis-\(s.id)"
        case .about(_, let r, _): "avis-de-\(r)"
        case .propose(let c, let k, _): "proposer-\(c ?? "")-\(k ?? "")"
        }
    }
    /// L'adresse du site que cette feuille remplace.
    init?(_ path: String) {
        guard let items = URLComponents(string: path).map({ $0.queryItems ?? [] }) else { return nil }
        let q = { (k: String) in items.first { $0.name == k }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        switch SitePath.page(path) {
        case "/fr/contribuer":
            let cafe = q("cafe")
            self = .propose(cafe: cafe, kind: cafe == nil ? "new_place" : q("type").flatMap { $0 == "new_place" ? nil : $0 }, day: q("jour").flatMap(Int.init).flatMap { 0...6 ~= $0 ? $0 : nil })
        case "/fr/passport/journal":
            guard let id = q("passage") else { return nil }
            self = .visit(id)
        default: return nil
        }
    }
}

/// Ce qu'un invité voulait faire quand la connexion s'est ouverte : repris à son retour, sur l'écran d'où il venait.
enum Wish: Equatable {
    case stamp(Cafe), favorite(Cafe), write(Writing)
    /// L'échange choisi à la Boutique, par son identifiant public : sa feuille se rouvre, et se confirme de nouveau.
    case exchange(String)
    var cafe: Cafe? { switch self { case .stamp(let c), .favorite(let c): c; case .exchange, .write: nil } }
    static func == (a: Wish, b: Wish) -> Bool {
        switch (a, b) { case (.stamp(let x), .stamp(let y)), (.favorite(let x), .favorite(let y)): x.id == y.id; case (.exchange(let x), .exchange(let y)): x == y; case (.write(let x), .write(let y)): x == y; default: false }
    }
}
extension Wish? {
    /// Une seule fiche obtient l'intention, même si deux l'attendent.
    mutating func take(_ wanted: Wish) -> Bool { guard self == wanted else { return false }; self = nil; return true }
}

/// Qui est connecté, tel que le site le dit. Une réponse qui manque (panne, session illisible) n'est pas une déconnexion.
struct Account: Equatable {
    /// nil : le site ne l'a pas dit. Faux : invité.
    var signedIn: Bool?
    /// Un repère du compte, en mémoire seulement : jamais écrit ni journalisé.
    var who: String?
    /// Son empreinte : ce qui s'écrit sur le téléphone à sa place, pour savoir à qui est une copie.
    static func mark(_ who: String) -> String { SHA256.hash(data: Data(who.utf8)).map { String(format: "%02x", $0) }.joined() }
    /// Vrai : le membre d'avant est parti (déconnexion, autre compte), rien de lui ne doit rester à l'écran.
    mutating func learn(signedIn now: Bool?, who id: String? = nil) -> Bool {
        guard let now else { return false }
        let gone = signedIn == true && (!now || (who != nil && id != nil && who != id))
        signedIn = now
        who = now ? id ?? who : nil
        return gone
    }
}

/// Une feuille ne s'ouvre qu'une fois l'écran réellement libre : demandée pendant une fermeture, iOS l'oublie ; sous une photo en grand, on ne la voit pas.
/// Ici, ce qui couvre l'écran, chacun son identifiant, fermeture comprise, et la seule demande qui attend : la dernière reçue.
struct Covers {
    typealias Act = () -> Void
    /// La feuille du routeur, et ce qu'iOS finit de fermer sans que personne ne l'ait déclaré (une alerte).
    static let sheet = "feuille", leaving = "départ"
    /// `now` : l'écran est libre. `wait` : elle attend, et voici comment fermer ce qui couvre. `held` : elle attend qu'un formulaire commencé se ferme.
    enum Answer { case now, wait([Act]), held }
    private var up: [(id: String, keeps: Bool, close: Act)] = []
    private var next: (act: Act, own: Bool, first: Bool)?
    private var after: [(id: String, act: Act)] = []

    func has(_ id: String) -> Bool { up.contains { $0.id == id } }
    mutating func opened(_ id: String, keeps: Bool = false, close: @escaping Act = {}) {
        up.removeAll { $0.id == id }
        up.append((id, keeps, close))
    }
    /// Un texte non envoyé commence, ou part. Rien pour un écran déjà parti : il ne reviendrait plus se fermer.
    mutating func keeps(_ id: String, _ on: Bool) { if let i = up.firstIndex(where: { $0.id == id }) { up[i].keeps = on } }
    /// `own` : la demande est au membre, et part avec lui. `first` : « Compte ouvert », que seule une autre annonce remplace.
    mutating func ask(own: Bool = false, first: Bool = false, _ act: @escaping Act) -> Answer {
        guard !up.isEmpty else { return .now }
        if next?.first != true || first { next = (act, own, first) }
        return up.contains { $0.keeps } ? .held : .wait(up.reversed().map(\.close))
    }
    /// `act` dès que cet écran est parti, quoi qu'il reste.
    mutating func once(_ id: String, _ act: @escaping Act) { after.append((id, act)) }
    /// Fermé pour de bon, par l'app ou au doigt : ce qu'il faut faire maintenant, une seule fois.
    mutating func closed(_ id: String) -> [Act] {
        up.removeAll { $0.id == id }
        var acts = after.filter { $0.id == id }.map(\.act)
        after.removeAll { $0.id == id }
        if up.isEmpty, let next { acts.append(next.act); self.next = nil }
        return acts
    }
    /// Un autre membre, ou plus personne.
    mutating func forget() { if next?.own == true { next = nil } }
}

/// Une feuille du routeur. `own` : ce qu'elle montre est au membre.
protocol RouterSheet: Identifiable where ID == String { var own: Bool { get } }
/// Ce que fait le routeur de `Covers`, le même dans l'app et dans les tests.
@MainActor protocol Presenter: AnyObject {
    associatedtype Sheet: RouterSheet
    var sheet: Sheet? { get set }
    var covers: Covers { get set }
    /// iOS finit-il de fermer quelque chose que personne n'a déclaré ? Vrai : `done` sera appelé.
    func leaving(_ done: @escaping @MainActor () -> Void) -> Bool
}
extension Presenter {
    func uncovered(_ id: String) { let acts = covers.closed(id); acts.forEach { $0() } }
    /// `then` une fois l'écran libre : tout de suite si rien n'y était ; sinon ce qui le couvre se ferme, sauf un formulaire commencé, qu'on attend.
    func afterClose(own: Bool = false, first: Bool = false, _ then: @escaping () -> Void) {
        switch covers.ask(own: own, first: first, then) {
        case .held: break
        case .wait(let close): sheet = nil; close.forEach { $0() }
        case .now:
            sheet = nil
            guard leaving({ [weak self] in self?.uncovered(Covers.leaving) }) else { return then() }
            covers.opened(Covers.leaving)
            _ = covers.ask(own: own, first: first, then)
        }
    }
    /// Ouvre une feuille dès que l'écran est libre. Le même identifiant change de contenu sur place.
    func show(_ next: Sheet) {
        if sheet?.id == next.id { sheet = next } else { afterClose(own: next.own) { [weak self] in self?.sheet = next } }
    }
    /// Ferme la feuille du routeur et attend qu'elle soit partie. Pas le reste : un formulaire gardé dessous ne bloque personne.
    func closeSheet() async {
        sheet = nil
        if covers.has(Covers.sheet) { await withCheckedContinuation { c in covers.once(Covers.sheet) { c.resume() } } }
    }
}

/// Ce que l'app retrouve à son retour. Reprise (moins d'une demi-heure) : tout, comme si elle ne s'était jamais arrêtée. Lancement ordinaire :
/// Accueil, à sa racine, avec la recherche, les filtres et la position qu'on y avait.
struct Resume: Codable {
    static let window: TimeInterval = 30 * 60
    var nav: Nav
    var filter: ExploreFilter
    /// La rangée en haut d'Accueil, et le défilement de chaque page du site.
    var top: String?
    var ys: [Int: Double]
    var savedAt: Date
    /// La Carte : seulement pour une reprise.
    var map: MapContext?

    func at(_ now: Date) -> Resume {
        guard now.timeIntervalSince(savedAt) >= Self.window else { return clean }
        return Resume(nav: Nav(), filter: filter.saved, top: top, ys: [:], savedAt: savedAt)
    }
    /// La seule forme écrite.
    var clean: Resume {
        let nav = nav.saved, kept = Set(nav.pages.map(\.id))
        return Resume(nav: nav, filter: filter.saved, top: top, ys: ys.filter { kept.contains($0.key) }, savedAt: savedAt, map: map?.saved)
    }
}

/// Les pieds d'écran affichés, par onglet, et leur hauteur. Par identifiant : un écran annoncé deux fois, ou parti deux fois, ne fausse rien.
struct Feet {
    private var heights: [AppTab: [UUID: Double]] = [:]
    func on(_ tab: AppTab) -> Bool { heights[tab]?.isEmpty == false }
    func height(_ tab: AppTab) -> Double { heights[tab]?.values.max() ?? 0 }
    func height(_ id: UUID, _ tab: AppTab) -> Double { heights[tab]?[id] ?? 0 }
    /// Zéro : parti, ou sans action.
    mutating func set(_ id: UUID, _ tab: AppTab, _ height: Double) { heights[tab, default: [:]][id] = height > 0 ? height : nil }
}
