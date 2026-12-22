import UIKit
import Capacitor

// Raccourcis d'icône (UIApplicationShortcutItems dans Info.plist) : SwiftUI ne les expose pas, d'où ce délégué.
// Le « type » d'un raccourci est son URL. Elle suit le même chemin qu'un lien universel : SceneDelegateProxy
// attend que la webview soit prête, puis le plugin App émet appUrlOpen et le web navigue (src/scripts/native.ts).
// Ne pas implémenter scene(_:openURLContexts:) ni scene(_:continue:) ici : ils couperaient .onOpenURL d'App.swift.
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    // Lancement à froid depuis un raccourci.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem {
            open(item)
        }
    }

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
        SceneDelegateProxy.shared.handle(openURL: url)
        return true
    }
}
