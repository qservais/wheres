import SwiftUI

/// La Boutique, les bons et le bon présenté : une seule source. En mémoire seulement ; tout s'efface quand le membre change.
@MainActor
final class ShopModel: ObservableObject {
    @Published private(set) var shop: Shop?
    /// La dernière lecture n'a rien donné : l'écran le dit, et garde ce qu'il montrait.
    @Published private(set) var failed = false
    /// L'échange ou la déclaration en route. Un seul à la fois.
    @Published private(set) var busy: String?

    /// Le bon présenté, avec son code : demandé à l'ouverture de son écran, oublié dès qu'il n'est plus affiché.
    @Published private(set) var bon: BonOuvert?
    @Published private(set) var bonState = BonState.waiting
    enum BonState { case waiting, read, missing, failed }
    private var bonId: String?

    /// L'écran du comptoir, et le bon choisi au toucher : une relecture, un bon servi ou minuit n'y mettent jamais un autre. Porté par la coquille (CounterCover).
    /// `forgets` : ouvert d'un ticket, le code part avec lui ; depuis le détail, c'est le détail qui le garde.
    @Published var counter: Counter?
    struct Counter: Identifiable, Equatable { let id: String; var forgets = true }

    private var intents = Intentions()
    /// Les échanges dont le débit reste incertain, par clé : l'offre, et le repère du membre qui l'a demandée (« » : inconnu). Survit à la fin de session, où la clé
    /// s'efface : une clé neuve débiterait une seconde fois.
    private var doubts: [String: (offer: String, who: String)] = [:]
    /// « Mes bons » dit pourquoi il s'ouvre à la place de l'échange.
    @Published var unsure = false
    /// Le membre du moment, puis les lectures : une réponse demandée avant ne compte plus.
    private var life = 0, round = 0
    private let reading = Lecture()
    private unowned let router: AppRouter
    init(router: AppRouter) { self.router = router }

    /// Le membre a changé : ni ses bons, ni un code, ni une intention ne restent.
    func forget() {
        life += 1
        doubt(); close(); counter = nil
        shop = nil; failed = false; busy = nil; unsure = false; intents = Intentions()
    }
    /// Une page du site s'ouvre : on peut y échanger, s'y connecter. Une réponse déjà en route date d'avant.
    func doubt() { round += 1; reading.drop() }

    // MARK: Lire

    func follow() async {
        await Self.insist(read: { await self.refresh() }, warn: { self.failed = true })
    }
    /// Avant sa première ouverture (AppRouter.prime).
    func ahead() async { if shop == nil { _ = await refresh() } }
    func retry() { router.reread() } // la panne reste dite jusqu'à la réponse
    private static func insist(read: @escaping () async -> Bool, warn: @escaping () -> Void) async {
        await Relire.follow(clock: { ProcessInfo.processInfo.systemUptime }, sleep: { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }, read: { _ in await read() }, warn: warn)
    }

    /// Vrai : le site a répondu, fût-ce par une panne.
    private func refresh() async -> Bool {
        await reading.run(turn: router.rereads + round) { [self] in
            let mine = (life, round)
            guard await router.siteBack() else { return false }
            let answer = await router.read("/api/me/shop/")
            return mine == (life, round) && keep(answer)
        }
    }
    private func keep(_ answer: (status: Int, body: [String: Any])?) -> Bool {
        switch MeAnswer<Shop>(answer, guests: true) {
        case .silent: return false
        case .failed, .guest: failed = true
        case .data(let read):
            router.learned(signedIn: read.signedIn)
            failed = false
            if shop != read { shop = read }
            if let n = read.woffees, router.woffees != n { router.woffees = n }
        }
        return true
    }
    /// Ce que le site dit après une écriture. nil : il n'a pas répondu.
    private func after() async -> Shop? {
        doubt()
        let mine = (life, round), answer = await router.read("/api/me/shop/")
        guard mine == (life, round), keep(answer), !failed, shop?.signedIn == true else { return nil }
        return shop
    }

    /// Connecté pour un échange : sa feuille se rouvre une fois la Boutique relue en membre. Elle se confirme de nouveau. Un premier envoi de ce
    /// membre a pu aboutir : ses bons d'abord.
    func reopen(_ id: String) async {
        if doubtful(id) {
            guard router.nav.tab == .shop, router.path.isEmpty, router.sheet == nil else { return }
            return checkBons(id)
        }
        await follow()
        if shop?.signedIn == true, shop?.item(id) != nil, router.nav.tab == .shop, router.path.isEmpty, router.sheet == nil { router.show(.exchange(id)) }
    }

    /// Un débit incertain, et c'est peut-être le sien.
    private func doubtful(_ id: String) -> Bool { doubts.values.contains { mine($0, id) } }
    private func mine(_ d: (offer: String, who: String), _ id: String) -> Bool { d.offer == id && (d.who.isEmpty || router.who == nil || d.who == router.who) }
    /// « Mes bons » d'abord. Une fois vus, l'échange redevient ordinaire.
    private func checkBons(_ id: String) { doubts = doubts.filter { !mine($0.value, id) }; unsure = true; router.nav.push(.shop(.bons)) }

    // MARK: Échanger

    /// Ce qu'un échange a donné : le bon, et le sticker du café s'il vient avec.
    struct Got { let bon: String?, sticker: (id: String, name: String, art: String?)? }

    /// nil : le membre a changé entre-temps, un échange est déjà en route, « Mes bons » s'ouvre à la place, ou la session a fini une fois la feuille fermée.
    func exchange(_ item: Shop.Item) async -> (outcome: Exchange.Outcome, got: Got)? {
        guard busy == nil else { return nil }
        // La clé du premier envoi est partie avec la session : une neuve pourrait débiter deux fois. Tant qu'elle est là, la renvoyer est sans risque.
        if doubtful(item.id), !intents.holds(item.id) { router.sheet = nil; checkBons(item.id); return nil }
        busy = item.id
        Haptic.action()
        let mine = life, who = router.who
        let key: String? = if case .offer = item { intents.key(for: item.id) } else { nil }
        // Noté avant l'envoi : la session peut tomber avant la réponse, même si l'échange aboutit.
        let had = key.map { doubts[$0] != nil } ?? false
        var left: Int? // le solde de la réponse : il se montre avec le bon, jamais avant lui
        if let key { doubts[key] = (item.id, who ?? "") }
        let outcome = await Exchange.run(send: {
            let r = if let key { await router.write(.redeem, by: who, ["offerId": item.id, "key": key]) } else { await router.write(.sticker, by: who, ["stickerId": item.id]) }
            if r?.status == 200 { left = r?.body["balance"] as? Int }
            let reply = Exchange.Reply(r.map { ($0.status, $0.body) }, proof: key.map { ("id", $0) } ?? ("stickerId", item.id))
            switch reply {
            case .guest, .slow, .refused: if let key, !had { doubts[key] = nil } // rien n'a été débité ; un envoi d'avant, peut-être
            case .done, .lost: break
            }
            return reply
        }, landed: {
            guard let now = await after() else { return nil }
            left = nil // la relecture a tout apporté d'un coup : bon, solde, état de l'offre
            return if let key { now.bons.contains { $0.id == key } } else { now.item(item.id)?.state == .owned }
        })
        guard mine == life else { return nil }
        busy = nil
        if outcome == .done, let left { shop?.settle(item, bon: key, balance: left); router.woffees = left }
        switch outcome {
        case .done, .refused: intents.settled(item.id); if let key { doubts[key] = nil } // le site a tranché : le prochain échange sera une autre intention
        case .guest, .slow, .notDone, .unknown: break
        }
        if outcome == .done { Haptic.success(); router.passport.outdated() } // la planche et les widgets suivent
        let got = switch item {
        case .sticker(let s): Got(bon: nil, sticker: (s.id, s.name, s.art))
        case .offer(let o): Got(bon: key, sticker: o.sticker.flatMap { $0.owned ? nil : (o.id, $0.name, $0.art) })
        }
        if router.sheet?.id != AppRouter.Sheet.exchange(item.id).id { // la feuille s'est fermée avant la réponse
            router.say(outcome == .done ? (key == nil ? "\(item.name) a rejoint ta collection." : "Ton bon est prêt. Il t’attend dans «\u{00A0}Mes bons\u{00A0}».") : outcome.said ?? "Reconnecte-toi pour continuer.")
            if outcome == .guest { return nil } // la connexion surgirait sur un autre écran
        }
        return (outcome, got)
    }

    // MARK: Le bon présenté

    func present(_ id: String) async {
        if bonId != id { close(); bonId = id }
        await Self.insist(read: { await self.readBon(id) }, warn: { if self.bonId == id { self.bonState = .failed } })
    }
    /// `id` : l'écran qui se ferme n'oublie que son bon, pas celui qui vient de le remplacer.
    func close(_ id: String? = nil) { guard id == nil || id == bonId else { return }; bonId = nil; bon = nil; bonState = .waiting }
    /// Minuit est passé sur un bon affiché.
    func lapse(on today: String) { bon?.lapse(on: today) }

    private func readBon(_ id: String) async -> Bool {
        let mine = life
        guard await router.siteBack() else { return false }
        let answer = await router.read("/api/me/bons/\(id)/")
        guard mine == life, bonId == id else { return true }
        switch MeAnswer<BonOuvert.Reponse>(answer) {
        case .silent: return false
        case .failed: bonState = .failed
        case .guest: router.learned(signedIn: false); close()
        case .data(let read): router.learned(signedIn: true); bon = read.bon; bonState = read.bon == nil ? .missing : .read
        }
        return true
    }

    /// « Je l'ai utilisé », pour un code comptoir. Seule la relecture dit ce qui est vrai.
    func use(_ id: String) async -> Exchange.Outcome? {
        guard busy == nil else { return nil }
        busy = id
        Haptic.action()
        let mine = life, who = router.who
        let outcome = await Exchange.run(send: {
            let reply = Exchange.Reply(await router.write(.used, by: who, ["bon": id]).map { ($0.status, $0.body) }, proof: ("id", id))
            if reply == .done, mine == life, bonId == id { bon?.spend(on: Heure.key(Date())) } // le code s'oublie sans attendre la relecture
            return reply
        }, landed: {
            let answer = await router.read("/api/me/bons/\(id)/")
            guard mine == life, case .data(let read) = MeAnswer<BonOuvert.Reponse>(answer), let now = read.bon else { return nil }
            if bonId == id { bon = now; bonState = .read }
            return now.bon.state == "used"
        })
        guard mine == life else { return nil }
        busy = nil
        if outcome == .done { _ = await after() }
        return mine == life ? outcome : nil
    }
}

extension AppRouter {
    /// La racine de la Boutique, d'où qu'on vienne.
    func shopHome() { nav[.shop] = []; if nav.tab != .shop { choose(.shop) } }
}
