import SwiftUI

/// Le Passeport du membre, en mémoire seulement. Une source pour la racine, la planche et la révélation.
@MainActor
final class PassportModel: ObservableObject {
    @Published private(set) var heard = Heard<Passport>()
    @Published private(set) var reveal = Reveal()
    /// Un autre membre, ou plus personne : une réponse partie avant ne compte plus.
    @Published private(set) var life = 0
    /// Quelque chose a changé sur le site : le journal et les bilans ouverts se relisent.
    @Published private(set) var round = 0
    /// Ce que le site a dit d'aujourd'hui, par café : la trace du jour sur sa fiche. Gardée jusqu'au soir, pour ce membre : l'app relancée sans réseau sait
    /// encore qu'il est passé. Ni note, ni boisson, ni position, ni nom du compte.
    @Published private var traces: [String: Stamp.Trace] = [:] { didSet { if traces != oldValue { save() } } }
    private struct Kept: Codable { let compte: String, traces: [String: Stamp.Trace] }
    static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("visites-du-jour.json")
    /// Le compte de ces traces, en empreinte. nil : pas encore dit, rien ne s'écrit.
    private var owner: String?
    private func save() {
        let today = traces.filter { $0.value.holds(Clock.now()) }
        if owner != nil, today.isEmpty, unread { return } // ce que le fichier garde n'a pas encore été lu
        guard let owner, !today.isEmpty else { try? FileManager.default.removeItem(at: Self.file); return }
        if let data = try? JSONEncoder().encode(Kept(compte: owner, traces: today)), (try? data.write(to: Self.file, options: [.atomic, .completeFileProtection])) != nil { unread = false }
    }
    private var unread = false
    /// Illisible (téléphone verrouillé) : elle reste, sans se montrer.
    private func recall() {
        guard let data = try? Data(contentsOf: Self.file) else { unread = FileManager.default.fileExists(atPath: Self.file.path); return }
        guard let kept = try? JSONDecoder().decode(Kept.self, from: data) else { return save() }
        owner = kept.compte; traces = kept.traces.filter { $0.value.holds(Clock.now()) }
        if traces.isEmpty { save() }
    }
    /// Le site dit qui est là (« » : un invité). Un autre que celui des traces : elles s'effacent.
    func heard(_ who: String?) {
        guard let who else { return }
        let mark = who.isEmpty ? nil : Account.mark(who)
        guard mark == nil || mark != owner else { return }
        let others = mark == nil || owner != nil
        owner = mark
        if others, !traces.isEmpty { traces = [:] }
        save()
    }
    func trace(_ cafe: String, now: Date) -> Stamp.Trace? { traces[cafe].flatMap { $0.holds(now) ? $0 : nil } }
    /// nil : la visite est d'un autre jour, elle ne dit rien d'aujourd'hui.
    func keep(_ trace: Stamp.Trace?, _ cafe: String) { if let trace { traces[cafe] = trace } }
    /// Ce passage est supprimé (nil), ou porte maintenant cette date : sa trace part s'il n'est plus de ce jour-là.
    func moved(visit id: String, to day: String?) {
        traces = traces.filter { $0.value.id != id || $0.value.day == day }
        router.moved(visit: id, to: day)
    }
    /// Un journal lu après la trace a le dernier mot : le passage a pu partir, ou se confirmer, depuis un autre appareil.
    func settle(_ cafe: String, before: Stamp.Trace?, by journal: Journal, now: Date) {
        guard let before, traces[cafe] == before, !before.stands(in: journal, now: now) else { return }
        traces[cafe] = nil
    }
    /// Un sticker est à l'écran (RevealLayer).
    @Published var revealing = false
    private var claim = Claim()
    private var reading: Task<Void, Never>?
    private var again: Task<Void, Never>?
    private var stale = true
    private let images: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; return c }()
    private unowned let router: AppRouter

    init(router: AppRouter) { self.router = router; recall() }

    /// Un écran du Passeport est devant : sa racine, ou l'un des siens posé sur un autre onglet (la planche depuis Moi).
    private var onScreen: Bool {
        if router.nav.page != nil { return false }
        if case .passport = router.nav.path.last { return true }
        return router.nav.tab == .passport
    }
    /// La collection, sans les stickers qui attendent d'être collés.
    var stickers: [Passport.Sticker] { reveal.shown(heard.value?.stickers ?? []) }

    /// Obtenu, même pas encore collé. Collection inconnue : oui, on ne promet pas un tampon que le site refuserait.
    func holds(_ id: String) -> Bool { heard.value.map { $0.stickers.contains { $0.id == id } } ?? true }

    /// L'écran a changé : le Passeport se lit à sa première ouverture, et quand ce qu'il montre date.
    func shown() {
        guard onScreen, stale else { return }
        claim.opened()
        read()
    }
    /// Une visite, une page du site refermée, l'app revenue devant : ce qu'on montre date peut-être.
    func outdated() { stale = true; round += 1; if router.nav.tab == .home { glance() }; shown() }
    func retry() { heard.retrying(); round += 1; claim.opened(); read() }
    func refresh() async { stale = true; round += 1; refreshing = true; defer { refreshing = false }; read(); await reading?.value }
    private var refreshing = false

    /// Déconnexion ou autre compte : plus rien de lui, ni à l'écran, ni en route.
    func forget() {
        life += 1; round += 1
        reading?.cancel(); again?.cancel(); reading = nil; again = nil
        heard = Heard(); reveal = Reveal(); revealing = false; claim = Claim(); stale = true; asking = false; wanted = false; turn += 1; lost = nil; pocket = nil; telling = false; owner = nil; traces = [:]; save()
        images.removeAllObjects()
        Task { shown() } // l'écran affiché se relit : invité, ou le nouveau membre
    }

    /// Avant sa première ouverture : la page est prête quand on y vient. Elle se relit alors, stickers compris, et cette lecture-ci s'arrête.
    func ahead() { guard heard.shown == .waiting, reading == nil else { return }; let mine = life; reading = Task { _ = await load(mine, ahead: true) } }

    /// L'Accueil montre le compte : une relecture seule, sans demander ni révéler de sticker. Elle n'arrête une lecture demandée que si celle-ci date déjà
    /// (`stale`) : le Passeport en refera alors une à son retour.
    func glance() {
        guard !onScreen, !asking, !refreshing, !wanted || stale else { return }
        let mine = life
        reading?.cancel(); reading = Task { _ = await load(mine, ahead: true) }
    }

    /// Un écran du Passeport ouvert hors de son onglet : lire, sans rien demander d'autre qu'à l'onglet.
    func load() { if stale { claim.opened(); read() } }
    private func read() {
        if asking { stale = true; return } // une demande de stickers est en route : elle finit, puis on relit
        stale = false
        reading?.cancel()
        wanted = true; turn += 1
        let mine = life, now = turn
        reading = Task {
            defer { if now == turn { wanted = false } } // remplacée entre-temps : c'est l'autre qui court
            guard await load(mine) else { return }
            asking = true
            await ask(mine)
            guard mine == life else { return }
            asking = false
            shown()
        }
    }
    private var asking = false
    /// Une lecture demandée par le Passeport est en route ; `turn` dit laquelle.
    private var wanted = false, turn = 0
    /// La collection d'avant une demande dont on n'a pas su le résultat : ce qui s'y ajoute vient d'elle. Gardée jusqu'à ce que le Passeport le dise.
    private var lost: Set<String>?
    /// Ce que les widgets et iMessage ont reçu pour la dernière fois.
    private var pocket: [String]?
    /// Vrai : le Passeport est là, à jour. `ahead` : personne ne regarde encore, un échec se tait et l'onglet attendra sa propre lecture.
    private func load(_ mine: Int, ahead: Bool = false) async -> Bool {
        let answer = await router.relay("/api/me/passport/")
        guard mine == life, !Task.isCancelled else { return false }
        if answer?.status == 200 { router.learned(signedIn: answer?.body["signedIn"] as? Bool) } // un départ appris ici efface tout d'abord (`forget`)
        var next = heard
        next.hear(answer, Passport.init)
        if ahead, next.shown == .failed { return false }
        heard = next
        guard mine == life, !heard.late, let p = heard.value else { stale = heard.shown != .guest; return false }
        if let n = p.woffees, n != router.woffees { router.woffees = n }
        if router.initial == nil { Task { await router.readMe() } }
        reveal.settle(with: p.stickers)
        if let before = lost {
            let new = p.stickers.filter { !before.contains($0.id) }
            reveal.add(new)
            if !new.isEmpty || !p.pending { lost = nil }
        }
        revealed() // un « vu » que le site n'a pas reçu repart ici
        let now = p.stickers.map(\.id) + p.goals.map { "\($0.id) \($0.current)" }
        if now != pocket { Task { if await router.pocketStickers(), mine == life { pocket = now } } }
        return true
    }

    /// Un sticker est mérité mais pas attribué : l'app le demande (Claim). La lecture, elle, n'attribue rien.
    private func ask(_ mine: Int) async {
        while mine == life, !Task.isCancelled, claim.start(pending: heard.value?.pending == true, now: Date()) {
            let known = Set(heard.value?.stickers.map(\.id) ?? [])
            let answer = await router.relay("/api/me/stickers/", post: true, by: router.who)
            guard mine == life else { return }
            switch claim.hear(answer, now: Date()) {
            case .reveal(let won):
                if won.isEmpty { lost = lost ?? known } // une demande perdue les a peut-être déjà donnés
                reveal.add(won)
                guard await load(mine) else { return }
            case .compare:
                lost = lost ?? known
                guard await load(mine) else { return }
            case .wait(let seconds): return later(seconds, mine)
            case .nothing: _ = await load(mine); return
            }
        }
    }
    private func later(_ seconds: Double, _ mine: Int) {
        again?.cancel()
        again = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard mine == life, !Task.isCancelled else { return }
            stale = true
            shown()
        }
    }

    // MARK: Révélation

    /// `given` : la réponse les nomme et les dessine déjà (Passport.gains).
    func won(_ ids: [String], given: [Passport.Sticker]? = nil) { reveal.expect(ids); reveal.add(given ?? []) }
    /// Ceux qu'un tampon vient de donner, avec leur nom et leur image. Si sa réponse n'avait que leurs identifiants, le Passeport relu fait le reste.
    /// Vide : il n'a pas répondu ; ils attendent dans la collection.
    func bring(_ ids: [String]) async -> [Passport.Sticker] {
        let known = { ids.compactMap { id in self.reveal.queue.first { $0.id == id } } }
        guard known().count < ids.count else { return known() }
        let mine = life
        await refresh()
        return mine == life ? known() : []
    }
    /// Collé sur la feuille du tampon.
    func stuck(_ id: String) { reveal.take(id); revealed() }
    func shownOnSite(_ ids: [String]) { reveal.skip(ids) }
    func take() -> Passport.Sticker? { reveal.take() }
    /// Tout est collé : le site l'apprend. Un échec se retentera ; en attendant, rien ne se rejoue.
    func revealed() {
        guard reveal.owed, reveal.queue.isEmpty, !telling else { return }
        let mine = life, who = router.who
        telling = true
        Task { defer { telling = false }; if let s = await router.relay("/api/scc/reveal/", post: true, by: who)?.status, 200..<300 ~= s, mine == life { reveal.told() } }
    }

    private var telling = false

    // MARK: Images du membre

    /// Remplacée sur le site : même adresse, autre image.
    func dropImage(_ path: String?) { if let path { images.removeObject(forKey: path as NSString) } }

    func image(_ path: String) async -> UIImage? {
        if let hit = images.object(forKey: path as NSString) { return hit }
        let mine = life, image = await router.readPhoto(path)
        guard mine == life, let image else { return nil }
        images.setObject(image, forKey: path as NSString)
        return image
    }
}

/// Le journal affiché par un écran : ses filtres, ses tranches. La dernière demande gagne.
@MainActor
final class JournalModel: ObservableObject {
    @Published var filter: JournalFilter
    @Published private(set) var heard = Heard<Log>()
    /// De quoi filtrer, et « Mes cafés » : seule une première tranche sans café précis les donne.
    @Published private(set) var choices: Log.Choices?
    @Published private(set) var busy = false
    private var turn = 0
    private var asked: (path: String, round: Int, life: Int)?

    init(filter: JournalFilter) { self.filter = filter }

    func sync(_ router: AppRouter, round: Int, life: Int) {
        let path = filter.api()
        if let asked, asked.life != life { heard = Heard(); choices = nil }
        else if let asked, asked.path != path { heard = Heard() } // jamais les passages d'un autre filtre sous celui-ci
        else if let asked, asked.round == round, heard.shown != .waiting { return }
        asked = (path, round, life)
        turn += 1
        let mine = turn, wanted = heard.value?.visits.count ?? 0
        busy = false
        Task {
            var answer = await router.relay(path), log = answer.flatMap { $0.status == 200 ? Log($0.body) : nil }
            // Relu jusqu'où l'on était : la position tient.
            while mine == turn, let next = log?.next, (log?.visits.count ?? 0) < wanted {
                let more = await router.relay(filter.api(after: next))
                if more?.status == 200, let slice = more.flatMap({ Log($0.body) }) { log?.append(slice, after: next) } else { answer = more?.status == 400 ? answer : more; break }
            }
            guard mine == turn else { return }
            if answer?.status == 200 { router.learned(signedIn: answer?.body["signedIn"] as? Bool) }
            guard mine == turn else { return }
            heard.hear(answer) { _ in log }
            if let c = log?.choices { choices = c }
        }
    }

    func more(_ router: AppRouter) {
        guard !busy, let next = heard.value?.next else { return }
        busy = true
        let mine = turn
        Task {
            let answer = await router.relay(filter.api(after: next))
            guard mine == turn else { return }
            busy = false
            if answer?.status == 200, let slice = answer.flatMap({ Log($0.body) }) { heard.grow { $0.append(slice, after: next) } }
            else if answer?.status == 400 { heard = Heard(); if let a = asked { sync(router, round: a.round, life: a.life) } } // repère périmé : la liste repart du début
            else { router.say("La suite n’a pas pu être chargée. Réessaie.") }
        }
    }
}

/// Un bilan (mois, année) : une lecture, la dernière demandée gagne.
@MainActor
final class RecapModel<Value: Equatable>: ObservableObject {
    @Published private(set) var heard = Heard<Value>()
    private var asked: (path: String, round: Int, life: Int)?
    func sync(_ router: AppRouter, _ path: String, round: Int, life: Int, _ parse: @escaping ([String: Any]) -> Value?) {
        if let asked, asked.path == path, asked.round == round, asked.life == life, heard.shown != .waiting { return }
        if asked?.path != path || asked?.life != life { heard = Heard() }
        asked = (path, round, life)
        Task {
            let answer = await router.relay(path)
            guard let a = asked, a == (path, round, life) else { return }
            if answer?.status == 200 { router.learned(signedIn: answer?.body["signedIn"] as? Bool) }
            guard let a = asked, a == (path, round, life) else { return }
            heard.hear(answer, parse)
        }
    }
}

// MARK: « Pas encore visités »

extension ExploreStore {
    /// Une visite que le site vient de confirmer (tampon, visite notée, visites passées) : ces cafés ne sont plus « pas encore visités », sans attendre la relecture.
    func visited(_ ids: Set<String>) { var v = visits; v.grow { $0.formUnion(ids) }; learn(v) }
}

extension AppRouter {
    /// Le journal se lit quand on demande « Pas encore visités », puis à chaque changement du passeport (VisitsKeeper). Invité et panne se disent (VisitsNeeded).
    /// L'Accueil le lit aussi d'avance, en silence, pour ranger « À découvrir » (JournalAhead, HomeView.swift).
    func readVisits() async {
        guard filter.tags.contains(Envies.unvisited) else { return }
        let life = passport.life, round = passport.round
        var visits = store.visits
        visits.asking(signedIn: signedIn); store.learn(visits)
        let answer = await relay("/api/me/journal/")
        // Une visite faite entre-temps a changé `round` : cette réponse date d'avant elle, et une autre lecture est en route.
        guard life == passport.life, round == passport.round, !Task.isCancelled else { return }
        if answer?.status == 200 { learned(signedIn: answer?.body["signedIn"] as? Bool) } // un départ appris ici efface tout d'abord
        guard life == passport.life else { return }
        visits = store.visits
        visits.hearVisits(answer, signedIn: signedIn)
        store.learn(visits)
    }
}
