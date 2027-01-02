import Foundation

// La fiche complète : les règles, sans interface (mobile/ios/tests/fiche-test.swift). Ce que le site ne dit pas reste inconnu : rien n'est inventé.

/// La position de chaque vue sous un sélecteur qui colle en haut.
struct FicheScroll: Equatable {
    private var kept: [FicheTab: Double] = [:]
    /// `y` : le défilement ; `pin` : celui où le sélecteur touche la barre. Avant ce point, rien ne bouge sous le doigt. Après, la vue choisie
    /// reprend où on l'avait laissée, au plus haut juste sous le sélecteur.
    mutating func change(from old: FicheTab, to new: FicheTab, y: Double, pin: Double) -> Double {
        kept[old] = y
        return y < pin - 1 ? y : max(pin, kept[new] ?? pin)
    }
}

/// Les avis que cette personne peut lire. Un membre a pu bloquer un auteur : seul le site sait lesquels montrer (GET /api/reviews/?cafeId=).
enum Avis: Equatable {
    case list([CafeDetail.Review])
    /// On ne sait pas encore qui regarde, ou ce qu'il peut lire.
    case waiting
    /// Lecture impossible : aucun avis, et on propose de réessayer.
    case unreadable

    static func shown(_ items: [CafeDetail.Review], signedIn: Bool?, readable: Set<String>?, failed: Bool) -> Avis {
        if items.isEmpty || signedIn == false { return .list(items) }
        if signedIn == true, let readable { return .list(items.filter { readable.contains($0.id) }) }
        return failed ? .unreadable : .waiting
    }
    /// Les `id` lisibles dans une réponse 200 ; nil si elle n'a pas la forme attendue.
    static func readable(_ body: [String: Any]) -> Set<String>? { (body["reviews"] as? [[String: Any]]).map { Set($0.compactMap { $0["id"] as? String }) } }
}

/// Quand la fiche a fini d'apprendre qui regarde et ce qu'il peut voir. Le site peut tarder : on réessaie, jamais sans fin.
enum Relire {
    static let tries = 12, warning = 4, pause = 2.5
    /// Une page qui ne répond pas prend tout son délai à chaque essai : passé ce temps, on le dit sans attendre le quatrième.
    static let patience = 10.0
    /// `answered` : le site a répondu, même par une panne (503) : l'écran la dit et propose « Réessayer », sans insister.
    static func done(likes: Bool, signedIn: Bool?, answered: Bool) -> Bool { likes && (signedIn == false || signedIn == true && answered) }

    /// Tous les essais. `read` : un essai (faux au premier : tout ; vrai ensuite : ce qui manque), vrai quand tout est su. `warn` : le dire.
    @MainActor static func follow(clock: () -> Double, sleep: (Double) async -> Void, read: (Bool) async -> Bool, warn: () -> Void) async {
        let start = clock()
        for n in 1...tries {
            if await read(n > 1) || Task.isCancelled { return }
            if n >= warning || clock() - start >= patience { warn() }
            if n < tries { await sleep(pause) }
            if Task.isCancelled { return }
        }
    }
}

/// Une lecture à la fois. Qui arrive pendant qu'une autre court partage sa réponse, sauf si une relecture a été demandée depuis son départ (`turn`
/// a monté : un tampon vient d'être posé) : elle ne sait rien de ce geste, on la laisse finir puis on relit.
@MainActor final class Lecture {
    private var running: (id: Int, turn: Int, task: Task<Bool, Never>)?
    private var count = 0

    func run(turn: Int, _ read: @escaping @MainActor () async -> Bool) async -> Bool {
        while let now = running {
            let done = await now.task.value
            if now.turn >= turn { return done }
        }
        count += 1
        let id = count, task = Task { @MainActor in
            let done = await read()
            if running?.id == id { running = nil } // avant de rendre la main : qui attendait ne retrouve pas une lecture finie
            return done
        }
        running = (id, turn, task)
        return await task.value
    }
    /// La lecture en cours ne compte plus : la suivante part sans l'attendre.
    func drop() { running = nil }
}

/// Ce que le site a répondu à un membre pour ce café, et ce que l'écran en dit. Une absence de réponse n'efface jamais une panne déjà dite :
/// « Réessayer » reste, au lieu d'une attente sans fin.
struct Reponses: Equatable {
    /// Les avis lisibles (Avis.shown) ; nil : pas encore lu, ou dans le doute.
    private(set) var readable: Set<String>?
    private(set) var reviewsFailed = false
    var journalFailed = false
    /// Le bon, les avis et le journal ont tous eu une réponse, fût-ce une panne.
    private(set) var answered = false

    /// Un essai. `reviews` nil : pas de réponse du tout.
    mutating func heard(reviews: (status: Int, body: [String: Any])?, others: Bool) {
        answered = reviews != nil && others
        readable = reviews?.status == 200 ? Avis.readable(reviews?.body ?? [:]) : nil // dans le doute, aucun avis
        if reviews != nil { reviewsFailed = readable == nil }
    }
    /// Toujours rien : l'écran le dit au lieu d'attendre.
    mutating func unreachable(signedIn: Bool?, journal: Bool) {
        guard signedIn != false else { return }
        if readable == nil { reviewsFailed = true }
        if !journal { journalFailed = true }
    }
    /// « Réessayer » : l'attente reprend, et finit par `heard` ou `unreachable`.
    mutating func retrying() { reviewsFailed = false; journalFailed = false }
}

/// Un bon à présenter ici (GET /api/me/bons/?cafeId=). Jamais de code : il se lit sur la page du bon.
struct Bon: Equatable {
    let title: String
    let count: Int
    let lastDay: String?
    let path: String

    /// nil : pas de bon, ou pas utilisable à cette adresse aujourd'hui.
    init?(_ body: [String: Any], cafeId: String, today: String) {
        guard body["signedIn"] as? Bool == true, let bon = body["bon"] as? [String: Any], bon["state"] as? String == "active",
              let title = bon["title"] as? String, let path = bon["url"] as? String, path.hasPrefix("/fr/passport/portefeuille/") else { return nil }
        if let at = (bon["cafe"] as? [String: Any])?["id"] as? String, at != cafeId { return nil }
        lastDay = bon["lastDay"] as? String
        self.title = title; self.path = path
        count = body["count"] as? Int ?? 1
        if !valid(on: today) { return nil }
    }
    /// Dernier jour compris. Redemandé à l'affichage : une fiche peut rester ouverte passé minuit.
    func valid(on today: String) -> Bool { lastDay.map { $0 >= today } ?? true }
}

struct Passage: Equatable, Identifiable {
    enum Status: String { case confirmed, declared, souvenir }
    let id: String
    /// « 2026-12-26 », « 2026-12 » pour un souvenir daté au mois, nil sans date.
    fileprivate(set) var day: String?
    let status: Status
    let drink: String?
    let note: String?
    let photo: String?

    init?(_ json: [String: Any]) {
        guard let id = json["id"] as? String, let status = (json["status"] as? String).flatMap(Status.init) else { return nil }
        let text = { (k: String) in (json[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        self.id = id; self.status = status
        day = text("day"); drink = text("drink"); note = text("note")
        photo = text("photo").flatMap { $0.hasPrefix("/api/visits/") && $0.hasSuffix("/photo/") ? $0 : nil }
    }

    /// « samedi 26 décembre », « décembre 2025 », « Sans date ».
    func when(now: Date) -> String {
        guard let day else { return "Sans date" }
        if let date = Heure.date(day) {
            let same = day.prefix(4) == Heure.key(now).prefix(4)
            return Heure.long(date) + (same ? "" : " \(day.prefix(4))")
        }
        return Heure.date(day + "-01").map { "\(Heure.long($0).split(separator: " ").last ?? "") \(day.prefix(4))" } ?? "Sans date"
    }
}

extension Stamp.Trace {
    /// Relancée, l'app n'a plus la réponse du tampon : le journal du café dit la même chose. Un souvenir n'est pas une trace du jour.
    init?(_ journal: Journal?, now: Date, in calendar: Calendar = Cafe.calendar) {
        let today = Heure.key(now, in: calendar)
        guard let p = journal?.passages.first(where: { $0.day == today && $0.status != .souvenir }) else { return nil }
        self.calendar = calendar; id = p.id; day = today; confirmed = p.status == .confirmed; at = nil
    }
    /// Ce journal dit la même chose d'aujourd'hui.
    func stands(in journal: Journal, now: Date) -> Bool { let said = Stamp.Trace(journal, now: now, in: calendar); return said?.id == id && said?.confirmed == confirmed }
}

/// Le journal du membre dans un café (GET /api/me/journal/?cafeId=), tranche après tranche.
struct Journal: Equatable {
    private(set) var total: Int
    private(set) var passages: [Passage]
    /// À repasser tel quel pour la suite ; nil : tout est là.
    private(set) var next: String?

    /// nil : déconnecté, ou réponse illisible.
    init?(_ body: [String: Any]) {
        guard body["signedIn"] as? Bool == true, let list = body["passages"] as? [[String: Any]] else { return nil }
        passages = list.compactMap(Passage.init)
        total = body["total"] as? Int ?? passages.count
        next = (body["next"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
    /// La tranche demandée après `after`, si c'est encore elle qui suit : le journal a pu être relu pendant l'attente. Un passage déjà là (la
    /// liste a glissé entre deux lectures) ne se répète pas.
    mutating func append(_ more: Journal, after: String) {
        guard next == after else { return }
        let known = Set(passages.map(\.id))
        passages += more.passages.filter { !known.contains($0.id) }
        total = more.total; next = more.next
    }
    /// Supprimé (nil), ou redaté.
    mutating func moved(visit id: String, to day: String?) {
        guard let i = passages.firstIndex(where: { $0.id == id }) else { return }
        if let day { passages[i].day = day } else { passages.remove(at: i); total = max(0, total - 1) }
    }
    /// Relu depuis le début (une correction peut toucher n'importe quel passage) : la tranche à redemander tant qu'on en montre moins qu'avant.
    func missing(from shown: Int) -> String? { passages.count < shown ? next : nil }

    /// « Dernier passage le 12 mars », comme lastVisitLine (src/lib/cafe-status.ts) : la date de visite, jamais celle de saisie.
    func last(now: Date) -> String? {
        guard let day = passages.compactMap(\.day).max(by: { $0.prefix(7) == $1.prefix(7) ? $0 < $1 : $0.prefix(7) < $1.prefix(7) }) else { return nil }
        let dated = passages.contains { $0.day == nil } ? "daté " : ""
        if let date = Heure.date(day) { return "Dernier passage \(dated)le \(Heure.day(date, now: now))" }
        guard let month = Heure.date(day + "-01") else { return nil }
        return "Dernier passage \(dated)en \(Heure.day(month, now: now).split(separator: " ").dropFirst().joined(separator: " "))"
    }

    /// Les boissons notées, de la plus prise à la moins prise. Vide tant que tout n'est pas chargé : un compte partiel serait faux.
    var drinks: [(name: String, count: Int)] {
        guard next == nil else { return [] }
        return Dictionary(grouping: passages.compactMap(\.drink)) { $0 }.map { ($0.key, $0.value.count) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }
}

/// La carte relevée : les signatures d'abord, puis la saison, puis l'ordre du café.
struct Carte {
    struct Part: Equatable {
        enum Kind: Int { case signature, season, plain }
        /// Son rang dans la carte du café : deux parties peuvent porter le même nom.
        let id: Int
        let name: String, detail: String?, kind: Kind
        let items: [Item]
    }
    struct Item: Equatable {
        let name: String, price: String?, note: String?
        /// Le membre a déjà noté cette boisson ici.
        let taken: Bool
    }
    let parts: [Part]
    var count: Int { parts.reduce(0) { $0 + $1.items.count } }

    /// `drinks` : les boissons du journal. Le site note une famille (« Flat white »), pas un article : seul un nom identique est rapproché.
    init(_ menu: CafeDetail.Menu?, drinks: Set<String> = []) {
        let had = Set(drinks.map(ExploreFilter.fold)).subtracting(["autre"])
        let all = (menu?.sections ?? []).enumerated().compactMap { i, s -> Part? in
            let items = (s.items ?? []).compactMap { x in x.name.flatMap { $0.isEmpty ? nil : Item(name: $0, price: x.price, note: x.note, taken: had.contains(ExploreFilter.fold($0))) } }
            guard !items.isEmpty else { return nil }
            let name = ExploreFilter.fold(s.name ?? "")
            return Part(id: i, name: s.name ?? "", detail: s.detail.flatMap { $0.isEmpty ? nil : $0 }, kind: name.contains("signature") ? .signature : name.contains("saison") ? .season : .plain, items: items)
        }
        parts = all.enumerated().sorted { ($0.element.kind.rawValue, $0.offset) < ($1.element.kind.rawValue, $1.offset) }.map(\.element)
    }

    /// Tous les mots, dans le nom, la précision ou le titre de la partie.
    func search(_ query: String) -> [Part] {
        let words = ExploreFilter.fold(query).split(separator: " ")
        if words.isEmpty { return parts }
        return parts.compactMap { p in
            let items = p.items.filter { i in
                let hay = ExploreFilter.fold([i.name, i.note ?? "", p.name].joined(separator: " "))
                return words.allSatisfy { hay.contains($0) }
            }
            return items.isEmpty ? nil : Part(id: p.id, name: p.name, detail: p.detail, kind: p.kind, items: items)
        }
    }
}

extension CafeDetail.Body {
    /// Les crédits photo, une ligne par auteur : « Photos 1 à 3 et 5 : Kawa Liège (instagram) ».
    var photoCredits: [String] {
        var order: [String] = [], at: [String: [Int]] = [:]
        for (i, p) in (photos ?? []).enumerated() {
            guard let author = p.author, !author.isEmpty else { continue }
            let who = p.platform.map { $0.isEmpty || $0 == author ? author : "\(author) (\($0.prefix(1).uppercased())\($0.dropFirst()))" } ?? author
            if at[who] == nil { order.append(who) }
            at[who, default: []].append(i + 1)
        }
        return order.map { who in
            var runs: [(Int, Int)] = []
            for n in at[who]! { if let last = runs.last, last.1 == n - 1 { runs[runs.count - 1].1 = n } else { runs.append((n, n)) } }
            let said = runs.flatMap { $0.0 == $0.1 ? ["\($0.0)"] : $0.1 == $0.0 + 1 ? ["\($0.0)", "\($0.1)"] : ["\($0.0) à \($0.1)"] }
            let list = said.count > 1 ? said.dropLast().joined(separator: ", ") + " et " + said.last! : said[0]
            return "\(at[who]!.count == 1 ? "Photo" : "Photos") \(list) : \(who)"
        }
    }
}
