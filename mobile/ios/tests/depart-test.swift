import CoreLocation
import SwiftUI
@preconcurrency import UserNotifications

// Le vrai LoginModel, les vrais Reminders et le vrai NearbyPlugin avec un faux routeur et un faux centre de notifications, sur le Mac (README.md) :
// un lien reçu n'ouvre rien tout seul, et le départ d'un membre fait taire ses notifications sans la page ni le réseau.

// MARK: Ce que le Mac n'a pas

enum UIAccessibility { enum Notification { case announcement }; static func post(notification: Notification, argument: Any?) {} }
enum Haptic { static func choice() {}; static func success() {} }
enum Perf { static func mark(_ s: String) {} }
class CAPPlugin: NSObject {}
protocol CAPBridgedPlugin {}
let CAPPluginReturnPromise = "promise"
struct CAPPluginMethod { init(name: String, returnType: String) {} }
class CAPPluginCall: NSObject { func getBool(_ k: String) -> Bool? { nil }; func getString(_ k: String) -> String? { nil }; func resolve(_ v: [String: Any] = [:]) {}; func reject(_ m: String, _ c: String? = nil) {} }
class UNLocationNotificationTrigger: UNNotificationTrigger, @unchecked Sendable { init(region: CLRegion, repeats: Bool) { super.init(coder: NSCoder())! }; required init?(coder: NSCoder) { nil } }
@MainActor final class SystemSignIn {
    struct Proof { let token, nonce: String; var firstName = "", lastName = "" }
    var window: (() async throws -> Proof)?
    static var last: SystemSignIn?
    nonisolated init() { Task { @MainActor in SystemSignIn.last = self } }
    func apple() async throws -> Proof { try await window!() }
    func google(clientId: String) async throws -> Proof { throw CancellationError() }
}

/// Le centre d'iOS, en mémoire.
final class UNUserNotificationCenter: @unchecked Sendable {
    struct Settings { var authorizationStatus = UNAuthorizationStatus.denied; let lockScreenSetting = UNNotificationSetting.disabled }
    /// Ce qu'iOS a répondu à la demande d'autorisation.
    var status = UNAuthorizationStatus.denied
    struct Shown { let request: UNNotificationRequest }
    static let shared = UNUserNotificationCenter()
    static func current() -> UNUserNotificationCenter { shared }
    var waiting: Set<String> = [], shown: Set<String> = []
    private func request(_ id: String) -> UNNotificationRequest { UNNotificationRequest(identifier: id, content: UNMutableNotificationContent(), trigger: nil) }
    func add(_ r: UNNotificationRequest) async throws { waiting.insert(r.identifier) }
    func add(_ r: UNNotificationRequest, done: @escaping (Error?) -> Void) { waiting.insert(r.identifier); done(nil) }
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }
    func notificationSettings() async -> Settings { Settings(authorizationStatus: status) }
    func pendingNotificationRequests() async -> [UNNotificationRequest] { waiting.map(request) }
    func removePendingNotificationRequests(withIdentifiers ids: [String]) { waiting.subtract(ids) }
    func removeDeliveredNotifications(withIdentifiers ids: [String]) { shown.subtract(ids) }
    func getDeliveredNotifications(_ done: @escaping ([Shown]) -> Void) { done(shown.map { Shown(request: request($0)) }) }
}

// MARK: Le faux routeur

@MainActor final class AppRouter: ObservableObject, Presenter {
    var covers = Covers()
    /// Un iPhone neuf à chaque routeur : rien de ce qu'un autre a gardé (UserDefaults est commun).
    init() { UserDefaults.standard.removeObject(forKey: Reminders.kept); UserDefaults.standard.removeObject(forKey: Reminders.offered) }
    func leaving(_ done: @escaping @MainActor () -> Void) -> Bool { false }
    struct AccountAnswer { let status: Int; var body: [String: Any] = [:]; var at = ""; var retryAfter: Double? }
    enum Sheet: RouterSheet { case login(Int); var id: String { "connexion" }; var own: Bool { false } }
    final class Stage { var renewed = 0; func renew() { renewed += 1 } }
    final class Passport { func outdated() {} }
    var nav = Nav(), sheet: Sheet?, wish: Wish?, said: [String] = [], routed: [URL] = [], resumed = 0
    let stage = Stage(), passport = Passport()
    lazy var login = LoginModel(router: self)
    lazy var reminders = Reminders(router: self)
    private var account = Account()
    var who: String? { account.signedIn == false ? "" : account.who }
    var signedIn: Bool? { account.signedIn }

    /// La session du site, et ce que fait chaque envoi : la nouvelle session, et la réponse (nil : perdue).
    var session = WhoIs.guest
    var sent: [String] = []
    var acts: [String: (WhoIs?, AccountAnswer?)] = [:]
    /// La page du site : son stockage local. nil : pas de réseau.
    var storage: [String: String]?
    var bons: SiteAnswer?
    var beforeBons: (() -> Void)?

    func whoIs(tries: Int = 1) async -> WhoIs { await Task.yield(); asked?(); return reads.isEmpty ? session : reads.removeFirst() }
    func send(_ path: String, _ json: [String: Any] = [:], follow: Bool = false) async -> AccountAnswer? {
        sent.append(path)
        await Task.yield()
        guard let (now, answer) = acts[path] else { return nil }
        if let now { session = now }
        await during?()
        return answer
    }
    /// Comme le vrai (NativeRoot) : la même règle (Account), et forgetMember qui vide l'intention et les rappels.
    func learned(signedIn: Bool?, who: String? = nil, left: Bool = false) {
        let gone = account.learn(signedIn: signedIn, who: who)
        if gone { wish = nil; reminders.forget(); self.left += 1 }
        guard signedIn != nil else { return }
        if gone, account.signedIn == true { login.found() } else { login.recheck() }
    }
    /// Combien de fois un membre a été oublié, et les feuilles présentées.
    var left = 0, shown = 0
    func presentLogin() { shown += 1; sheet = .login(login.turn); if appears { login.told() } }
    /// La feuille arrive-t-elle à l'écran ?
    var appears = true
    /// Une écriture, comme AppRouter.post : le site compare l'en-tête à sa session (src/middleware.ts). Ce qu'il a écrit, et pour qui.
    var wrote: [String] = []
    func post(by author: String?) async -> Int {
        guard let who = await writer(author) else { login.refused(); return 0 }
        guard who == session.id ?? "" else { let status = await disowned(who); if status == 409 { login.refused() }; return status }
        wrote.append(who)
        return 200
    }
    /// Les lectures de session, dans l'ordre, avant `session` ; et ce qui arrive pendant un envoi.
    var reads: [WhoIs] = [], during: (() async -> Void)?, asked: (() -> Void)?
    func siteBack(tries: Int = 1) async -> Bool { storage != nil }
    func call(_ js: String, arguments: [String: Any]) async -> [String: Any]? {
        guard storage != nil else { return nil }
        for (key, value) in arguments["put"] as? [String: Any] ?? [:] { storage![key] = value as? String } // NSNull : la clé s'en va
        return storage
    }
    func relay(_ path: String) async -> SiteAnswer? { beforeBons?(); return bons }
    var mail: (() -> Void)?
    func accountEmail() async -> String? { let was = session; await Task.yield(); mail?(); return "\(was.id ?? "")@example.test" }
    func signOut() async { sent.append("sign-out") }
    func reread() {}
    func readMe() async {}
    func say(_ text: String) { said.append(text) }
    func shellRoute(_ url: URL, fromWeb: Bool) { routed.append(url) }
    func signedInAgain() { resumed += 1 }
}

@main struct Depart {
    static let link = "/api/auth/magic-link/verify?token=essai&callbackURL=%2Ffr%2F", otp = "/api/auth/sign-in/email-otp", ask = "/api/auth/email-otp/send-verification-otp", social = "/api/auth/sign-in/social"
    static func member(_ id: String, _ at: Double) -> WhoIs { .member(id: id, since: Date(timeIntervalSince1970: at)) }
    static let cafe = Cafe(id: "01ESSAI", status: "published", slug: "cafe-exemple", name: "Café Exemple", address: "Rue Inventée 1", lat: 50.6, lon: 5.5, citySlug: "liege", countrySlug: "belgique", hours: nil, exceptions: nil)
    @MainActor static func settle(_ s: Double = 0.05) async { for _ in 0..<200 { await Task.yield() }; try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); for _ in 0..<200 { await Task.yield() } }
    @MainActor static func router(_ session: WhoIs) -> AppRouter {
        let r = AppRouter(); r.session = session; r.storage = [:]
        r.learned(signedIn: session != .guest, who: session.id)
        return r
    }

    @MainActor static func main() async {
        flock(open(NSTemporaryDirectory() + "depart-test.lock", O_CREAT | O_RDWR, 0o600), LOCK_EX) // UserDefaults est commun aux exécutions : l'une après l'autre
        UserDefaults.standard.removeObject(forKey: doubt); await lien(); await lienCroise(); await lienMuet(); await lienFerme(); await lienPerdu(); await lienTue(); await fond(); await perdue(); await attente(); await plafond(); await depart(); await enRoute(); await gardes(); await autreCompte(); await avantLAnnonce(); await deuxLiens(); await deuxComptes(); await parApple()
        print("connexion et départ : ok")
    }

    /// Un tiers envoie un lien vers son propre compte à un membre qui avait un geste en attente.
    @MainActor static func lien() async {
        for before in [member("lea00000", 100), .guest] {
            let r = router(before)
            r.wish = .stamp(cafe)
            r.acts[link] = (member("tiers000", 200), AppRouter.AccountAnswer(status: 0))
            r.login.open(next: "/fr/", link: link)
            await settle()
            precondition(r.sent.isEmpty && r.session == before && r.login.link == link, "un lien reçu n'ouvre rien tout seul")
            precondition(r.signedIn == (before != .guest), "la question sait si un compte sera remplacé")
            r.login.acceptLink()
            await settle()
            precondition(r.sent == [link] && r.login.opened == "tiers000@example.test", "le compte ouvert se lit à l'écran")
            precondition(r.wish == nil && r.resumed == 0 && r.routed.isEmpty, "rien de ce qui attendait ne s'exécute dans ce compte")
            r.login.keepOpened()
            precondition(r.resumed == 0 && r.routed.map(\.path) == ["/fr"], "\(r.routed)")
        }
        let r = router(.guest)
        r.acts[link] = (member("tiers000", 200), nil)
        r.login.open(next: nil, link: link); r.login.acceptLink(); await settle()
        r.login.refuseOpened(); await settle()
        precondition(r.sent == [link, "sign-out"], "« Ce n'est pas mon compte » le ferme")
    }

    static let doubt = "wc.lien.avant", lea = member("lea00000", 100), tiers = member("tiers000", 200)
    @MainActor static func asked(_ r: AppRouter) async {
        r.wish = .stamp(cafe); r.acts[link] = (tiers, AppRouter.AccountAnswer(status: 0))
        r.login.open(next: nil, link: link); await settle()
    }
    @MainActor static func told(_ r: AppRouter, _ why: String) {
        precondition(r.login.opened == "tiers000@example.test" && r.who == "tiers000" && r.left == 1 && r.wish == nil && r.resumed == 0, "\(why) : \(r.login.opened ?? "rien"), \(r.who ?? "?"), \(r.left)")
        r.login.told()
        precondition(UserDefaults.standard.object(forKey: doubt) == nil, "\(why) : c'est dit, plus rien à vérifier")
    }

    /// La session d'avant ne se lit pas : le lien ne part pas, et attend toujours.
    @MainActor static func lienMuet() async {
        let r = router(lea); await asked(r)
        r.reads = [.unknown]; r.login.acceptLink(); await settle()
        precondition(r.sent.isEmpty && r.login.link == link && r.login.error == "Le service ne répond pas. Réessaie." && r.login.doing == nil && r.who == "lea00000")
        r.login.acceptLink(); await settle()
        precondition(r.sent == [link]); told(r, "réessayé")
    }

    /// La feuille s'en va pendant l'envoi, seule ou remplacée par un autre lien : le compte ouvert se dit quand même.
    @MainActor static func lienFerme() async {
        var r = router(lea); await asked(r)
        r.during = { r.login.closed(r.login.turn) }
        r.login.acceptLink(); await settle()
        told(r, "feuille partie"); precondition(r.shown == 1)

        r = router(lea); await asked(r)
        r.during = { r.during = nil; r.login.open(next: nil, link: "/autre") }
        r.login.acceptLink(); await settle()
        told(r, "un autre lien par-dessus")
        r.login.keepOpened(); precondition(r.login.opened == nil && r.login.link == "/autre" && r.sent == [link], "sa question revient, il n'est pas parti")

        // Partie avant l'envoi : rien ne part.
        r = router(lea); await asked(r)
        r.login.acceptLink(); r.login.closed(r.login.turn); await settle()
        precondition(r.sent.isEmpty && r.who == "lea00000")

        // Une connexion Apple dont la feuille est partie ouvre un autre compte : il se dit aussi.
        r = router(lea); r.login.open(next: nil); await settle()
        SystemSignIn.last!.window = { SystemSignIn.Proof(token: "t", nonce: "n") }
        r.acts[social] = (tiers, AppRouter.AccountAnswer(status: 200)); r.during = { r.login.closed(r.login.turn) }
        r.login.apple(); await settle(); told(r, "Apple, feuille partie")
    }

    /// Le site a ouvert le compte, puis ne répond plus : dès qu'il reparle, le compte se dit. Un lien sans effet, lui, ne dit rien.
    @MainActor static func lienPerdu() async {
        for opens in [true, false] {
            let r = router(lea); await asked(r)
            r.acts[link] = (opens ? tiers : nil, nil)
            r.during = { r.reads = [.unknown] }
            r.login.acceptLink(); await settle()
            precondition(r.login.opened == nil && r.login.error != nil && r.who == "lea00000" && UserDefaults.standard.object(forKey: doubt) as? Double == 100, "on ne sait pas encore")
            r.login.closed(r.login.turn)
            r.reads = [.unknown]; r.learned(signedIn: true); await settle()
            precondition(r.login.opened == nil && UserDefaults.standard.object(forKey: doubt) != nil, "toujours muet : on redemandera")
            r.learned(signedIn: true); await settle() // n'importe quelle lecture de fond, sans dire de qui
            if opens { told(r, "réponse perdue"); precondition(r.shown == 1) } else { precondition(r.login.opened == nil && r.who == "lea00000" && r.left == 0 && UserDefaults.standard.object(forKey: doubt) == nil) }
        }
        // La lecture de fond nomme le compte pendant l'envoi, et la relecture échoue.
        let r = router(lea); await asked(r)
        r.during = { r.reads = [.unknown]; r.learned(signedIn: true, who: "tiers000") }
        r.login.acceptLink(); await settle(); told(r, "appris en route")
    }

    /// L'app est tuée pendant l'envoi : au lancement suivant, elle ne connaît personne, et le dit quand même.
    @MainActor static func lienTue() async {
        for before in [100.0, 0] {
            UserDefaults.standard.set(before, forKey: doubt)
            let r = AppRouter(); r.session = tiers; r.storage = [:]
            r.learned(signedIn: true, who: "tiers000"); await settle()
            precondition(r.login.opened == "tiers000@example.test" && r.shown == 1 && UserDefaults.standard.object(forKey: doubt) == nil)
        }
        UserDefaults.standard.set(100.0, forKey: doubt)
        let r = AppRouter(); r.session = lea; r.storage = [:]
        r.learned(signedIn: true, who: "lea00000"); await settle()
        precondition(r.login.opened == nil && r.shown == 0 && UserDefaults.standard.object(forKey: doubt) == nil, "le lien n'était pas parti")
    }

    /// Rien ne s'écrit dans un compte que l'écran ne montrait pas : le site refuse, l'app relit et l'annonce, et ne renvoie rien.
    @MainActor static func autreCompte() async {
        var r = router(lea); r.wish = .stamp(cafe)
        let author = r.who // le geste ; puis le tiers entre, avant que l'envoi parte
        r.session = tiers
        var status = await r.post(by: author); await settle()
        precondition(status == 409 && r.wrote.isEmpty && r.login.unsaved && r.said == [LoginModel.nothing]); told(r, "envoi refusé"); precondition(r.shown == 1)
        status = await r.post(by: author); precondition(status == 0 && r.wrote.isEmpty, "rien ne part tant que l'annonce attend")
        r.login.keepOpened(); r.login.closed(r.login.turn); precondition(!r.login.unsaved)
        status = await r.post(by: author); precondition(status == 409 && r.wrote.isEmpty, "le membre du geste, pas celui du départ")

        r = router(.guest); r.session = tiers
        status = await r.post(by: r.who); await settle()
        precondition(status == 409 && r.wrote.isEmpty && r.login.opened == "tiers000@example.test" && r.shown == 1, "un invité n'écrit pas dans ce compte non plus")

        r = router(lea); r.session = .guest
        status = await r.post(by: r.who); await settle()
        precondition(status == 401 && r.left == 0 && r.login.opened == nil, "session expirée : à l'écran de le dire, avec ses brouillons")

        r = router(lea); r.session = tiers; r.reads = [.unknown]
        status = await r.post(by: r.who); await settle()
        precondition(status == 409 && r.left == 1 && r.wrote.isEmpty && r.login.opened == "tiers000@example.test", "le site n'a pas dit qui : redemandé")
        precondition(r.said == [LoginModel.noAnswer], "un site muet n'est pas un autre compte")

        // L'app ne savait pas qui est là : le site le dit d'abord.
        r = AppRouter(); r.storage = [:]; r.session = lea
        status = await r.post(by: r.who); precondition(status == 200 && r.wrote == ["lea00000"] && r.who == "lea00000")
        r = AppRouter(); r.storage = [:]; r.session = .unknown
        status = await r.post(by: r.who); precondition(status == 0 && r.wrote.isEmpty)
        UserDefaults.standard.set(100.0, forKey: doubt)
        r = AppRouter(); r.storage = [:]; r.session = tiers
        status = await r.post(by: r.who); await settle()
        precondition(status == 0 && r.wrote.isEmpty && r.login.opened == "tiers000@example.test", "un lien en doute : il se dit avant tout envoi")
    }

    /// L'app nomme déjà le tiers, mais la personne ne l'a pas encore lu : son geste n'est pas pour lui.
    @MainActor static func avantLAnnonce() async {
        for silent in [false, true] { // tuée après un lien, relancée, geste aussitôt ; puis la même chose, relecture muette
            UserDefaults.standard.set(100.0, forKey: doubt)
            let r = AppRouter(); r.storage = [:]; r.session = tiers
            r.reads = silent ? [.unknown, .unknown] : []
            r.learned(signedIn: true, who: "tiers000")
            let status = await r.post(by: r.who)
            precondition(status == 0 && r.wrote.isEmpty, "\(silent) : \(r.wrote)")
            await settle(); r.learned(signedIn: true); await settle()
            precondition(r.login.opened == "tiers000@example.test" && r.login.unsaved)
        }
        // Une lecture de fond apprend le tiers ; la feuille n'est pas encore là.
        var r = router(lea); r.session = tiers; r.learned(signedIn: true, who: "tiers000")
        var status = await r.post(by: r.who); precondition(status == 0 && r.wrote.isEmpty && r.shown == 0, "\(r.wrote)")
        await settle(); told(r, "geste avant la feuille")
        // L'annonce arrive et s'affiche pendant que le geste relit le compte : le doute est tombé, le geste ne part pas pour autant.
        r = router(tiers); UserDefaults.standard.set(100.0, forKey: doubt)
        r.asked = { r.asked = nil; r.login.found(); r.login.told() }
        status = await r.post(by: r.who); precondition(status == 0 && r.wrote.isEmpty, "\(r.wrote)"); await settle()
        // Un doute sans suite : le geste part, et rien ne reste à dire du refus d'avant.
        UserDefaults.standard.set(100.0, forKey: doubt)
        r = AppRouter(); r.storage = [:]; r.session = lea; r.reads = [.unknown, .unknown]; r.learned(signedIn: true, who: "lea00000")
        status = await r.post(by: r.who); precondition(status == 0 && r.login.unsaved); await settle(); r.learned(signedIn: true); await settle()
        status = await r.post(by: r.who); precondition(status == 200 && r.wrote == ["lea00000"]); await settle()
        precondition(r.login.opened == nil && !r.login.doubting && !r.login.unsaved)
    }

    /// Deux liens : le premier ouvre le compte sans réponse, le second n'ouvre rien. Le doute du premier tient.
    @MainActor static func deuxLiens() async {
        let r = router(.guest); r.acts[link] = (tiers, nil); r.during = { r.during = nil; r.reads = [.unknown] }
        r.login.open(next: nil, link: link); await settle(); r.login.acceptLink(); await settle()
        precondition(r.login.opened == nil && UserDefaults.standard.object(forKey: doubt) as? Double == 0)
        r.reads = [.unknown]; r.acts["/autre"] = (nil, AppRouter.AccountAnswer(status: 0))
        r.login.open(next: nil, link: "/autre"); await settle(); precondition(r.login.opened == nil)
        r.appears = false; r.login.acceptLink(); await settle()
        precondition(r.sent == [link, "/autre"] && r.login.opened == "tiers000@example.test" && r.shown == 1, "\(r.login.opened ?? "rien")")
        precondition(UserDefaults.standard.object(forKey: doubt) != nil, "la feuille n'est pas arrivée à l'écran : tuée ici, l'app le redira")
        r.login.told(); precondition(UserDefaults.standard.object(forKey: doubt) == nil)
    }

    /// Un second compte s'ouvre pendant l'annonce du premier : c'est lui qui se lit.
    @MainActor static func deuxComptes() async {
        let max = member("max00000", 300)
        var r = router(lea); r.session = tiers; r.learned(signedIn: true, who: "tiers000"); await settle()
        r.session = max; r.learned(signedIn: true, who: "max00000"); await settle()
        precondition(r.login.opened == "max00000@example.test", r.login.opened ?? "rien")
        // Pendant que l'adresse du premier se lit, juste après un lien.
        r = router(lea); await asked(r)
        r.mail = { r.mail = nil; r.session = max; r.learned(signedIn: true, who: "max00000") }
        r.login.acceptLink(); await settle()
        precondition(r.login.opened == "max00000@example.test", r.login.opened ?? "rien")
        r.login.told()
    }

    /// Un accès Apple retiré ne ferme que la session qu'Apple a ouverte.
    @MainActor static func parApple() async {
        let r = router(.guest); r.login.open(next: nil); await settle()
        SystemSignIn.last!.window = { SystemSignIn.Proof(token: "t", nonce: "n") }
        r.acts[social] = (lea, AppRouter.AccountAnswer(status: 200)); r.login.apple(); await settle(0.7)
        precondition(r.who == "lea00000" && r.login.openedWithApple(r.session) && !r.login.openedWithApple(.guest))
        let again = AppRouter(); precondition(again.login.openedWithApple(lea), "l'app relancée s'en souvient")
        precondition(!r.login.openedWithApple(member("lea00000", 150)), "ouverte ailleurs que par l'app")
        r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 200)); r.acts[otp] = (member("lea00000", 200), AppRouter.AccountAnswer(status: 200))
        r.login.open(next: nil); r.login.email = "essai@example.test"; r.login.sendCode(); await settle()
        r.login.code = "123456"; r.login.verify(); await settle(0.7)
        precondition(!r.login.openedWithApple(r.session) && UserDefaults.standard.object(forKey: "wc.apple.session") == nil, "le même membre, revenu par un code")
    }

    /// Une lecture de fond montre un autre compte, sans qu'aucune connexion soit en cours.
    @MainActor static func fond() async {
        let r = router(lea); r.wish = .stamp(cafe); r.session = tiers
        r.learned(signedIn: true, who: "tiers000"); await settle()
        told(r, "lecture de fond"); precondition(r.shown == 1)
        r.learned(signedIn: true, who: "tiers000"); await settle(); precondition(r.shown == 1, "une seule fois")
        r.login.refuseOpened(); await settle(); precondition(r.sent == ["sign-out"])
    }

    /// Un lien ouvert pendant une connexion Apple : la fenêtre d'Apple ne connecte plus personne.
    @MainActor static func lienCroise() async {
        let r = router(.guest)
        r.login.open(next: nil); await settle()
        var release: CheckedContinuation<Void, Never>?
        SystemSignIn.last!.window = { await withCheckedContinuation { release = $0 }; return SystemSignIn.Proof(token: "t", nonce: "n") }
        r.login.apple(); await settle()
        r.login.open(next: nil, link: link)
        release!.resume(); await settle()
        precondition(r.sent.isEmpty && r.login.link == link && r.login.doing == nil, "l'autre connexion est annulée")
    }

    /// Un membre connecté, une réponse perdue sans nouvelle session : ce n'est pas une réussite.
    @MainActor static func perdue() async {
        let r = router(member("lea00000", 100))
        r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 200)); r.acts[otp] = (nil, nil)
        r.login.open(next: nil); r.login.email = "essai@example.test"; r.login.sendCode(); await settle()
        r.login.code = "123456"; r.login.verify(); await settle(0.7)
        precondition(r.login.error != nil && r.resumed == 0 && r.stage.renewed == 0, "la session d'avant n'est pas une réussite")
        r.acts[otp] = (member("max00000", 200), nil) // perdue aussi, mais la session s'est ouverte
        r.wish = .stamp(cafe)
        r.login.verify(); await settle(0.7)
        precondition(r.login.error == nil && r.resumed == 1 && r.wish == nil && r.who == "max00000", "l'autre membre est parti, son intention avec lui")
    }

    @MainActor static func attente() async {
        let r = router(.guest)
        r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 200))
        r.login.open(next: nil); r.login.email = "essai@example.test"; r.login.sendCode(); await settle()
        r.login.changeEmail(); r.login.sendCode(); await settle()
        precondition(r.sent.count == 1 && r.login.codeFor == "essai@example.test" && r.login.nextCode > Date(), "la même adresse attend toujours")
        r.login.changeEmail(); r.login.email = "autre@example.test"; r.login.sendCode(); await settle()
        precondition(r.sent.count == 2 && r.login.codeFor == "autre@example.test")
    }

    /// Une adresse a reçu ses cinq e-mails de l'heure : elle attend seule, et son dernier code se tape encore.
    @MainActor static func plafond() async {
        let r = router(.guest), l = r.login, no = AppRouter.AccountAnswer(status: 429, body: ["code": "TOO_MANY_MAILS"], retryAfter: 2520)
        r.acts[ask] = (nil, no)
        l.open(next: nil); l.email = "essai@example.test"; l.sendCode(); await settle()
        precondition(r.sent.count == 1 && l.codeFor == nil && l.email == "essai@example.test" && l.full && l.error?.contains("42\u{00A0}minutes") == true, "\(l.error ?? "rien")")
        l.email = "Essai@example.test"; l.sendCode(); await settle()
        precondition(r.sent.count == 1 && l.error?.contains("42\u{00A0}minutes") == true, "redemander avant la fin le redit, sans rien envoyer")
        l.email = "autre@example.test"; precondition(!l.full)
        r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 200)); l.sendCode(); await settle()
        precondition(r.sent.count == 2 && l.codeFor == "autre@example.test" && l.error == nil, "l'autre adresse n'attend pas")
        l.changeEmail(); l.email = "essai@example.test"; l.useLastCode()
        precondition(l.codeFor == "essai@example.test" && l.full && l.error == nil && l.nextCode > Date().addingTimeInterval(2400))
        // Refusé en redemandant depuis l'écran du code : on y reste.
        l.open(next: nil); l.email = "essai@example.test"; r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 200, retryAfter: 1)); l.sendCode(); await settle(1.2)
        r.acts[ask] = (nil, no); l.sendCode(again: true); await settle()
        precondition(l.codeFor == "essai@example.test" && l.full && l.error?.contains("42\u{00A0}minutes") == true)
        // Sans ce code, le 429 vaut pour tout le monde.
        r.acts[ask] = (nil, AppRouter.AccountAnswer(status: 429, retryAfter: 40)); l.open(next: nil); l.email = "max@example.test"; l.sendCode(); await settle()
        let sent = r.sent.count; l.email = "lea@example.test"; l.sendCode(); await settle()
        precondition(r.sent.count == sent && !l.full && l.error?.hasPrefix("Trop de demandes. Réessaie dans") == true)
    }

    /// Hors ligne, la page muette : les notifications du membre s'en vont quand même, tout de suite.
    @MainActor static func depart() async {
        let c = UNUserNotificationCenter.shared, defaults = UserDefaults.standard
        defaults.set(["A"], forKey: "nearby.armed"); defaults.set(["B": Date().timeIntervalSince1970], forKey: "nearby.rang")
        c.waiting = ["1001", "1100", "1200", "1209", "nearby-A"]; c.shown = ["1002", "1201", "nearby-B", "nearby-VIEUX"]
        let r = router(member("lea00000", 100))
        r.storage = nil
        r.learned(signedIn: false)
        precondition(c.waiting == ["1001", "1100"], "sans attendre : \(c.waiting)")
        precondition(c.shown == ["1002"], "affichées comprises : \(c.shown)")
        precondition(defaults.stringArray(forKey: "nearby.armed") == [] && (defaults.dictionary(forKey: "nearby.rang") ?? [:]).keys.sorted() == ["B"])
        await settle()

        // Le même membre revient dans l'heure : ses bons reviennent aussi, keep() ne les croit pas déjà là.
        let soon = ISO8601DateFormatter().string(from: Date().addingTimeInterval(20 * 86400))
        r.bons = SiteAnswer(status: 200, body: ["redemptions": [["title": "Un filtre offert", "cafeName": "Café Exemple", "endsAt": soon, "usedAt": NSNull()] as [String: Any]]])
        r.storage = ["wc:app:bons": "\(Int(Date().timeIntervalSince1970 * 1000)) lea00000"]
        r.learned(signedIn: true, who: "lea00000")
        r.reminders.keep(); await settle()
        precondition(c.waiting == ["1001", "1100", "1200"], "\(c.waiting)")
        defaults.removeObject(forKey: "nearby.armed"); defaults.removeObject(forKey: "nearby.rang")
    }

    /// L'interrupteur est gardé par l'app : il se lit et se change sans la page du site, qui recopie à son retour. La question du bon : une seule fois.
    @MainActor static func gardes() async {
        let c = UNUserNotificationCenter.shared
        c.waiting = []; c.status = .authorized
        defer { c.status = .denied }
        let r = AppRouter(); r.session = member("lea00000", 100) // la page n'a encore jamais répondu
        r.learned(signedIn: true, who: "lea00000")
        let never = await r.reminders.offersBons()
        precondition(r.reminders.on == nil && !never, "jamais su : on ne demande rien")
        r.storage = [:]
        await r.reminders.read()
        precondition(r.reminders.on == [], "la page a dit ce que l'app d'avant avait allumé : rien")

        r.storage = nil // plus de page : hors ligne, ou la webview ailleurs
        r.reminders.set(.weekend, true); await settle()
        precondition(r.reminders.on == [.weekend] && c.waiting == ["1001"] && r.reminders.problems.isEmpty, "\(c.waiting) \(r.reminders.problems)")
        precondition(Reminders(router: r).on == [.weekend], "au lancement suivant, sans la page")
        r.storage = [:]
        r.reminders.keep(); await settle()
        precondition(r.storage?["wc:app:weekend-reminder"] == "1", "la page recopie à son retour")

        // Un bon arrive : la question, une fois. Le toucher allume ce rappel-là, et lui seul.
        let first = await r.reminders.offersBons(), second = await r.reminders.offersBons()
        precondition(first && !second, "posée une seule fois")
        let soon = ISO8601DateFormatter().string(from: Date().addingTimeInterval(20 * 86400))
        r.bons = SiteAnswer(status: 200, body: ["redemptions": [["title": "Un filtre offert", "cafeName": "Café Exemple", "endsAt": soon] as [String: Any]]])
        r.reminders.set(.bons, true); await settle()
        precondition(r.reminders.on == [.weekend, .bons] && c.waiting == ["1001", "1200"], "\(c.waiting)")
        precondition(r.storage?["wc:app:bons"]?.hasSuffix(" lea00000") == true && r.storage?["wc:app:daily"] == nil)

        // Le site ne répond pas : rien ne s'allume, et l'interrupteur le dit.
        let other = router(member("max00000", 100))
        await other.reminders.read()
        other.bons = nil; c.waiting = []
        other.reminders.set(.bons, true); await settle()
        precondition(other.reminders.on == [] && c.waiting.isEmpty && other.reminders.problems[.bons] != nil, "\(c.waiting)")

        // Coupé sans la page, qu'une page du site avait reprogrammé entre-temps : à son retour, tout part.
        let last = router(member("lea00000", 100))
        last.storage = ["wc:app:bons": "0 lea00000"]
        await last.reminders.read()
        precondition(last.reminders.on == [.bons])
        last.storage = nil
        last.reminders.set(.bons, false); await settle()
        precondition(last.reminders.on == [])
        last.storage = ["wc:app:bons": "0 lea00000"]; c.waiting = ["1200"]
        await last.reminders.read()
        precondition(last.reminders.on == [] && last.storage?["wc:app:bons"] == nil && c.waiting.isEmpty, "\(c.waiting)")
    }

    /// Le membre part pendant que ses bons se lisent : ils ne se programment pas.
    @MainActor static func enRoute() async {
        let c = UNUserNotificationCenter.shared
        c.waiting = []
        let r = router(member("lea00000", 100))
        let soon = ISO8601DateFormatter().string(from: Date().addingTimeInterval(20 * 86400))
        r.bons = SiteAnswer(status: 200, body: ["redemptions": [["title": "Un filtre offert", "cafeName": "Café Exemple", "endsAt": soon] as [String: Any]]])
        r.storage = ["wc:app:bons": "0 lea00000"]
        r.beforeBons = { r.beforeBons = nil; r.storage = nil; r.learned(signedIn: false); r.learned(signedIn: true, who: "lea00000") }
        r.reminders.keep(); await settle()
        precondition(c.waiting.isEmpty, "\(c.waiting)")
    }
}
