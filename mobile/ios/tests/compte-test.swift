// La connexion, les réglages, la suppression et les rappels, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Compte,Rappels}.swift ios/tests/compte-test.swift -o /tmp/compte && /tmp/compte
import Foundation

@main struct Check {
    static func main() {
        liens(); qui(); connexion(); reglages(); suppression(); apple(); pauses(); bons(); choix()
        print("compte : ok")
    }

    static func liens() {
        precondition(LoginLink("/fr/connexion/?next=%2Ffr%2Fprofil%2Famis%2F%3Fami%3Dlea") == .sheet(next: "/fr/profil/amis/?ami=lea"))
        precondition(LoginLink("/fr/connexion/") == .sheet(next: nil) && LoginLink("/fr/profil/") == nil && LoginLink("/api/auth/callback/google?code=x") == nil)
        for bad in ["//ailleurs.example/", "https://ailleurs.example/fr/", "/api/account/export/", "/fr/connexion/?next=/fr/", "javascript:alert(1)", ""] { precondition(LoginLink.safe(bad) == nil, bad) }
        let mail = "/api/auth/magic-link/verify?token=abc&callbackURL=%2Ffr%2Fpassport%2F"
        precondition(LoginLink(mail) == .magic(path: mail, next: "/fr/passport/"), "le lien part tel quel")
    }

    static func qui() {
        let now = Date(timeIntervalSince1970: 1_800_000_000), ms = { (hoursAgo: Double) in (now.timeIntervalSince1970 - hoursAgo * 3600) * 1000 }
        precondition(WhoIs(status: nil, id: nil, since: nil) == .unknown && WhoIs(status: 500, id: "", since: nil) == .unknown && WhoIs(status: 200, id: nil, since: nil) == .unknown, "une panne n'est pas une déconnexion")
        precondition(WhoIs(status: 200, id: "", since: 0) == .guest)
        let fresh = WhoIs(status: 200, id: "abcd1234", since: ms(1)), old = WhoIs(status: 200, id: "abcd1234", since: ms(25)), edge = WhoIs(status: 200, id: "abcd1234", since: ms(23.9))
        precondition(fresh.recent(at: now) && !old.recent(at: now) && !edge.recent(at: now) && !WhoIs.guest.recent(at: now))
        precondition(fresh.opened(since: old) && !old.opened(since: old) && fresh.opened(since: .guest) && !WhoIs.unknown.opened(since: .guest) && !fresh.opened(since: .unknown))
    }

    static func connexion() {
        precondition(CodeMail.digits("123 456") == "123456" && CodeMail.digits("12345678") == "123456" && CodeMail.digits("٣12a") == "12")
        precondition(CodeMail.email(" essai@example.test\n") == "essai@example.test" && CodeMail.email("essai@example") == nil && CodeMail.email("a b@example.test") == nil)
        precondition(CodeMail.pause(retryAfter: nil) == 30 && CodeMail.pause(retryAfter: 42) == 42 && CodeMail.pause(retryAfter: 0) == 1)
        precondition(LoginAsk.verify.said(400, code: "INVALID_OTP") != LoginAsk.verify.said(400, code: "OTP_EXPIRED") && LoginAsk.verify.said(429, code: "").hasPrefix("Trop de tentatives"))
        precondition(LoginAsk.full(wait: 2520).contains("dans 42\u{00A0}minutes.") && LoginAsk.full(wait: 61).contains("dans 2\u{00A0}minutes.") && LoginAsk.full(wait: 1).contains("dans 1\u{00A0}minute.") && LoginAsk.full(wait: 1).contains("dernier code reçu"))
        precondition(LoginAsk.code.said(nil, code: "").contains("peut-être parti"), "un envoi sans réponse a pu partir")
    }

    static func reglages() {
        precondition(SettingReply(status: 200, body: ["signedIn": true]) == .saved && SettingReply(status: 200, body: [:]) != .saved, "jamais un succès non confirmé")
        precondition(SettingReply(status: 409, body: ["error": "Ce pseudo est déjà pris."]) == .refused("Ce pseudo est déjà pris.") && SettingReply(status: 401, body: [:]) == .signIn)
        for s in [nil, 500, 503] as [Int?] { precondition(SettingReply(status: s, body: [:]) == .unknown, "\(s as Any)") }
    }

    static func suppression() {
        precondition(DeleteReply(status: 200, body: ["deleted": true], at: "") == .deleted && DeleteReply(status: 200, body: [:], at: "https://wheres.coffee/fr/?compte=supprime") == .deleted)
        precondition(DeleteReply(status: 403, body: ["error": "confirmer"], at: "") == .confirm && DeleteReply(status: 200, body: [:], at: "https://wheres.coffee/fr/connexion/?next=x&erreur=confirmer") == .confirm)
        for (s, b) in [(nil, [:]), (200, [:]), (401, [:]), (403, [:]), (503, ["error": "indisponible"])] as [(Int?, [String: Any])] { precondition(DeleteReply(status: s, body: b, at: "") == .unknown, "\(s as Any)") }
    }

    static func apple() {
        let one: [String: Any] = ["providerId": "apple", "accountId": "000.essai"], google: [String: Any] = ["providerId": "google", "accountId": "1"]
        precondition(AppleLink(status: 200, accounts: [google, one]) == .user("000.essai", others: true) && AppleLink(status: 200, accounts: [one]) == .user("000.essai", others: false) && AppleLink(status: 200, accounts: [google]) == .none && AppleLink(status: 200, accounts: []) == .none)
        for s in [nil, 401, 429, 503] as [Int?] { precondition(AppleLink(status: s, accounts: nil) == .unknown, "une panne ne dit pas « pas Apple »") }
        precondition(AppleLink.none.farewell == nil && AppleLink.unknown.farewell!.hasPrefix("Si tu te connectais avec Apple"))
    }

    static func pauses() {
        var brussels = Calendar(identifier: .gregorian); brussels.timeZone = TimeZone(identifier: "Europe/Brussels")!
        let monday = ISO8601DateFormatter().date(from: "2026-12-28T10:00:00Z")! // 11 h : la pause d'aujourd'hui est passée
        let all = Rappel.daily(from: monday, skipSaturday: false, calendar: brussels), some = Rappel.daily(from: monday, skipSaturday: true, calendar: brussels)
        precondition(all.count == 14 && all.map(\.id) == Rappel.daily.ids && brussels.dateComponents([.day, .hour], from: all[0].at) == DateComponents(day: 29, hour: 10))
        precondition(some.count == 14 && !some.contains { brussels.component(.weekday, from: $0.at) == 7 })
        precondition(all[0].body == Rappel.lines[20816 % 30], "la même phrase que le site ce jour-là") // 2026-12-29 : 20 816 jours depuis 1970
        let spring = Rappel.daily(from: ISO8601DateFormatter().date(from: "2027-03-27T12:00:00Z")!, skipSaturday: false, calendar: brussels)
        precondition(spring.allSatisfy { brussels.component(.hour, from: $0.at) == 10 }, "10 h, changement d'heure compris")
    }

    static func bons() {
        func bon(_ title: String, _ end: Any, used: Any = NSNull()) -> Rappel.Bon? { Rappel.Bon(["title": title, "cafeName": "Café Exemple", "endsAt": end, "usedAt": used]) }
        precondition(bon("x", NSNull()) == nil && bon("x", "2027-01-10T23:00:00.000Z", used: "2026-12-01T10:00:00.000Z") == nil)
        let now = ISO8601DateFormatter().date(from: "2026-12-28T10:00:00Z")!
        // Fin exclue à minuit le 11 : dernier jour le 10, rappel le 7 à 11 h.
        let one = Rappel.bons([bon("Un filtre offert", "2027-01-10T23:00:00.000Z")!, bon("Trop tard", "2026-12-29T23:00:00.000Z")!], now: now)
        precondition(one.count == 1 && one[0].id == "1200" && one[0].at == ISO8601DateFormatter().date(from: "2027-01-07T10:00:00Z")! && one[0].body.contains("10 janvier"), one.first?.body ?? "rien")
        let named = Rappel.Bon(["title": "-5 % sur un café", "cafeName": "Café Exemple (Le Coin)", "endsAt": "2027-01-10T23:00:00.000Z"])!
        precondition(named.title == "−5% sur un café" && named.cafe == "Café Exemple\u{00A0}· Le Coin", "comme le site")
        let fine: [String: Any] = ["notifications": true, "location": true, "precise": true, "lockScreen": true, "failed": 0, "cafes": [1, 2]]
        precondition(Rappel.watch(fine) == "2 cafés sous surveillance." && Rappel.watch(fine.merging(["precise": false]) { $1 }).contains("approximative") && Rappel.watch([:]).contains("coupées"))
        precondition(IdentityField(refusal: "Ce pseudo est déjà pris.") == .handle && IdentityField(refusal: "Le nom public fait 40 caractères au plus.") == .name && IdentityField(refusal: "Le service ne répond pas.") == nil, "chaque refus sous son champ")
        precondition(Rappel.bons([bon("A", "2027-01-10T23:00:00.000Z")!, bon("B", "2027-01-10T23:00:00.000Z")!], now: now).map(\.title) == ["Tes bons se terminent bientôt"])
    }

    /// Les interrupteurs gardés par l'app : sus sans la page du site, recopiés quand elle revient, et la question du bon posée à bon escient.
    static func choix() {
        let keys = Rappel.allCases.map(\.flag), weekend = Rappel.weekend.flag, bons = Rappel.bons.flag
        var c = Rappel.Choix()
        precondition(c.on == nil && !Rappel.offersBons(on: c.on, asked: false, refused: false), "jamais su : on ne propose rien")
        c.meet(page: [weekend: "1"], sent: c.toWrite, keys: keys) // la première réponse de la page : ce que l'app d'avant avait allumé
        precondition(c.on == [.weekend] && c.owed.isEmpty)
        precondition(Rappel.offersBons(on: c.on, asked: false, refused: false), "un bon arrive, le rappel est éteint : la question")
        precondition(!Rappel.offersBons(on: c.on, asked: true, refused: false) && !Rappel.offersBons(on: c.on, asked: false, refused: true), "une seule fois, et jamais vers un refus d'iOS")

        c.set(bons, "5 lea00000") // allumé sans la page : su tout de suite, et dû à la page
        precondition(c.on == [.weekend, .bons] && c.toWrite.count == 1 && c.toWrite[bons] == .some("5 lea00000"))
        precondition(!Rappel.offersBons(on: c.on, asked: false, refused: false), "déjà allumé : pas de question")
        precondition(Rappel.Choix(c.stored) == c && Rappel.Choix(["flags": 3]) == nil, "relu tel quel au lancement suivant")

        let sent = c.toWrite
        c.set(bons, nil) // coupé pendant que la page écrivait l'ancienne décision
        c.meet(page: [weekend: "1", bons: "5 lea00000"], sent: sent, keys: keys)
        precondition(c.on == [.weekend] && c.toWrite.count == 1 && c.toWrite[bons] == .some(nil), "la dernière décision reste due")
        c.meet(page: [weekend: "1"], sent: c.toWrite, keys: keys)
        precondition(c.owed.isEmpty && c.on == [.weekend])

        c.meet(page: ["wc:app:daily": "Mon Dec 28 2026"], sent: c.toWrite, keys: keys) // rien de dû : un interrupteur touché sur une page du site
        precondition(c.on == [.daily])
        precondition(Rappel.bonsQuestion == "Te prévenir 3 jours avant la fin\u{00A0}?" && Rappel.bonsAhead == 3, "la phrase et l'heure du rappel : le même nombre")
    }
}
