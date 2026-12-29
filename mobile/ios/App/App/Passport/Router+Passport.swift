import SwiftUI
import WidgetKit

/// Les gestes du Passeport qui mènent ailleurs. Ses lectures passent par le relais commun (AppRouter.relay).
extension AppRouter {
    /// Un lien donné par l'API : l'écran natif s'il existe, sinon la page du site.
    func go(_ path: String) { if let url = URL(string: path, relativeTo: Site.base)?.absoluteURL { shellRoute(url, fromWeb: true) } }

    /// Les widgets et iMessage suivent la collection : le site la donne, l'app la pose (comme StickersPlugin, quand une page du site s'ouvre). Une
    /// réponse d'un compte parti entre-temps n'est pas écrite.
    func pocketStickers() async -> Bool {
        if Self.plancheInventee { return false }
        let mine = passport.life
        guard let answer = await relay("/api/stickers.json"), answer.status == 200, mine == passport.life, let data = try? JSONSerialization.data(withJSONObject: answer.body), StickerBook.save(data) else { return false }
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    /// Le membre est parti ou un autre est là : la collection du précédent quitte les widgets tout de suite, puis le site dit ce qui revient au compte ouvert.
    func emptyPocket() {
        if Self.plancheInventee { return }
        _ = StickerBook.save(Data(#"{"total":0,"stickers":[]}"#.utf8))
        WidgetCenter.shared.reloadAllTimelines()
        Task { _ = await pocketStickers() }
    }

    /// Recette des surfaces (SurfacesGalerie.swift) : la planche inventée reste, l'app n'écrit pas celle du compte par-dessus.
    nonisolated static var plancheInventee: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "WCPlanche") != nil
        #else
        false
        #endif
    }

    /// La connexion, demandée depuis le Passeport : elle se pose dessus, et il reprend.
    func passportSignIn() { openLogin(.sheet(next: nil), follow: false) }
}
