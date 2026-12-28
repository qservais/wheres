import SwiftUI

/// Pourquoi se reconnecter au même compte. Les textes disent ce qui attend, et ce qui n'a pas été fait.
enum LoginReason {
    case erase, decide
    var ask: String {
        switch self {
        case .erase: "Reconnecte-toi avec le même compte pour confirmer sa suppression. Ta connexion date de plus d’un jour. Rien ne s’efface maintenant."
        case .decide: "Reconnecte-toi avec le même compte pour décider. Ta connexion date de plus d’un jour. Aucune décision n’est prise maintenant."
        }
    }
    var done: String { self == .erase ? "C’est confirmé. Tu peux supprimer ton compte." : "C’est confirmé. Tu peux reprendre ta décision." }
    var other: String { "C’est un autre compte. " + (self == .erase ? "Rien n’a été supprimé." : "Rien n’a été décidé.") }
}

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
    var nextCode: Date { codeFor.flatMap { waits[$0.lowercased()] } ?? .distantPast }
    /// L'attente de chaque adresse, gardée si l'on change d'adresse puis revient.
    @Published private var waits: [String: Date] = [:]
    /// Le site a dit d'attendre (429) : aucune adresse n'y échappe.
    private var limit = Date.distantPast
    @Published var email = ""
    @Published var code = ""
    /// Le compte qui doit se reconnecter avant sa suppression ou une décision (`reason`) ; nil : une connexion ordinaire.
    @Published private(set) var confirming: String?
    private(set) var reason = LoginReason.erase
    /// Un lien reçu, pas encore ouvert : n'importe qui peut en envoyer un, vers son propre compte. Seule la personne décide.
    @Published private(set) var link: String?
    /// Le compte qu'un lien vient d'ouvrir, à lire à l'écran ; « » : le site n'a pas dit son adresse.
    @Published private(set) var opened: String?
    private var next: String?
    private var done = false
    /// Change à chaque feuille : la réponse d'une feuille refermée n'écrit rien dans la suivante.
    private(set) var turn = 0
    private let system = SystemSignIn()
    private unowned let router: AppRouter
    init(router: AppRouter) { self.router = router }

    /// L'identifiant public de l'app iPhone chez Google (src/lib/app.ts).
    private static let googleClient = "464956418646-d93aqk9d6jql0nbvflbnndighclb742q.apps.googleusercontent.com"

    /// `link` : un lien reçu par e-mail. L'app n'en demande jamais (elle reçoit des codes) : rien de ce qui attendait une connexion ne s'exécute dans
    /// le compte qu'il ouvre.
    func open(next: String?, confirming: String? = nil, reason: LoginReason = .erase, link: String? = nil) {
        turn += 1 // une connexion en cours ne dira plus rien ici
        self.next = next; self.confirming = confirming; self.reason = reason; self.link = link; opened = nil
        codeFor = nil; doing = nil; error = nil; notice = nil; email = ""; code = ""; waits = [:]; done = false
        guard link != nil else { return }
        router.wish = nil
        Task { // la question dit si un compte sera remplacé
            switch await router.whoIs(tries: 3) {
            case .member(let id, _): router.learned(signedIn: true, who: id)
            case .guest: router.learned(signedIn: false)
            case .unknown: break
            }
        }
    }
    /// La feuille est partie. Refermée sans connexion, l'intention tombe : rien ne se rejouera plus tard.
    func closed(_ sheet: Int) {
        guard sheet == turn else { return } // une autre connexion l'a déjà remplacée
        turn += 1
        if !done { router.wish = nil }
        doing = nil; email = ""; code = ""; codeFor = nil; link = nil; waits = [:]
    }

    // MARK: Les gestes

    func sendCode(again: Bool = false) {
        guard let to = again ? codeFor : CodeMail.email(email) else { return fail(LoginAsk.badEmail) }
        let left = Int(limit.timeIntervalSinceNow.rounded(.up))
        guard left <= 0 else { return fail("Trop de demandes. Réessaie dans \(left) s.") }
        if waits[to.lowercased()] ?? .distantPast > Date() { // un code vient de partir vers cette adresse : on y revient
            if codeFor == nil { codeFor = to; code = ""; error = nil }
            return
        }
        run(.code) { [self] mine in
            let r = await router.send("/api/auth/email-otp/send-verification-otp", ["email": to, "type": "sign-in"])
            guard mine == turn else { return }
            if r?.status != 200 { fail(LoginAsk.code.said(r?.status, code: r?.body["code"] as? String ?? "")) }
            let until = Date().addingTimeInterval(CodeMail.pause(retryAfter: r?.retryAfter))
            if r == nil || r?.status == 200 || (again && r?.status == 429) { waits[to.lowercased()] = until }
            if r?.status == 429 { limit = until }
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

    /// « Me connecter » : le lien part, une seule fois, jamais rejoué.
    func acceptLink() {
        guard let path = link else { return }
        run(.link) { [self] mine in
            guard mine == turn else { return }
            link = nil
            await finish(.link, mine) { await self.router.send(path, follow: true) }
        }
    }
    /// Le compte ouvert par le lien est le bon.
    func keepOpened() {
        guard opened != nil else { return }
        router.sheet = nil
        if confirming != nil { router.nav.path = []; return router.say(reason.other) }
        goNext()
    }
    func refuseOpened() {
        guard opened != nil else { return }
        router.sheet = nil
        Task { await router.signOut() }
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
        let before = await router.whoIs(tries: 2)
        let r = await call()
        // Une réponse perdue ou une panne : la connexion a pu s'ouvrir quand même.
        let asked = ask == .link || (r.map { $0.status == 200 || $0.status >= 500 } ?? true) // un lien ne répond rien de lisible : seule la relecture le dit
        let who = asked ? await router.whoIs(tries: 3) : before
        // Sans l'état d'avant, seule une réponse claire prouve que cette session est la nouvelle.
        if case .member(let id, _) = who, before == .unknown ? r?.status == 200 && ask != .link : who.opened(since: before) { return await enter(id, mine, before: before, link: ask == .link) }
        guard mine == turn else { return }
        fail(ask.said(r?.status == 200 || (asked && who == .unknown) ? nil : r?.status, code: r?.body["code"] as? String ?? ""))
        if ask == .verify, r?.status != nil { code = "" }
    }

    /// Le site reconnaît le membre. La page gardée hors écran est relue avant tout le reste : l'intention reprend par elle, et elle le nommait encore invité.
    private func enter(_ id: String, _ mine: Int, before: WhoIs, link: Bool) async {
        router.stage.renew()
        _ = await router.siteBack(tries: 20)
        if let old = before.id { router.learned(signedIn: true, who: old) } // le compte remplacé, que l'app pouvait ne pas encore connaître : il part vraiment
        let other = confirming.map { $0 != id } ?? false
        router.learned(signedIn: true, who: id)
        router.passport.outdated()
        router.reread()
        router.reminders.keep()
        Task { await router.readMe() }
        guard mine == turn else { return } // feuille refermée entre-temps : on est connecté, rien ne se rejoue
        let next = next, confirmed = confirming != nil, reason = reason
        done = true
        Haptic.success()
        if link, !confirmed || other {
            let name = await router.accountEmail()
            guard mine == turn else { return }
            opened = name ?? ""
            return announce(name.map { "Compte ouvert\u{00A0}: \($0)" } ?? "Un compte est ouvert.")
        }
        router.sheet = nil
        try? await Task.sleep(nanoseconds: 500_000_000) // la feuille finit de se fermer avant qu'une autre s'ouvre
        if other { router.nav.path = []; return router.say(reason.other) }
        if confirmed { return router.say(reason.done) }
        announce("Ton passeport est ouvert.")
        goNext()
        router.signedInAgain()
    }
    private func goNext() {
        if let next, router.nav.page.map(router.nav.address).map(SitePath.sansAncre) != SitePath.sansAncre(next) { router.shellRoute(SitePath.url(next), fromWeb: true) }
    }

    private func fail(_ text: String) { error = text; announce(text) }
    private func announce(_ text: String?) { if let text { UIAccessibility.post(notification: .announcement, argument: text) } }
}
