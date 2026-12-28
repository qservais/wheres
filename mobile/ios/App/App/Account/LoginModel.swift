import SwiftUI
import UIKit

/// Une connexion en cours. Le succès ne se déduit jamais d'une réponse seule : on redemande au site qui il reconnaît. L'adresse et le code restent en
/// mémoire le temps de la feuille.
@MainActor
final class LoginModel: ObservableObject {
    /// Le code est parti (ou l'est peut-être) vers cette adresse.
    @Published private(set) var codeFor: String?
    @Published private(set) var doing: LoginAsk?
    @Published private(set) var error: String?
    @Published private(set) var notice: String?
    /// Avant cette heure, pas d'autre code.
    @Published private(set) var nextCode = Date.distantPast
    /// Le site a dit d'attendre (429) : aucune adresse n'y échappe.
    private var limit = Date.distantPast
    @Published var email = ""
    @Published var code = ""
    /// Le compte qui doit se reconnecter avant sa suppression ; nil : une connexion ordinaire.
    @Published private(set) var confirming: String?
    private var next: String?
    private var done = false
    /// Change à chaque feuille : la réponse d'une feuille refermée n'écrit rien dans la suivante.
    private(set) var turn = 0
    private let system = SystemSignIn()
    private unowned let router: AppRouter
    init(router: AppRouter) { self.router = router }

    /// L'identifiant public de l'app iPhone chez Google (src/lib/app.ts).
    private static let googleClient = "464956418646-d93aqk9d6jql0nbvflbnndighclb742q.apps.googleusercontent.com"

    func open(next: String?, confirming: String? = nil) {
        turn += 1
        self.next = next; self.confirming = confirming
        codeFor = nil; doing = nil; error = nil; notice = nil; email = ""; code = ""; done = false
    }
    /// La feuille est partie. Refermée sans connexion, l'intention tombe : rien ne se rejouera plus tard.
    func closed(_ sheet: Int) {
        guard sheet == turn else { return } // une autre connexion l'a déjà remplacée
        turn += 1
        if !done { router.wish = nil }
        doing = nil; email = ""; code = ""; codeFor = nil
    }

    // MARK: Les gestes

    func sendCode(again: Bool = false) {
        guard let to = again ? codeFor : CodeMail.email(email) else { return fail(LoginAsk.badEmail) }
        let left = Int(limit.timeIntervalSinceNow.rounded(.up))
        guard left <= 0 else { return fail("Trop de demandes. Réessaie dans \(left) s.") }
        guard !again || nextCode <= Date() else { return }
        run(.code) { [self] mine in
            let r = await router.send("/api/auth/email-otp/send-verification-otp", ["email": to, "type": "sign-in"])
            guard mine == turn else { return }
            if r?.status != 200 { fail(LoginAsk.code.said(r?.status, code: r?.body["code"] as? String ?? "")) }
            if r == nil || r?.status == 200 || r?.status == 429 { nextCode = Date().addingTimeInterval(CodeMail.pause(retryAfter: r?.retryAfter)) }
            if r?.status == 429 { limit = nextCode }
            guard r == nil || r?.status == 200 else { return }
            codeFor = to; code = ""
            if again, r != nil { notice = "Un nouveau code est parti. L’ancien ne marche plus."; announce(notice) }
        }
    }
    func changeEmail() { codeFor = nil; code = ""; error = nil; notice = nil }

    func verify() {
        guard let to = codeFor, code.count == CodeMail.length else { return } // incomplet : inutile de brûler un des trois essais
        let otp = code
        run(.verify) { [self] mine in await finish(.verify, mine) { await self.router.send("/api/auth/sign-in/email-otp", ["email": to, "otp": otp]) } }
    }

    func apple() { native(.apple, "apple") { try await self.system.apple() } }
    func google() { native(.google, "google") { try await self.system.google(clientId: Self.googleClient) } }
    private func native(_ ask: LoginAsk, _ provider: String, _ window: @escaping () async throws -> SystemSignIn.Proof) {
        run(ask) { [self] mine in
            let proof: SystemSignIn.Proof
            do { proof = try await window() } catch {
                if mine == turn, !(error is CancellationError) { fail(ask.said(400, code: "")) }
                return
            }
            guard mine == turn else { return }
            // Apple ne donne le nom qu'une fois, à part de son jeton : il ne sert qu'à créer le compte.
            await finish(ask, mine) { await self.router.send("/api/auth/sign-in/social", ["provider": provider, "idToken": ["token": proof.token, "nonce": proof.nonce, "user": ["name": ["firstName": String(proof.firstName.prefix(60)), "lastName": String(proof.lastName.prefix(60))]]] as [String: Any]]) }
        }
    }

    /// Le lien reçu par e-mail : suivi une seule fois, jamais rejoué.
    func follow(_ link: String) {
        doing = nil // il finit la connexion commencée dans cette feuille
        run(.link) { [self] mine in
            await finish(.link, mine) { await self.router.send(link, follow: true) }
        }
    }

    // MARK: Le fil commun

    private func run(_ ask: LoginAsk, _ work: @escaping (Int) async -> Void) {
        guard doing == nil else { return }
        let mine = turn
        doing = ask; error = nil; notice = nil
        Task {
            if await router.siteBack(tries: 30) { await work(mine) } else if mine == turn { fail("Pas de réseau. Rien n’est parti\u{00A0}: vérifie ta connexion, puis réessaie.") }
            if mine == turn { doing = nil }
        }
    }

    private func finish(_ ask: LoginAsk, _ mine: Int, _ call: () async -> AppRouter.AccountAnswer?) async {
        let before = confirming != nil || ask == .link ? await router.whoIs(tries: 2) : .guest
        let r = await call()
        // Une réponse perdue ou une panne : la connexion a pu s'ouvrir quand même.
        let asked = ask == .link || (r.map { $0.status == 200 || $0.status >= 500 } ?? true) // un lien ne répond rien de lisible : seule la relecture le dit
        let who = asked ? await router.whoIs(tries: 3) : before
        if case .member(let id, _) = who, (r?.status == 200 && ask != .link) || who.opened(since: before) { return await enter(id, mine) }
        guard mine == turn else { return }
        fail(ask.said(r?.status == 200 || (asked && who == .unknown) ? nil : r?.status, code: r?.body["code"] as? String ?? ""))
        if ask == .verify, r?.status != nil { code = "" }
    }

    /// Le site reconnaît le membre. La page gardée hors écran est relue avant tout le reste : l'intention reprend par elle, et elle le nommait encore invité.
    private func enter(_ id: String, _ mine: Int) async {
        router.stage.renew()
        _ = await router.siteBack(tries: 20)
        let other = confirming.map { $0 != id } ?? false
        router.learned(signedIn: true, who: id)
        router.passport.outdated()
        router.reread()
        router.reminders.keep()
        Task { await router.readMe() }
        guard mine == turn else { return } // feuille refermée entre-temps : on est connecté, rien ne se rejoue
        let next = next, confirmed = confirming != nil
        done = true
        Haptic.success()
        router.sheet = nil
        try? await Task.sleep(nanoseconds: 500_000_000) // la feuille finit de se fermer avant qu'une autre s'ouvre
        if other { router.nav.path = []; return router.say("C’est un autre compte. Rien n’a été supprimé.") }
        if confirmed { return router.say("C’est confirmé. Tu peux supprimer ton compte.") }
        announce("Ton passeport est ouvert.")
        if let next, router.nav.page.map(router.nav.address).map(SitePath.sansAncre) != SitePath.sansAncre(next) { router.shellRoute(SitePath.url(next), fromWeb: true) }
        router.signedInAgain()
    }

    private func fail(_ text: String) { error = text; announce(text) }
    private func announce(_ text: String?) { if let text { UIAccessibility.post(notification: .announcement, argument: text) } }
}
