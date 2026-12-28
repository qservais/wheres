import Foundation
import SwiftUI

// Les envois, avec un faux routeur : une réponse perdue ne crée jamais deux avis, deux passages ni deux propositions, et un brouillon ne se perd pas.
enum Haptic { static func success() {}; static func action() {} }
enum UIAccessibility { enum N { case announcement }; static func post(notification: N, argument: Any?) {} }
@MainActor final class PassportStub { var dropped: [String] = []; func dropImage(_ p: String?) { if let p { dropped.append(p) } }; func outdated() {}; var moves: [String] = []; func moved(visit id: String, to day: String?) { moves.append("\(id) \(day ?? "-")") } }
@MainActor final class AppRouter {
    var signedIn: Bool? = true, who: String? = "A", woffees: Int?
    let passport = PassportStub()
    /// Les réponses, dans l'ordre ; nil : perdue. Et ce qui est parti.
    var answers: [SiteAnswer?] = [], posts: [(path: String, fields: [(String, String)], json: String, photo: Bool)] = [], authors: [String?] = []
    var reads: [String: SiteAnswer] = [:], asked: Writing?, wrotes = 0
    var during: (() -> Void)?
    /// Une réponse retenue : elle n'arrive que quand le test appelle `release`.
    var hold = false, release: (() -> Void)?
    lazy var write = WriteModel(router: self)
    func submit(_ path: String, by author: String?, _ fields: [(String, String)], json: String = "", photo: Data? = nil, progress: @escaping (Double) -> Void) async -> SiteAnswer? {
        authors.append(author); posts.append((path, fields, json, photo != nil))
        await Task.yield(); during?()
        if hold { await withCheckedContinuation { c in release = { c.resume() } } }
        return answers.isEmpty ? nil : answers.removeFirst()
    }
    func relay(_ path: String, tries: Int) async -> SiteAnswer? { reads[path] }
    func cutUpload() async {}
    var session = WhoIs.unknown
    func whoIs(tries: Int) async -> WhoIs { session }
    func say(_ s: String) {}
    func wrote() { wrotes += 1 }
    func learned(signedIn on: Bool?, who id: String? = nil) {
        guard let on else { return }
        if !on { write.lapse() } // comme le vrai (NativeRoot)
        let gone = signedIn == true && (!on || (id != nil && id != who))
        signedIn = on; who = on ? id ?? who : ""
        if gone { write.forget() }
    }
    /// Une feuille retenue au moment où la connexion se demande la ferait attendre pour toujours.
    var kept: [Bool] = []
    func keepWriting(_ on: Bool) { kept.append(on) }
    func signIn(toWrite w: Writing) { precondition(kept.last != true, "la connexion attendrait sa propre feuille"); asked = w; learned(signedIn: false) }
    func passportSignIn() {}
    func back(as id: String) { signedIn = true; who = id; write.open() }
}
func ok(_ body: [String: Any]) -> SiteAnswer { SiteAnswer(status: 200, body: body) }

@main struct EcrireModeleTest {
    static func visit(day: String? = "2026-12", drink: String? = nil, note: String? = nil, photo: Bool = false) -> [String: Any] {
        var j: [String: Any] = ["id": "01V", "status": "declared", "cafe": ["id": "01A", "name": "Café", "slug": "x", "citySlug": "liege", "countrySlug": "belgique"]]
        j["day"] = day; j["drink"] = drink; j["note"] = note; if photo { j["photo"] = "/api/visits/01V/photo/" }
        return j
    }
    static let log = "/api/me/journal/?cafeId=01A", reviews = "/api/reviews/?cafeId=01A", spot = Spot(id: "01A", name: "Café")

    @MainActor static func main() async {
        await passage(); await avis(); await passees(); await proposition(); await session(); await partiel(); await signaler(); await relu(); await auteur()
        let r = AppRouter(); r.answers = [nil]; r.write.drafts.replies["R"] = "Merci"
        _ = await r.write.reply("R", spot, .review(spot)); precondition(r.kept == [true, false], "la feuille reste pendant l'envoi, puis se libère même s'il échoue : \(r.kept)")
        print("envois : ok")
    }

    @MainActor static func passage() async {
        let r = AppRouter(), m = r.write
        m.know(VisitFacts(Passport.Visit(visit())!))
        m.drafts.visits["01V"] = VisitDraft(day: "2026-12-04", drink: "the", note: "Bien", photo: Data([1]))
        // La date est refusée ; la boisson et la note partent ; la réponse de la note se perd, mais elle est arrivée.
        r.answers = [SiteAnswer(status: 422, body: ["error": "date", "message": "Date pas changée."]), ok(["drink": "the"]), nil]
        r.reads[log] = ok(["signedIn": true, "passages": [visit(drink: "Thé", note: "Bien", photo: true)]])
        var done = await m.save("01V")
        precondition(!done && r.posts.map(\.path) == ["date", "drink", "note"].map { "/api/visits/01V/\($0)/" } && r.posts[2].photo)
        precondition(m.drafts.visits["01V"] == VisitDraft(day: "2026-12-04") && r.passport.dropped == ["/api/visits/01V/photo/"], "seule la date refusée attend encore")
        // Journal muet : rien n'est annoncé, rien n'est oublié.
        r.answers = [nil]; r.reads = [:]
        done = await m.save("01V"); precondition(!done && m.drafts.visits["01V"]?.day == "2026-12-04" && m.problem != nil)
        // Suppression sans réponse : réussie seulement si le journal, lu en entier, ne l'a plus.
        r.answers = [nil]; r.reads[log] = ok(["signedIn": true, "passages": [visit()]])
        done = await m.erase(visit: "01V"); precondition(!done && m.facts["01V"] != nil)
        r.answers = [nil]; r.reads[log] = ok(["signedIn": true, "passages": [[String: Any]]()])
        done = await m.erase(visit: "01V"); precondition(done && m.facts["01V"] == nil && r.passport.moves.last == "01V -", "supprimé : la fiche du café ne le dit plus d'aujourd'hui")
    }

    /// La date passe, puis le réseau tombe : « rien n'est parti » serait faux.
    @MainActor static func partiel() async {
        for (status, whole, part) in [(Verdict.notSent, "Rien n’est parti", "Le reste n’est pas parti"), (Verdict.cut, "Rien n’est parti", "Le reste n’est pas parti")] {
            let r = AppRouter(), m = r.write
            m.know(VisitFacts(Passport.Visit(visit())!)); m.drafts.visits["01V"] = VisitDraft(day: "2026-12-04", drink: "the")
            r.answers = [ok([:]), SiteAnswer(status: status)]
            var done = await m.save("01V"); precondition(!done && m.problem!.contains(part) && !m.problem!.contains(whole), m.problem!)
            r.answers = [SiteAnswer(status: status)]
            done = await m.save("01V"); precondition(!done && m.problem!.contains(whole), "cette fois, rien n'est parti")
        }
    }

    @MainActor static func signaler() async {
        let about = Writing.about(spot, review: "01R", author: "Membre")
        func go(_ session: WhoIs, signedIn: Bool?, after: [String]?) async -> (Bool?, AppRouter) {
            let r = AppRouter(); r.session = session; r.signedIn = signedIn; r.who = signedIn == true ? "A" : ""; r.answers = [ok(["reported": true])]
            if let after { r.reads[reviews] = ok(["reviews": after.map { ["id": $0] }]) }
            let hidden = await r.write.report("01R", spot, reason: "", about)
            await Task.yield() // la coupure de l'envoi finit avant le routeur
            return (hidden, r)
        }
        let a = WhoIs.member(id: "A", since: Date())
        var (hidden, r) = await go(a, signedIn: true, after: ["01S"]); precondition(hidden == true && r.posts.count == 1, "relu : il n'y est plus")
        (hidden, r) = await go(a, signedIn: true, after: ["01R"]); precondition(hidden == false, "toujours là : seulement transmis")
        (hidden, r) = await go(a, signedIn: true, after: nil); precondition(hidden == false, "pas relu : on ne dit pas masqué")
        (hidden, r) = await go(.guest, signedIn: false, after: ["01S"]); precondition(hidden == false && r.posts.count == 1)
        (hidden, r) = await go(.guest, signedIn: true, after: []); precondition(hidden == nil && r.posts.isEmpty && r.asked == about, "session expirée : se reconnecter d'abord")
        (hidden, r) = await go(.unknown, signedIn: true, after: []); precondition(hidden == nil && r.posts.isEmpty && r.write.problem != nil)
        (hidden, r) = await go(.member(id: "B", since: Date()), signedIn: true, after: []); precondition(hidden == nil && r.posts.isEmpty, "un autre compte : rien ne part en son nom")
    }

    /// Un passage ouvert par une adresse se relit ; celui qu'on touche dans le journal est déjà sous les yeux.
    @MainActor static func relu() async {
        let r = AppRouter(), m = r.write, old = VisitFacts(Passport.Visit(visit())!)
        r.reads[log] = ok(["signedIn": true, "passages": [visit(drink: "Thé")]])
        m.know(old); var f = await m.load("01V"); precondition(f == .here(old))
        f = await m.load("01V"); precondition(f != .here(old) && m.facts["01V"]?.drink == "the", "relu")
        r.reads = [:]; f = await m.load("01V"); precondition(f != .unknown, "muet : ce qu'on en savait")
        r.reads[log] = ok(["signedIn": true, "passages": [[String: Any]]()])
        f = await m.load("01V"); precondition(f == .absent && m.facts["01V"] == nil)
        m.asked(.visit("01V")); precondition(m.takeFresh(.visit("01V")) && !m.takeFresh(.visit("01V")), "une seule fois par ouverture")
    }

    /// Le membre du geste signe chaque étape, même si l'app en connaît un autre entre deux.
    @MainActor static func auteur() async {
        let r = AppRouter(), m = r.write
        m.know(VisitFacts(Passport.Visit(visit())!)); m.drafts.visits["01V"] = VisitDraft(day: "2026-12-04", drink: "the")
        r.answers = [ok([:]), ok([:])]; r.during = { r.who = "B" }
        _ = await m.save("01V"); precondition(r.authors == ["A", "A"], "\(r.authors)")
        // Session expirée, apprise par une lecture de fond : le même membre retrouve son brouillon.
        let s = AppRouter(); s.write.drafts.reviews["01A"] = ReviewDraft(body: "À moi")
        s.learned(signedIn: false); precondition(s.write.drafts == .init())
        s.back(as: "A"); precondition(s.write.drafts.reviews["01A"]?.body == "À moi")
        await Task.yield(); precondition(s.wrotes == 0)
    }

    @MainActor static func avis() async {
        let r = AppRouter(), m = r.write
        m.drafts.reviews["01A"] = ReviewDraft(body: "Très  bon", tags: ["calme"])
        r.answers = [nil]; r.reads[reviews] = ok(["reviews": [], "mine": NSNull()])
        var won = await m.publish(spot, was: nil); precondition(won == nil && m.drafts.reviews["01A"] != nil, "pas arrivé : le brouillon reste")
        r.answers = [nil]; r.reads[reviews] = ok(["reviews": [], "mine": ["id": "01R", "body": "Très bon", "tags": ["calme"], "status": "published"]])
        won = await m.publish(spot, was: nil); precondition(won == 0 && m.drafts.reviews["01A"] == nil && r.posts.count == 2, "arrivé : relu, pas renvoyé")
    }

    @MainActor static func passees() async {
        let r = AppRouter(), m = r.write, all = "/api/me/journal/"
        let book = { (ids: [String]) in ok(["signedIn": true, "passages": [], "filters": [String: Any](), "cafes": ids.map { ["id": $0, "name": $0, "slug": $0, "citySlug": "liege", "countrySlug": "belgique"] }]) }
        m.drafts.past["liege"] = PastDraft(picks: ["01A": "", "01B": "2025-03"])
        r.answers = [nil] // et le passeport ne répond pas non plus
        var added = await m.fill("liege"); precondition(added == nil && r.posts.count == 1 && m.drafts.past["liege"]?.unsure == true)
        added = await m.fill("liege"); precondition(added == nil && r.posts.count == 1, "sans relecture, rien ne repart")
        r.reads[all] = book(["01A", "01B"])
        added = await m.fill("liege"); precondition(added?.cafes == 2 && r.posts.count == 1 && m.drafts.past["liege"]?.picks.isEmpty == true, "arrivés : jamais renvoyés")
        m.drafts.past["liege"] = PastDraft(picks: ["01C": ""]); r.answers = [ok(["added": 1, "woffees": 10])]
        added = await m.fill("liege"); precondition(added == .init(cafes: 1, woffees: 10) && r.posts.last!.json.contains("01C"))
        await cles(book)
    }

    /// La clé d'envoi des visites passées, telle qu'elle part.
    @MainActor static func cles(_ book: ([String]) -> SiteAnswer) async {
        let r = AppRouter(), m = r.write, all = "/api/me/journal/"
        let sent = { (try! JSONSerialization.jsonObject(with: Data(r.posts.last!.json.utf8)) as! [String: Any])["cle"] as! String }
        m.drafts.past["liege"] = PastDraft(picks: ["01A": ""])
        r.reads[all] = book([]); r.answers = [nil]
        var added = await m.fill("liege"); let first = sent()
        precondition(added == nil && first.range(of: "^[A-Za-z0-9_-]{8,64}$", options: .regularExpression) != nil && m.drafts.past["liege"]?.key == first)
        r.answers = [ok(["added": 0, "woffees": 0])]
        added = await m.fill("liege"); precondition(added == .init(cafes: 0, woffees: 0) && r.posts.count == 2 && sent() == first && m.drafts.past["liege"] == nil, "réponse perdue : la même clé repart, 0 veut dire déjà au passeport")
        m.drafts.past["liege"] = PastDraft(picks: ["01B": "2025-03"]); r.answers = [nil]
        added = await m.fill("liege"); let lost = sent()
        m.drafts.past["liege"]?.picks["01B"] = "2025-04"; r.answers = [ok(["added": 1, "woffees": 5])]
        added = await m.fill("liege"); precondition(added?.cafes == 1 && r.posts.count == 4 && sent() != lost && r.posts.last!.json.contains("2025-04"), "date corrigée : un autre envoi")
        // Session perdue, un autre membre se connecte : ni la liste ni la clé ne le suivent, ni ne reviennent.
        m.drafts.past["liege"] = PastDraft(picks: ["01C": ""]); r.answers = [SiteAnswer(status: 401)]
        added = await m.fill("liege"); let his = sent()
        precondition(added == nil && m.drafts == .init())
        r.back(as: "B"); precondition(m.drafts.past.isEmpty)
        m.drafts.past["liege"] = PastDraft(picks: ["01C": ""]); r.answers = [ok(["added": 1])]
        added = await m.fill("liege"); precondition(added?.cafes == 1 && sent() != his, "la même liste chez un autre membre : une autre clé")
        r.back(as: "A"); precondition(m.drafts.past.isEmpty)
    }

    @MainActor static func proposition() async {
        let r = AppRouter(), m = r.write, w = Writing.propose(cafe: "01A", kind: nil, day: nil)
        var p = Proposal(kind: "other"); p["texte"] = "Bonjour"; m.drafts.proposals["01A"] = p
        let key = { r.posts.last!.fields.first { $0.0 == "cle" }!.1 }
        r.answers = [nil]; var sent = await m.propose("01A", cafe: "01A", w)
        precondition(sent == .no && m.drafts.proposals["01A"]?.unsure == true && key() == p.key)
        r.answers = [SiteAnswer(status: 429, body: ["text": "Trop de requêtes"])]; sent = await m.propose("01A", cafe: "01A", w)
        precondition(sent == .no && m.drafts.proposals["01A"]?.unsure == true, "un débit dépassé ne dit rien de l'envoi d'avant")
        r.answers = [ok(["id": "1"])]; sent = await m.propose("01A", cafe: "01A", w)
        precondition(sent == .yes && key() == p.key && m.drafts.proposals["01A"] == nil, "la même clé, donc une seule proposition")
        m.drafts.proposals["nouveau"] = Proposal(kind: "new_place")
        r.answers = [SiteAnswer(status: 409, body: ["error": "contrib.match.title", "matches": [["id": "1", "name": "A", "href": "/fr/x/"]]])]
        sent = await m.propose("nouveau", cafe: nil, w)
        precondition(sent == .lookalikes([Lookalike(id: "1", name: "A", address: "", href: "/fr/x/")]) && m.problem == nil && m.drafts.proposals["nouveau"] != nil)
    }

    @MainActor static func session() async {
        let r = AppRouter(), m = r.write
        let write = { m.drafts.reviews["01A"] = ReviewDraft(body: "À moi") }
        write(); r.answers = [SiteAnswer(status: 401)]
        let won = await m.publish(spot, was: nil)
        precondition(won == nil && r.asked == .review(spot) && m.drafts == .init() && !m.busy, "session expirée : rien du membre ne reste sous les yeux d'un autre")
        r.back(as: "A"); precondition(m.drafts.reviews["01A"]?.body == "À moi", "le même membre retrouve son brouillon")
        r.answers = [SiteAnswer(status: 401)]; _ = await m.publish(spot, was: nil)
        r.back(as: "B"); precondition(m.drafts == .init()); r.back(as: "A"); precondition(m.drafts == .init(), "un autre membre : effacé pour de bon")
        write(); m.forget(); r.back(as: "A"); precondition(m.drafts == .init(), "déconnecté : effacé")
        // Le membre change pendant un envoi : sa réponse ne touche plus à rien.
        write(); r.answers = [ok(["woffees": 15])]
        r.hold = true
        async let late = m.publish(spot, was: nil)
        while r.release == nil { await Task.yield() }
        m.forget(); r.release?(); let none = await late
        precondition(none == nil && r.woffees == nil && !m.busy)
    }
}
