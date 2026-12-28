import SwiftUI
import UIKit

/// Une page du site, écran de la pile comme un autre : la barre et le retour sont ceux de l'app, la page n'a ni l'un ni l'autre.
struct WebScreen: View {
    let page: WebPage
    /// La racine d'un onglet : sa barre est celle de RootBar.
    let root: AppTab?
    @ObservedObject var stage: WebStage

    private var mine: Bool { stage.owner == page }

    var body: some View {
        ZStack {
            T.crema.ignoresSafeArea()
            if mine { WebHost(page: page).ignoresSafeArea(edges: .bottom).opacity(stage.lost ? 0 : 1).accessibilityHidden(!stage.ready) }
            if !mine || !stage.ready && !stage.lost { cover } // « Pas de réseau » ne s'écrit pas sur l'image d'avant
            if mine, stage.lost { offline }
        }
        .navigationTitle(root?.title ?? stage.titles[page.id] ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Tant que la page montre son titre, la barre ne le reprend qu'une fois qu'il a défilé ; sinon elle le porte.
            if root == nil {
                ToolbarItem(placement: .principal) {
                    Text((stage.titles[page.id] ?? "").poster).font(.bar).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: 240)
                        .opacity(stage.untitled.contains(page.id) || mine && stage.past ? 1 : 0).animation(Motion.change, value: stage.past).accessibilityHidden(true)
                }
            }
        }
        .toolbarBackground(T.crema, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    /// La page telle qu'on l'a quittée, ou un papier nu le temps qu'elle arrive.
    @ViewBuilder private var cover: some View {
        if let shot = stage.shots[page.id] {
            GeometryReader { g in Image(uiImage: shot).resizable().frame(width: g.size.width, height: g.size.width * shot.size.height / max(1, shot.size.width)) }
                .ignoresSafeArea(edges: .bottom).accessibilityHidden(true).allowsHitTesting(false)
        } else if !stage.lost {
            T.crema.ignoresSafeArea()
            Waiting(label: "Chargement de la page")
        }
    }

    private var offline: some View {
        StateMessage(title: "Pas de réseau", text: "Cette page vient du site. Vérifie ta connexion, puis réessaie.", drawing: "Pluie") {
            Button("Réessayer") { stage.retry() }.buttonStyle(ActStyle())
        }
    }
}

/// La place de la webview dans l'écran qui la tient. Elle passe d'un écran à l'autre : celui qui la perd ne la retire que si elle est encore à lui.
private struct WebHost: UIViewControllerRepresentable {
    let page: WebPage
    final class Box: UIViewController {
        /// L'écran quitté est encore mis à jour pendant qu'il s'en va : il ne reprend pas ce qui n'est plus à lui.
        func claim(for page: WebPage) {
            let web = AppRouter.shared.web
            guard web.parent !== self, AppRouter.shared.stage.owner == page else { return }
            // Entrer dans la fenêtre fait attendre l'app après la page (WebKit) : l'onglet touché et sa barre se dessinent d'abord.
            guard AppRouter.shared.stage.ready || waited else {
                if !waiting { waiting = true; DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.waiting = false; self?.waited = true; self?.claim(for: page); self?.waited = false } }
                return
            }
            web.willMove(toParent: nil); web.view.removeFromSuperview(); web.removeFromParent()
            addChild(web)
            Perf.mark("web-pose")
            fit(web)
            view.addSubview(web.view)
            Perf.mark("web-posee")
            web.didMove(toParent: self)
            yieldToBack()
            AppRouter.shared.stage.hush()
            AppRouter.shared.stage.posed(for: page)
        }
        /// Jamais de taille nulle : une page construite dans 0 × 0 garde les mesures par défaut de ce qu'elle dessine (la Carte, 300 pt de haut).
        private func fit(_ web: UIViewController) { if !view.bounds.isEmpty { web.view.frame = view.bounds } }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            let web = AppRouter.shared.web
            if web.parent === self { fit(web) }
        }
        private var waiting = false, waited = false
        override func didMove(toParent parent: UIViewController?) { super.didMove(toParent: parent); yieldToBack() }
        /// Depuis le bord gauche, le retour du système passe avant le défilement de la page.
        private func yieldToBack() {
            guard let back = navigationController?.interactivePopGestureRecognizer else { return }
            AppRouter.shared.web.webView?.scrollView.panGestureRecognizer.require(toFail: back)
        }
        func release() {
            let web = AppRouter.shared.web
            guard web.parent === self else { return }
            web.willMove(toParent: nil); web.view.removeFromSuperview(); web.removeFromParent()
        }
    }
    func makeUIViewController(context: Context) -> Box { Box() }
    func updateUIViewController(_ box: Box, context: Context) { box.claim(for: page) }
    static func dismantleUIViewController(_ box: Box, coordinator: ()) { box.release() }
}
