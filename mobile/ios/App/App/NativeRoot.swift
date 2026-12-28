import Capacitor
import CoreLocation
import Network
import os
import SwiftUI
import WebKit

/// Qui est à l'écran : Explorer et la fiche en natif, ou la webview pour le reste du site (issue 219, premier lot).
/// Une seule barre à la fois : la barre native avec les écrans natifs, le grain du site avec la webview.
@MainActor
final class AppRouter: NSObject, ObservableObject, Presenter, WKScriptMessageHandler {
    /// Retour arrière : `WCNativeExplorer` à faux (Info.plist, ou `-WCNativeExplorer NO` au lancement) rend le démarrage dans la webview seule.
    nonisolated static let isNative: Bool = {
        let key = "WCNativeExplorer"
        if UserDefaults.standard.object(forKey: key) != nil { return UserDefaults.standard.bool(forKey: key) }
        return Bundle.main.object(forInfoDictionaryKey: key) as? Bool ?? true
    }()
    /// Retour arrière du tampon natif : `WCNativeStamp` à faux (Info.plist, ou `-WCNativeStamp NO`) rend à « Tamponner » le chemin du site.
    nonisolated static let nativeStamp: Bool = {
        let key = "WCNativeStamp"
        if UserDefaults.standard.object(forKey: key) != nil { return UserDefaults.standard.bool(forKey: key) }
        return Bundle.main.object(forInfoDictionaryKey: key) as? Bool ?? true
    }()
    /// La V3 (issue 219) : quatre onglets et leurs piles, dans App/Shell/. Retour arrière : `WCShellV3` à faux (Info.plist, ou `-WCShellV3 NO`)
    /// rend le démarrage d'avant, NativeRoot et sa barre.
    nonisolated static let isV3: Bool = {
        let key = "WCShellV3"
        guard isNative else { return false }
        if UserDefaults.standard.object(forKey: key) != nil { return UserDefaults.standard.bool(forKey: key) }
        return Bundle.main.object(forInfoDictionaryKey: key) as? Bool ?? true
    }()
    static let shared = AppRouter()

    let store = ExploreStore()
    /// La seule webview de l'app, avec ses plugins : créée au lancement, gardée, attachée à l'écran seulement quand elle s'affiche.
    private(set) lazy var web = AppViewController()

    /// Où l'on est : l'onglet, une pile par onglet, l'adresse de chaque page du site. Avant la V3, seule la pile d'Accueil sert.
    @Published var nav = Nav() { didSet { if nav != oldValue { moved(from: oldValue) } } }
    /// La pile affichée.
    var path: [Screen] { get { nav.path } set { nav.path = newValue } }
    private func moved(from old: Nav) {
        if path != old.path || nav.tab != old.tab { dock.open() } // nouvel écran : la barre est ouverte, d'où qu'on vienne
        if Self.isV3 { return shellMoved(from: old) }
        if path.isEmpty, !old.path.isEmpty, cameFromWeb { cameFromWeb = false; webOver = true } // fiche ouverte depuis le site : le retour y ramène
    }
    /// La barre basse, à part : un repli ne réévalue ni la liste ni la fiche.
    let dock = Dock()

    func say(_ text: String) { dock.say(text) }
    func scrolled(to y: Double, end: Double) { dock.scrolled(to: y, end: end) }

    // V3 (App/Shell/) : la scène des pages du site, le solde qu'elles affichent, et ce qu'un invité voulait faire avant de se connecter.
    private(set) lazy var stage = WebStage(router: self)
    let map = MapModel()
    /// Moi, À visiter et leurs écrans (App/Me/).
    private(set) lazy var mine = MeModel(router: self)
    private(set) lazy var passport = PassportModel(router: self)
    /// La Boutique et les bons (App/Shop/).
    private(set) lazy var shop = ShopModel(router: self)
    /// Le compte (App/Account/) : la connexion en cours, et les rappels de cet iPhone.
    private(set) lazy var login = LoginModel(router: self)
    private(set) lazy var reminders = Reminders(router: self)
    /// Ce qu'on écrit (App/Write/) : les brouillons et leur envoi.
    private(set) lazy var write = WriteModel(router: self)
    @Published var woffees: Int?
    @Published var initial: String?
    @Published var wish: Wish?
    var activeAt = Date.distantPast
    /// Change quand il faut remonter en haut de l'écran affiché (onglet retouché à sa racine).
    @Published var toTop = 0
    /// Les onglets déjà ouverts : leurs écrans restent en vie.
    @Published var opened: Set<AppTab> = [.home]
    /// Le membre (PassportModel.life) dont on a lu d'avance les onglets.
    var primed: Int?
    @Published var filter = ExploreFilter()
    /// La webview posée par-dessus tout, avant la V3.
    @Published private var webOver = false
    /// Une page du site est à l'écran.
    var showsWeb: Bool { Self.isV3 ? nav.page != nil : webOver }
    /// Ce que le site a répondu (GET /api/favorites/) : connecté, invité, ou nil tant qu'il n'a rien dit. Sert à proposer « Journal »
    /// et à savoir où mène le signet. Aucun cookie n'est inspecté.
    @Published private var account = Account()
    var signedIn: Bool? { account.signedIn }
    /// Quelqu'un était-il connecté ici la dernière fois ? Un oui ou un non, rien de lui : il garde les places du membre avant la réponse du site.
    private(set) var lastMember = UserDefaults.standard.object(forKey: "wc.v3.membre") as? Bool
    /// Un membre, ou la place d'un membre.
    var maybeMember: Bool { signedIn ?? lastMember ?? false }
    /// Un invité, ou personne la dernière fois : son écran se montre d'emblée. Jamais vrai pour qui était connecté.
    var asGuest: Bool { (signedIn ?? lastMember) == false }
    /// Le repère du compte ouvert ; « » : un invité ; nil : on ne sait pas.
    var who: String? { account.signedIn == false ? "" : account.who }
    /// Tout ce que le site dit de la connexion passe par ici. `who` : un repère du compte, en mémoire seulement. `left` : le membre est parti exprès ;
    /// sinon sa session a expiré, et ses brouillons l'attendent.
    func learned(signedIn: Bool?, who: String? = nil, left: Bool = false) {
        if signedIn == false, !left { write.lapse() }
        var next = account
        let gone = next.learn(signedIn: signedIn, who: who)
        if let now = next.signedIn, now != lastMember { lastMember = now; UserDefaults.standard.set(now, forKey: "wc.v3.membre") }
        if next != account { account = next }
        if next.signedIn == false { if woffees != nil { woffees = nil }; if initial != nil { initial = nil } }
        if gone { closeExport(); forgetMember() }
        guard Self.isV3, signedIn != nil else { return }
        if gone, next.signedIn == true { login.found() } else { login.recheck() } // un autre compte que celui qu'on croyait : il se dit à l'écran
    }
    /// Une seule source par café (CafeMember) : deux fiches ouvertes du même café disent toujours la même chose.
    private var members: [CafeRoute: CafeMember] = [:]
    func member(_ route: CafeRoute) -> CafeMember {
        if let known = members[route] { return known }
        let new = CafeMember(route: route, router: self)
        members[route] = new
        return new
    }
    /// Le signet d'un café a changé hors de sa fiche (À visiter). nil : la réponse s'est perdue, elle le relira.
    func kept(_ route: CafeRoute, _ favorite: Bool?) { members[route]?.kept(favorite) }
    /// Un passage supprimé (nil) ou redaté : les journaux gardés le savent sans attendre leur relecture.
    func moved(visit id: String, to day: String?) { members.values.forEach { $0.moved(visit: id, to: day) } }
    /// Cette fiche est l'écran affiché.
    func shows(_ route: CafeRoute) -> Bool { path.last == .cafe(route) && !showsWeb }
    /// La fiche affichée relit cœurs, signet, bon, avis et journal : feuille refermée, retour au premier plan, réseau revenu.
    func reread() { rereads += 1 }
    @Published private(set) var rereads = 0
    /// Le réseau du téléphone, une seule écoute pour toute l'app. Revenu après une coupure : la Carte relit son fond s'il manque, la fiche ce qu'elle sait.
    private let network = NWPathMonitor()
    func watchNetwork() {
        network.pathUpdateHandler = { path in
            let up = path.status == .satisfied
            Task { @MainActor in await AppRouter.shared.heardNetwork(up: up) }
        }
        network.start(queue: .main)
    }
    private func heardNetwork(up: Bool) async {
        if dock.online != up { dock.online = up }
        if !up { store.saved() }
        if map.network(up: up) { reread(); passport.outdated(); await store.refreshIfOld() }
    }
    /// Une page du site est à l'écran : ce que les fiches ouvertes savent des avis se vérifie au retour.
    func doubtMembers() { members.values.forEach { $0.doubt() }; mine.doubt(); shop.doubt() }
    /// Le membre est parti, ou un autre est là : rien du précédent ne reste, ni à l'écran, ni dans les images gardées, ni dans une intention.
    private func forgetMember() {
        woffees = nil; initial = nil; wish = nil
        if sheet?.own == true { sheet = nil }
        covers.forget()
        members.values.forEach { $0.forget() }; mine.forget(); shop.forget()
        if Self.isV3 { nav.dropOthersPages(); stage.forget(); map.visited = []; passport.forget(); emptyPocket(); reminders.forget(); write.forget() }
        // Une page du site garde ses images sur le disque, photos du journal comprises. Ni cookies ni stockage local : une connexion qui vient de s'ouvrir tient.
        WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache], modifiedSince: .distantPast) { Perf.mark("cache-vide") }
    }
    /// Un envoi au site est en route (visite, cœur, signet) : recharger la page le couperait.
    var writing: Bool { stampBusy || writes > 0 }
    var writes = 0
    private var patience = 10.0
    /// La webview n'a pas encore l'écran demandé : un voile Crema évite de montrer la page d'avant.
    @Published private(set) var settling = false
    /// La webview n'est pas sur le site (page hors ligne) : son grain manque, l'app offre le retour.
    @Published private(set) var webLost = false
    /// Debug (`-WCScript`) : la ligne ou la section à amener en haut de l'écran, faute de doigt dans un simulateur sans interface.
    @Published var anchor: String?
    /// Ce que le lien d'une fiche demandait en plus : elle le fait une fois à l'écran.
    @Published var asked: Asked?
    struct Asked: Equatable { let route: CafeRoute, what: CafeAsk }

    private var cameFromWeb = false
    /// La feuille du tampon et le choix des cafés proches, présentés par la racine : ils s'ouvrent aussi depuis Explorer. Une seule feuille
    /// à la fois : passer du choix au tampon remplace l'une par l'autre, sans présenter pendant qu'une autre se ferme.
    enum Sheet: RouterSheet {
        case stamp(Cafe, Stamp.Day, Int), nearby([(cafe: Cafe, meters: Double)]), choose, filters, exchange(String), login(Int), write(Writing)
        /// « Où es-tu ? », les cafés à portée et « Ma visite » : la même feuille change de contenu, sans rendre l'écran du dessous entre deux.
        var id: String { switch self { case .stamp, .nearby, .choose: "visite"; default: what } }
        /// Le tampon porte le numéro de sa demande (`stampAsk`) : rouvert pendant qu'il se ferme, il ne garde pas le ticket d'avant.
        var what: String { switch self { case .stamp(_, _, let turn): "tampon-\(turn)"; case .nearby: "proches"; case .choose: "choix"; case .filters: "filtres"; case .exchange(let id): "echange-\(id)"; case .login(let turn): "connexion-\(turn)"; case .write(let what): "ecrire-\(what.id)" } }
        var own: Bool { switch self { case .write, .exchange, .stamp: true; default: false } }
    }
    @Published var sheet: Sheet?
    var covers = Covers()
    /// Alerte, partage, export, choix d'un fichier ou d'une photo : iOS ne prévient de leur départ que ceux qui les ont ouverts. On regarde donc, seulement
    /// tant qu'une demande attend. Rien ne les ferme : on n'arrache pas un fichier en train d'être choisi.
    func leaving(_ done: @escaping @MainActor () -> Void) -> Bool {
        guard Self.covered else { return false }
        Task { while Self.covered { try? await Task.sleep(nanoseconds: 100_000_000) }; done() }
        return true
    }
    private static var covered: Bool { UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil } }
    func held() { dock.hold("Ferme cette feuille pour continuer.") }
    /// Le tampon attend une lecture (position, passage du jour) : elle se voit. `stampAsk` : la demande en cours ; une nouvelle l'annule.
    @Published var waiting: String?
    var stampAsk = 0
    /// L'export du compte est demandé : un second toucher attend.
    var exporting = false
    /// La feuille d'iOS qui tient la copie exportée.
    weak var exportSheet: UIViewController?
    /// Un envoi de visite est en cours : un lien reçu ne ferme pas sa feuille.
    var stampBusy = false
    /// L'app a écrit sur le site (visite, cœur, signet) : la page que montre la webview date d'avant, `show` la recharge.
    var webStale = false {
        didSet { if webStale, Self.isV3 { webStale = false; stage.outdated(); passport.outdated() } } // V3 : toutes les pages ouvertes, pas seulement celle-là
    }
    /// Le café dont on lit le passage du jour : sa ligne montre l'attente.
    @Published var opening: String?
    /// Où l'on est : une lecture (position, passage du jour) qui revient après un changement d'écran n'ouvre rien.
    var place: [AnyHashable] { [nav.tab, path, showsWeb, sheet?.what, shop.counter?.id] }
    private var lastLink: (url: URL, at: Date)?
    /// Un lien a déjà décidé de l'écran : l'état mémorisé de la scène ne le remplace pas.
    var routed = false
    /// L'adresse d'où vient chaque fiche ouverte par un lien, pour la rendre au site si ce n'était pas un café.
    var origin: [CafeRoute: URL] = [:]
    /// La dernière fiche ouverte en natif : si la webview hors écran l'ouvre à son tour (notification traitée deux fois), on ne rejoue rien.
    private var handled: CafeRoute?
    private var detour: Detour?
    private var target: URL?
    private var settledFrom: URL?
    private var lastURL: URL?
    private var loadedOnce = false
    private var watch: [NSKeyValueObservation] = []

    /// Liens universels, raccourcis d'icône, notifications : une fiche ou Explorer s'ouvrent en natif, sans empiler ; le reste va au site.
    nonisolated static func open(_ url: URL) {
        guard isNative else { return SceneDelegateProxy.shared.handle(openURL: url) }
        Task { @MainActor in
            // Un lien universel arrive parfois par deux portes (.onOpenURL et .onContinueUserActivity) : la même adresse dans la seconde est ignorée.
            if let last = shared.lastLink, last.url == url, Date().timeIntervalSince(last.at) < 1 { return }
            shared.lastLink = (url, Date())
            shared.routed = true
            if !isV3, Stamp.linkCloses(busy: shared.stampBusy) { shared.sheet = nil } // V3 : shellRoute ferme, ou attend
            if case .cafe = SiteLink(url) { await shared.store.settled() } // seule une fiche attend de savoir si son café est dans le guide
            shared.route(url, fromWeb: false, fromSystem: true)
        }
    }

    func route(_ url: URL, fromWeb: Bool, fromSystem: Bool = false) {
        if Self.isV3 { return shellRoute(url, fromWeb: fromWeb) }
        switch SiteLink(url) {
        case .explore(let wanted) where wanted?.tags.isDisjoint(with: Envies.asked.map(\.tag)) != false && url.query?.contains("tri=") != true: // la V2 ne lit pas les visites, n'a pas ces pastilles et ne trie pas : la page du site
            if let wanted { filter = wanted }
            detour = nil
            cameFromWeb = false
            path = []
            webOver = false
        case .cafe(let route) where store.cafe(route) != nil || store.knownDetail(route) != nil || store.cafes.contains { $0.citySlug == route.city }:
            // Dans la liste, ou dans une ville du guide (café fermé pour de bon, lien ancien) : la fiche s'ouvre et montre l'attente
            // pendant que le détail tranche. S'il n'y a pas de café à cette adresse, la fiche rend la main au site (notACafe).
            detour = nil
            cameFromWeb = fromWeb && showsWeb
            origin[route] = url
            handled = route
            if path != [.cafe(route)] { path = [.cafe(route)] }
            webOver = false
        default:
            detour = nil
            show(url, fromSystem: fromSystem)
        }
        Debug.dump("route")
    }

    /// Le détail ne connaît pas ce café et la liste non plus : c'était une autre page du site, de même forme. Elle s'ouvre dans la webview.
    func notACafe(_ route: CafeRoute) {
        guard path.last == .cafe(route), let url = origin[route] else { return }
        cameFromWeb = false
        path.removeLast()
        if Self.isV3 { return visit(url) }
        show(url)
    }

    enum Tab: String, CaseIterable { case explore = "Explorer", map = "Carte", stamp = "Tampon", passport = "Passeport", me = "Moi" }

    func select(_ tab: Tab) {
        Haptic.choice()
        switch tab {
        case .explore: detour = nil; cameFromWeb = false; path = [] // depuis une fiche venue du site aussi : Explorer, pas la page web
        case .map: route(Site.base.appendingPathComponent("fr/carte/"), fromWeb: false)
        case .passport: route(Site.base.appendingPathComponent("fr/passport/"), fromWeb: false)
        case .me: route(Site.base.appendingPathComponent("fr/profil/"), fromWeb: false)
        case .stamp:
            // Sur une fiche, le tampon central est celui de ce café, sans le redemander (même chemin que « Tamponner »). Ailleurs, ou si le café
            // est fermé pour de bon : la feuille « Où es-tu ? » du site (TabBar.astro, bouton [data-stamp]), sinon le raccourci « Je suis sur place ».
            if case .cafe(let route) = StampTarget.resolve(top: path.last, status: { self.cafe($0)?.status }), let cafe = cafe(route) { return stamp(cafe) }
            // Ailleurs, position déjà permise : les cafés à portée, calculés sur l'appareil (la position ne part nulle part). Un seul : sa feuille ;
            // plusieurs ou aucun à portée : on choisit. Sans permission, ou position trop vague : la feuille « Où es-tu ? » du site.
            stampNearby()
        }
    }

    /// La feuille « Où es-tu ? » du site (TabBar.astro, bouton [data-stamp]) ; page sans ce bouton, ou hors ligne : le raccourci « Je suis sur place ».
    func stampPicker() {
        if Self.isV3 { return chooseCafe() } // le tampon ne change pas d'onglet : on choisit sur place
        detour = nil
        show(nil)
        web.webView?.evaluateJavaScript("(function(){var b=document.querySelector('[data-stamp]');if(!b)return false;b.click();return true})()") { [weak self] done, _ in
            Task { @MainActor in if done as? Bool != true { self?.show(URL(string: "\(Site.base.absoluteString)/fr/passport/?scan=1")) } }
        }
        Debug.dump("stamp")
    }

    static var locationAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(CLLocationManager().authorizationStatus) }
    /// Une position, lue une fois, précise et fraîche. Jamais de suivi.
    /// `ask` : la personne vient de toucher un bouton qui la demande ; le téléphone pose alors sa question, une fois.
    func readPosition(ask: Bool = false) async -> CLLocation? {
        let reader = OneShotLocation()
        guard await reader.allowed(ask: ask) else { return nil }
        return await firstAnswer(within: 10) { await reader.current(precise: true) } // iOS finit en général par répondre ; sinon rien ne reste figé
    }

    /// Le café d'une fiche, qu'il vienne de la liste ou du détail seul (café hors liste).
    func cafe(_ route: CafeRoute) -> Cafe? { store.cafe(route)?.merged(with: store.knownDetail(route)?.cafe) ?? store.knownDetail(route)?.cafe.standalone }

    /// Le tampon sur la fiche du site (sa feuille s'y ouvre : ?tampon=1). Son retour ramène à l'écran natif. `fresh` : après une réponse
    /// perdue, la page est relue même si la webview y est déjà, sinon elle montrerait l'état d'avant l'envoi.
    func stampOnSite(_ cafe: Cafe, fresh: Bool = false) {
        if fresh { webStale = true }
        leave(for: cafe, to: URL(string: cafe.url.absoluteString + "?tampon=1"), endsOnCafe: false)
        Debug.dump("tamponner")
    }

    /// Le ticket complet du site (stickers, note, photo, avis, bon), ouvert depuis le ticket natif. Son retour ramène à l'écran natif.
    func showTicket(_ cafe: Cafe, _ url: URL) { leave(for: cafe, to: url, endsOnCafe: false) }

    /// Une action de membre touchée sans session : la connexion du site, qui revient sur la page du café ; l'app rend alors la fiche native.
    /// `stamp` : l'invité voulait tamponner ; l'intention suit ce détour (Detour) et sa feuille se rouvre au retour.
    /// Tampon demandé hors de la fiche (café proche, depuis Explorer) : la fiche se pose d'abord, c'est sur elle que la reprise se fait.
    func signIn(for cafe: Cafe, stamp: Bool = false) {
        if Self.isV3 { return shellSignIn(stamp ? .stamp(cafe) : .favorite(cafe)) }
        if stamp { path = Stack.onTop(.cafe(cafe.route), in: path) }
        var login = URLComponents(url: Site.base.appendingPathComponent("fr/connexion/"), resolvingAgainstBaseURL: false)
        login?.queryItems = [URLQueryItem(name: "next", value: cafe.url.path + "/")] // URL.path perd la barre finale ; sans elle, la page du café ne répond pas partout
        leave(for: cafe, to: login?.url, endsOnCafe: true, stamp: stamp)
    }

    private func leave(for cafe: Cafe, to url: URL?, endsOnCafe: Bool, stamp: Bool = false) {
        if Self.isV3 { if let url { visit(url) }; return } // un écran de la pile comme un autre : le retour rend la fiche
        detour = Detour(cafe: cafe, from: web.webView?.url, endsOnCafe: endsOnCafe, stamp: stamp)
        show(url)
    }

    /// Le journal du membre sur le site : là se vérifie une visite d'un autre jour dont la réponse s'est perdue.
    func journalPage() { webStale = true; route(Site.base.appendingPathComponent("fr/passport/journal/"), fromWeb: false) }

    // MARK: Relais vers le site

    /// Relais explicite tant que l'app n'a pas sa propre session : la requête part de la webview gardée vivante, en même origine, avec la session
    /// du site. Rien ne transite par le pont que l'identifiant public du café et la réponse. nil : la webview n'est pas (encore) sur le site.
    func call(_ js: String, cafeId: String) async -> [String: Any]? { await call(js, arguments: ["id": cafeId]) }
    /// La webview, si elle est sur le site et ne charge pas. Elle n'est pas créée pour ça : une fiche restaurée au lancement attend
    /// qu'elle existe (NativeRoot la crée après la liste).
    var siteReady: WKWebView? {
        guard web.isViewLoaded, let webView = web.webView, webView.url?.scheme == "https", webView.url?.host == Site.base.host, !webView.isLoading else { return nil }
        return webView
    }
    /// `within` : le délai natif. Une page qui navigue ou un processus web suspendu peuvent ne jamais répondre ; l'appelant, lui, reprend la main.
    func call(_ js: String, arguments: [String: Any], within seconds: Double = 10) async -> [String: Any]? {
        guard let webView = siteReady else { return nil }
        return await firstAnswer(within: seconds) { try? await webView.callAsyncJavaScript(js, arguments: arguments, in: nil, contentWorld: .defaultClient) as? [String: Any] }
    }

    /// Cœurs et signet d'un café, en un aller-retour : GET /api/likes/?ids= et GET /api/favorites/?ids=. Une route qui manque ou échoue
    /// laisse sa part inconnue. La réponse dit aussi si quelqu'un est connecté : c'est elle qui ouvre l'onglet « Journal ».
    func memberState(cafeId: String) async -> MemberState? {
        #if DEBUG
        if Debug.stampBase != nil { // faux site local : cœurs et connexion simulés, rien ne touche la production
            let state = MemberState(cafeId: cafeId, likes: await Debug.site("api/likes/?ids=\(cafeId)", post: nil)?.body, favorites: await Debug.site("api/favorites/?ids=\(cafeId)", post: nil)?.body)
            learned(signedIn: state.signedIn)
            return state
        }
        #endif
        let js = """
        const get = async (path) => { try { const r = await fetch(path + '?ids=' + encodeURIComponent(id), { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) }); return r.ok ? await r.json() : null; } catch (e) { return null; } };
        const [likes, favorites] = await Promise.all([get('/api/likes/'), get('/api/favorites/')]);
        return { likes: likes, favorites: favorites };
        """
        guard let out = await call(js, cafeId: cafeId) else { return nil }
        let state = MemberState(cafeId: cafeId, likes: out["likes"] as? [String: Any], favorites: out["favorites"] as? [String: Any])
        learned(signedIn: state.signedIn)
        return state
    }

    /// Une lecture privée du site, tout de suite. nil : pas de réponse. Un 503 est une panne, pas une déconnexion.
    func read(_ path: String) async -> (status: Int, body: [String: Any])? { await relay(path, tries: 1).map { ($0.status, $0.body) } }

    /// Le relais du membre : GET, ou POST sans corps, en même origine, avec la session du site ; rien n'est gardé (`no-store`). nil : pas de réponse,
    /// et un envoi a pu aboutir. `tries` : combien de temps attendre que la page du site soit là (siteBack) ; un envoi n'attend pas.
    func relay(_ path: String, post: Bool = false, by author: String? = nil, tries: Int = 40) async -> SiteAnswer? {
        #if DEBUG
        if let base = Debug.stampBase { return await Debug.fetch(path, post: post, base: base).map { SiteAnswer(status: $0.1.statusCode, body: (try? JSONSerialization.jsonObject(with: $0.0)) as? [String: Any] ?? [:], retryAfter: $0.1.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)) } }
        #endif
        if post { return await posted(path, by: author, quiet: true).map { SiteAnswer(status: $0.status, body: $0.body, retryAfter: $0.retryAfter) } }
        guard await siteBack(tries: tries) else { return nil }
        guard let out = await call("""
        const r = await fetch(path, { cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
        let body = {}; try { body = await r.json(); } catch (e) {}
        return { status: r.status, body: body, retry: Number(r.headers.get('retry-after')) || 0 };
        """, arguments: ["path": path]), let status = out["status"] as? Int else { return nil }
        return SiteAnswer(status: status, body: out["body"] as? [String: Any] ?? [:], retryAfter: (out["retry"] as? Double).flatMap { $0 > 0 ? $0 : nil })
    }

    /// La page du site est prête à relayer : on lui laisse le temps du lancement ou d'une navigation. Restée sur la page hors ligne sans écran web pour
    /// la relancer, on la recharge une fois.
    func siteBack(tries: Int = 12) async -> Bool {
        #if DEBUG
        if Debug.stampBase != nil { return true }
        #endif
        var reloaded = false
        for i in 0..<tries {
            if siteReady != nil { patience = 10; return true }
            // Un chargement qui n'aboutit jamais bloquerait tout : on le coupe, puis la page repart ci-dessous. Deux fois plus patient chaque fois : un réseau lent finit par passer.
            if Self.isV3, writes == 0, let since = stage.busySince, -since.timeIntervalSinceNow > patience { patience *= 2; web.webView?.stopLoading() }
            if !reloaded, i > 1, !showsWeb, web.isViewLoaded, let page = web.webView, !page.isLoading, page.url?.host != Site.base.host || page.url?.scheme != "https" { reloaded = true; page.load(URLRequest(url: SitePath.url("/fr/"))) }
            if i + 1 < tries { try? await Task.sleep(nanoseconds: 300_000_000) }
        }
        return false
    }

    /// Une image qui demande la session, réduite dans la page avant de passer le pont : photo d'un passage, ou sticker (sa transparence reste).
    func readPhoto(_ path: String) async -> UIImage? {
        #if DEBUG
        if let base = Debug.stampBase { return await Debug.fetch(path, post: false, base: base).flatMap { $0.1.statusCode == 200 ? UIImage(data: $0.0) : nil } }
        #endif
        guard await siteBack() else { return nil }
        let out = await call("""
        try {
          const r = await fetch(path, { cache: 'no-store', signal: AbortSignal.timeout(15000) }); if (!r.ok) return null;
          const image = await createImageBitmap(await r.blob()), k = Math.min(1, 1080 / Math.max(image.width, image.height));
          const c = document.createElement('canvas'); c.width = Math.round(image.width * k); c.height = Math.round(image.height * k);
          c.getContext('2d').drawImage(image, 0, 0, c.width, c.height);
          return { data: c.toDataURL(path.startsWith('/api/visits/') ? 'image/jpeg' : 'image/png', 0.85).split(',')[1] };
        } catch (e) { return null; }
        """, arguments: ["path": path], within: 20)
        return (out?["data"] as? String).flatMap { Data(base64Encoded: $0) }.flatMap(UIImage.init(data:))
    }

    /// Une bascule du site (POST, formulaire `cafeId`) : le cœur ou le signet.
    func toggle(_ api: SiteAPI, by author: String?, cafeId: String) async -> (status: Int, body: [String: Any])? { await write(api, by: author, ["cafeId": cafeId]).map { ($0.status, $0.body) } }

    /// Un formulaire du site. `at` : l'adresse où il a mené, seule réponse d'une route qui redirige. nil : pas de réponse, l'écriture a pu avoir lieu.
    func write(_ api: SiteAPI, by author: String?, _ form: [String: String]) async -> (status: Int, body: [String: Any], at: String)? {
        #if DEBUG
        if Debug.stampBase != nil { return await Debug.site(String(api.rawValue.dropFirst()), post: form) } // faux site : rien ne part vers le vrai
        #endif
        return await posted(api.rawValue, by: author, form.map { ($0.key, $0.value) }, stales: true, within: 8).map { ($0.status, $0.body, $0.at) }
    }

    /// Les seules routes d'écriture que l'app relaie ainsi (src/pages/api/likes.ts, favorites.ts, friends.ts, contributions/retirer.ts, me/settings.ts, shop/).
    enum SiteAPI: String { case like = "/api/likes/", favorite = "/api/favorites/", friends = "/api/friends/", withdraw = "/api/contributions/retirer/", settings = "/api/me/settings/", redeem = "/api/shop/redeem/", sticker = "/api/shop/sticker/", used = "/api/shop/used/" }

    func backToExplore() { if Self.isV3 { nav.open("/fr/explore/", native: { _ in true }); return }; detour = nil; cameFromWeb = false; path = []; webOver = false }

    /// `fromSystem` : un lien venu du système (lien universel, raccourci, notification). Il est livré au site une seule fois, par le pont
    /// (appUrlOpen, que Capacitor retient tant que le site n'écoute pas) : l'app montre la webview sans naviguer elle-même.
    private func show(_ url: URL?, fromSystem: Bool = false) {
        // Frontière de confiance : la webview de l'app n'ouvre que le site, quelle que soit l'origine du lien (lien universel, notification, page).
        if let url, url.scheme != "https" || url.host != Site.base.host || url.path.hasPrefix("//") { return }
        web.loadViewIfNeeded()
        webOver = true
        doubtMembers()
        guard let url, let webView = web.webView else { return }
        // Page périmée (l'app vient d'écrire sur le site) : elle est relue, même adresse ou non, sans passer par le routeur du site.
        let stale = webStale && !fromSystem
        if stale { webStale = false }
        if webView.url == url { if stale { webView.reload() }; return }
        let before = webView.url
        target = url
        settledFrom = before
        settling = true
        // Par le pont (le routeur du site change d'écran sans recharger) ou par un chargement complet : WebRetry.delivery.
        if !stale, WebRetry.delivery(fromSystem: fromSystem, current: before, loading: webView.isLoading, loadedOnce: loadedOnce, site: Site.base.host) == .bridge {
            SceneDelegateProxy.shared.handle(openURL: url)
        } else {
            webView.load(URLRequest(url: url))
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let self, self.settling, self.target == url else { return }
            // Le routeur n'a pas répondu : on charge l'adresse, dans les seuls cas que WebRetry.shouldReload admet.
            if WebRetry.shouldReload(target: url, before: before, now: webView.url, loading: webView.isLoading, fromSystem: fromSystem) { webView.load(URLRequest(url: url)) }
            self.settling = false
        }
    }

    // MARK: Ce que la webview nous dit

    /// Appelé une fois par AppViewController : suit l'adresse de la webview et reçoit les liens que le site adresse à un écran natif.
    func attach(_ webView: WKWebView) {
        let controller = webView.configuration.userContentController
        if Self.isV3 { return stage.attach(webView, controller) }
        controller.addUserScript(WKUserScript(source: Self.linkScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.add(self, name: "wcNative")
        watch = [
            webView.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.webMoved() } },
            webView.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.webMoved() } },
        ]
    }

    /// Un lien vers Explorer ou vers la fiche d'un café d'une ville du guide, touché dans le site : l'app décide avant le routeur du site.
    /// Les autres pages, même de forme voisine (`/fr/profil/gestion/historique/`), les liens avec `?` ou `#` (tampon, scan) et les pages
    /// de la ville (`cafes`, `quartier`) suivent leur cours.
    private static let linkScript = """
    document.addEventListener('click', function (e) {
      if (e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      var a = e.target && e.target.closest && e.target.closest('a[href]');
      if (!a || a.target || a.origin !== '\(Site.base.absoluteString)' || a.hash) return;
      var cafe = !a.search && /^\\/fr\\/[a-z0-9-]+\\/\(API.city)\\/(?!cafes\\/|quartier\\/)[a-z0-9-]+\\/$/.test(a.pathname);
      if (!cafe && a.pathname !== '/fr/explore/') return;
      e.preventDefault(); e.stopImmediatePropagation();
      window.webkit.messageHandlers.wcNative.postMessage(a.href);
    }, true);
    """

    nonisolated func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        let body = message.body as? String, main = message.frameInfo.isMainFrame && origin.protocol == "https" && origin.host == Site.base.host
        Task { @MainActor in
            // Frontière de confiance : seule la page principale, et seulement une adresse du site.
            guard main, let url = body.flatMap(URL.init(string:)), url.scheme == "https", url.host == Site.base.host else { return }
            if case .web = SiteLink(url) { return SceneDelegateProxy.shared.handle(openURL: url) }
            return self.route(url, fromWeb: true)
        }
    }

    private func webMoved() {
        guard let webView = web.webView, let url = webView.url else { return }
        if !webView.isLoading { loadedOnce = true }
        webLost = url.host != Site.base.host && !webView.isLoading
        // Arrivée à l'adresse demandée, ou ailleurs si elle redirige (connexion) : le voile se lève.
        if settling, !webView.isLoading, url.path == target?.path || url != settledFrom { settling = false }
        guard url != lastURL else { return }
        lastURL = url
        if showsWeb, let d = detour {
            if settling { return }
            let back = url == d.from || url.path == "/fr/\(d.cafe.countrySlug)/\(d.cafe.citySlug)/" || url.path == "/fr/explore/"
            if d.endsOnCafe {
                // Connexion demandée depuis la fiche (WebRetry.signIn) : arrivé sur la page du café, la fiche native reprend, et l'état du
                // membre redevient inconnu pour être relu. L'invité qui renonce et navigue ailleurs reste dans le site.
                switch WebRetry.signIn(path: url.path, cafePath: d.cafe.url.path, isBack: back) {
                case .stay: break
                case .backToFiche:
                    detour = nil; account = Account(); webOver = false
                    if d.reopensStamp(after: .backToFiche, top: path.last, showsWeb: showsWeb) { reopenStamp(d.cafe) }
                case .release: detour = nil
                }
                return
            }
            // Tampon ou journal ouverts depuis la fiche : tant qu'on reste sur la page du café, rien. Le retour du site (page d'avant, page de la
            // ville) ramène à la fiche native ; toute autre destination est une navigation ordinaire dans le site.
            if url.path == d.cafe.url.path { return }
            detour = nil
            if back { webOver = false }
        } else if !showsWeb, loadedOnce, case .cafe(let r) = SiteLink(url), store.cafe(r) != nil, r != handled {
            // La webview, hors écran, vient d'ouvrir une fiche : une notification de café touchée (src/scripts/native.ts). La fiche native la remplace.
            handled = r
            path = Stack.reveal(.cafe(r), in: path) // déjà dans la pile : ce qui est posé dessus s'en va, sinon rien ne s'ouvrirait
        }
    }
}

struct NativeRoot: View {
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var dock = AppRouter.shared.dock
    @SceneStorage("wc.explore") private var saved: Data?
    @State private var rows = RowTracker()
    @Environment(\.scenePhase) private var phase

    private struct Saved: Codable { var filter: ExploreFilter; var path: [Screen]; var top: String? }

    var body: some View {
        ZStack {
            NavigationStack(path: $router.path) {
                ExploreView(store: router.store, filter: $router.filter, rows: rows)
                    .navigationDestination(for: Screen.self) { screen in
                        switch screen {
                        case .cafe(let route): CafeView(route: route, member: router.member(route), store: router.store).id(route) // un autre café : un autre écran, sans l'état du précédent
                        case .list(let list): FilteredListView(list: list, store: router.store)
                        case .web, .me, .passport, .shop, .club: EmptyView() // V3 seulement
                        }
                    }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if let notice = dock.notice ?? router.waiting { Notice(text: notice).transition(.opacity) }
                    if !dock.typing { NativeTabBar(router: router, dock: dock) }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in dock.keyboard(up: true, inSheet: true) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in dock.keyboard(up: false, inSheet: false) }
            .accessibilityHidden(router.showsWeb)
            if router.showsWeb {
                // La webview n'entre dans la hiérarchie qu'ici : Explorer et la fiche se dessinent sans elle.
                CapacitorView().ignoresSafeArea()
                    .overlay { if router.settling { T.crema.ignoresSafeArea().overlay(ProgressView().tint(T.cobalt)) } }
                    .overlay(alignment: .bottom) {
                        if router.webLost {
                            Button("Revenir à Explorer") { router.backToExplore() }.buttonStyle(ActStyle(main: true)).padding(T.s4)
                        }
                    }
            }
        }
        .tint(T.cobalt)
        .sheet(item: $router.sheet) { sheet in
            switch sheet {
            case .stamp(let cafe, let day, _): StampSheet(cafe: cafe, before: day).environmentObject(router).id(sheet.what)
            case .nearby(let near): NearbySheet(near: near).environmentObject(router)
            case .choose, .filters, .exchange, .login, .write: EmptyView() // V3 seulement
            }
        }
        .environmentObject(router)
        .onAppear {
            // L'écran d'avant, seulement si aucun lien n'a déjà décidé de celui-ci.
            if !router.routed, let saved, let s = try? JSONDecoder().decode(Saved.self, from: saved) { router.filter = s.filter; router.path = s.path; rows.restore = s.top }
        }
        .onChange(of: phase) { now in // iOS 16 : la forme à un paramètre est la seule disponible
            guard now == .background else { return }
            let top = router.store.cafes.first { rows.visible.contains($0.id) }?.id
            saved = try? JSONEncoder().encode(Saved(filter: router.filter, path: router.path, top: top))
        }
        .onReceive(router.store.$phase) { if $0 != .loading { LaunchIntro.shared.ready() } } // liste gardée ou reçue : l'intro se lève
        .task {
            // La webview se crée au lancement, mais après la liste : sa mise en route occupe le fil principal (WebKit, mesuré au simulateur)
            // et ne doit pas retarder la première image d'Explorer ni le premier toucher.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            router.web.loadViewIfNeeded()
        }
    }
}

/// Barre basse native : le grain du site (src/components/TabBar.astro). Mêmes pictos, même hauteur, pastille active Cobalt, tampon central
/// en Miel avec son liseré ; elle se replie en grain rond quand on descend et se rouvre quand on remonte ou qu'on touche le grain.
struct NativeTabBar: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var dock: Dock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let icons: [AppRouter.Tab: String] = [.explore: "NavExplore", .map: "NavMap", .stamp: "NavStamp", .passport: "NavPassport", .me: "NavProfile"]
    private var collapsed: Bool { dock.collapsed }

    var body: some View {
        ZStack {
            tabs
                .opacity(collapsed ? 0 : 1).scaleEffect(collapsed && !reduceMotion ? 0.85 : 1)
                .allowsHitTesting(!collapsed).accessibilityHidden(collapsed)
            if collapsed { // construit seulement replié : jamais exposé en même temps que le tampon
                Button { dock.open() } label: {
                    Image("NavBean").resizable().frame(width: 26, height: 26).foregroundStyle(T.crema)
                        .frame(width: DesignTokens.tabbarH, height: DesignTokens.tabbarH).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
                .accessibilityLabel("Explorer. Ouvrir la navigation")
            }
        }
        .frame(maxWidth: collapsed ? DesignTokens.tabbarH : .infinity)
        .frame(height: DesignTokens.tabbarH)
        .background(Capsule().fill(collapsed ? T.cobalt : T.paperHi))
        .overlay(Capsule().strokeBorder(T.cobalt, lineWidth: 1.5))
        .overlay(alignment: .top) { stamp }
        .padding(.horizontal, 12).padding(.bottom, 4).padding(.top, 14)
        .frame(maxWidth: .infinity)
        .background { if !collapsed { LinearGradient(colors: [T.crema.opacity(0), T.crema], startPoint: .top, endPoint: .center).ignoresSafeArea().allowsHitTesting(false) } }
        // Ressort sans rebond ; « Réduire les animations » : un fondu, sans déplacement.
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 1), value: collapsed)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // comme une barre d'onglets du système : au-delà, la loupe de contenu (appui long)
        .accessibilityElement(children: .contain).accessibilityLabel("Navigation principale")
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(AppRouter.Tab.allCases, id: \.self) { tab in
                if tab == .stamp {
                    Color.clear.frame(width: 64) // la case du tampon, posé au-dessus
                } else {
                    Button { router.select(tab) } label: {
                        VStack(spacing: 2) {
                            Image(Self.icons[tab]!).resizable().frame(width: 24, height: 24)
                            Text(tab.rawValue).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75)
                        }
                        .foregroundStyle(tab == .explore ? T.crema : T.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background { if tab == .explore { Capsule().fill(T.cobalt) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.rawValue)
                    .accessibilityAddTraits(tab == .explore ? .isSelected : [])
                    .accessibilityShowsLargeContentViewer { Label { Text(tab.rawValue) } icon: { Image(Self.icons[tab]!) } }
                }
            }
        }
        .padding(.horizontal, 6)
    }

    /// Le tampon central : une action, pas un onglet. Il part avec la barre quand elle se replie.
    private var stamp: some View {
        Button { router.select(.stamp) } label: {
            Image("NavStamp").resizable().frame(width: 28, height: 28).foregroundStyle(T.cobalt)
                .frame(width: 56, height: 56).background(Circle().fill(T.miel)).overlay(Circle().strokeBorder(T.cobalt, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .offset(y: -10)
        .opacity(collapsed ? 0 : 1).scaleEffect(collapsed && !reduceMotion ? 0.5 : 1).allowsHitTesting(!collapsed)
        .accessibilityLabel("Enregistrer un passage")
        .accessibilityShowsLargeContentViewer { Label { Text("Tampon") } icon: { Image("NavStamp") } }
        .accessibilityHidden(collapsed)
    }
}

/// Repères de temps dans les journaux (`log stream --predicate 'subsystem == "coffee.wheres.app"'`) : aucun contenu de membre, seulement des noms d'écran.
enum Perf {
    private static let log = Logger(subsystem: "coffee.wheres.app", category: "perf")
    @MainActor private static var seen: Set<String> = []
    /// Millisecondes depuis la création du processus.
    private static var sinceStart: Int {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return -1 }
        let t = info.kp_proc.p_starttime
        return Int((Date().timeIntervalSince1970 - (Double(t.tv_sec) + Double(t.tv_usec) / 1e6)) * 1000)
    }
    /// En debug seulement : les cafés consultés ne s'écrivent pas dans les journaux d'une app publiée.
    static func mark(_ name: String) {
        #if DEBUG
        log.notice("perf \(name, privacy: .public) +\(sinceStart, privacy: .public) ms")
        #endif
    }
    @MainActor static func once(_ name: String) { if seen.insert(name).inserted { mark(name) } }
}

/// Outils de vérification, en debug seulement (mobile/ios/tests/README.md) : `-WCOpen <url>` ouvre un lien comme le ferait le système,
/// `-WCDumpViews YES` écrit la hiérarchie de vues dans les journaux (preuve qu'aucune webview ne dessine Explorer ni la fiche),
/// `-WCPerf YES` date chaque toucher, `-WCScript` enchaîne des étapes sans toucher l'écran.
enum Debug {
    private static let log = Logger(subsystem: "coffee.wheres.app", category: "debug")

    #if DEBUG
    /// `-WCStampBase http://127.0.0.1:8765` : un faux site local (mobile/ios/tests/faux-site.py) répond à la place du site pour l'état du
    /// membre et pour POST /api/visits/. Sert à voir l'aller-retour du tampon sans rien écrire en production. Absent d'une app publiée.
    static let stampBase: URL? = UserDefaults.standard.string(forKey: "WCStampBase").flatMap(URL.init(string:))
    /// L'app parle à un hôte de test (faux site, ou site du dépôt en local). Sans lui, le pilote refuse ses commandes d'écriture :
    /// un script lancé par erreur ne tamponne pas, n'aime pas et ne garde rien sur le vrai site.
    static var testHost: Bool { stampBase != nil || Site.base.host != "wheres.coffee" }
    static func mayWrite(_ step: String) -> Bool {
        if !testHost { log.error("pilote : « \(step, privacy: .public) » refusé sans hôte de test (-WCSiteBase ou -WCStampBase)") }
        return testHost
    }

    /// Le faux site répond au relais du membre : une lecture, ou un envoi sans corps.
    static func fetch(_ path: String, post: Bool, base: URL) async -> (Data, HTTPURLResponse)? {
        guard let url = URL(string: path, relativeTo: base) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        if post { request.httpMethod = "POST" }
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return nil }
        return (data, http)
    }
    static func site(_ path: String, post: [String: String]?) async -> (status: Int, body: [String: Any], at: String)? {
        guard let base = stampBase, let url = URL(string: path, relativeTo: base) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("application/json", forHTTPHeaderField: "accept")
        if let post {
            request.httpMethod = "POST"
            var form = URLComponents(); form.queryItems = post.map { URLQueryItem(name: $0.key, value: $0.value) }
            request.httpBody = form.percentEncodedQuery?.data(using: .utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return nil }
        return (http.statusCode, (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:], http.url?.absoluteString ?? "")
    }
    #endif

    @MainActor static func start() {
        #if DEBUG
        let args = UserDefaults.standard
        if let url = args.string(forKey: "WCOpen").flatMap(URL.init(string:)) { AppRouter.open(url) }
        if let script = args.string(forKey: "WCScript") {
            Task {
                if AppRouter.isNative { return await AppRouter.shared.run(script) }
                // Webview seule : seulement attendre et ouvrir un lien, pour mesurer le même trajet dans les deux modes.
                for step in script.split(separator: ";") {
                    let parts = step.split(separator: ":", maxSplits: 1).map(String.init), arg = parts.count > 1 ? parts[1] : ""
                    Perf.mark("script \(step)")
                    if parts[0] == "wait" { try? await Task.sleep(nanoseconds: (UInt64(arg) ?? 500) * 1_000_000) }
                    if parts[0] == "open", let url = URL(string: arg) { AppRouter.open(url) }
                }
            }
        }
        if args.bool(forKey: "WCPerf") {
            for window in windows { window.addGestureRecognizer(TouchClock(target: nil, action: nil)) }
        }
        dump("launch")
        #endif
    }

    @MainActor static func dump(_ why: String) {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "WCDumpViews") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            var web = 0, total = 0, hosts: Set<String> = []
            func walk(_ view: UIView) {
                total += 1
                let name = String(describing: type(of: view))
                if view is WKWebView || name.contains("WKWebView") || name.contains("WKContentView") { web += 1 }
                if name.contains("Hosting") || name.contains("NavigationBar") { hosts.insert(name) }
                view.subviews.forEach(walk)
            }
            windows.filter { !$0.isHidden }.forEach(walk)
            log.notice("hier \(why, privacy: .public) webviews=\(web, privacy: .public) views=\(total, privacy: .public) \(hosts.sorted().joined(separator: ","), privacy: .public)")
        }
        #endif
    }

    @MainActor private static var windows: [UIWindow] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }
}

#if DEBUG
extension AppRouter {
    /// « wait:800;tags:matcha;scroll:kawa;open:https://…;back;tab:Passeport;stamp;explore » : chaque étape passe par le même code que le geste.
    func run(_ script: String) async {
        await store.settled()
        for step in script.split(separator: ";") {
            let parts = step.split(separator: ":", maxSplits: 1).map(String.init), arg = parts.count > 1 ? parts[1] : ""
            Perf.mark("script \(step)")
            switch parts[0] {
            case "wait": try? await Task.sleep(nanoseconds: (UInt64(arg) ?? 500) * 1_000_000)
            case "open": if let url = URL(string: arg) { route(url, fromWeb: false) }
            case "link": if let url = URL(string: arg) { AppRouter.open(url) } // comme un lien universel reçu app ouverte
            case "back": if !path.isEmpty { path.removeLast() }
            case "push": path.append(.list(arg.hasPrefix("q=") ? ListFilter(quartier: String(arg.dropFirst(2))) : ListFilter(tag: arg)))
            case "pushcafe": path.append(.cafe(CafeRoute(city: API.city, slug: arg)))
            case "tamponner": if let cafe = path.last?.cafe.flatMap(cafe) { stamp(cafe) }
            case "scroll": anchor = arg
            case "tab": if Self.isV3 { AppTab.allCases.first { $0.title == arg }.map(choose) } else { Tab(rawValue: arg).map(select) }
            case "follow": if let url = URL(string: arg) { route(url, fromWeb: true) } // un lien touché dans une page
            case "choisir": if let cafe = store.cafes.first(where: { $0.slug == arg }) { stamp(cafe) } // une ligne de « Où es-tu ? »
            case "moi": open(.me)
            case "montrer": if let cafe = store.cafes.first(where: { $0.slug == arg }) { showOnMap(cafe) }
            case "visiter": open(.toVisit)
            case "aide": open(.help)
            case "presenter": shop.counter = arg.isEmpty ? nil : .init(id: arg) // comme « Présenter » sur un ticket
            case "relire": reread() // comme de retour dans l'app
            case "horsligne": dock.online = false // le Mac garde son réseau
            case "echange": if arg.isEmpty { sheet = nil } else { show(.exchange(arg)) }
            case "compte": if let screen = MeScreen(rawValue: arg) { open(screen) }
            case "retireapple": NotificationCenter.default.post(name: Self.appleRetired, object: nil)
            case "connexion": openLogin(.sheet(next: nil), follow: false)
            case "ecrire": if let what = Writing(arg) { write(what) } // « ecrire:/fr/contribuer/?cafe=ID »
            case "avis": write(.review(Spot(id: arg, name: store.cafes.first { $0.id == arg }?.shortName ?? "")))
            case "stamp": Self.isV3 ? stampHere() : select(.stamp)
            case "query": filter.query = arg
            case "tags": filter.tags = Set(arg.split(separator: ",").map(String.init))
            case "opennow": filter.openNow = true
            case "explore": backToExplore()
            case "bas": await Glisse.bottom()
            case "defiler": Glisse.by(Double(arg) ?? 0) // « defiler:-60 » : d'où il est, animé
            case "grain": dock.open()
            case "replier": dock.fold()
            case "reseau": await heardNetwork(up: arg == "1") // « reseau:0 » : comme si le téléphone perdait le réseau
            case "glisser": await Glisse(arg).run()
            case "relais": _ = try? await web.webView?.evaluateJavaScript(arg, in: nil, contentWorld: .defaultClient) // dans le monde du relais : « relais:Object.defineProperty(navigator,'onLine',{get:()=>false}) »
            case "lire": Perf.mark("lu \((try? await web.webView?.evaluateJavaScript(arg)) ?? "rien")") // une mesure prise dans la page
            case "js": _ = try? await web.webView?.evaluateJavaScript(arg) // un clic dans le site : « js:document.querySelector('a[href="/fr/explore/"]').click() »
            default: break
            }
        }
    }
}

/// « bas » va au bout de l'écran affiché ; « glisser:<nom> » le parcourt en 4 s et compte les images en retard. Au simulateur, le résultat vaut
/// pour comparer deux versions sur le même Mac, pas pour un iPhone.
@MainActor private final class Glisse: NSObject {
    private let name: String
    private var last = 0.0, start = 0.0, frames = 0, late = 0, worst = 0.0, done: CheckedContinuation<Void, Never>?
    private weak var view = Glisse.front
    init(_ name: String) { self.name = name }
    private static var front: UIScrollView? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        var view = window.hitTest(CGPoint(x: window.bounds.midX, y: window.bounds.midY), with: nil), found: UIScrollView?
        while let v = view { if let s = v as? UIScrollView, end(s) > 0 { found = s }; view = v.superview }
        return found
    }
    private static func end(_ s: UIScrollView) -> CGFloat { s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height }
    static func by(_ y: Double) { if let s = front { s.setContentOffset(CGPoint(x: 0, y: min(end(s), max(-s.adjustedContentInset.top, s.contentOffset.y + y))), animated: true) } }
    static func bottom() async {
        for _ in 0..<8 { // une liste paresseuse grandit en chemin
            guard let s = front else { return }
            s.setContentOffset(CGPoint(x: 0, y: max(-s.adjustedContentInset.top, end(s))), animated: false)
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
    }
    func run() async {
        let link = CADisplayLink(target: self, selector: #selector(tick))
        await withCheckedContinuation { done = $0; link.add(to: .main, forMode: .common) }
        link.invalidate()
        Perf.mark("glisse \(name) images=\(frames) retards=\(late) pire=\(Int(worst * 1000))ms")
    }
    @objc private func tick(_ link: CADisplayLink) {
        if start == 0 { start = link.timestamp } else {
            let gap = link.timestamp - last; frames += 1; worst = max(worst, gap)
            if gap > link.duration * 1.5 { late += 1 }
        }
        last = link.timestamp
        if let view { view.contentOffset.y = min(Self.end(view), view.contentOffset.y + 12) }
        if link.timestamp - start > 4 { done?.resume(); done = nil }
    }
}

/// Date la fin de chaque toucher sans jamais le consommer.
private final class TouchClock: UIGestureRecognizer {
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { Perf.mark("touch-up"); state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}
#endif

extension View {
    /// Sur le contenu de toute feuille ou plein écran qu'une page pose elle-même : une feuille du routeur le ferme et attend qu'il soit parti, au lieu de
    /// s'ouvrir dessous. `keeps` : un texte non envoyé ; alors c'est elle qui attend.
    func covering(keeps: Bool = false) -> some View { modifier(Covering(keeps: keeps)) }
}
private struct Covering: ViewModifier {
    let keeps: Bool
    @State private var id = UUID().uuidString
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        content.onAppear { AppRouter.shared.covers.opened(id, keeps: keeps) { dismiss() } }
            .onChange(of: keeps) { AppRouter.shared.covers.keeps(id, $0) }
            .onDisappear { AppRouter.shared.uncovered(id) }
    }
}
