import Foundation

// La Boutique, sans interface : ce que dit le site (docs/api-mobile.md), ce qu'on en écrit, et ce que vaut la réponse à un échange.
// Prix, stock, droits et règles viennent du site ; ici, aucun n'est calculé. Prouvé en ligne de commande (mobile/ios/tests/shop-test.swift).

struct Shop: Decodable, Equatable {
    struct Place: Decodable, Equatable { let id, slug, name, address, citySlug: String; var route: CafeRoute { CafeRoute(city: citySlug, slug: slug) } }
    struct Rule: Decodable, Equatable { let woffees: Int; let label: String }
    /// Ce que rapporte un tout premier tampon, dans la phrase du site. L'Accueil la montre telle quelle à l'invité.
    struct FirstStamp: Decodable, Equatable { let woffees: Int; let line: String }

    /// Un bon, sans son code.
    struct Bon: Decodable, Equatable, Identifiable {
        let id, title: String
        fileprivate(set) var state: String
        /// Code comptoir : le café l'encode à sa caisse, le membre déclare son bon utilisé.
        let counter: Bool
        /// Dernier jour compris.
        let lastDay: String?
        fileprivate(set) var usedOn: String?
        let cafe: Place
        /// Redemandé à l'affichage : un écran peut rester ouvert passé minuit.
        func usable(on today: String) -> Bool { state == "active" && lastDay.map { $0 >= today } ?? true }
        func said(now: Date) -> String {
            if let usedOn { return "Utilisé le \(Shop.day(usedOn, now: now))" }
            if !usable(on: Heure.key(now)) { return lastDay.map { "Expiré le \(Shop.day($0, now: now))" } ?? "Expiré" }
            return lastDay.map { Shop.until($0, now: now) } ?? "À utiliser"
        }
    }

    enum State: String { case owned, locked, guest, missing, available, held, once_done, later, sold_out, unknown }
    struct Sticker: Decodable, Equatable {
        let id, name: String
        let line, art, requires: String?
        let price, missing: Int
        fileprivate(set) var state: State
    }
    struct Section: Decodable, Equatable, Identifiable { let id, title, intro: String; fileprivate(set) var items: [Sticker] }
    /// Le sticker du café, donné avec le premier échange.
    struct Gift: Decodable, Equatable { let name: String; let art: String?; let owned: Bool }
    struct Offer: Decodable, Equatable {
        let id, title: String
        let description, lastDay, againOn: String?
        let price, stock, missing: Int
        let validityDays, cooldownDays: Int?
        let once: Bool
        fileprivate(set) var state: State
        /// Ses bons encore à utiliser.
        fileprivate(set) var bons: [String]
        let sticker: Gift?
        let cafe: Place
    }

    let signedIn: Bool
    private(set) var woffees: Int?
    let rules: [Rule]
    let rulesNote: String
    /// nil : un site d'avant ce champ. L'Accueil ne dit alors rien.
    private(set) var firstStamp: FirstStamp? = nil
    private(set) var bons: [Bon]
    private(set) var sections: [Section]
    private(set) var offers: [Offer]

    /// Échange confirmé, relecture ratée : solde, bon et état de l'offre changent ensemble. `balance` et `bon` (sa clé) viennent de la réponse ; une date que le site n'a pas donnée ne s'invente pas.
    mutating func settle(_ item: Item, bon: String?, balance: Int) {
        woffees = balance
        switch item {
        case .sticker(let s): for i in sections.indices { for j in sections[i].items.indices where sections[i].items[j].id == s.id { sections[i].items[j].state = .owned } }
        case .offer(let o):
            guard let bon, !bons.contains(where: { $0.id == bon }) else { return }
            bons.insert(Bon(id: bon, title: o.title, state: "active", counter: false, lastDay: o.validityDays == nil ? o.lastDay : nil, usedOn: nil, cafe: o.cafe), at: 0)
            for i in offers.indices where offers[i].id == o.id { offers[i].state = .held; offers[i].bons.append(bon) }
        }
    }

    /// « 24 janvier 2027 », « 1er mars » : le jour ne quitte jamais son mois.
    static func day(_ key: String, now: Date) -> String {
        guard let date = Heure.date(key) else { return key }
        let part = Heure.day(date, now: now).split(maxSplits: 1, whereSeparator: \.isWhitespace)
        return (part[0] == "1" ? "1er" : part[0]) + "\u{00A0}" + part[1]
    }
    /// Le premier qui expire d'abord, ceux sans date à la fin. À égalité, l'ordre du site.
    func usable(on today: String) -> [Bon] {
        bons.filter { $0.usable(on: today) }.enumerated().sorted { ($0.element.lastDay ?? "9", $0.offset) < ($1.element.lastDay ?? "9", $1.offset) }.map(\.element)
    }
    /// Celui que la Boutique montre.
    func next(on today: String) -> Bon? { usable(on: today).first }
    /// Parmi plusieurs bons à utiliser, celui dont le dernier jour tombe avant tous les autres : son échéance le met devant, rien d'autre.
    /// nil : un seul bon, aucun dernier jour, ou le même jour pour les deux premiers.
    func pressing(on today: String) -> String? {
        let all = usable(on: today)
        guard all.count > 1, let first = all[0].lastDay, all[1].lastDay != first else { return nil }
        return all[0].id
    }
    /// L'ordre de la vitrine : ce qu'on peut s'offrir, ce qui s'approche (le moins cher à atteindre devant), ce qui attend une étape, ce qu'on a. Dans chaque part, celui du site.
    static func window(_ items: [Sticker]) -> [String] {
        func rank(_ s: State) -> Int { switch s { case .available, .guest: 0; case .missing: 1; case .owned: 3; default: 2 } }
        return items.enumerated().sorted { (rank($0.element.state), $0.element.missing, $0.offset) < (rank($1.element.state), $1.element.missing, $1.offset) }.map(\.element.id)
    }
    func past(on today: String) -> [Bon] { bons.filter { !$0.usable(on: today) } }
    func item(_ id: String) -> Item? { sections.lazy.flatMap(\.items).first { $0.id == id }.map(Item.sticker) ?? offers.first { $0.id == id }.map(Item.offer) }

    /// Ce qu'on peut échanger.
    enum Item: Equatable, Identifiable {
        case sticker(Sticker), offer(Offer)
        var id: String { switch self { case .sticker(let s): s.id; case .offer(let o): o.id } }
        var name: String { switch self { case .sticker(let s): s.name; case .offer(let o): o.title } }
        var price: Int { switch self { case .sticker(let s): s.price; case .offer(let o): o.price } }
        var state: State { switch self { case .sticker(let s): s.state; case .offer(let o): o.state } }

        /// La même réponse en deux ou trois mots, sous un sticker.
        func short(now: Date) -> String? {
            switch (state, self) {
            case (.owned, _): "Obtenu"
            case (.missing, .sticker(let s)): "Il manque \(s.missing)"
            case (.locked, .sticker(let s)): s.requires.map { "Après \($0)" } ?? "Pas encore"
            default: why(now: now)
            }
        }

        /// Pourquoi on ne peut pas l'échanger ; nil : on peut, ou il suffit de se connecter.
        func why(now: Date) -> String? {
            switch (state, self) {
            case (.available, _), (.guest, _): return nil
            case (.owned, _): return "Dans ta collection"
            case (.locked, .sticker(let s)): return s.requires.map { "Obtiens d’abord \($0)." } ?? "Pas encore disponible"
            case (.missing, .sticker(let s)): return "Il te manque \(Releve.said(s.missing))"
            case (.missing, .offer(let o)): return "Il te manque \(Releve.said(o.missing))"
            case (.held, _): return "Tu as déjà un bon à utiliser pour cette offre."
            case (.once_done, _): return "Tu as déjà pris cette offre."
            case (.later, .offer(let o)): return o.againOn.map { "Disponible à nouveau le \(Shop.day($0, now: now))" } ?? "Pas encore disponible"
            case (.sold_out, _): return "Stock épuisé"
            default: return "Pas disponible pour le moment" // un état que cette version ne connaît pas : jamais un échange
            }
        }
    }
}

extension Shop.State: Decodable {
    init(from decoder: Decoder) throws { self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown }
}

extension Shop.Place {
    private static let ways: Set = ["rue", "place", "quai", "avenue", "boulevard", "chaussée", "impasse", "passage", "square", "allée", "galerie", "cour", "esplanade", "route", "en"]
    /// L'adresse au milieu d'une phrase : « rue Saint-Gilles 12 », jamais coupée après son trait d'union.
    var inline: String {
        let way = address.prefix { $0 != " " }.lowercased()
        return (Self.ways.contains(way) ? way + address.dropFirst(way.count) : address).replacingOccurrences(of: "-", with: "\u{2011}")
    }
}

extension Shop.Offer {
    /// Les conditions, sans la description, qui se lit à part.
    func conditions(now: Date) -> [String] {
        func days(_ n: Int) -> String { n == 1 ? "1 jour" : "\(n) jours" }
        return ["Un bon sert une seule fois, chez \(cafe.name), \(cafe.inline).",
                validityDays.map { "Tu as \(days($0)) après l’échange pour l’utiliser. Passé ce délai, les woffees ne sont pas rendus." },
                validityDays == nil ? lastDay.map { "Valable jusqu’au \(Shop.day($0, now: now))." } : lastDay.map { "En vente jusqu’au \(Shop.day($0, now: now))." },
                once ? "Une seule fois par membre." : cooldownDays.map { "Un seul bon à la fois. \(days($0)) après l’échange, tu pourras en reprendre un." }].compactMap { $0 }
    }
}

/// Le bon à présenter (GET /api/me/bons/{id}/) : la seule lecture qui porte un code. Il vit en mémoire, le temps de l'écran ; rien ne l'encode,
/// ne l'écrit ni ne le journalise, et sa description le tait.
struct BonOuvert: Decodable, CustomStringConvertible, CustomDebugStringConvertible {
    struct Reponse: Decodable { let bon: BonOuvert? }
    private(set) var bon: Shop.Bon
    let about, gotOn: String?
    private(set) var code: String?
    private enum Key: String, CodingKey { case about = "description", gotOn, code }
    init(from decoder: Decoder) throws {
        bon = try Shop.Bon(from: decoder)
        let c = try decoder.container(keyedBy: Key.self)
        about = try c.decodeIfPresent(String.self, forKey: .about); gotOn = try c.decodeIfPresent(String.self, forKey: .gotOn)
        code = bon.state == "active" ? try c.decodeIfPresent(String.self, forKey: .code) : nil
    }
    /// Le site vient de noter qu'il a servi.
    mutating func spend(on day: String) { code = nil; bon.state = "used"; bon.usedOn = day }
    /// Passé son dernier jour, le code ne sert plus : il s'oublie, même sans réseau.
    mutating func lapse(on today: String) { if !bon.usable(on: today) { code = nil } }
    var description: String { "bon \(bon.state)" }
    var debugDescription: String { description }
    /// « B, B, B, B, 2, 2 » : VoiceOver l'épelle.
    static func spelled(_ code: String) -> String { code.filter { $0.isLetter || $0.isNumber }.map(String.init).joined(separator: ", ") }
}

/// La clé d'un échange : un ULID, le seul format que le site reconnaît. Tirée une fois par intention, gardée tant qu'on ne sait pas ce que l'échange
/// est devenu : renvoyée, la même clé rend le même bon et ne débite jamais deux fois. En mémoire seulement.
struct Intentions {
    private var keys: [String: String] = [:]
    mutating func key(for offer: String, now: Date = Date()) -> String {
        if let known = keys[offer] { return known }
        let new = Self.ulid(now)
        keys[offer] = new
        return new
    }
    func holds(_ offer: String) -> Bool { keys[offer] != nil }
    mutating func settled(_ offer: String) { keys[offer] = nil }

    static func ulid(_ now: Date) -> String {
        let letters = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        var ms = UInt64(now.timeIntervalSince1970 * 1000), time: [Character] = []
        for _ in 0..<10 { time.append(letters[Int(ms % 32)]); ms /= 32 }
        return String(time.reversed()) + String((0..<16).map { _ in letters[Int.random(in: 0..<32)] })
    }
}

/// Une écriture de la Boutique : `redeem`, `sticker` ou `used`.
enum Exchange {
    /// Ce que vaut la réponse du site (src/pages/api/shop/). Une réponse qu'on ne comprend pas laisse le doute : l'écriture a pu avoir lieu.
    enum Reply: Equatable {
        case done, refused(String), guest, slow, lost
        /// `proof` : le champ que porte une vraie réussite, et sa valeur.
        init(_ answer: (status: Int, body: [String: Any])?, proof: (field: String, value: String)) {
            guard let answer else { self = .lost; return }
            switch answer.status {
            case 200: self = answer.body[proof.field] as? String == proof.value ? .done : .lost
            case 401: self = .guest
            case 429: self = .slow // la limite passe avant l'écriture
            case 400..<500: self = .refused(answer.body["error"] as? String ?? "Impossible pour le moment. Réessaie.")
            default: self = .lost
            }
        }
    }
    enum Outcome: Equatable { case done, refused(String), guest, slow, notDone, unknown }

    /// Envoyer, puis relire : seul ce que le site montre ensuite tranche un doute. `landed` : la relecture montre l'écriture faite ; nil, le site
    /// n'a pas répondu. Un refus peut venir d'un premier envoi qui avait abouti (« déjà dans ta collection ») : lui aussi se vérifie.
    @MainActor static func run(send: () async -> Reply, landed: () async -> Bool?) async -> Outcome {
        switch await send() {
        case .guest: return .guest
        case .slow: return .slow
        case .done: _ = await landed(); return .done
        case .refused(let why): return await landed() == true ? .done : .refused(why)
        case .lost: switch await landed() { case true?: return .done; case false?: return .notDone; case nil: return .unknown }
        }
    }
}

extension Exchange.Outcome {
    /// Ce qu'on dit d'un échange qui n'a pas abouti. nil : il est fait, ou il faut se connecter.
    var said: String? {
        switch self {
        case .done, .guest: nil
        case .refused(let why): why
        case .slow: "Trop d’essais d’affilée. Attends une minute, puis réessaie."
        case .notDone: "L’échange n’est pas passé, tes woffees sont toujours là. Réessaie\u{00A0}: il ne sera compté qu’une fois."
        case .unknown: "Le service ne répond pas. Réessaie\u{00A0}: l’échange ne sera compté qu’une fois."
        }
    }
    /// Le même doute, pour « Je l’ai utilisé » : déclaré deux fois, un bon garde sa première date.
    var saidOfUse: String? {
        switch self {
        case .notDone: "Pas enregistré. Réessaie."
        case .unknown: "Le service ne répond pas. Réessaie\u{00A0}: le redire ne change rien si c’était déjà noté."
        default: said
        }
    }
}

extension Shop {
    /// L'essentiel d'un coup d'œil, sous le nom d'une offre : ce qui la bloque, sinon jusqu'à quand elle est en vente.
    /// Le dernier jour, dit avec des mots quand il est là : la couleur seule ne presse personne.
    static func until(_ last: String, now: Date, long: Bool = false) -> String {
        if last == Heure.key(now) { return "Se termine aujourd’hui" }
        if let day = Heure.date(Heure.key(now)), let next = Cafe.calendar.date(byAdding: .day, value: 1, to: day), last == Heure.key(next) { return "Se termine demain" }
        return long ? "Valable jusqu’au \(day(last, now: now)) compris" : "Jusqu’au \(day(last, now: now))"
    }

    static func note(_ o: Offer, now: Date) -> String? {
        switch o.state {
        case .held: "Bon à utiliser"
        case .once_done: "Déjà pris"
        default: Item.offer(o).why(now: now) ?? o.lastDay.map { until($0, now: now) }
        }
    }
}
