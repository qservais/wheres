import SwiftUI

// Le vrai PassportModel avec un faux routeur, sur le Mac (README.md) : quand il lit, ce qu'il redemande, ce qu'il n'oublie pas.
typealias UIImage = NSImage
enum Clock { static func now() -> Date { Date(timeIntervalSince1970: 1_798_450_000) } }

@MainActor final class AppRouter: ObservableObject {
    var filter = ExploreFilter(), signedIn: Bool? = true
    let store = ExploreStore()
    lazy var passport = PassportModel(router: self)
    var nav = Nav(), woffees: Int?, initial: String? = "E", pockets = 0
    /// Ce que le site répond, dans l'ordre ; vide : la dernière réponse du Passeport.
    var answers: [String: [SiteAnswer?]] = [:]
    var asked: [String] = [], authors: [String?] = [], who: String? = "MEMBRE-A"
    /// La demande est partie, la réponse attend : ce qui se passe entre les deux se joue sans dépendre de l'ordre des tâches.
    var holds = false
    func relay(_ path: String, post: Bool = false, by author: String? = nil) async -> SiteAnswer? {
        if post { authors.append(author) }
        asked.append(path)
        repeat { await Task.yield() } while holds
        guard var queue = answers[path], !queue.isEmpty else { return nil }
        let a = queue.removeFirst()
        if !queue.isEmpty { answers[path] = queue }
        return a
    }
    func count(_ path: String) -> Int { asked.filter { $0 == path }.count }
    func learned(signedIn: Bool?) {}
    func readMe() async {}
    func readPhoto(_ path: String) async -> UIImage? { nil }
    func pocketStickers() async -> Bool { pockets += 1; return true }
    func say(_ text: String) {}
    func moved(visit id: String, to day: String?) { moves.append("\(id) \(day ?? "-")") }
    var moves: [String] = []
}

@MainActor final class ExploreStore {
    var visits = Heard<Set<String>>()
    func learn(_ new: Heard<Set<String>>) { visits = new }
}

@main struct PassportModelTest {
    static let me = "/api/me/passport/", claim = "/api/me/stickers/", seen = "/api/scc/reveal/"
    static func sticker(_ id: String, seen: Bool = true) -> [String: Any] { ["id": id, "name": id, "description": "Test.", "family": "ville", "seen": seen] }
    static func passport(_ ids: [String], pending: Bool = false, unseen: Set<String> = []) -> SiteAnswer {
        SiteAnswer(status: 200, body: ["signedIn": true, "woffees": 370, "counts": ["cafes": 1, "stickers": ids.count], "pending": pending, "cities": [[String: Any]](), "stickers": ids.map { sticker($0, seen: !unseen.contains($0)) }])
    }
    static func given(_ ids: [String]) -> SiteAnswer { SiteAnswer(status: 200, body: ["signedIn": true, "stickers": ids.map { sticker($0) }]) }
    @MainActor static func settle() async { for _ in 0..<200 { await Task.yield() }; try? await Task.sleep(nanoseconds: 20_000_000); for _ in 0..<200 { await Task.yield() } }
    @MainActor static func make(_ tab: AppTab = .passport) -> (AppRouter, PassportModel) { let r = AppRouter(); _ = r.nav.tap(tab); return (r, PassportModel(router: r)) }

    @MainActor static func main() async {
        // La planche ouverte ailleurs que dans l'onglet Passeport, le site en panne puis revenu.
        var (r, m) = make(.shop)
        r.nav.push(.passport(.board(.all)))
        r.answers[me] = [SiteAnswer(status: 503), passport(["un"])]
        m.load(); await settle()
        precondition(m.heard.shown == .failed && r.count(me) == 1)
        m.retry(); await settle()
        precondition(m.heard.value?.stickers.count == 1 && r.count(me) == 2, "« Réessayer » relit, quel que soit l'onglet")
        m.forget()
        precondition(m.heard.shown == .waiting && m.stickers.isEmpty, "le membre a changé : plus rien de lui dans l’instant, l’écran montre sa forme vide")
        await settle()
        precondition(r.count(me) == 3 && m.heard.value != nil, "le membre a changé : la planche affichée se relit")
        precondition(r.pockets == 2, "les widgets suivent la collection, et celle du nouveau membre")
        m.outdated(); await settle()
        precondition(r.count(me) == 4 && r.pockets == 2, "rien de neuf dans la collection : rien à leur dire")
        withExtendedLifetime((r, m)) {}

        // Un tampon vient de donner deux stickers : le Passeport relu les nomme, la feuille les colle, l'onglet ne les rejoue pas.
        (r, m) = make(.home)
        r.answers[me] = [passport(["un", "deux", "trois"], unseen: ["un", "deux", "trois"])]
        m.won(["deux", "un"])
        let got = await m.bring(["deux", "un"])
        precondition(got.map(\.id) == ["deux", "un"] && r.count(me) == 1, "lus même hors de l'onglet, dans l'ordre du ticket")
        m.stuck("deux"); m.stuck("un"); await settle()
        precondition(r.count(seen) == 0 && m.reveal.queue.map(\.id) == ["trois"], "celui qui n'a pas été montré reste à révéler, et le site n'apprend rien trop tôt")
        precondition(m.take()?.id == "trois")
        withExtendedLifetime((r, m)) {}
        (r, m) = make(.home)
        r.answers[me] = [SiteAnswer(status: 503)]
        m.won(["un"])
        let none = await m.bring(["un"])
        precondition(none.isEmpty, "Passeport muet : rien d'inventé, il les révélera")
        withExtendedLifetime((r, m)) {}

        // La réponse les nomme déjà : on les dessine sans relire le Passeport, et il ne les rejoue pas quand il se relit.
        (r, m) = make(.home)
        r.answers[me] = [passport(["un", "deux"])] // comme le site : seul un secret peut être « pas vu »
        let body: [String: Any] = ["newBadges": ["deux", "un"], "stickers": [sticker("un"), sticker("deux")]]
        m.won(["deux", "un"], given: Passport.gains(body))
        let named = await m.bring(["deux", "un"])
        precondition(named.map(\.id) == ["deux", "un"] && r.count(me) == 0, "aucune relecture pour dessiner")
        // Un seul a eu le temps d'être vu : l'autre reste au Passeport.
        var seen1 = 0
        await oneByOne(named, while: { seen1 < 1 }, pause: {}) { m.stuck($0.id); seen1 += 1 }
        await settle(); precondition(r.count(seen) == 0 && m.reveal.queue.map(\.id) == ["un"], "feuille fermée : le reste n'est pas vu")
        await m.refresh()
        precondition(m.stickers.map(\.id) == ["deux"] && m.take()?.id == "un" && m.take() == nil, "chacun une seule fois")
        withExtendedLifetime((r, m)) {}
        // La feuille se ferme au milieu : sa tâche est annulée, rien d'autre n'est posé.
        var laid: [Int] = []
        let scene = Task { @MainActor in await oneByOne([1, 2, 3], while: { true }, pause: { try? await Task.sleep(nanoseconds: 5_000_000_000) }) { laid.append($0) } }
        await settle(); scene.cancel(); await scene.value
        precondition(laid == [1], "annulée : pas un de plus")
        (r, m) = make(.home)

        let today = Date(timeIntervalSince1970: 1_798_450_000)
        m.keep(Stamp.Trace(Stamp.Day(["signedIn": true, "today": ["id": "01J", "confirmation": "declared"]]), now: today), "cafe")
        precondition(m.trace("cafe", now: today) != nil && m.trace("autre", now: today) == nil && m.trace("cafe", now: today.addingTimeInterval(86400)) == nil)
        m.keep(nil, "cafe"); precondition(m.trace("cafe", now: today) != nil, "une visite d'hier n'efface pas celle d'aujourd'hui")
        m.moved(visit: "autre", to: nil); m.moved(visit: "01J", to: Heure.key(today)); precondition(m.trace("cafe", now: today) != nil)
        let mark = Stamp.Trace(Stamp.Day(["signedIn": true, "today": ["id": "01J", "confirmation": "declared"]]), now: today)
        m.moved(visit: "01J", to: "2026-12-01"); precondition(m.trace("cafe", now: today) == nil, "redaté : il n'est plus d'aujourd'hui")
        m.keep(mark, "cafe"); m.moved(visit: "01J", to: nil); precondition(m.trace("cafe", now: today) == nil, "supprimé : plus de trace")
        precondition(r.moves.last == "01J -", "les journaux gardés le savent aussi")
        // Le journal relu après la trace a le dernier mot ; une trace posée pendant sa lecture n'y est pas encore, elle reste.
        func journal(_ list: String) -> Journal { Journal(try! JSONSerialization.jsonObject(with: Data("{\"signedIn\":true,\"next\":null,\"passages\":[\(list)]}".utf8)) as! [String: Any])! }
        let line = "{\"id\":\"01J\",\"day\":\"\(Heure.key(today))\",\"status\":\"declared\"}"
        m.keep(mark, "cafe"); m.settle("cafe", before: mark, by: journal(line), now: today); precondition(m.trace("cafe", now: today) == mark)
        m.settle("cafe", before: nil, by: journal(""), now: today); precondition(m.trace("cafe", now: today) == mark, "tamponné pendant la lecture")
        m.settle("cafe", before: mark, by: journal(""), now: today); precondition(m.trace("cafe", now: today) == nil, "supprimé depuis un autre appareil")
        m.keep(mark, "cafe"); m.settle("cafe", before: mark, by: journal(line.replacingOccurrences(of: "declared", with: "confirmed")), now: today); precondition(m.trace("cafe", now: today) == nil, "confirmé depuis : le journal le dit")
        m.keep(mark, "cafe")
        m.forget(); precondition(m.trace("cafe", now: today) == nil, "la trace part avec le membre")

        // L'app relancée, avec ou sans réseau : la visite du jour est encore là, pour ce compte seulement.
        let file = PassportModel.file, there = { FileManager.default.fileExists(atPath: file.path) }
        let done = Stamp.Trace(Stamp.Day(["signedIn": true, "today": ["id": "01K", "confirmation": "confirmed", "confirmedAt": today.timeIntervalSince1970 * 1000]]), now: today)!
        m.keep(done, "cafe"); precondition(!there(), "compte pas encore dit : rien ne s'écrit")
        m.heard("camille1"); precondition(there() && !String(decoding: try! Data(contentsOf: file), as: UTF8.self).contains("camille1"), "le compte est dit : elle se garde, sans son repère")
        let back = PassportModel(router: r), kept = back.trace("cafe", now: today)
        precondition(kept?.id == "01K" && kept?.text == done.text && Stamp.act(kept, held: false, now: today) == .review, "relancée sans réseau : la fiche propose de revoir la visite, pas de tamponner")
        back.heard(nil); back.heard("camille1"); precondition(back.trace("cafe", now: today) != nil, "le même compte")
        back.heard("autre123"); precondition(back.trace("cafe", now: today) == nil && !there(), "un autre compte")
        func again() -> PassportModel { m.heard("camille1"); m.keep(done, "autre"); m.keep(done, "cafe"); m.moved(visit: "rien", to: nil); return PassportModel(router: r) }
        m.forget(); let guest = again(); precondition(guest.trace("cafe", now: today) != nil); guest.heard(""); precondition(guest.trace("cafe", now: today) == nil && !there(), "un invité")
        m.forget(); _ = again(); m.forget(); precondition(!there(), "déconnexion")
        _ = again(); let text = String(decoding: try! Data(contentsOf: file), as: UTF8.self)
        try! Data(text.replacingOccurrences(of: Heure.key(today), with: "2020-01-01").utf8).write(to: file)
        precondition(PassportModel(router: r).trace("cafe", now: today) == nil && !there(), "celle d'hier s'efface")
        // Illisible au lancement (téléphone verrouillé) : elle reste pour la fois d'après, sauf si le membre s'en va.
        func lock(_ on: Bool) { try! FileManager.default.setAttributes([.posixPermissions: on ? 0o000 : 0o600], ofItemAtPath: file.path) }
        m.forget(); _ = again(); lock(true); let locked = PassportModel(router: r); locked.heard("camille1"); precondition(there(), "illisible n'est pas vide"); lock(false)
        precondition(PassportModel(router: r).trace("cafe", now: today) != nil, "lisible à nouveau")
        lock(true); let gone = PassportModel(router: r); gone.forget(); precondition(!there(), "déconnexion, même illisible")
        precondition(m.holds("rebonjour"), "collection pas encore lue : pas de second tampon promis")
        m.forget()
        await settle()
        withExtendedLifetime((r, m)) {}

        // La lecture d'avance : ratée, elle se tait ; dépassée par l'ouverture de l'onglet, elle ne compte plus.
        (r, m) = make(.home)
        r.answers[me] = [SiteAnswer(status: 503), passport(["un"])]
        m.ahead(); await settle()
        precondition(m.heard.shown == .waiting && r.count(me) == 1, "personne ne regarde : pas de panne à dire")
        _ = r.nav.tap(.passport); m.shown(); await settle()
        precondition(m.heard.value?.stickers.map(\.id) == ["un"] && r.count(me) == 2)
        withExtendedLifetime(m) {}
        (r, m) = make(.home)
        r.answers[me] = [passport(["vieux"]), passport(["neuf"])]
        m.ahead(); while r.count(me) == 0 { await Task.yield() }
        _ = r.nav.tap(.passport); m.shown(); await settle()
        precondition(m.heard.value?.stickers.map(\.id) == ["neuf"] && r.count(me) == 2, "deux lectures : la plus récente gagne")
        withExtendedLifetime(m) {}
        (r, m) = make(.home)
        r.answers[me] = [passport(["ancien compte"]), passport(["nouveau"])]
        m.ahead(); while r.count(me) == 0 { await Task.yield() }
        m.forget(); await settle()
        precondition(m.heard.shown == .waiting, "le membre a changé : la lecture d'avance de l'autre ne s'affiche jamais")
        withExtendedLifetime(m) {}

        // L'Accueil tiré pendant une lecture demandée par le Passeport : elle finit, et sa demande de stickers part.
        (r, m) = make()
        r.answers[me] = [passport(["un"], pending: true), passport(["un", "deux"])]
        r.answers[claim] = [given(["deux"])]
        r.holds = true
        m.shown(); while r.count(me) == 0 { await Task.yield() }
        _ = r.nav.tap(.home); m.glance(); await settle()
        precondition(r.count(me) == 1, "la lecture demandée n'est ni arrêtée, ni doublée")
        r.holds = false; await settle()
        precondition(r.count(claim) == 1 && m.reveal.queue.map(\.id) == ["deux"], "le sticker mérité est demandé et attend sa révélation")
        let calm = r.count(me)
        m.glance(); await settle()
        precondition(r.count(me) == calm + 1, "elle a fini : l'Accueil relit de nouveau")
        withExtendedLifetime(m) {}
        // Une visite entre-temps : la lecture en route date déjà, celle de l'Accueil la remplace, et le Passeport relira.
        (r, m) = make()
        r.answers[me] = [passport(["neuf"])]
        r.holds = true
        m.shown(); while r.count(me) == 0 { await Task.yield() }
        _ = r.nav.tap(.home); m.outdated(); while r.count(me) == 1 { await Task.yield() }
        r.holds = false; await settle()
        precondition(r.count(me) == 2 && m.heard.value?.stickers.map(\.id) == ["neuf"])
        _ = r.nav.tap(.passport); m.shown(); await settle()
        precondition(r.count(me) == 3, "le Passeport fait sa propre lecture")
        withExtendedLifetime(m) {}

        // « Vu » que le site n'a pas reçu : il repart à la lecture suivante, sans rejouer le sticker.
        (r, m) = make()
        r.answers[me] = [passport(["un"], unseen: ["un"])]
        r.answers[seen] = [SiteAnswer(status: 503), SiteAnswer(status: 204)]
        m.shown(); await settle()
        precondition(m.take()?.id == "un")
        m.revealed(); await settle()
        precondition(r.count(seen) == 1 && r.authors.allSatisfy { $0 == "MEMBRE-A" })
        m.outdated(); await settle()
        precondition(r.count(seen) == 2 && m.take() == nil, "renvoyé, pas rejoué")
        m.outdated(); await settle()
        precondition(r.count(seen) == 2, "reçu : plus rien ne part")
        withExtendedLifetime((r, m)) {}

        // Demande perdue, puis relecture en échec : le sticker se colle à la première lecture qui aboutit.
        (r, m) = make()
        r.answers[me] = [passport(["un"], pending: true), SiteAnswer(status: 503), SiteAnswer(status: 503), passport(["un", "deux"])] // la relecture est retentée une fois d’elle-même
        r.answers[claim] = [nil]
        m.shown(); await settle()
        precondition(m.take() == nil && r.count(claim) == 1)
        m.retry(); await settle()
        precondition(m.take()?.id == "deux" && m.take() == nil && r.count(claim) == 1, "gardé d'une lecture à l'autre")
        withExtendedLifetime((r, m)) {}

        // Demande perdue, le site encore occupé ; la seconde demande ne rend rien, la première avait tout donné.
        (r, m) = make()
        r.answers[me] = [passport(["un"], pending: true), passport(["un"], pending: true), passport(["un", "deux"])]
        r.answers[claim] = [nil, given([])]
        m.shown(); await settle()
        precondition(r.count(claim) == 2 && m.take()?.id == "deux" && m.take() == nil, "une réponse vide se compare aussi")
        withExtendedLifetime((r, m)) {}

        // « Pas encore visités » : un café tamponné en sort tout de suite, et une relecture ratée ne remontre jamais l'ancienne liste.
        r = AppRouter()
        let journal = "/api/me/journal/", log = SiteAnswer(status: 200, body: ["signedIn": true, "cafes": [["id": "a"]]])
        r.filter.tags = [Envies.unvisited]
        r.answers[journal] = [log, SiteAnswer(status: 503), log]
        await r.readVisits()
        precondition(r.store.visits.value == ["a"])
        r.store.visited(["b"])
        precondition(r.store.visits.value == ["a", "b"], "tamponné : visité, sans attendre la relecture")
        r.passport.outdated(); await r.readVisits()
        precondition(r.store.visits.shown == .failed, "relecture ratée : on le dit, jamais la vieille liste")
        let same = r, reads = r.count(journal), before = Task { await same.readVisits() }
        r.holds = true
        while r.count(journal) == reads { await Task.yield() }
        r.passport.outdated(); r.holds = false; await before.value
        precondition(r.store.visits.value == nil, "une réponse partie avant la visite ne compte pas")

        // Invité, puis connecté, et la lecture échoue : une panne, pas « Connecte-toi ».
        r = AppRouter(); r.signedIn = false
        r.filter.tags = [Envies.unvisited]
        r.answers[journal] = [SiteAnswer(status: 200, body: ["signedIn": false]), SiteAnswer(status: 503)]
        await r.readVisits()
        precondition(r.store.visits.shown == .guest)
        r.signedIn = true; await r.readVisits()
        precondition(r.store.visits.shown == .failed, "connecté : plus jamais traité en invité")
        print("modèle du passeport : ok")
    }
}
