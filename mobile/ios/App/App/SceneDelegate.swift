import UIKit
import Capacitor
import WidgetKit

// Raccourcis d'icône (UIApplicationShortcutItems dans Info.plist) : SwiftUI ne les expose pas, d'où ce délégué.
// Le « type » d'un raccourci est son URL. Elle suit le même chemin qu'un lien universel : SceneDelegateProxy
// attend que la webview soit prête, puis le plugin App émet appUrlOpen et le web navigue (src/scripts/native.ts).
// Ne pas implémenter scene(_:openURLContexts:) ni scene(_:continue:) ici : ils couperaient .onOpenURL d'App.swift.
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    // Lancement à froid depuis un raccourci.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        LaunchIntro.shared.direct = !connectionOptions.urlContexts.isEmpty || !connectionOptions.userActivities.isEmpty || connectionOptions.shortcutItem != nil || connectionOptions.notificationResponse != nil
        if let item = connectionOptions.shortcutItem {
            open(item)
        }
        // Lancement à froid depuis une notification de café (NearbyPlugin.swift) : le pont Capacitor naît trop tard pour la recevoir à coup sûr.
        if let extra = connectionOptions.notificationResponse?.notification.request.content.userInfo["cap_extra"] as? [String: Any],
           let url = (extra["url"] as? String).flatMap(URL.init(string:)) {
            AppRouter.open(url) // fiche ou Explorer : écran natif ; le reste : la webview, comme avant
        }
    }

    // Lancement et retour dans l'app : iOS ne décompte pas les rechargements demandés app ouverte.
    func sceneWillEnterForeground(_ scene: UIScene) { WidgetCenter.shared.reloadAllTimelines() }

    // App déjà ouverte.
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(open(shortcutItem))
    }

    @discardableResult
    private func open(_ item: UIApplicationShortcutItem) -> Bool {
        guard let url = URL(string: item.type) else { return false }
        AppRouter.open(url) // fiche ou Explorer : écran natif ; le reste : la webview, comme avant
        return true
    }
}
