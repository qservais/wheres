import SwiftUI
import UIKit

/// Cœur, signet et reprise d'une intention pour un café : une seule source, partagée par toutes les fiches ouvertes de ce café, dans tous les
/// onglets. Le site décide ; un état inconnu (nil) se relit avant tout envoi, il n'est jamais présumé.
@MainActor
final class CafeMember: ObservableObject {
    @Published var liked: Bool?
    @Published var likes: Int?
    @Published var favorite: Bool?
    /// Ce que le site ne montre qu'à ce membre, pour ce café. En mémoire seulement : rien ne s'écrit sur l'appareil.
    @Published private(set) var bon: Bon?
    @Published private var said = Reponses()
    var readable: Set<String>? { said.readable }
    var reviewsFailed: Bool { said.reviewsFailed }
    var journalFailed: Bool { said.journalFailed }
    /// Le membre a déjà donné son avis ici.
    @Published private(set) var reviewed = false
    @Published private(set) var journal: Journal?
    /// « lea et 2 amis ont un tampon ici. » : la phrase du site, toute faite, lue avec la première tranche du journal. nil : personne, ou pas encore su.
    @Published private(set) var friendsHere: String?
    @Published private(set) var shots: [String: UIImage] = [:]
    /// Change quand le membre change : une réponse demandée pour le précédent n'est pas gardée.
    private var life = 0
    private var more = false
    /// Une requête est partie : le toucher suivant attend sa réponse (pas de double envoi).
    private var sending: Set<AppRouter.SiteAPI> = []
    private var likeEpoch = MemberState.Epoch(), favEpoch = MemberState.Epoch()
    private let route: CafeRoute
    private unowned let router: AppRouter

    init(route: CafeRoute, router: AppRouter) { self.route = route; self.router = router }

    /// Une page du site s'ouvre : on y bloque un auteur, on y corrige un passage. Les avis se cachent jusqu'à la relecture, et une réponse déjà en
    /// route, d'avant ce geste, ne compte plus.
    func doubt() {
        life += 1; reading.drop(); more = false
        said = Reponses()
    }
    /// Le membre a changé : ce qu'on savait était à lui, une réponse encore en route aussi.
    func forget() {
        doubt()
        likeEpoch.toggled(); favEpoch.toggled(); liked = nil; favorite = nil
        bon = nil; reviewed = false; journal = nil; friendsHere = nil; shots = [:]; shotsFailed = []
    }

    private static let failed = "Impossible pour le moment. Réessaie."
    private var onScreen: Bool { router.shows(route) }

    /// La fiche est à l'écran : on apprend ce qu'il faut savoir, en réessayant tant que le site ne répond pas (Relire). Après quelques échecs elle le
    /// dit, et « Réessayer » reste.
    func follow() async {
        await Relire.follow(clock: { ProcessInfo.processInfo.systemUptime }, sleep: { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) },
                            read: { await refresh(again: $0) }, warn: unreachable)
    }
    func retry() async {
        said.retrying()
        let mine = life
        if await !refresh(), mine == life { unreachable() }
    }

    /// Tout ce que le site sait du membre ici. Une relecture à la fois : apprendre que quelqu'un est connecté réveille la fiche pendant la lecture même
    /// qui l'a appris ; elle partage celle-ci. Une relecture demandée (AppRouter.reread) en veut une neuve (Lecture). `again` : seulement ce qui manque encore.
    @discardableResult func refresh(again: Bool = false) async -> Bool {
        await reading.run(turn: router.rereads) { [self] in
            let mine = life
            let likes = await read()
            guard mine == life else { return false } // une page du site s'est ouverte entre-temps : cette lecture ne compte plus
            if !again || !said.answered { await readMine() }
            return Relire.done(likes: likes, signedIn: router.signedIn, answered: said.answered)
        }
    }
    private let reading = Lecture()

    /// Cœurs, le mien, signet et connexion, lus sur le site en un aller-retour. Une lecture partie avant une bascule n'écrase pas son
    /// résultat (MemberState.Epoch). Vrai : les cœurs sont connus.
    @discardableResult private func read() async -> Bool {
        guard let id = router.cafe(route)?.id else { return false }
        let (likeAt, favAt) = (likeEpoch.count, favEpoch.count)
        guard let state = await router.memberState(cafeId: id) else { return false }
        if let n = state.likes, likeEpoch.accepts(readStartedAt: likeAt) { likes = n; liked = state.liked }
        if state.signedIn != nil, favEpoch.accepts(readStartedAt: favAt) { favorite = state.favorite }
        return state.likes != nil
    }

    /// Toujours rien : la fiche le dit au lieu d'attendre sans fin.
    private func unreachable() { said.unreachable(signedIn: router.signedIn, journal: journal != nil) }

    /// Bon, avis lisibles et journal, en même temps. Une panne garde ce qu'on montrait, sauf les avis : dans le doute, aucun.
    private func readMine() async {
        guard router.signedIn == true, let id = router.cafe(route)?.id else { return }
        let mine = life, trace = router.passport.trace(id, now: Clock.now()) // d'avant la lecture : un tampon posé pendant qu'elle court n'y est pas
        async let bons = router.read("/api/me/bons/?cafeId=\(id)")
        async let reviews = router.read("/api/reviews/?cafeId=\(id)")
        async let first = router.read(Self.journalPath(id, after: nil))
        let (b, r, j) = await (bons, reviews, first)
        guard mine == life else { return }
        if b?.status == 200, let body = b?.body { bon = Bon(body, cafeId: id, today: Heure.key(Clock.now())) }
        said.heard(reviews: r, others: b != nil && j != nil)
        if let body = r?.body, readable != nil { reviewed = !(body["mine"] is NSNull) && body["mine"] != nil }
        guard await keep(first: j, id, mine), let journal else { return }
        router.passport.settle(id, before: trace, by: journal, now: Clock.now())
        // Tamponné ailleurs : le journal n'a pas l'heure, et sans elle « Tamponner à nouveau » ne reviendrait jamais.
        guard let zone = router.cafe(route)?.calendar, router.passport.trace(id, now: Clock.now()) == nil, Stamp.Trace(journal, now: Clock.now(), in: zone)?.confirmed == true else { return }
        let day = await router.visitDay(cafeId: id)
        if mine == life { router.passport.keep(Stamp.Trace(day, now: Clock.now(), in: zone), id) }
    }

    private static func journalPath(_ id: String, after: String?) -> String {
        var c = URLComponents(); c.queryItems = [URLQueryItem(name: "cafeId", value: id)] + (after.map { [URLQueryItem(name: "apres", value: $0)] } ?? [])
        return "/api/me/journal/?" + (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
    }
    /// Le journal repart de sa première tranche, puis reprend autant de passages qu'on en montrait : la position tient, et une correction se voit.
    /// Vrai : il vient d'être relu.
    private func keep(first answer: (status: Int, body: [String: Any])?, _ id: String, _ mine: Int) async -> Bool {
        shotsFailed = []; shotsRead = []; round += 1 // une photo a pu être remplacée, à la même adresse
        guard let answer else { return false } // pas de réponse du tout : on réessaie avant de le dire
        guard answer.status == 200 else { said.journalFailed = true; return false }
        let body = answer.body
        if body["signedIn"] as? Bool == false { router.learned(signedIn: false); return false } // seul un 200 le dit
        guard var fresh = Journal(body) else { said.journalFailed = true; return false }
        while let after = fresh.missing(from: journal?.passages.count ?? 0) {
            let had = fresh.passages.count, more = await router.read(Self.journalPath(id, after: after))
            guard mine == life else { return false }
            guard more?.status == 200, let page = Journal(more?.body ?? [:]) else { break } // « Voir la suite » reste
            fresh.append(page, after: after)
            if fresh.passages.count == had { break }
        }
        said.journalFailed = false
        journal = fresh
        friendsHere = Self.friendsLine(body)
        return true
    }
    /// Une ligne, jamais composée ici : le site sait qui est ami et qui cache ses passages. Absente (site d'avant, suite du journal) ou vide : rien.
    private static func friendsLine(_ body: [String: Any]) -> String? {
        guard let line = (body["friendsHere"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty, !line.contains("\n") else { return nil }
        return line
    }
    func moved(visit id: String, to day: String?) { journal?.moved(visit: id, to: day) }

    /// La suite du journal. Repère devenu illisible pour le site (400) : on repart du début, jamais une tranche à la place d'une autre.
    func readMore() async {
        guard !more, let after = journal?.next, let id = router.cafe(route)?.id else { return }
        more = true
        let mine = life
        defer { if mine == life { more = false } }
        let answer = await router.read(Self.journalPath(id, after: after))
        guard mine == life else { return }
        if answer?.status == 200, let page = Journal(answer?.body ?? [:]) { journal?.append(page, after: after); return }
        if answer?.status == 400 {
            let first = await router.read(Self.journalPath(id, after: nil))
            guard mine == life else { return }
            if first?.status == 200, let body = first?.body, let page = Journal(body) { journal = page; friendsHere = Self.friendsLine(body); return }
        }
        router.say(Self.failed)
    }

    /// Une photo du journal : elle demande la session, et ne reste qu'en mémoire. Relue après chaque lecture du journal ; d'ici là, l'ancienne tient.
    func readShot(_ passage: Passage) async {
        guard let path = passage.photo, shotsRead.insert(passage.id).inserted else { return }
        shotsFailed.remove(passage.id)
        let mine = life, at = round, image = await router.readPhoto(path)
        guard mine == life, at == round else { return }
        if Task.isCancelled { shotsRead.remove(passage.id); return } // sortie de l'écran : elle se redemandera
        if let image { shots[passage.id] = image } else { shotsRead.remove(passage.id); if shots[passage.id] == nil { shotsFailed.insert(passage.id) } }
    }
    /// Change à chaque lecture du journal.
    @Published private(set) var round = 0
    @Published private(set) var shotsFailed: Set<String> = []
    private var shotsRead: Set<String> = []

    /// Interrupteur du site (POST /api/likes/), ouvert à tous. État inconnu : on le relit d'abord, pour ne pas retirer un cœur qu'on voulait
    /// donner. L'affichage change tout de suite ; la réponse le confirme, un refus l'annule, une réponse perdue le rend inconnu
    /// (MemberState.afterToggle) ; un échec se dit.
    func like(_ cafe: Cafe) {
        guard sending.insert(.like).inserted else { return }
        let who = router.who
        Task {
            defer { sending.remove(.like); Task { await read() } }
            if MemberState.heartTap(liked: liked) == .read {
                await read()
                if liked == nil { return router.say(Self.failed) }
            }
            likeEpoch.toggled()
            let was = (liked, likes), now = !(liked ?? false)
            Haptic.action()
            liked = now
            likes = likes.map { max(0, $0 + (now ? 1 : -1)) }
            let r = await router.toggle(.like, by: who, cafeId: cafe.id)
            likeEpoch.toggled() // une lecture partie pendant la bascule a pu lire l'état d'avant l'écriture
            liked = MemberState.afterToggle(status: r?.status, answer: r?.body["liked"] as? Bool, was: was.0)
            if r?.status == 200, liked != nil { likes = r?.body["count"] as? Int ?? likes } else { likes = was.1; router.say(Self.failed) }
        }
    }

    /// « À visiter » (POST /api/favorites/, réservé aux membres) : un invité va à la connexion, qui revient ici. Pour un membre, une seule
    /// bascule depuis un état connu ; inconnu, on le relit d'abord, et s'il le reste on ne touche à rien. `adding` : l'intention reprise après
    /// la connexion est d'ajouter ; déjà ajouté, rien ne part.
    func keep(_ cafe: Cafe, adding: Bool = false) {
        guard sending.insert(.favorite).inserted else { return }
        let who = router.who
        Task {
            defer { sending.remove(.favorite); Task { await read() } }
            if MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) == .read { await read() }
            switch MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) {
            case .read: return router.say(Self.failed)
            case .signIn: return onScreen ? router.signIn(for: cafe) : ()
            case .toggle: break
            }
            if adding, favorite == true { return }
            favEpoch.toggled()
            let was = favorite
            Haptic.action()
            favorite = !(favorite ?? false)
            let r = await router.toggle(.favorite, by: who, cafeId: cafe.id)
            favEpoch.toggled()
            favorite = MemberState.afterToggle(status: r?.status, answer: r?.body["favorite"] as? Bool, was: was)
            if r?.status == 200, let on = favorite {
                UIAccessibility.post(notification: .announcement, argument: on ? "Ajouté à «\u{00A0}À visiter\u{00A0}»" : "Retiré de «\u{00A0}À visiter\u{00A0}»")
            } else if r?.status == 401 {
                if onScreen { router.signIn(for: cafe) } // session perdue : la connexion, si cette fiche est toujours à l'écran
            } else {
                router.say(Self.failed)
            }
        }
    }

    /// Changé depuis À visiter : une lecture partie avant ne compte plus.
    func kept(_ on: Bool?) { favEpoch.toggled(); favorite = on }

    /// Connecté pour ajouter ce café à « À visiter » : on attend que le site le sache, puis on fait ce qui était demandé. L'intention est
    /// prise avant l'envoi : deux fiches du même café l'attendent, une seule l'obtient.
    func resume() async {
        guard let wanted = router.wish, case .favorite(let cafe) = wanted, cafe.route == route else { return }
        while !Task.isCancelled, !onScreen || router.signedIn != true { try? await Task.sleep(nanoseconds: 300_000_000) }
        for _ in 0..<20 where !Task.isCancelled && favorite == nil { await read(); try? await Task.sleep(nanoseconds: 400_000_000) }
        guard !Task.isCancelled, onScreen, router.wish.take(wanted) else { return }
        keep(cafe, adding: true)
    }
}
