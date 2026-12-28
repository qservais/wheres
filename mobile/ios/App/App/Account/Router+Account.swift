import AuthenticationServices
import SwiftUI
import UIKit

// Le compte, vu du routeur. Il n'y a qu'une session : le cookie HttpOnly que Better Auth pose dans la webview de l'app. La connexion native appelle les
// routes de Better Auth depuis cette webview, en même origine ; WebKit range le cookie, et toutes les lectures, écritures et widgets, qui passent déjà
// par là, en vivent. L'app ne voit ni ne garde aucun jeton de session.
extension AppRouter {
    struct AccountAnswer { let status: Int; let body: [String: Any]; let at: String; let retryAfter: Double? }

    /// Un envoi JSON à une route du compte. De la réponse, seuls un code, une erreur et « supprimé » passent le pont : Better Auth y joint un jeton de
    /// session, qui reste dans la page. `follow` : un lien à ouvrir (GET), au lieu d'un envoi ; sa redirection n'est pas suivie
    /// (le passeport du site attribue des stickers à l'ouverture), le navigateur en garde quand même le cookie. nil : pas de réponse, l'envoi a pu aboutir.
    /// `only` : l'envoi ne part que si le site reconnaît encore ce compte (409 sinon), vérifié juste avant, dans la même page.
    func send(_ path: String, _ json: [String: Any] = [:], follow: Bool = false, only: String = "", within: Double = 15) async -> AccountAnswer? {
        #if DEBUG
        if let base = Debug.stampBase { return await Self.sendTest(path, json, follow: follow, base: base) }
        #endif
        writes += 1
        defer { writes -= 1 }
        guard let out = await call("""
        if (only) {
          const s = await fetch('/api/auth/get-session', { cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
          const u = s.ok ? await s.json() : null;
          if (!s.ok || !u || !u.user) return { status: s.ok ? 401 : 503, body: {}, at: '', retry: 0 };
          if (u.user.id.slice(0, 8) !== only) return { status: 409, body: { error: 'autre_compte' }, at: '', retry: 0 };
        }
        const r = await fetch(path, follow ? { cache: 'no-store', redirect: 'manual', signal: AbortSignal.timeout(ms) }
          : { method: 'POST', cache: 'no-store', headers: { 'content-type': 'application/json', accept: 'application/json' }, body: JSON.stringify(json), signal: AbortSignal.timeout(ms) });
        let j = {}; if (!follow) try { j = await r.json() || {}; } catch (e) {}
        const text = (v) => typeof v === 'string' ? v : '';
        return { status: r.status, body: { code: text(j.code), error: text(j.error), deleted: j.deleted === true }, at: r.url, retry: Number(r.headers.get('x-retry-after') || r.headers.get('retry-after')) || 0 };
        """, arguments: ["path": path, "json": json, "follow": follow, "only": only, "ms": within * 1000], within: within + (only.isEmpty ? 3 : 11)), let status = out["status"] as? Int else { return nil }
        return AccountAnswer(status: status, body: out["body"] as? [String: Any] ?? [:], at: out["at"] as? String ?? "", retryAfter: (out["retry"] as? Double).flatMap { $0 > 0 ? $0 : nil })
    }

    /// Qui le site reconnaît, là, maintenant. Seuls le repère court du compte et l'heure de connexion sortent de la page.
    func whoIs(tries: Int = 1) async -> WhoIs {
        var who = WhoIs.unknown
        for i in 0..<tries where who == .unknown {
            if i > 0 { try? await Task.sleep(nanoseconds: 800_000_000) }
            who = await askWho()
        }
        return who
    }
    private func askWho() async -> WhoIs {
        #if DEBUG
        if let base = Debug.stampBase {
            guard let (data, http) = await Debug.fetch("/api/auth/get-session", post: false, base: base) else { return .unknown }
            let s = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? [String: Any]
            return WhoIs(status: http.statusCode, id: s?["id"] as? String ?? "", since: s?["since"] as? Double)
        }
        #endif
        guard await siteBack(), let out = await call("""
        const r = await fetch('/api/auth/get-session', { cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
        if (!r.ok) return { status: r.status };
        const s = await r.json();
        return { status: 200, id: s && s.user ? s.user.id.slice(0, 8) : '', since: s && s.session ? Date.parse(s.session.createdAt) || 0 : 0 };
        """, arguments: [:]) else { return .unknown }
        return WhoIs(status: out["status"] as? Int, id: out["id"] as? String, since: out["since"] as? Double)
    }

    // MARK: Se connecter

    /// La feuille de connexion, sur l'écran affiché : il ne bouge pas, et l'intention (`wish`) attend dessous. `follow` : la connexion a été demandée par
    /// une page ou un lien, elle mène à leur adresse ; sinon on reste où l'on est.
    func openLogin(_ link: LoginLink, follow: Bool) {
        switch link {
        case .sheet(let next): wish = nil; login.open(next: follow ? next : nil)
        case .magic(let path, let next):
            var confirming: String?
            if case .login = sheet { confirming = login.confirming }
            login.open(next: next, confirming: confirming, reason: login.reason, link: path) // rien ne s'ouvre sans l'accord de la personne
        }
        presentLogin()
    }
    /// L'adresse du compte ouvert, pour la dire à l'écran après un lien.
    func accountEmail() async -> String? { (await relay("/api/me/settings/"))?.body["email"] as? String }
    /// Le site veut une connexion de moins d'un jour avant d'effacer un compte, ou de décider dans la Gestion.
    func confirmLogin(of id: String, to reason: LoginReason = .erase) { login.open(next: nil, confirming: id, reason: reason); presentLogin() }

    /// Une page du site a mené à sa connexion : elle quitte la pile, la feuille prend sa place et y ramène ensuite.
    func loginLanded() {
        guard let page = nav.page, let link = LoginLink(nav.address(page)), case .sheet = link else { return }
        if !path.isEmpty { path.removeLast() }
        openLogin(link, follow: true)
    }

    func presentLogin() {
        let turn = login.turn
        sheet = nil
        Task { // une feuille qui se ferme encore empêcherait celle-ci de s'ouvrir
            for _ in 0..<20 where Self.presenting { try? await Task.sleep(nanoseconds: 100_000_000) }
            if sheet == nil, turn == login.turn { sheet = .login(turn) }
        }
    }
    private static var presenting: Bool { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController }.first != nil }

    // MARK: Partir

    /// Annoncé seulement quand le site ne reconnaît plus personne.
    func signOut() async {
        guard await siteBack(tries: 20) else { return say("Pas de réseau. Ton compte est toujours ouvert ici.") }
        switch await closeSession() {
        case .guest: say("C’est fait. Ton compte est fermé sur cet iPhone.")
        case .member: say("La déconnexion n’a pas abouti. Réessaie.")
        case .unknown: say("Pas de réponse du site. On ne sait pas encore si ton compte est fermé ici.")
        }
    }

    private func closeSession() async -> WhoIs {
        _ = await send("/api/auth/sign-out")
        let who = await whoIs(tries: 3)
        if who == .guest {
            memberLeft()
            nav.path = Array(nav.path.prefix { $0 != .me(.settings) })
        }
        return who
    }

    // MARK: Accès Apple

    /// Le membre reconnu par le site se connecte-t-il avec Apple ? Relu chez Better Auth à chaque besoin : l'identifiant Apple reste en mémoire le temps
    /// de la question, jamais sur l'appareil.
    func appleLink(tries: Int = 2) async -> AppleLink {
        for i in 0..<tries {
            if i > 0 { try? await Task.sleep(nanoseconds: 800_000_000) }
            let link = await askApple()
            if link != .unknown { return link }
        }
        return .unknown
    }
    private func askApple() async -> AppleLink {
        #if DEBUG
        if let base = Debug.stampBase {
            guard let (data, http) = await Debug.fetch("/api/auth/list-accounts", post: false, base: base) else { return .unknown }
            return AppleLink(status: http.statusCode, accounts: (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]])
        }
        #endif
        guard await siteBack(), let out = await call("""
        const r = await fetch('/api/auth/list-accounts', { cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
        if (!r.ok) return { status: r.status };
        return { status: 200, accounts: (await r.json()).map((a) => ({ providerId: a.providerId, accountId: a.accountId })) };
        """, arguments: [:]) else { return .unknown }
        return AppleLink(status: out["status"] as? Int, accounts: out["accounts"] as? [[String: Any]])
    }

    static let appleRetired = ASAuthorizationAppleIDProvider.credentialRevokedNotification
    /// iOS prévient qu'un accès Apple a été retiré, sans dire lequel : la session ne se ferme que si c'est celui du membre que le site reconnaît.
    func watchApple() async {
        for await _ in NotificationCenter.default.notifications(named: Self.appleRetired) { await appleRevoked(told: true) }
    }
    /// Retiré pendant que l'app était fermée : iOS ne prévient plus, on le lui demande au lancement.
    func checkApple() async {
        for _ in 0..<20 where signedIn == nil { try? await Task.sleep(nanoseconds: 500_000_000) } // la première page le dit
        if signedIn == true { await appleRevoked(told: false) }
    }
    private func appleRevoked(told: Bool) async {
        guard case .user(let user, let others) = await appleLink(tries: 3), await Self.appleState(user) == .revoked else { return }
        if others { // il s'ouvre encore autrement : rien à fermer, et rien à répéter à chaque lancement
            if told { say("Tu as retiré l’accès Apple de l’app. Ton compte reste ouvert\u{00A0}: tu peux toujours te connecter autrement.") }
            return
        }
        guard await closeSession() == .guest else { return }
        say("Tu as retiré l’accès Apple de l’app\u{00A0}: ton compte est fermé sur cet iPhone. Rien n’est effacé.")
    }
    private static func appleState(_ user: String) async -> ASAuthorizationAppleIDProvider.CredentialState? {
        #if DEBUG
        if Debug.stampBase != nil { return UserDefaults.standard.bool(forKey: "WCAppleRetire") ? .revoked : .authorized } // compte inventé : iOS ne le connaît pas
        #endif
        return try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: user)
    }

    enum Deletion: Equatable { case done, confirm, other, failed(String) }
    /// `id` : le compte dont l'écran a montré la suppression. Un autre compte ouvert entre-temps n'est jamais effacé à sa place, et rien ne part
    /// sans que le site ait d'abord dit qui il reconnaît.
    func deleteAccount(_ id: String) async -> Deletion {
        let who = await whoIs(tries: 2)
        guard let now = who.id else {
            if who == .guest { memberLeft() }
            return .failed(who == .guest ? "Ta session est fermée. Rien n’a été supprimé." : "Pas de réponse du site. Rien n’a été supprimé.")
        }
        guard now == id else { learned(signedIn: true, who: now); return .other }
        guard who.recent(at: Date()) else { return .confirm }
        let r = await send("/api/account/delete/", ["who": id], only: id, within: 30) // `who` : le site refuse aussi, une fois la vérification en ligne
        switch DeleteReply(status: r?.status, body: r?.body ?? [:], at: r?.at ?? "") {
        case .deleted: memberLeft(); return .done
        case .confirm: return .confirm
        case .other: return .other
        case .unknown:
            let after = await whoIs(tries: 3)
            if after == .guest { memberLeft() }
            return .failed(DeleteReply.said(after))
        }
    }

    /// Le site l'a confirmé : tout ce qui est au membre quitte l'app (forgetMember), et la page gardée hors écran cesse de le nommer.
    private func memberLeft() {
        learned(signedIn: true) // l'app pouvait ne pas encore le savoir : sans membre connu, rien ne s'effacerait
        learned(signedIn: false)
        stage.renew()
        reminders.keep()
    }

    #if DEBUG
    private static func sendTest(_ path: String, _ json: [String: Any], follow: Bool, base: URL) async -> AccountAnswer? {
        guard let url = URL(string: path, relativeTo: base) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        if !follow { request.httpMethod = "POST"; request.httpBody = try? JSONSerialization.data(withJSONObject: json); request.setValue("application/json", forHTTPHeaderField: "content-type") }
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return nil }
        return AccountAnswer(status: http.statusCode, body: (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:], at: http.url?.absoluteString ?? "", retryAfter: http.value(forHTTPHeaderField: "X-Retry-After").flatMap(Double.init))
    }
    #endif
}
