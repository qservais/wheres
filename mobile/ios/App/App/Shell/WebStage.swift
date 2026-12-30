import Combine
import SwiftUI
import UIKit
import WebKit

/// La frontière avec le site. Une seule webview existe (elle porte la session et les plugins) : elle se montre dans l'écran web affiché.
/// Les autres écrans web gardent une image fixe, celle qu'on voit pendant un geste de retour. L'app décide des écrans (Nav) ; la page dit où
/// elle en est (`shellScript`) et ne navigue jamais seule par un lien.
@MainActor
final class WebStage: NSObject, ObservableObject, WKScriptMessageHandler {
    /// L'écran qui tient la webview. Il la garde quand un écran natif passe au-dessus : au retour, la page n'a pas bougé.
    /// shortcut: plus aucun écran ne montre la webview (UnknownPage), donc nil partout ; ce qui en dépend ici part avec elle, quand session, tour et consentement seront natifs.
    @Published private(set) var owner: WebPage?
    /// La page montrée est bien celle de l'écran ; avant, son image (ou un papier) la couvre.
    @Published private(set) var ready = false
    /// Le site ne répond pas : l'app le dit elle-même, sans la page hors ligne de la webview.
    @Published private(set) var lost = false
    @Published private(set) var titles: [Int: String] = [:]
    /// Le titre de la page est passé sous la barre : la barre le reprend.
    @Published private(set) var past = false
    /// Les pages qui laissent leur titre à la barre (le site masque un `h1` identique) : la barre le montre dès l'ouverture.
    @Published private(set) var untitled: Set<Int> = []
    private(set) var shots: [Int: UIImage] = [:]
    /// Le numéro de la dernière arrivée sur une page : la page le rend avec chaque lien touché (Nav.heeds).
    private(set) var turn = 0
    private var stale: Set<Int> = []
    /// Le défilement de chaque page quittée.
    var ys: [Int: Double] = [:]

    private unowned let router: AppRouter
    /// L'adresse demandée, tant que la page n'a pas répondu, et l'heure de la demande : une page partie avant n'y répond pas.
    private var want: (path: String, at: Double)?
    /// Un document du site est là, son routeur aussi : on change d'écran sans recharger.
    private var alive = false
    /// Depuis quand la page charge (AppRouter.siteBack).
    private(set) var busySince: Date?
    /// La demande attend la fin d'un premier chargement : l'interrompre ferait afficher à Capacitor sa page hors ligne.
    private var queued: (() -> Void)?
    /// Nav suit la page : rien à lui redemander.
    private(set) var following = false
    private var watch: [NSKeyValueObservation] = []

    init(router: AppRouter) {
        self.router = router
        super.init()
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.shots = [:] } // les pages se couvrent alors d'un papier nu
        }
    }
    private var webView: WKWebView? { router.web.isViewLoaded ? router.web.webView : nil }
    private var here: String? { webView?.url.flatMap(SitePath.of) }

    // MARK: Montrer

    /// Une action native a abouti (tampon, cœur, signet) : toutes les pages ouvertes, dans tous les onglets, disent l'état d'avant. Celle qu'on
    /// regarde est relue tout de suite, les autres quand elles reviennent à l'écran, à la même position. Une connexion en cours est laissée.
    func outdated() {
        stale = Set(router.nav.pages.filter { !SitePath.isLogin(router.nav.address($0)) }.map(\.id))
        Task { // le temps que la page apprenne la visite (« wc:visit », Coffee Tour) avant d'être relue
            repeat { try? await Task.sleep(nanoseconds: 800_000_000) } while router.stampBusy // relire la page couperait l'envoi qui passe par elle
            await router.readMe()
            if let page = router.nav.page, page == owner, stale.contains(page.id) { show(page, at: router.nav.address(page)) }
        }
    }

    /// Le membre a changé : ni image, ni titre, ni position de ses pages ; chacune est relue quand elle revient à l'écran.
    func forget() {
        shots = [:]; ys = [:]; titles = [:]; untitled = []
        stale = Set(router.nav.pages.map(\.id))
        if let page = router.nav.page, page == owner { // la page affichée : celle qui vient d'arriver, ou une page à relire
            if landing { stale.remove(page.id) } else { ready = false; show(page, at: router.nav.address(page)) }
        }
    }
    private var landing = false

    /// Le compte vient de changer par un geste natif : la page gardée, même hors écran, nomme encore celui d'avant, et tout passe par elle. Elle repart.
    func renew() {
        guard router.web.isViewLoaded else { return }
        whenQuiet { [weak self] in self?.alive = false; self?.webView?.load(URLRequest(url: SitePath.url("/fr/"))) }
    }

    /// Un autre onglet est devant : la page quitte la fenêtre, comme sous une fiche. Son contenu vit dans un autre processus : VoiceOver le
    /// lirait sous une vue transparente, cachée ou marquée comme telle.
    func hush() {
        guard router.web.isViewLoaded, let owner, let web = router.web.view, let box = router.web.parent?.view else { return }
        if router.nav.pages(in: router.nav.tab).contains(owner) {
            if web.superview == nil { if !box.bounds.isEmpty { web.frame = box.bounds }; box.addSubview(web) }
        } else if web.superview != nil { leave(owner); web.removeFromSuperview() }
    }

    /// Recharger couperait un envoi en route (visite, cœur, signet) : il finit d'abord.
    private func whenQuiet(_ work: @escaping () -> Void) {
        guard router.writing else { return work() }
        Task { while router.writing { try? await Task.sleep(nanoseconds: 200_000_000) }; work() }
    }

    /// L'écran affiché a changé : la webview le suit, si c'est une page du site.
    func show(_ page: WebPage, at path: String) {
        guard !following else { owner = page; return }
        if let old = owner, old != page { leave(old) }
        turn += 1
        webView?.evaluateJavaScript("window.wcTurn = \(turn)") // après les touchers déjà partis vers la page : ils gardent l'ancien numéro
        if owner != page { owner = page; past = false }
        guard stale.remove(page.id) != nil else { return go(to: path, first: titles[page.id] == nil) }
        if ready { leave(page) } // relue sur place : sa position et son image d'abord
        // Un geste déjà fait (« ?tampon=1 ») ne se rejoue pas.
        go(to: path.contains("tampon=1") || path.contains("scan=1") ? SitePath.page(path) + "/" : path, first: true)
    }

    private func leave(_ old: WebPage) {
        guard ready, !lost, let webView else { return }
        ys[old.id] = Double(webView.scrollView.contentOffset.y)
        let format = UIGraphicsImageRendererFormat(); format.scale = 2; format.opaque = true
        if webView.window != nil, !webView.bounds.isEmpty {
            shots[old.id] = UIGraphicsImageRenderer(bounds: webView.bounds, format: format).image { _ in webView.drawHierarchy(in: webView.bounds, afterScreenUpdates: false) }
        }
        let kept = Set(router.nav.pages.map(\.id))
        shots = shots.filter { kept.contains($0.key) }
        ys = ys.filter { kept.contains($0.key) }
    }

    /// `first` : cet écran s'ouvre. Une page déjà à cette adresse est relue (un geste comme `?tampon=1` se rejoue), et rien ne revient en arrière.
    private func go(to path: String, first: Bool) {
        guard router.web.isViewLoaded else {
            // Première page du site : WebKit démarre sur le fil principal. L'onglet et sa barre s'affichent d'abord.
            ready = false
            Task { try? await Task.sleep(nanoseconds: 60_000_000); router.web.loadViewIfNeeded(); if let owner { go(to: router.nav.address(owner), first: first) } }
            return
        }
        guard webView != nil else { return }
        if alive, !first, let here, SitePath.sansAncre(here) == SitePath.sansAncre(path) { want = nil; return settle() }
        want = (path, Date().timeIntervalSince1970 * 1000)
        leaving = nil
        ready = false
        lost = false
        // La page se mesure en arrivant (la Carte se cadre) : elle ne part que dans son écran, à sa taille. Écran qui tarde : elle part quand même.
        if place == owner { depart(path, first: first) } else {
            leaving = { [weak self] in self?.depart(path, first: first) }
            Task { try? await Task.sleep(nanoseconds: 600_000_000); guard want?.path == path else { return }; leaving?(); leaving = nil }
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard want?.path == path, queued == nil, let webView = self.webView else { return }
            // Le routeur du site n'a pas répondu : on charge l'adresse, dans les seuls cas que WebRetry admet (jamais un lien à usage unique).
            if alive, WebRetry.shouldReload(target: SitePath.url(path), before: asked, now: webView.url, loading: webView.isLoading, fromSystem: false) { load(path) }
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard want?.path == path else { return }
            if !alive || here.map(SitePath.page) != SitePath.page(path) { lost = true } else // jamais une autre page sous ce titre
            { want = nil; settle() }
        }
    }
    /// Où était la webview au moment de la dernière demande.
    private var asked: URL?

    /// L'écran qui contient la webview, et la demande qui attend qu'elle y soit.
    private var place: WebPage?
    private var leaving: (() -> Void)?
    func posed(for page: WebPage) { place = page; leaving?(); leaving = nil }
    private func depart(_ path: String, first: Bool) {
        guard let webView, want?.path == path else { return }
        if opening == path { queued = nil; return } // elle arrive déjà
        if !alive, webView.isLoading { queued = { [weak self] in self?.send(path, first: first) } } else { send(path, first: first) }
    }

    /// L'adresse que la webview charge en naissant, tant qu'elle n'a pas répondu : la page du site déjà demandée, sinon Explorer.
    /// Capacitor charge toujours une page et ne se laisse pas interrompre (sa page hors ligne s'affiche). Une page plus légère qu'Explorer ne
    /// fait rien gagner : l'attente est le démarrage de WebKit.
    private var opening: String?
    func start() -> String {
        "/fr/explore/"
    }

    private func send(_ path: String, first: Bool) {
        guard let webView, want?.path == path else { return }
        queued = nil
        asked = webView.url
        want = (path, Date().timeIntervalSince1970 * 1000)
        guard alive, let here else { return load(path) }
        if SitePath.sansAncre(here) == SitePath.sansAncre(path) { if first { whenQuiet { [weak self] in guard let self, want?.path == path else { return }; alive = false; self.webView?.reload() } } else { want = nil; settle() } }
        else if !first, let back = webView.backForwardList.backItem?.url, SitePath.of(back).map(SitePath.sansAncre) == SitePath.sansAncre(path) {
            webView.goBack() // le site rend l'écran tel qu'il l'a laissé, position comprise
        } else {
            webView.evaluateJavaScript("(function(){var a=document.createElement('a');a.href=\(Self.quoted(SitePath.url(path).absoluteString));a.dataset.wcGo='';a.hidden=true;document.body.appendChild(a);a.click();a.remove()})()")
        }
    }
    private func load(_ path: String) {
        whenQuiet { [weak self] in
            guard let self, want?.path == path else { return }
            alive = false; opening = nil
            webView?.load(URLRequest(url: SitePath.url(path)))
        }
    }
    private static func quoted(_ s: String) -> String { String(data: (try? JSONEncoder().encode(s)) ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\"" }

    /// La bonne page est là : sa position, puis on la découvre.
    private func settle() {
        Perf.mark("web-la")
        guard let owner, let webView else { return }
        lost = false
        let first = titles[owner.id] == nil, y = ys.removeValue(forKey: owner.id) ?? 0
        guard !ready else { return }
        // Une page qui s'ouvre part du haut, même si le doigt venait de lancer la précédente ; une ancre garde la sienne.
        guard y > 8 || (first && !router.nav.address(owner).contains("#")), abs(webView.scrollView.contentOffset.y - y) > 8 else { ready = true; return }
        webView.evaluateJavaScript("scrollTo({ top: \(y), behavior: 'instant' })") { [weak self] _, _ in Task { @MainActor in self?.ready = true } }
    }

    func retry() {
        guard let owner else { return }
        lost = false; ready = false
        want = (router.nav.address(owner), Date().timeIntervalSince1970 * 1000)
        load(router.nav.address(owner))
    }


    // MARK: Écouter

    func attach(_ webView: WKWebView, _ controller: WKUserContentController) {
        // Capacitor crée la webview à 0 × 0 et la charge aussitôt : la page se mesurerait dans le vide. Elle a la taille de l'écran dès le départ.
        if webView.bounds.isEmpty { webView.frame = UIScreen.main.bounds }
        controller.addUserScript(WKUserScript(source: Self.shellScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.add(self, name: "wcShell")
        watch = [
            webView.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.addressChanged() } },
            webView.observe(\.isLoading) { [weak self] web, _ in Task { @MainActor in self?.busySince = web.isLoading ? self?.busySince ?? Date() : nil; self?.addressChanged() } },
            webView.scrollView.observe(\.contentOffset) { [weak self] scroll, _ in MainActor.assumeIsolated { self?.scrolled(scroll) } },
        ]
    }

    private func scrolled(_ scroll: UIScrollView) {
        guard ready, router.nav.page == owner, owner != nil, scroll.isTracking || scroll.isDecelerating || scroll.contentOffset.y < 1 else { return }
        router.scrolled(to: scroll.contentOffset.y, end: scroll.contentSize.height - scroll.bounds.height)
        if (scroll.contentOffset.y > 72) != past { past.toggle() }
    }

    /// Un filtre ou une vue réécrit l'adresse sans changer d'écran ; hors du site, la page hors ligne s'est affichée.
    private func addressChanged() {
        guard let webView else { return }
        if here == nil, webView.url != nil, !webView.isLoading { // la page hors ligne : la demande en attente part d'ici, sinon l'app le dit
            alive = false; opening = nil
            if let queued { return queued() }
            if owner != nil { lost = true; ready = false }
        }
        guard want == nil, let owner, let here, SitePath.page(here) == SitePath.page(router.nav.address(owner)) else { return }
        follow { _ = router.nav.moved(owner, to: here, pushed: false, native: router.isNativeCafe) }
    }
    private func follow(_ change: () -> Void) { following = true; change(); following = false }

    nonisolated func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        // Frontière de confiance : la page principale du site, et rien d'autre.
        guard message.frameInfo.isMainFrame, origin.protocol == "https", origin.host == Site.base.host, let body = message.body as? [String: Any] else { return }
        Task { @MainActor in
            if body["export"] as? Bool == true { return self.router.exportData() }
            if let link = (body["link"] as? String).flatMap(URL.init(string:)) { return self.router.touched(link, byHand: body["byHand"] as? Bool ?? true, turn: body["turn"] as? Int) }
            if let at = (body["at"] as? String).flatMap(URL.init(string:)).flatMap(SitePath.of) { self.landed(at, body) }
        }
    }

    /// Un écran du site est posé : où, comment, et ce qu'il dit du membre (connecté, solde). Rien n'est écrit ni journalisé.
    private func landed(_ path: String, _ body: [String: Any]) {
        alive = true; opening = nil
        landing = true
        defer { landing = false }
        // « me » absent (session illisible, panne) : on ne sait pas, rien ne change.
        var me = body["me"] as? String
        #if DEBUG
        if Debug.stampBase != nil { me = nil } // le membre vient du faux site : la page du vrai n'en dit rien
        #endif
        if let me { router.learned(signedIn: !me.isEmpty, who: me.isEmpty ? nil : me) }
        if let woffees = (body["woffees"] as? String).flatMap({ Int($0.filter(\.isNumber)) }), router.signedIn == true, woffees != router.woffees { router.woffees = woffees }
        if router.signedIn == true, router.initial == nil || !router.met { router.met = true; Task { await router.readMe() } } // l'initiale gardée se relit une fois par lancement
        router.prime()
        if let queued { return queued() }
        guard let page = owner else { return }
        let old = router.nav.address(page)
        if let asked = want {
            guard SitePath.page(path) == SitePath.page(asked.path) || body["began"] as? Double ?? 0 >= asked.at else { return } // une page d'avant la demande
            want = nil
            follow { _ = router.nav.moved(page, to: path, pushed: false, native: router.isNativeCafe) } // l'adresse demandée, ou celle où le site l'a redirigée
        } else if router.nav.page == page {
            follow { _ = router.nav.moved(page, to: path, pushed: body["how"] as? String != "replace" && body["how"] as? String != "traverse", native: router.isNativeCafe) }
        }
        if router.nav.tab == .home, router.nav.path.isEmpty || router.nav.path.last == .catalogue, case .explore(let wanted?) = SiteLink(SitePath.url(path)) { router.filter = wanted }
        if router.nav.tab == .map, router.nav.path.isEmpty, case .map(let wanted?) = SiteLink(SitePath.url(path)) { router.filter = wanted; router.map.refit = true }
        if SitePath.isLogin(old), !SitePath.isLogin(path) { router.signedInAgain() }
        if SitePath.isLogin(path) { return router.loginLanded() } // page réservée ouverte par un invité : la feuille native prend le relais
        if let now = router.nav.page { // connexion finie, page poussée par un script : la webview est déjà sur la bonne
            if owner != now { owner = now; past = false }
            if SitePath.page(router.nav.address(now)) == SitePath.page(path) { settle() } else { show(now, at: router.nav.address(now)) }
            if let title = body["title"] as? String { titles[now.id] = Self.short(title) }
            if (body["bare"] as? Bool ?? false) != untitled.contains(now.id) { untitled.formSymmetricDifference([now.id]) }
        }
    }
    /// « Mon passeport · Where's Coffee? » : le nom de la maison ne titre pas un écran.
    static func short(_ title: String) -> String {
        title.components(separatedBy: CharacterSet(charactersIn: "·|")).first?.trimmingCharacters(in: .whitespaces) ?? title
    }

    /// La réserve du bas, comptée depuis le bord de l'écran, comme dans les écrans natifs (DockRoom) : avec l'indicateur d'accueil, ou sans.
    private static let room: String = {
        let home = DockMetrics(screen: 393, home: true).room(safeBottom: 34), plain = DockMetrics(screen: 393, home: false).room(safeBottom: 0)
        return "max(\(Int(plain))px, calc(\(Int(home))px + env(safe-area-inset-bottom)))"
    }()
    /// Au tout début du document : le site sait qu'il est dans l'app V3 (`data-shell="native"`) et masque sa barre, son retour et un titre que la nôtre porte (docs/api-mobile.md). Puis il dit chaque écran posé,
    /// et rend à l'app les liens que personne dans la page n'a pris. En écoute normale, pas en capture : une feuille, un onglet ou un
    /// interrupteur du site gardent la main ; posé avant le routeur du site, il passe devant lui.
    private static let shellScript = """
    (function () {
      var root = document.documentElement, tell = function (m) { window.webkit.messageHandlers.wcShell.postMessage(m); };
      root.dataset.shell = 'native';
      root.style.setProperty('--shell-bottom', '\(room)'); /* ce que la barre de l'app couvre (docs/api-mobile.md) */
      var how = 'load', began = performance.timeOrigin, at = function () {
        var me = document.querySelector('meta[name="wc-me"]'), w = document.querySelector('[data-woffee-balance]');
        tell({ at: location.href, how: how, began: began, title: document.title, bare: !!document.querySelector('main h1.visually-hidden'), me: me ? me.content : null, woffees: me && me.content && w ? w.textContent : null });
      };
      document.addEventListener('DOMContentLoaded', at);
      addEventListener('pageshow', function (e) { if (e.persisted) { delete window.wcTurn; /* rendue avec un numéro passé */ how = 'traverse'; began = Date.now(); at(); } });
      document.addEventListener('astro:before-preparation', function (e) { how = e.navigationType; began = Date.now(); });
      document.addEventListener('astro:after-swap', function () { setTimeout(at, 32); });
      document.addEventListener('click', function (e) {
        if (e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
        var a = e.target && e.target.closest && e.target.closest('a[href]');
        if (a && a.origin === location.origin && a.pathname === '/api/account/export/') { e.preventDefault(); e.stopImmediatePropagation(); return tell({ export: true }); }
        if (!a || a.target || a.hasAttribute('download') || 'wcGo' in a.dataset || a.origin !== location.origin || /^\\/(api|media)\\//.test(a.pathname)) return;
        if (a.pathname === location.pathname) return;
        e.preventDefault(); e.stopImmediatePropagation();
        tell({ link: a.href, byHand: e.isTrusted, turn: window.wcTurn });
      });
    })();
    """
}
