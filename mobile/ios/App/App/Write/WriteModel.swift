import SwiftUI

/// Ce qu'on écrit : les brouillons et leur envoi. En mémoire seulement : une feuille fermée ou une panne n'y touchent pas, un départ les efface.
@MainActor
final class WriteModel: ObservableObject {
    struct Drafts: Equatable {
        var visits: [String: VisitDraft] = [:], reviews: [String: ReviewDraft] = [:], replies: [String: String] = [:]
        /// Par café, ou « nouveau ». Par ville.
        var proposals: [String: Proposal] = [:], past: [String: PastDraft] = [:], claims: [String: ClaimDraft] = [:]
    }
    @Published var drafts = Drafts()
    @Published private(set) var facts: [String: VisitFacts] = [:]
    /// Un envoi à la fois, dans toute l'app.
    @Published private(set) var busy = false { didSet { router.keepWriting(busy) } }
    /// La part de la photo déjà partie.
    @Published private(set) var progress: Double?
    @Published private(set) var problem: String?
    /// Change avec le membre : la réponse d'un envoi parti avant ne compte plus.
    private(set) var life = 0
    /// Une partie de l'envoi en cours est arrivée : « rien n'est parti » serait faux.
    private var some = false
    /// La feuille s'ouvre à neuf (un bouton, un lien), et non au retour de la connexion : ce qu'elle demande l'emporte sur le brouillon.
    private var fresh: Writing?
    /// Le passage qu'on avait sous les yeux : lui seul n'a pas à être relu.
    private var seen: String?
    /// Session perdue pendant qu'on écrivait : les brouillons attendent ce membre-là, et lui seul.
    private var lapsed: String?
    private var held: (who: String, drafts: Drafts)?
    private unowned let router: AppRouter
    init(router: AppRouter) { self.router = router }

    func open() { if !busy { problem = nil }; back() }
    func know(_ f: VisitFacts) { facts[f.id] = f; seen = f.id }
    func asked(_ what: Writing) { fresh = what }
    func takeFresh(_ what: Writing) -> Bool { defer { fresh = nil }; return fresh == what }
    func warn(_ text: String?) { problem = text; if let text { UIAccessibility.post(notification: .announcement, argument: text) } }

    // MARK: Le membre

    func lapse() { if router.signedIn == true { lapsed = router.who ?? "" } }
    func forget() {
        life += 1
        held = lapsed.flatMap { $0.isEmpty ? nil : ($0, drafts) } // sans savoir de qui c'était, on ne garde rien
        lapsed = nil
        drafts = Drafts(); facts = [:]; busy = false; progress = nil; problem = nil
        Task { await router.cutUpload() }
    }
    /// Le même membre est revenu : ses brouillons aussi.
    func back() {
        guard let h = held, router.signedIn == true, let who = router.who else { return }
        held = nil
        guard h.who == who else { return }
        // Ce qui a été écrit depuis l'emporte.
        drafts.visits.merge(h.drafts.visits) { new, _ in new }; drafts.reviews.merge(h.drafts.reviews) { new, _ in new }; drafts.replies.merge(h.drafts.replies) { new, _ in new }
        drafts.proposals.merge(h.drafts.proposals) { new, _ in new }; drafts.past.merge(h.drafts.past) { new, _ in new }; drafts.claims.merge(h.drafts.claims) { new, _ in new }
    }

    // MARK: Envoyer

    private func send(_ path: String, by who: String?, _ fields: [(String, String)] = [], json: String = "", photo: Data? = nil) async -> (verdict: Verdict, body: [String: Any]) {
        let mine = life
        progress = photo == nil ? nil : 0
        let answer = await router.submit(path, by: who, fields, json: json, photo: photo) { [weak self] n in if mine == self?.life { self?.progress = n } }
        guard mine == life else { return (.cancelled, [:]) }
        progress = nil
        return (Verdict(answer), answer?.body ?? [:])
    }
    func cancel() { Task { await router.cutUpload() } }
    /// Autour d'un geste : un seul à la fois, et rien de lui si le membre a changé.
    private func act(_ what: Writing?, _ work: (_ who: String?) async -> Verdict) async -> Bool {
        guard !busy else { return false }
        busy = true; problem = nil; some = false
        let mine = life, v = await work(router.who)
        guard mine == life else { return false }
        busy = false
        switch v {
        case .done: Haptic.success(); router.wrote(); return true
        case .guest:
            if let what { router.signIn(toWrite: what); router.say("Ta session a expiré. Ce que tu as écrit t’attend.") } else { router.learned(signedIn: false); router.passportSignIn() } // un écran, pas une feuille : il est toujours là au retour
        case .gone: warn("Ça n’existe plus sur le site.")
        case .refused(let said): warn(said)
        case .offline: warn(some ? "Pas de réseau. Le reste n’est pas parti, il t’attend ici." : "Pas de réseau. Rien n’est parti, rien n’est perdu.")
        case .cancelled: warn(some ? "Envoi annulé. Le reste n’est pas parti." : "Envoi annulé. Rien n’est parti.")
        case .lost: warn("Le service ne répond pas. Ce qui manque est resté ici\u{00A0}: tu peux réessayer.")
        }
        return false
    }
    private func pay(_ body: [String: Any]) { if let n = body["balance"] as? Int { router.woffees = n } }
    private func read(_ path: String) async -> [String: Any]? { (await router.relay(path, tries: 12)).flatMap { $0.status == 200 ? $0.body : nil } }

    // MARK: Un passage

    enum Found: Equatable { case here(VisitFacts), absent, unknown }
    /// Le passage tel que le journal le dit. Absent seulement si tout le journal a été lu.
    func find(_ id: String) async -> Found {
        let filter = JournalFilter(cafe: facts[id]?.spot.id)
        var after: String?
        for _ in 0..<60 {
            guard let body = await read(filter.api(after: after)), let log = Log(body) else { return .unknown }
            if let v = log.visits.first(where: { $0.id == id }) { return .here(VisitFacts(v)) }
            guard let next = log.next, next != after else { return .absent }
            after = next
        }
        return .unknown
    }
    func load(_ id: String) async -> Found {
        if seen == id, let f = facts[id] { seen = nil; return .here(f) }
        let mine = life, found = await find(id)
        guard mine == life else { return .unknown }
        switch found {
        case .here(let f): facts[id] = f
        case .absent: facts[id] = nil
        case .unknown: if let f = facts[id] { return .here(f) } // faute de mieux, ce qu'on en savait
        }
        return found
    }

    func save(_ id: String) async -> Bool {
        await act(.visit(id)) { who in
            guard let first = facts[id], let draft = drafts.visits[id] else { return .done }
            var end = Verdict.done
            steps: for step in draft.steps(from: first) {
                let r: (verdict: Verdict, body: [String: Any])
                switch step {
                case .date(let day): r = await send("/api/visits/\(id)/date/", by: who, [("visitedOn", day)])
                case .drink(let key): r = await send("/api/visits/\(id)/drink/", by: who, [("drink", key)])
                case .note(let text, _): r = await send("/api/visits/\(id)/note/", by: who, text.isEmpty ? [] : [("note", text)], photo: draft.photo)
                }
                guard facts[id] != nil else { return .cancelled }
                switch r.verdict {
                case .done: kept(step, id)
                case .refused: if end == .done { end = r.verdict } // une date refusée n'empêche pas la note de partir
                case .gone: drafts.visits[id] = nil; facts[id] = nil; router.passport.moved(visit: id, to: nil); end = .gone; break steps
                case .lost:
                    guard case .here(let now) = await find(id) else { end = .lost; break steps }
                    drafts.visits[id]?.settle(before: first, now: now)
                    facts[id] = now
                    router.passport.moved(visit: id, to: now.day)
                    router.passport.dropImage(now.photo)
                    if drafts.visits[id]?.steps(from: now).isEmpty == false { end = .lost; break steps }
                default: end = r.verdict; break steps
                }
            }
            some = (drafts.visits[id].flatMap { d in facts[id].map { d.steps(from: $0).count } } ?? 0) < draft.steps(from: first).count
            if end == .done { drafts.visits[id] = nil } else { router.wrote() } // une partie a pu passer
            return end
        }
    }
    private func kept(_ step: VisitDraft.Step, _ id: String) {
        switch step {
        case .date(let day): facts[id]?.day = day; router.passport.moved(visit: id, to: day); drafts.visits[id]?.day = nil
        case .drink(let key): facts[id]?.drink = key; drafts.visits[id]?.drink = nil
        case .note(let text, let photo):
            if !text.isEmpty { facts[id]?.note = text }
            drafts.visits[id]?.note = nil
            if photo { let path = "/api/visits/\(id)/photo/"; facts[id]?.photo = path; drafts.visits[id]?.photo = nil; router.passport.dropImage(path) } // même adresse, autre image
        }
    }
    func erase(visit id: String) async -> Bool {
        await act(.visit(id)) { who in
            let r = await send("/api/visits/\(id)/delete/", by: who)
            var v = r.verdict == .gone ? .done : r.verdict // déjà parti : c'est ce qu'on voulait
            if v == .lost, await find(id) == .absent { v = .done }
            if v == .done { pay(r.body); drafts.visits[id] = nil; facts[id] = nil; router.passport.moved(visit: id, to: nil) }
            return v
        }
    }

    // MARK: Un avis

    func reviews(_ cafe: String) async -> SiteAnswer? { await router.relay("/api/reviews/?cafeId=\(cafe)", tries: 12) }
    private func mine(_ cafe: String) async -> ReviewPage? { await read("/api/reviews/?cafeId=\(cafe)").flatMap(ReviewPage.init) }

    /// Les woffees gagnés, inconnus si la réponse s'est perdue ; nil : pas publié.
    func publish(_ spot: Spot, was: ReviewPage.Mine?) async -> Int? {
        var won = 0
        let ok = await act(.review(spot)) { who in
            let draft = drafts.reviews[spot.id] ?? ReviewDraft()
            var r = await send("/api/reviews/", by: who, draft.fields(spot.id, was))
            if r.verdict == .lost, draft.landed(in: await mine(spot.id)?.mine, was: was) { r.verdict = .done } // un seul avis par café : relu, c'est le bon
            if r.verdict == .done { won = r.body["woffees"] as? Int ?? 0; drafts.reviews[spot.id] = nil }
            return r.verdict
        }
        return ok ? won : nil
    }
    func erase(review id: String, _ spot: Spot) async -> Bool {
        await act(.review(spot)) { who in
            let r = await send("/api/reviews/\(id)/delete/", by: who)
            var v = r.verdict == .gone ? .done : r.verdict
            if v == .lost, let page = await mine(spot.id), page.mine == nil { v = .done }
            if v == .done { pay(r.body); drafts.reviews[spot.id] = nil }
            return v
        }
    }
    /// Signaler ou bloquer : répétés, ces gestes ne changent rien de plus.
    /// Le signalement d'un membre masque l'avis, celui d'un invité est seulement transmis : on demande d'abord au site qui il reconnaît, et on ne dit
    /// « masqué » qu'après avoir relu. Vrai : masqué. Faux : transmis. nil : pas parti.
    func report(_ id: String, _ spot: Spot, reason: String, _ from: Writing) async -> Bool? {
        var hidden = false
        let ok = await act(from) { who in
            let now = await router.whoIs(tries: 2)
            if now == .unknown { return .lost }
            if now == .guest, router.signedIn == true { return .guest }
            let mine = life
            router.learned(signedIn: now != .guest, who: now.id)
            guard mine == life else { return .cancelled } // un autre compte est ouvert : rien ne part en son nom
            let v = await send("/api/reviews/\(id)/report/", by: who, reason.trimmed.isEmpty ? [] : [("reason", reason.trimmed)]).verdict
            if v == .done, now != .guest, let list = await read("/api/reviews/?cafeId=\(spot.id)")?["reviews"] as? [[String: Any]] {
                hidden = list.count < 50 && !list.contains { $0["id"] as? String == id } // au-delà de 50, le site n'envoie pas les plus anciens : absent ne prouve rien
            }
            return v
        }
        return ok ? hidden : nil
    }
    func block(author id: String, _ from: Writing) async -> Bool { await act(from) { who in await send("/api/reviews/\(id)/block/", by: who).verdict } }

    /// Le membre gère-t-il ce café, et cet avis attend-il sa réponse ? Sans route ou sans droit : non.
    func answerable(_ review: String, _ cafe: String) async -> Bool {
        guard router.signedIn == true, let b = await read("/api/owner/\(cafe)/"), let list = b["reviews"] as? [[String: Any]], let r = list.first(where: { $0["id"] as? String == review }) else { return false }
        return !(r["reply"] is String)
    }
    func reply(_ id: String, _ spot: Spot, _ from: Writing) async -> Bool {
        await act(from) { who in
            var r = await send("/api/reviews/\(id)/reply/", by: who, [("body", (drafts.replies[id] ?? "").trimmed)])
            if r.verdict == .lost, let b = await read("/api/owner/\(spot.id)/"), (b["reviews"] as? [[String: Any]])?.first(where: { $0["id"] as? String == id })?["reply"] is String { r.verdict = .done }
            if r.verdict == .done { drafts.replies[id] = nil }
            return r.verdict
        }
    }

    // MARK: Visites passées

    /// Les cafés déjà au passeport. nil : pas de réponse.
    func visited() async -> Set<String>? { await read("/api/me/journal/").flatMap(Log.init)?.choices.map { Set($0.cafes.map(\.id)) } }

    /// Ce qui est déjà au passeport n'est plus à envoyer.
    @discardableResult func settle(_ city: String, _ now: Set<String>) -> Int { drafts.past[city]?.settle(now: now) ?? 0 }
    /// `cafes` à 0 : tout était déjà au passeport.
    struct Added: Equatable { let cafes: Int, woffees: Int? }
    func fill(_ city: String) async -> Added? {
        var added: Added?
        let ok = await act(nil) { who in
            if drafts.past[city]?.unsure == true { // l'envoi d'avant n'a rien dit : le passeport, lui, sait
                guard let now = await visited() else { return .lost }
                let n = settle(city, now)
                drafts.past[city]?.unsure = false
                if n > 0 { added = Added(cafes: n, woffees: nil); return .done }
            }
            guard let draft = drafts.past[city], !draft.picks.isEmpty, let data = try? JSONSerialization.data(withJSONObject: ["cle": draft.key, "items": draft.items]) else { return .done }
            let r = await send("/api/visits/past/", by: who, json: String(decoding: data, as: UTF8.self))
            switch r.verdict {
            case .done:
                added = Added(cafes: r.body["added"] as? Int ?? draft.picks.count, woffees: r.body["woffees"] as? Int)
                drafts.past[city] = nil
            case .lost:
                drafts.past[city]?.unsure = true
                guard let now = await visited() else { return .lost }
                let n = settle(city, now)
                guard n > 0 else { return .lost } // il peut encore arriver : on relira avant de renvoyer
                drafts.past[city]?.unsure = false
                added = Added(cafes: n, woffees: nil)
                return .done
            default: break
            }
            return r.verdict
        }
        return ok ? added : nil
    }

    // MARK: Proposer

    enum Sent: Equatable { case yes, no, lookalikes([Lookalike]) }
    func propose(_ slot: String, cafe: String?, _ from: Writing) async -> Sent {
        guard let p = drafts.proposals[slot] else { return .no }
        var like: [Lookalike] = []
        let ok = await act(from) { who in
            let r = await send("/api/contributions/", by: who, p.fields(cafe: cafe), photo: p.photo)
            like = Lookalike.list(r.body)
            switch r.verdict {
            case .done: drafts.proposals[slot] = nil
            case .lost: drafts.proposals[slot]?.unsure = true
            // Rien n'est parti cette fois ; un envoi d'avant, lui, a pu arriver.
            case .offline, .cancelled, .guest: break
            default: if r.body["error"] != nil { drafts.proposals[slot]?.unsure = false } // un refus motivé : le site ne l'avait pas. « Trop de requêtes » n'en dit rien
            }
            return r.verdict
        }
        if !ok, !like.isEmpty { problem = nil; return .lookalikes(like) }
        return ok ? .yes : .no
    }
}
