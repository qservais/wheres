import Capacitor
import os
import SwiftUI
import WebKit

/// Qui est à l'écran : Explorer et la fiche en natif, ou la webview pour le reste du site (issue 219, premier lot).
/// Une seule barre à la fois : la barre native avec les écrans natifs, le grain du site avec la webview.
@MainActor
final class AppRouter: NSObject, ObservableObject, WKScriptMessageHandler {
    /// Retour arrière : `WCNativeExplorer` à faux (Info.plist, ou `-WCNativeExplorer NO` au lancement) rend le démarrage dans la webview seule.
    nonisolated static let isNative: Bool = {
        let key = "WCNativeExplorer"
        if UserDefaults.standard.object(forKey: key) != nil { return UserDefaults.standard.bool(forKey: key) }
        return Bundle.main.object(forInfoDictionaryKey: key) as? Bool ?? true
    }()
    static let shared = AppRouter()

    let store = ExploreStore()
    /// La seule webview de l'app, avec ses plugins : créée au lancement, gardée, attachée à l'écran seulement quand elle s'affiche.
    private(set) lazy var web = AppViewController()

    @Published var path: [CafeRoute] = [] {
        didSet {
            if path != oldValue { openBar() } // nouvel écran : la barre est ouverte, d'où qu'on vienne
            if path.isEmpty, !oldValue.isEmpty, cameFromWeb { cameFromWeb = false; showsWeb = true } // fiche ouverte depuis le site : le retour y ramène
        }
    }
    /// La barre basse est repliée en grain (défilement vers le bas), comme sur le site.
    @Published private(set) var collapsed = false
    /// Une saisie est en cours (clavier levé) : rien ne se replie, et la barre s'efface comme sur le site.
    @Published var typing = false
    private var grain = Grain()

    func scrolled(to y: Double, end: Double) {
        grain.scrolled(to: y, end: end, held: typing)
        if grain.collapsed != collapsed { collapsed = grain.collapsed }
    }
    func openBar() { grain.open(); collapsed = false }
    @Published var filter = ExploreFilter()
    @Published private(set) var showsWeb = false
    /// La webview n'a pas encore l'écran demandé : un voile Crema évite de montrer la page d'avant.
    @Published private(set) var settling = false
    /// La webview n'est pas sur le site (page hors ligne) : son grain manque, l'app offre le retour.
    @Published private(set) var webLost = false
    /// Debug (`-WCScript`) : la ligne ou la section à amener en haut de l'écran, faute de doigt dans un simulateur sans interface.
    @Published var anchor: String?

    private var cameFromWeb = false
    private var stamping: (cafe: Cafe, from: URL?)?
    private var target: URL?
    private var lastURL: URL?
    private var loadedOnce = false
    private var watch: [NSKeyValueObservation] = []

    /// Liens universels, raccourcis d'icône, notifications : une fiche ou Explorer s'ouvrent en natif, sans empiler ; le reste va au site.
    nonisolated static func open(_ url: URL) {
        guard isNative else { return SceneDelegateProxy.shared.handle(openURL: url) }
        Task { @MainActor in
            await shared.store.settled() // au lancement : savoir si ce café est dans le guide
            shared.route(url, fromWeb: false)
        }
    }

    private func route(_ url: URL, fromWeb: Bool) {
        switch SiteLink(url) {
        case .explore(let wanted):
            if let wanted { filter = wanted }
            cameFromWeb = false
            path = []
            showsWeb = false
        case .cafe(let route) where store.cafe(route) != nil || store.knownDetail(route) != nil:
            cameFromWeb = fromWeb && showsWeb
            if path != [route] { path = [route] }
            showsWeb = false
        case .cafe(let route) where store.cafes.contains { $0.citySlug == route.city }:
            // Pas dans la liste, mais dans une ville du guide : un café fermé pour de bon, ou une autre page du site de même forme. Le détail tranche.
            Task {
                if await store.detail(route) != nil { self.route(url, fromWeb: fromWeb) } else { stamping = nil; show(url) }
            }
            return
        default:
            stamping = nil
            show(url)
        }
        Debug.dump("route")
    }

    enum Tab: String, CaseIterable { case explore = "Explorer", map = "Carte", stamp = "Tampon", passport = "Passeport", me = "Moi" }

    func select(_ tab: Tab) {
        Kit.selection()
        switch tab {
        case .explore: path = []
        case .map: route(Site.base.appendingPathComponent("fr/carte/"), fromWeb: false)
        case .passport: route(Site.base.appendingPathComponent("fr/passport/"), fromWeb: false)
        case .me: route(Site.base.appendingPathComponent("fr/profil/"), fromWeb: false)
        case .stamp:
            // Le tampon central du site ouvre la feuille « Où es-tu ? » (TabBar.astro, bouton [data-stamp]) : on touche ce bouton-là.
            // Page sans ce bouton, ou hors ligne : le raccourci « Je suis sur place », qui existe déjà en icône.
            show(nil)
            web.webView?.evaluateJavaScript("(function(){var b=document.querySelector('[data-stamp]');if(!b)return false;b.click();return true})()") { [weak self] done, _ in
                Task { @MainActor in if done as? Bool != true { self?.show(URL(string: "https://wheres.coffee/fr/passport/?scan=1")) } }
            }
            Debug.dump("stamp")
        }
    }

    /// « Tamponner » : le parcours du tampon reste celui du site pour ce lot. Son retour ramène à la fiche native.
    func stamp(_ cafe: Cafe) {
        Kit.impact()
        stamping = (cafe, web.webView?.url)
        show(URL(string: cafe.url.absoluteString + "?tampon=1"))
        Debug.dump("tamponner")
    }

    func backToExplore() { stamping = nil; cameFromWeb = false; showsWeb = false }

    private func show(_ url: URL?) {
        web.loadViewIfNeeded()
        showsWeb = true
        guard let url, let webView = web.webView, webView.url != url else { return }
        target = url
        settling = true
        // Le site est chargé : son routeur change d'écran sans recharger (appUrlOpen, src/scripts/native.ts). Sinon, chargement complet.
        if webView.url?.host == Site.base.host, !webView.isLoading { SceneDelegateProxy.shared.handle(openURL: url) } else { webView.load(URLRequest(url: url)) }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let self, self.settling, self.target == url else { return }
            if webView.url?.path != url.path, !webView.isLoading { webView.load(URLRequest(url: url)) } // le routeur n'a pas répondu
            self.settling = false
        }
    }

    // MARK: Ce que la webview nous dit

    /// Appelé une fois par AppViewController : suit l'adresse de la webview et reçoit les liens que le site adresse à un écran natif.
    func attach(_ webView: WKWebView) {
        let controller = webView.configuration.userContentController
        controller.addUserScript(WKUserScript(source: Self.linkScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.add(self, name: "wcNative")
        watch = [
            webView.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.webMoved() } },
            webView.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.webMoved() } },
        ]
    }

    /// Un lien vers Explorer ou vers une page à trois segments, touché dans le site : l'app décide avant le routeur du site.
    /// Les liens avec `?` ou `#` (tampon, scan) et tout le reste suivent leur cours.
    private static let linkScript = """
    document.addEventListener('click', function (e) {
      if (e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      var a = e.target && e.target.closest && e.target.closest('a[href]');
      if (!a || a.target || a.origin !== 'https://wheres.coffee' || a.hash) return;
      var cafe = !a.search && /^\\/fr\\/[a-z0-9-]+\\/[a-z0-9-]+\\/[a-z0-9-]+\\/$/.test(a.pathname);
      if (!cafe && a.pathname !== '/fr/explore/') return;
      e.preventDefault(); e.stopImmediatePropagation();
      window.webkit.messageHandlers.wcNative.postMessage(a.href);
    }, true);
    """

    nonisolated func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body as? String, main = message.frameInfo.isMainFrame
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
        if settling, url.path == target?.path, !webView.isLoading { settling = false }
        guard url != lastURL else { return }
        lastURL = url
        if showsWeb, let s = stamping {
            // Tampon ouvert depuis la fiche native : tant qu'on reste sur la page du café, rien. Le retour du site (page d'avant, ou page de la
            // ville) ramène à la fiche native ; toute autre destination est une navigation ordinaire dans le site.
            if url.path == s.cafe.url.path || settling { return }
            stamping = nil
            if url == s.from || url.path == "/fr/\(s.cafe.countrySlug)/\(s.cafe.citySlug)/" || url.path == "/fr/explore/" { showsWeb = false }
        } else if !showsWeb, loadedOnce, case .cafe(let r) = SiteLink(url), store.cafe(r) != nil {
            // La webview, hors écran, vient d'ouvrir une fiche : une notification de café touchée (src/scripts/native.ts). La fiche native la remplace.
            if path != [r] { path = [r] }
        }
    }
}

struct NativeRoot: View {
    @ObservedObject private var router = AppRouter.shared
    @SceneStorage("wc.explore") private var saved: Data?
    @State private var topRow: String?
    @Environment(\.scenePhase) private var phase

    private struct Saved: Codable { var filter: ExploreFilter; var path: [CafeRoute]; var top: String? }

    var body: some View {
        ZStack {
            NavigationStack(path: $router.path) {
                ExploreView(store: router.store, filter: $router.filter, topRow: $topRow)
                    .navigationDestination(for: CafeRoute.self) { CafeView(route: $0, store: router.store) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !router.typing { NativeTabBar(router: router) } }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in router.typing = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in router.typing = false }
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
        .environmentObject(router)
        .onAppear {
            if let saved, let s = try? JSONDecoder().decode(Saved.self, from: saved) { router.filter = s.filter; router.path = s.path; topRow = s.top }
        }
        .onChange(of: phase) { now in // iOS 16 : la forme à un paramètre est la seule disponible
            if now == .background { saved = try? JSONEncoder().encode(Saved(filter: router.filter, path: router.path, top: topRow)) }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let icons: [AppRouter.Tab: String] = [.explore: "NavExplore", .map: "NavMap", .stamp: "NavStamp", .passport: "NavPassport", .me: "NavProfile"]
    private var collapsed: Bool { router.collapsed }

    var body: some View {
        ZStack {
            tabs
                .opacity(collapsed ? 0 : 1).scaleEffect(collapsed && !reduceMotion ? 0.85 : 1)
                .allowsHitTesting(!collapsed).accessibilityHidden(collapsed)
            Button { router.openBar() } label: {
                Image("NavBean").resizable().frame(width: 26, height: 26).foregroundStyle(T.crema)
                    .frame(width: DesignTokens.tabbarH, height: DesignTokens.tabbarH).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .opacity(collapsed ? 1 : 0).allowsHitTesting(collapsed).accessibilityHidden(!collapsed)
            .accessibilityLabel("Explorer. Ouvrir la navigation")
        }
        .frame(maxWidth: collapsed ? DesignTokens.tabbarH : .infinity)
        .frame(height: DesignTokens.tabbarH)
        .background(Capsule().fill(collapsed ? T.cobalt : Kit.paperHi))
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
        .opacity(collapsed ? 0 : 1).scaleEffect(collapsed && !reduceMotion ? 0.5 : 1).allowsHitTesting(!collapsed).accessibilityHidden(collapsed)
        .accessibilityLabel("Tamponner : enregistrer un passage")
        .accessibilityShowsLargeContentViewer { Label { Text("Tampon") } icon: { Image("NavStamp") } }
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
    static func mark(_ name: String) { log.notice("perf \(name, privacy: .public) +\(sinceStart, privacy: .public) ms") }
    @MainActor static func once(_ name: String) { if seen.insert(name).inserted { mark(name) } }
}

/// Outils de vérification, en debug seulement (mobile/ios/tests/README.md) : `-WCOpen <url>` ouvre un lien comme le ferait le système,
/// `-WCDumpViews YES` écrit la hiérarchie de vues dans les journaux (preuve qu'aucune webview ne dessine Explorer ni la fiche),
/// `-WCPerf YES` date chaque toucher, `-WCScript` enchaîne des étapes sans toucher l'écran.
enum Debug {
    private static let log = Logger(subsystem: "coffee.wheres.app", category: "debug")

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
            case "back": path = []
            case "scroll": anchor = arg
            case "tab": Tab(rawValue: arg).map(select)
            case "stamp": if let cafe = path.last.flatMap(store.cafe) { stamp(cafe) }
            case "query": filter.query = arg
            case "tags": filter.tags = Set(arg.split(separator: ",").map(String.init))
            case "opennow": filter.openNow = true
            case "explore": backToExplore()
            case "js": _ = try? await web.webView?.evaluateJavaScript(arg) // un clic dans le site : « js:document.querySelector('a[href="/fr/explore/"]').click() »
            default: break
            }
        }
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
