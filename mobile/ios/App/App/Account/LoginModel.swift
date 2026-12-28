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
    var nextCode: Date { codeFor.flatMap { waits[$0.lowercased()]?.until } ?? .distantPast }
    /// L'attente de chaque adresse, gardée si l'on change d'adresse puis revient.
    /// `full` : elle a reçu tous ses e-mails de l'heure, plus rien ne part ; les autres adresses n'attendent pas.
    @Published private var waits: [String: (until: Date, full: Bool)] = [:]
    /// L'adresse saisie, ou celle du code, est au plafond : il lui reste le dernier code reçu.
    var full: Bool { (codeFor ?? CodeMail.email(email)).flatMap { waits[$0.lowercased()]?.full } ?? false }
    /// Le site a dit d'attendre (429 sans adresse en cause) : aucune adresse n'y échappe.
    private var limit = Date.distantPast
    @Published var email = ""
    @Published var code = ""
    /// Le compte qui doit se reconnecter avant sa suppression ou une décision (`reason`) ; nil : une connexion ordinaire.
    @Published private(set) var confirming: String?
    private(set) var reason = LoginReason.erase
    /// Un lien reçu, pas encore ouvert : n'importe qui peut en envoyer un, vers son propre compte. Seule la personne décide.
    @Published private(set) var link: String?
    /// Le compte qu'un lien vient d'ouvrir, ou que le site reconnaît à la place de celui que l'app croyait : à lire à l'écran, jusqu'à la réponse de la
    /// personne. « » : le site n'a pas (encore) dit son adresse.
    @Published private(set) var opened: String?
    /// Un geste a été refusé à cause de ce compte : l'annonce le dit aussi, elle couvre le message du bas de l'écran.
    @Published private(set) var unsaved = false
    static let nothing = "Cet envoi n’a pas été enregistré.", noAnswer = "Le service ne répond pas. Réessaie."
    /// Le refus vient d'un site muet, pas d'un autre compte (`writer`, `disowned`).
    var mute = false
    func refused() { unsaved = opened != nil || doubt != nil; router.say(mute ? Self.noAnswer : Self.nothing) }
    private var next: String?
    private var done = false
    /// Une connexion est partie : elle finira par dire elle-même quel compte est ouvert.
    private var settling = false
    private var checking = false
    /// La personne a répondu à l'annonce (`opened`) : la feuille s'en va, une autre peut la remplacer.
    private var answered = false
    /// Un lien est parti et l'app n'a pas encore vu quel compte il a ouvert : l'heure de la session d'avant (0 : un invité), rien d'autre. Sur le disque,
    /// parce que l'app peut être tuée entre l'envoi et la réponse.
    private static let doubtKey = "wc.lien.avant"
    private var doubt: Double? {
        get { UserDefaults.standard.object(forKey: Self.doubtKey) as? Double }
        set { if let newValue { UserDefaults.standard.set(newValue, forKey: Self.doubtKey) } else { UserDefaults.standard.removeObject(forKey: Self.doubtKey) } }
    }
    var doubting: Bool { doubt != nil }
    /// Ce lien a pu ouvrir un autre compte, et l'app ne l'a pas encore dit.
    func suspects(_ who: WhoIs) -> Bool { doubt.map { who.id != nil && who.since > $0 } ?? false }
    /// Le site a refusé le compte que l'app croyait, sans dire lequel est ouvert : le premier qu'il nommera s'annoncera.
    func suspect() { doubt = 0 }
    /// L'annonce est à l'écran. Pas avant : une app tuée entre-temps la redira.
    func told() { if opened != nil { doubt = nil } }

    /// L'heure de la session ouverte avec Apple, rien d'autre : une autre connexion a une autre heure, la sienne ne compte alors plus.
    private static let appleKey = "wc.apple.session"
    /// La session en cours vient-elle d'Apple ? Le compte peut y être lié et s'être ouvert par un code, que Better Auth ne range pas parmi les comptes liés.
    func openedWithApple(_ who: WhoIs) -> Bool { who.id != nil && UserDefaults.standard.object(forKey: Self.appleKey) as? Double == who.since }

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
        self.next = next; self.confirming = confirming; self.reason = reason; self.link = link; if answered { opened = nil }
        codeFor = nil; doing = nil; error = nil; notice = nil; email = ""; code = ""; waits = [:]; done = false
        guard link != nil else { return }
        router.wish = nil
        Task { // la question dit si un compte sera remplacé
            let who = await router.whoIs(tries: 3)
            if who != .unknown { router.learned(signedIn: who != .guest, who: who.id) }
        }
    }
    /// La feuille est partie. Refermée sans connexion, l'intention tombe : rien ne se rejouera plus tard.
    func closed(_ sheet: Int) {
        guard sheet == turn else { return } // une autre connexion l'a déjà remplacée
        turn += 1
        if !done { router.wish = nil }
        doing = nil; email = ""; code = ""; codeFor = nil; link = nil; waits = [:]; opened = nil; unsaved = false; confirming = nil
    }

    // MARK: Les gestes

    func sendCode(again: Bool = false) {
        guard let to = again ? codeFor : CodeMail.email(email) else { return fail(LoginAsk.badEmail) }
        let left = Int(limit.timeIntervalSinceNow.rounded(.up))
        guard left <= 0 else { return fail("Trop de demandes. Réessaie dans \(left) s.") }
        if let wait = waits[to.lowercased()], wait.until > Date() {
            if wait.full { return fail(LoginAsk.full(wait: wait.until.timeIntervalSinceNow)) }
            // Un code vient de partir vers cette adresse : on y revient.
            if codeFor == nil { codeFor = to; code = ""; error = nil }
            return
        }
        run(.code) { [self] mine in
            let r = await router.send("/api/auth/email-otp/send-verification-otp", ["email": to, "type": "sign-in"])
            guard mine == turn else { return }
            let pause = CodeMail.pause(retryAfter: r?.retryAfter), until = Date().addingTimeInterval(pause)
            if r?.status == 429, r?.body["code"] as? String == "TOO_MANY_MAILS" {
                waits[to.lowercased()] = (until, true)
                return fail(LoginAsk.full(wait: pause))
            }
            if r?.status != 200 { fail(LoginAsk.code.said(r?.status, code: r?.body["code"] as? String ?? "")) }
            if r == nil || r?.status == 200 || (again && r?.status == 429) { waits[to.lowercased()] = (until, false) }
            if r?.status == 429 { limit = until }
            guard r == nil || r?.status == 200 else { return }
            codeFor = to; code = ""
            if again, r != nil { notice = "Un nouveau code est parti. L’ancien ne marche plus."; announce(notice) }
        }
    }
    /// Au plafond, le dernier code reçu se tape quand même.
    func useLastCode() { codeFor = CodeMail.email(email); code = ""; error = nil }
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
            await finish(.link, mine) { self.link = nil; return await self.router.send(path, follow: true) }
        }
    }
    /// Le compte ouvert par le lien est le bon.
    func keepOpened() {
        guard opened != nil else { return }
        guard link == nil else { opened = nil; return } // un autre lien attendait dessous : la question revient
        answered = true
        router.sheet = nil
        if confirming != nil { router.nav.path = []; return router.say(reason.other) }
        goNext()
    }
    func refuseOpened() {
        guard opened != nil else { return }
        answered = true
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
        guard mine == turn else { return } // rien n'est parti
        // Sans savoir qui est là, on ne saurait pas dire ensuite si le lien a changé le compte.
        if ask == .link, before == .unknown { return fail("Le service ne répond pas. Réessaie.") }
        if before != .unknown { router.learned(signedIn: before != .guest, who: before.id) } // le compte remplacé, que l'app pouvait ne pas encore connaître : il partira vraiment
        guard mine == turn else { return } // un autre compte était déjà ouvert : `found` l'annonce
        let believed = router.who
        settling = true
        defer { settling = false }
        if ask == .link { doubt = min(doubt ?? before.since, before.since) } // un lien d'avant a pu ouvrir le compte que le site reconnaît déjà
        let r = await call()
        // Une réponse perdue ou une panne : la connexion a pu s'ouvrir quand même.
        let asked = ask == .link || (r.map { $0.status == 200 || $0.status >= 500 } ?? true) // un lien ne répond rien de lisible : seule la relecture le dit
        var who = asked ? await router.whoIs(tries: 3) : before
        if let seen = router.who, !seen.isEmpty, seen != believed, !asked || who == .unknown { who = .member(id: seen, since: .distantFuture) } // une lecture de fond l'a appris entre-temps
        // Sans l'état d'avant, une réponse claire, ou un autre compte que celui que l'app croyait, prouve que cette session est la nouvelle.
        if case .member(let id, let since) = who, before == .unknown ? r?.status == 200 || believed.map({ $0 != id }) ?? false : who.opened(since: before) {
            // Heure inconnue (lecture de fond) : sans repère, un accès Apple retiré ne ferme rien.
            if ask == .apple, since != .distantFuture { UserDefaults.standard.set(who.since, forKey: Self.appleKey) } else { UserDefaults.standard.removeObject(forKey: Self.appleKey) }
            return await enter(id, mine, from: believed, link: ask == .link)
        }
        if ask == .link, who != .unknown { settling = false; if reveal(who) { return } }
        guard mine == turn else { return }
        fail(ask.said(r?.status == 200 || (asked && who == .unknown) ? nil : r?.status, code: r?.body["code"] as? String ?? ""))
        if ask == .verify, r?.status != nil { code = "" }
    }

    /// Le site reconnaît le membre. La page gardée hors écran est relue avant tout le reste : l'intention reprend par elle, et elle le nommait encore invité.
    private func enter(_ id: String, _ mine: Int, from old: String?, link: Bool) async {
        router.stage.renew()
        _ = await router.siteBack(tries: 20)
        let other = confirming.map { $0 != id } ?? false
        settle(id)
        // Feuille refermée entre-temps : rien ne se rejoue, mais un compte qui a changé se dit.
        guard mine == turn else { settling = false; if link || id != old { found() }; return }
        let confirmed = confirming != nil, reason = reason
        done = true
        Haptic.success()
        if link, !confirmed || other {
            opened = ""; answered = false
            await tell()
            settling = false
            if opened == nil || replaced(id) { found() } // la feuille est partie avant de l'avoir dit, ou un autre compte s'est ouvert pendant ce temps
            return
        }
        doubt = nil // la personne sait quel compte elle ouvre : un lien d'avant, resté sans réponse, ne compte plus
        router.sheet = nil
        try? await Task.sleep(nanoseconds: 500_000_000) // la feuille finit de se fermer avant qu'une autre s'ouvre
        if replaced(id) { settling = false; return found() }
        if other { router.nav.path = []; return router.say(reason.other) }
        if confirmed { return router.say(reason.done) }
        announce("Ton passeport est ouvert.")
        goNext()
        router.signedInAgain()
    }
    private func replaced(_ id: String) -> Bool { router.who.map { !$0.isEmpty && $0 != id } ?? false }
    /// Tout ce que l'app montre devient celui de ce compte ; l'ancien membre est oublié (`learned`).
    private func settle(_ id: String) {
        router.learned(signedIn: true, who: id)
        router.passport.outdated()
        router.reread()
        router.reminders.keep()
        Task { await router.readMe() }
    }

    // MARK: Un compte que l'app n'attendait pas

    /// Le site reconnaît un autre compte que celui que l'app croyait, hors d'une connexion en cours : il s'annonce, par-dessus tout le reste.
    func found() {
        guard !settling else { return }
        if opened != nil, !answered { opened = ""; Task { await tell() }; return } // l'annonce est déjà là : elle change de compte
        turn += 1; doing = nil; error = nil; notice = nil; codeFor = nil; next = nil; done = true
        router.wish = nil
        opened = ""; answered = false
        Task { await tell(); if opened != nil { router.presentLogin() } }
    }
    private var telling = 0
    private func tell() async {
        telling += 1
        let mine = telling, name = await router.accountEmail()
        guard opened != nil, mine == telling else { return } // une adresse demandée pour le compte d'avant ne s'affiche pas
        opened = name ?? ""
        announce(name.map { "Compte ouvert\u{00A0}: \($0)" } ?? "Un compte est ouvert.")
    }
    /// Un lien est resté sans réponse : dès que le site reparle, on lui demande quel compte est ouvert.
    func recheck() {
        guard !settling, !checking, opened == nil, doubt != nil else { return }
        checking = true
        Task {
            let who = await router.whoIs()
            checking = false
            guard !settling, opened == nil, doubt != nil, who != .unknown else { return }
            if !reveal(who) { router.learned(signedIn: who != .guest, who: who.id) }
        }
    }
    /// Plus récent que le doute, le compte vient du lien : il se dit. Sinon le lien n'a rien ouvert, et le doute tombe.
    private func reveal(_ who: WhoIs) -> Bool {
        guard suspects(who), let id = who.id else { doubt = nil; unsaved = false; return false }
        router.stage.renew()
        settle(id)
        found()
        return true
    }

    private func goNext() {
        if let next, router.nav.page.map(router.nav.address).map(SitePath.sansAncre) != SitePath.sansAncre(next) { router.shellRoute(SitePath.url(next), fromWeb: true) }
    }

    private func fail(_ text: String) { error = text; announce(text) }
    private func announce(_ text: String?) { if let text { UIAccessibility.post(notification: .announcement, argument: text) } }
}

// Pour qui l'app écrit (AppRouter.post). Ici, pour être essayé avec le vrai LoginModel (depart-test).
extension AppRouter {
    /// Le membre du geste, tel qu'il part dans l'en-tête ; « » : un invité. L'app ne le savait pas, ou un lien reste en doute : le site le dit d'abord.
    /// nil : rien ne part, comme tant que « Compte ouvert » attend sa réponse, car `who` nomme déjà ce compte-là.
    func writer(_ author: String?) async -> String? {
        login.mute = false
        guard login.opened == nil else { return nil }
        if let author, !login.doubting { return author }
        let believed = who, now = await whoIs(tries: 2)
        login.mute = now == .unknown
        guard now != .unknown, login.opened == nil else { return nil }
        if let author, !login.suspects(now) { return author }
        let other = login.suspects(now) || believed.map { $0 != now.id ?? "" } ?? false
        learned(signedIn: now != .guest, who: now.id)
        return other ? nil : now.id ?? ""
    }
    /// Le site a refusé d'écrire pour `author`. Plus de session : 401, comme avant l'en-tête, et les brouillons attendent. Un autre compte : l'ancien membre
    /// est oublié, le nouveau s'annonce.
    func disowned(_ author: String) async -> Int {
        let now = await whoIs(tries: 2)
        login.mute = now == .unknown
        switch now {
        case .guest: return 401
        case .member(let id, _):
            if id != author { learned(signedIn: true, who: id); if author.isEmpty { login.found() } } // d'invité à membre, `learned` ne dit rien
        case .unknown: login.suspect(); learned(signedIn: false)
        }
        return 409
    }
}
