import SwiftUI
import UIKit

/// Ce que le site dit au membre dans Moi, Amis, Contributions, Woffees, Réglages et À visiter : une seule source, partagée par ces écrans dans
/// tous les onglets. En mémoire seulement ; tout s'efface quand le membre change, et une réponse demandée pour le précédent n'est pas gardée.
@MainActor
final class MeModel: ObservableObject {
    @Published private(set) var me: Me?
    @Published private(set) var friends: Friends?
    @Published private(set) var contributions: Contributions?
    @Published private(set) var releve: Releve?
    @Published private(set) var reglages: Reglages?
    @Published private(set) var favoris: Favoris?
    /// Les écrans dont la dernière lecture n'a rien donné : ils le disent, et gardent ce qu'ils montraient.
    @Published private(set) var failed: Set<MeScreen> = []
    /// Retirés d'« À visiter » à l'instant : leur ligne reste, avec « Annuler », jusqu'à la prochaine lecture.
    @Published private(set) var removed: Set<String> = []
    /// Un geste est parti pour cette ligne : le toucher suivant attend sa réponse.
    @Published private(set) var busy: Set<String> = []
    /// Ce que le site a refusé, par réglage : la phrase reste sous sa ligne jusqu'au geste suivant.
    @Published private(set) var refused: [String: String] = [:]
    var reminders: Reminders { router.reminders }

    private var life = 0
    /// Change à chaque geste : une lecture partie avant lui ne compte plus.
    private var rounds: [MeScreen: Int] = [:]
    private var readings: [MeScreen: Lecture] = [:]
    /// Les écrans de membre, de gérant et de Gestion ouverts (Desk) : ils s'effacent en même temps que Moi.
    let desks = NSHashTable<AnyObject>.weakObjects()
    private unowned let router: AppRouter
    init(router: AppRouter) { self.router = router }

    /// Le membre a changé.
    func forget() {
        doubt()
        me = nil; friends = nil; contributions = nil; releve = nil; reglages = nil; favoris = nil
        failed = []; removed = []; busy = []; refused = [:]
        desks.allObjects.forEach { ($0 as? Forgets)?.forget() }
    }
    /// Une page du site s'ouvre : on y change un réglage, on y retire un ami. Une réponse déjà en route date d'avant.
    func doubt() { life += 1; readings.values.forEach { $0.drop() }; desks.allObjects.forEach { ($0 as? Forgets)?.doubt() } }

    // MARK: Lire

    /// L'écran est affiché : ses lectures, réessayées tant que le site ne répond pas (Relire).
    func follow(_ parts: [MeScreen]) async {
        var left = parts
        await Relire.follow(clock: { ProcessInfo.processInfo.systemUptime }, sleep: { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }, read: { _ in
            var rest: [MeScreen] = []
            for part in left where router.signedIn != false { if await !refresh(part) { rest.append(part) } }
            left = rest
            return rest.isEmpty
        }, warn: { failed.formUnion(left) })
    }
    func retry(_ parts: [MeScreen]) { failed.subtract(parts); router.reread() }

    /// Vrai : le site a répondu, fût-ce par une panne.
    @discardableResult private func refresh(_ part: MeScreen) async -> Bool {
        let reading = readings[part] ?? Lecture()
        readings[part] = reading
        return await reading.run(turn: router.rereads + rounds[part, default: 0]) { [self] in
            let mine = (life, rounds[part, default: 0])
            guard await router.siteBack() else { return false }
            let answer = await router.read("/api/me/" + (part == .me ? "" : part.api + "/"))
            guard mine == (life, rounds[part, default: 0]) else { return false }
            return keep(part, answer)
        }
    }

    private func keep(_ part: MeScreen, _ answer: (status: Int, body: [String: Any])?) -> Bool {
        switch part {
        case .me: return keep(part, answer, \.me)
        case .friends: return keep(part, answer, \.friends)
        case .contributions: return keep(part, answer, \.contributions)
        case .woffees: return keep(part, answer, \.releve)
        case .settings: return keep(part, answer, \.reglages)
        case .toVisit: return keep(part, answer, \.favoris)
        case .help, .identity, .crowns, .blocked, .reminders, .erase: return true
        }
    }
    private func keep<Value: Decodable & Equatable>(_ part: MeScreen, _ answer: (status: Int, body: [String: Any])?, _ place: ReferenceWritableKeyPath<MeModel, Value?>) -> Bool {
        switch MeAnswer<Value>(answer) {
        case .silent: return false
        case .failed: failed.insert(part)
        case .guest: failed.remove(part); router.learned(signedIn: false)
        case .data(let read):
            failed.remove(part)
            router.learned(signedIn: true)
            if part == .toVisit { removed = [] }
            if self[keyPath: place] != read { self[keyPath: place] = read }
            if let n = (read as? Me)?.woffees ?? (read as? Releve)?.woffees, n != router.woffees { router.woffees = n } // un seul solde dans l'app
        }
        return true
    }

    // MARK: Agir

    /// Une demande, une réponse, un retrait : la liste est relue ensuite, elle seule dit ce qui est vrai.
    func friend(_ act: FriendAct, id: String = "", name: String) async -> (ok: Bool, text: String)? {
        let key = act == .request ? "request" : id
        guard busy.insert(key).inserted else { return nil }
        defer { busy.remove(key) }
        Haptic.action()
        let mine = life, r = await router.write(.friends, by: router.who, ["action": act.rawValue, act == .request ? "handle" : "id": act == .request ? name : id])
        guard mine == life else { return nil }
        if r?.status == 401 { router.learned(signedIn: false) }
        rounds[.friends, default: 0] += 1
        await refresh(.friends)
        return FriendAct.said(r.map { ($0.status, $0.body) }, name: name)
    }

    func withdraw(_ item: Contributions.Item) async {
        guard busy.insert(item.id).inserted else { return }
        defer { busy.remove(item.id) }
        Haptic.action()
        let mine = life, r = await router.write(.withdraw, by: router.who, ["id": item.id])
        guard mine == life else { return }
        rounds[.contributions, default: 0] += 1
        await refresh(.contributions)
        if r?.status == 401 { return router.learned(signedIn: false) }
        router.say(r?.status == 200 && r?.at.contains("retrait=ok") == true ? "Proposition retirée." : r == nil ? "Le service ne répond pas. Regarde ta liste avant de recommencer." : "Impossible pour le moment. Réessaie.")
    }

    /// Un réglage : seuls ses champs partent, et le site rend tous les réglages relus. Sans réponse claire, on relit : `done` dit si le changement y est.
    /// Un envoi à la fois : une réponse plus ancienne ne remet pas un réglage changé depuis. Vrai : c'est enregistré.
    @discardableResult func change(_ key: String, _ fields: [String: String], done: (Reglages) -> Bool) async -> Bool {
        guard busy.insert(key).inserted else { return false }
        defer { busy.remove(key) }
        refused[key] = nil
        let who = router.who
        while sending { try? await Task.sleep(nanoseconds: 100_000_000) }
        sending = true
        defer { sending = false }
        let mine = life
        guard await router.siteBack() else { return refuse(key, "Pas de réseau. Rien n’a changé.") }
        let r = await router.write(.settings, by: who, fields)
        guard mine == life else { return false }
        rounds[.settings, default: 0] += 1
        let reply = SettingReply(status: r?.status, body: r?.body ?? [:])
        if reply == .signIn { router.learned(signedIn: false); return false }
        if reply == .saved, let r, keep(.settings, (r.status, r.body)), let now = reglages, done(now) { return true }
        let read = await refresh(.settings)
        guard mine == life else { return false }
        if case .refused(let why) = reply { return refuse(key, why) }
        if read, !failed.contains(.settings), let now = reglages { return done(now) ? true : refuse(key, "Le changement n’est pas enregistré. Réessaie.") }
        return refuse(key, "Le service ne répond pas. On ne sait pas encore si c’est enregistré.")
    }
    private var sending = false
    /// Le champ change : son refus ne vaut plus.
    func rewrote(_ key: String) { refused[key] = nil }
    private func refuse(_ key: String, _ why: String) -> Bool { refused[key] = why; UIAccessibility.post(notification: .announcement, argument: why); return false }

    /// Retirer (`wanted` faux) ou annuler ce retrait. La ligne change tout de suite ; un refus la rend, une réponse perdue fait relire la liste.
    func keep(_ item: Favoris.Item, wanted: Bool) async {
        guard busy.insert(item.id).inserted else { return }
        defer { busy.remove(item.id) }
        Haptic.action()
        let mine = life, who = router.who
        rounds[.toVisit, default: 0] += 1
        mark(item, removed: !wanted)
        for tries in 1...2 {
            let r = await router.toggle(.favorite, by: who, cafeId: item.id)
            guard mine == life else { return }
            switch Bascule.next(wanted: wanted, status: r?.status, favorite: r?.body["favorite"] as? Bool, tries: tries) {
            case .again: continue
            case .done: router.kept(item.route, wanted); UIAccessibility.post(notification: .announcement, argument: wanted ? "\(item.name), remis dans « À visiter »" : "\(item.name), retiré de « À visiter »")
            case .signIn: router.learned(signedIn: false)
            case .failed: mark(item, removed: wanted); router.say("Impossible pour le moment. Réessaie.")
            case .unknown: router.kept(item.route, nil); router.say("Le service ne répond pas. On relit ta liste."); router.reread()
            }
            break
        }
        rounds[.toVisit, default: 0] += 1
    }
    private func mark(_ item: Favoris.Item, removed out: Bool) { if out { removed.insert(item.id) } else { removed.remove(item.id) } }
}

private extension MeScreen {
    /// La route de lecture (docs/api-mobile.md) ; Moi est la racine.
    var api: String { switch self { case .friends: "friends"; case .contributions: "contributions"; case .woffees: "woffees"; case .settings: "settings"; case .toVisit: "favorites"; case .me, .help, .identity, .crowns, .blocked, .reminders, .erase: "" } }
}

extension AppRouter {
    func open(_ screen: MeScreen) { nav.push(.me(screen)) }
    /// Une page du site, par son adresse : « /fr/profil/parametres/#public ».
    func visit(_ path: String) { visit(SitePath.url(path)) }
    /// La connexion, par-dessus l'écran affiché : il ne bouge pas, et se remplit une fois le membre reconnu.
    func signIn() { openLogin(.sheet(next: nil), follow: false) }
    func signIn(from screen: MeScreen) { signIn() }
    /// Un café sur la Carte : son onglet, à sa racine, le café choisi. Un filtre qui le cacherait est levé.
    func showOnMap(_ cafe: Cafe) {
        accueil.follow(cafe.citySlug)
        if filter.apply(to: [cafe], now: Clock.now()).isEmpty { filter = ExploreFilter() }
        nav[.map] = []
        if nav.tab != .map { choose(.map) }
        map.reveal(cafe)
    }
}
