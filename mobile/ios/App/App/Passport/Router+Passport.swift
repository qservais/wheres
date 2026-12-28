import SwiftUI
import WidgetKit

/// Les gestes du Passeport qui mènent ailleurs. Ses lectures passent par le relais commun (AppRouter.relay).
extension AppRouter {
    /// Un lien donné par l'API : l'écran natif s'il existe, sinon la page du site.
    func go(_ path: String) { if let url = URL(string: path, relativeTo: Site.base)?.absoluteURL { shellRoute(url, fromWeb: true) } }

    /// Les widgets et iMessage suivent la collection : le site la donne, l'app la pose (comme StickersPlugin, quand une page du site s'ouvre). Une
    /// réponse d'un compte parti entre-temps n'est pas écrite.
    func pocketStickers() async -> Bool {
        let mine = passport.life
        guard let answer = await relay("/api/stickers.json"), answer.status == 200, mine == passport.life, let data = try? JSONSerialization.data(withJSONObject: answer.body), StickerBook.save(data) else { return false }
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    /// Le membre est parti ou un autre est là : la collection du précédent quitte les widgets tout de suite, puis le site dit ce qui revient au compte ouvert.
    func emptyPocket() {
        _ = StickerBook.save(Data(#"{"total":0,"stickers":[]}"#.utf8))
        WidgetCenter.shared.reloadAllTimelines()
        Task { _ = await pocketStickers() }
    }

    /// La connexion, demandée depuis le Passeport. Elle revient au journal du site, qui n'attribue rien à l'ouverture (le passeport du site, si) ;
    /// l'écran natif reprend aussitôt (Nav.moved).
    func passportSignIn() { visit(SitePath.url("/fr/connexion/?next=%2Ffr%2Fpassport%2Fjournal%2F")) }
}
