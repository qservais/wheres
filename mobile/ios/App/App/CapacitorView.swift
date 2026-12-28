import SwiftUI
import Capacitor

public struct CapacitorView: UIViewControllerRepresentable {
    public func makeUIViewController(context: Context) -> CAPBridgeViewController {
        // Mode natif : toujours la même webview, gardée par AppRouter, qu'elle soit à l'écran ou non.
        AppRouter.isNative ? AppRouter.shared.web : AppViewController()
    }

    public func updateUIViewController(_ vc: CAPBridgeViewController, context: Context) {}
}

final class AppViewController: CAPBridgeViewController {
    private var loading: NSKeyValueObservation?
    private var moved: NSKeyValueObservation?

    /// Mode natif : la webview, hors écran au lancement, part de la page Explorer du site (en V3, de WebStage.start) et non de l'accueil. L'accueil lance le guide
    /// de première ouverture (src/scripts/guide.ts), qui s'ouvrirait sans être vu puis surgirait au premier onglet web.
    /// `appStartPath` ne convient pas : Capacitor exige alors ce chemin dans www/. Les autres pages restent permises par `allowNavigation`.
    override func instanceDescriptor() -> InstanceDescriptor {
        let descriptor = super.instanceDescriptor()
        if AppRouter.isNative, descriptor.serverURL == "https://wheres.coffee/fr/" { descriptor.serverURL = "https://wheres.coffee" + (AppRouter.isV3 ? AppRouter.shared.stage.start() : "/fr/explore/") }
        #if DEBUG
        if let host = Site.base.host, host != "wheres.coffee" { // -WCSiteBase : le site du dépôt lancé en local, jamais dans une app publiée
            descriptor.serverURL = descriptor.serverURL?.replacingOccurrences(of: "https://wheres.coffee", with: Site.base.absoluteString)
            descriptor.allowedNavigationHostnames.append(host)
        }
        #endif
        return descriptor
    }

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(NearbyPlugin())
        bridge?.registerPluginInstance(SignInPlugin())
        bridge?.registerPluginInstance(StickersPlugin())
        bridge?.registerPluginInstance(IntroPlugin())
        if #available(iOS 16.2, *) { bridge?.registerPluginInstance(TourPlugin()) } // absent avant : le site ne propose pas le tour
        guard let webView else { return }
        // Page chargée, ou échouée (hors ligne) : dans les deux cas l'intro n'a plus rien à attendre.
        // En mode natif, c'est Explorer qui lève l'intro (NativeRoot) : la webview charge hors écran.
        loading = webView.observe(\.isLoading) { webView, _ in
            guard !webView.isLoading else { return }
            #if DEBUG
            Perf.mark("web-loaded \(webView.url?.path ?? "")")
            #endif
            if !AppRouter.isNative { DispatchQueue.main.async { LaunchIntro.shared.ready() } }
        }
        #if DEBUG // repères de mesure : une adresse du site peut nommer un membre, elle ne s'écrit pas dans les journaux d'une app publiée
        moved = webView.observe(\.url) { webView, _ in Perf.mark("web-url \(webView.url?.path ?? "")") }
        #endif
        if AppRouter.isNative { AppRouter.shared.attach(webView) }
        // Glisser depuis le bord gauche pour revenir. Le geste de Safari emporte toute la page, menu compris : on ne donne au site
        // que la course du doigt, et lui ne déplace que l'écran (src/scripts/router.ts).
        // En V3, une page du site est un écran de la pile : le geste est celui du système (App/Shell/).
        if AppRouter.isV3 { return }
        let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(swipeBack))
        edge.edges = .left
        webView.addGestureRecognizer(edge)
        webView.scrollView.panGestureRecognizer.require(toFail: edge)
    }

    @objc private func swipeBack(_ gesture: UIScreenEdgePanGestureRecognizer) {
        let phase: String
        switch gesture.state {
        case .began: phase = "start"
        case .changed: phase = "move"
        case .ended: phase = "end"
        default: phase = "cancel"
        }
        let x = Int(gesture.translation(in: view).x), speed = Int(gesture.velocity(in: view).x)
        webView?.evaluateJavaScript("document.dispatchEvent(new CustomEvent('wc:swipe', { detail: { phase: '\(phase)', x: \(x), speed: \(speed) } }))")
    }
}
