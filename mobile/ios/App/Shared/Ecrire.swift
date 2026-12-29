import Foundation
import ImageIO

// Écrire, sans interface : ce qu'on a commencé, ce qui part, ce que la réponse veut dire. Les règles sont celles des routes du site
// (visits/[id]/, visits/past, reviews, contributions). En mémoire seulement. Prouvé en ligne de commande (mobile/ios/tests/ecrire-test.swift).

/// Ce qu'un envoi est devenu. Seul `done` s'annonce comme un succès.
enum Verdict: Equatable {
    case done
    /// La session n'est plus là.
    case guest
    /// Ce qu'on visait n'existe plus.
    case gone
    /// Le site a dit non, et n'a rien écrit.
    case refused(String)
    /// Rien n'est parti : pas de réseau, ou l'envoi annulé avant la fin.
    case offline, cancelled
    /// L'envoi a pu aboutir : on relit avant de rien dire.
    case lost

    /// Les états que le relais donne lui-même.
    static let notSent = 0, cut = -1

    init(_ answer: SiteAnswer?) {
        guard let a = answer else { self = .lost; return }
        let said = Self.said(a.body)
        switch a.status {
        case Self.notSent: self = .offline
        case Self.cut: self = .cancelled
        case 200..<300: self = a.body["text"] == nil ? .done : .lost // une page au lieu d'une réponse : un site d'avant a redirigé, seul l'état relu le dira
        case 401: self = .guest
        case 404: self = .gone
        case 429: self = .refused(a.body["message"] as? String ?? "Trop d’envois. Réessaie dans \(Int((a.retryAfter ?? 60).rounded(.up)))\u{00A0}s.")
        case 400..<500: self = .refused(said ?? "Le site a refusé cet envoi.")
        default: self = .lost
        }
    }
    /// La phrase du site, jamais un code ni une page.
    private static func said(_ body: [String: Any]) -> String? {
        ["message", "error", "text"].lazy.compactMap { body[$0] as? String }.first { $0.contains(" ") && !$0.contains("<") && $0.count < 200 }
    }
}

/// Comme le site : les blancs se resserrent. Les longueurs se comptent en unités UTF-16, celles de JavaScript.
extension String {
    var tidy: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: Un passage

enum Boisson {
    /// DRINKS (src/domain/collection.ts), dans l'ordre du site.
    static let all: [(key: String, label: String)] = [("espresso", "Espresso"), ("filtre", "Café filtre"), ("cappuccino", "Cappuccino"), ("flat-white", "Flat white"), ("latte", "Latte"), ("matcha", "Matcha"), ("chai", "Chai"), ("the", "Thé"), ("autre", "Autre")]
    static func key(_ label: String?) -> String { all.first { $0.label == label }?.key ?? "" }
}

/// Un passage tel que le site le connaît.
struct VisitFacts: Equatable {
    let id: String, spot: Spot, confirmed: Bool
    var day: String?, drink: String, note: String?, photo: String?
    init(_ v: Passport.Visit) {
        id = v.id; spot = Spot(id: v.place.id, name: v.place.shortName); confirmed = v.status == .confirmed
        day = v.day; drink = Boisson.key(v.drink); note = v.note; photo = v.photo
    }
}

/// Seulement ce qu'on a touché : le reste ne repart pas, et n'écrase rien de changé ailleurs. `drink` vide efface la boisson.
struct VisitDraft: Equatable {
    static let noteMax = 2000
    var day: String?, drink: String?, note: String?, photo: Data?
    enum Step: Equatable { case date(String), drink(String), note(String, photo: Bool) }

    func steps(from f: VisitFacts) -> [Step] {
        var out: [Step] = []
        if let day, !f.confirmed, day != f.day { out.append(.date(day)) }
        if let drink, drink != f.drink { out.append(.drink(drink)) }
        let words = (note ?? "").trimmed, new = words != (f.note ?? "").trimmed ? words : "" // une note vidée ne s'efface pas, sur le site non plus
        if !new.isEmpty || photo != nil { out.append(.note(new, photo: photo != nil)) }
        return out
    }
    /// Relu après une réponse perdue : ce qui est arrivé n'est plus à envoyer. `before` : l'état d'avant l'envoi. Une photo qui en remplace une garde
    /// la même adresse : rien ne dit laquelle est là, elle peut repartir sans créer de double.
    mutating func settle(before: VisitFacts, now: VisitFacts) {
        if day == now.day { day = nil }
        if drink == now.drink { drink = nil }
        if let n = note, n.trimmed == (now.note ?? "").trimmed { note = nil }
        if before.photo == nil, now.photo != nil { photo = nil }
    }
}

// MARK: Un avis

/// GET /api/reviews/?cafeId=. `form` manque sur un site d'avant : on écrit quand même, le site tranche.
struct ReviewPage: Equatable {
    struct Mine: Equatable { let id, body: String, tags: [String], hidden: Bool }
    struct Tag: Equatable { let tag, label: String }
    struct Group: Equatable { let name: String, tags: [Tag] }
    let mine: Mine?, canWrite: Bool, max: Int, groups: [Group]
    init?(_ b: [String: Any]) {
        guard b["reviews"] is [Any] else { return nil }
        mine = (b["mine"] as? [String: Any]).flatMap { m in
            (m["id"] as? String).map { Mine(id: $0, body: m["body"] as? String ?? "", tags: m["tags"] as? [String] ?? [], hidden: (m["status"] as? String ?? "published") != "published") }
        }
        let form = b["form"] as? [String: Any]
        canWrite = form?["canWrite"] as? Bool ?? true
        max = form?["max"] as? Int ?? 280
        groups = (form?["groups"] as? [[String: Any]] ?? []).compactMap { g in
            let tags = (g["tags"] as? [[String: Any]] ?? []).compactMap { t in (t["tag"] as? String).map { Tag(tag: $0, label: t["label"] as? String ?? $0) } }
            return tags.isEmpty ? nil : Group(name: g["name"] as? String ?? "", tags: tags)
        }
    }
}

struct ReviewDraft: Equatable {
    var body: String?, tags: Set<String>?
    func text(_ mine: ReviewPage.Mine?) -> String { body ?? mine?.body ?? "" }
    func picked(_ mine: ReviewPage.Mine?) -> Set<String> { tags ?? Set(mine?.tags ?? []) }
    func left(_ page: ReviewPage) -> Int { page.max - text(page.mine).tidy.utf16.count }
    func problem(_ page: ReviewPage) -> String? {
        if text(page.mine).tidy.isEmpty { return "Écris quelques mots, même trois." }
        return left(page) < 0 ? "\(page.max) caractères maximum." : nil
    }
    func fields(_ cafe: String, _ mine: ReviewPage.Mine?) -> [(String, String)] { [("cafeId", cafe), ("body", text(mine))] + picked(mine).sorted().map { ("tags", $0) } }
    /// L'avis relu est bien celui qu'on envoyait.
    func landed(in now: ReviewPage.Mine?, was: ReviewPage.Mine?) -> Bool { now.map { $0.body == text(was).tidy && Set($0.tags) == picked(was) } ?? false }
}

// MARK: Visites passées

struct PastDraft: Equatable {
    static let max = 60
    init(picks: [String: String] = [:], unsure: Bool = false) { self.picks = picks; self.unsure = unsure }
    /// Café coché, et son mois (« 2025-03 ») ; vide : « Je ne sais plus ».
    var picks: [String: String] = [:] { didSet { if picks != oldValue { key = UUID().uuidString } } }
    /// `cle` : le site ne compte pas deux fois un même envoi. Une liste ou une date changée est un autre envoi.
    private(set) var key = UUID().uuidString
    /// Un envoi n'a pas eu de réponse : on relit le passeport avant d'en refaire un. Un souvenir sans date renvoyé un autre jour compterait double.
    var unsure = false
    var items: [[String: String]] { picks.sorted { $0.key < $1.key }.map { $0.value.isEmpty ? ["cafeId": $0.key] : ["cafeId": $0.key, "visitedOn": $0.value] } }
    /// Relu : un café déjà au passeport ne se coche pas, donc un café coché qui s'y trouve vient d'arriver. Il ne repart pas. Rend leur nombre.
    mutating func settle(now: Set<String>) -> Int {
        let landed = picks.keys.filter(now.contains), sent = key
        landed.forEach { picks[$0] = nil }
        key = sent // ce qui reste appartient au même envoi, qui peut encore arriver
        return landed.count
    }
    static func months(year: Int, today: String) -> [String] { (1...12).map { String(format: "%04d-%02d", year, $0) }.filter { $0 <= today.prefix(7) } }
}

/// Une fiche revendiquée, en cours d'écriture : elle survit à un retour en arrière. Le document, lui, se rechoisit : on ne garde pas une pièce qu'on n'envoie pas.
struct ClaimDraft: Equatable { var role = "", email: String?, proof: String?, phone = "" }

// MARK: Le document

struct PassportDocument: Equatable {
    let handle, given, surname, signature, city, memberNo, image, since: String?
    let stickers: Int, mrz: [String]
    init?(_ b: [String: Any]) {
        guard b["signedIn"] as? Bool == true, let no = b["memberNo"] as? String else { return nil }
        let t = { (k: String) in (b[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        memberNo = no; handle = t("handle"); given = t("given"); surname = t("surname"); signature = t("signature"); city = t("city"); image = t("image"); since = t("since")
        stickers = b["stickers"] as? Int ?? 0; mrz = b["mrz"] as? [String] ?? []
    }
}

// MARK: Proposer

/// GET /api/contributions/form/ : le café visé et les mots du site.
struct ProposalForm: Equatable {
    struct Kind: Equatable, Identifiable { let kind, label: String, detail: String?; var id: String { kind } }
    struct Attribute: Equatable, Identifiable { let id, label: String, present: Bool }
    struct Slot: Equatable { let weekday: Int, opens, closes: String }
    struct Place: Equatable { let id, name, address: String, postalCode: String?, published: Bool, hours: [Slot] }
    let cafe: Place?, kinds: [Kind], attributes: [Attribute], texts: [String: String]
    init?(_ b: [String: Any]) {
        guard let k = b["kinds"] as? [[String: Any]], let t = b["texts"] as? [String: String] else { return nil }
        kinds = k.compactMap { k in (k["kind"] as? String).map { Kind(kind: $0, label: k["label"] as? String ?? "", detail: k["detail"] as? String) } }
        attributes = (b["attributes"] as? [[String: Any]] ?? []).compactMap { a in (a["id"] as? String).map { Attribute(id: $0, label: a["label"] as? String ?? "", present: a["present"] as? Bool ?? false) } }
        texts = t
        cafe = (b["cafe"] as? [String: Any]).flatMap { c in
            guard let id = c["id"] as? String, let name = c["name"] as? String else { return nil }
            return Place(id: id, name: name, address: c["address"] as? String ?? "", postalCode: c["postalCode"] as? String, published: c["status"] as? String == "published",
                         hours: (c["hours"] as? [[String: Any]] ?? []).compactMap { h in (h["weekday"] as? Int).flatMap { d in (h["opens"] as? String).flatMap { o in (h["closes"] as? String).map { Slot(weekday: d, opens: o, closes: $0) } } } })
        }
    }
    subscript(_ key: String) -> String { texts[key] ?? "" }
    func slots(_ day: Int) -> [Slot] { cafe?.hours.filter { $0.weekday == day }.sorted { $0.opens < $1.opens } ?? [] }
    /// « 8 h – 17 h, 18 h – 22 h » ; fermé, ou aucun horaire connu.
    func current(_ day: Int) -> String {
        let s = slots(day)
        return s.isEmpty ? self[cafe?.hours.isEmpty == false ? "day.closed" : "day.none"] : s.map { Proposal.span($0.opens, $0.closes) }.joined(separator: ", ")
    }
}

/// Un café ressemblant, déjà au guide.
struct Lookalike: Equatable, Identifiable {
    let id, name, address, href: String
    static func list(_ body: [String: Any]) -> [Lookalike] {
        (body["matches"] as? [[String: Any]] ?? []).compactMap { m in
            guard let id = m["id"] as? String, let name = m["name"] as? String, let href = m["href"] as? String else { return nil }
            return Lookalike(id: id, name: name, address: m["address"] as? String ?? "", href: href)
        }
    }
}

/// Une proposition en cours. Les noms des champs sont ceux que lit readPayload (src/domain/contributions.ts).
struct Proposal: Equatable {
    var kind: String?
    var values: [String: String] = [:]
    var days: Set<Int> = []
    var photo: Data?
    /// La même clé ne crée jamais deux propositions, même renvoyée.
    let key: String
    var distinct = false
    /// Relue, prête à partir : c'est là qu'on revient après la connexion.
    var ready = false
    /// Partie sans réponse. Elle ne change plus : la même, avec la même clé, ou rien.
    var unsure = false

    /// Ce que la personne a rempli, sans les étapes de l'envoi : s'il change, l'erreur affichée ne vaut plus.
    var written: Proposal { var p = self; p.ready = false; p.unsure = false; p.distinct = false; return p }

    init(kind: String? = nil, key: String = UUID().uuidString) { self.kind = kind; self.key = key }
    subscript(_ name: String) -> String {
        get { values[name] ?? "" }
        set { if name == "nom", newValue != self[name] { distinct = false }; values[name] = newValue } // « c'est un autre café » valait pour le nom d'avant
    }
    /// Un lien demande ce sujet, ou ce jour : il l'emporte, et ce qui était rempli reste. Une proposition partie sans réponse, elle, ne change plus.
    mutating func aim(_ wanted: String, day: Int?, _ form: ProposalForm) {
        guard !unsure else { return }
        if kind != wanted { kind = wanted; ready = false }
        if wanted == "hours", let day, !days.contains(day) { toggle(day, form); ready = false }
    }

    /// Un jour coché part des heures de la fiche, comme sur le site.
    mutating func toggle(_ day: Int, _ form: ProposalForm) {
        if days.remove(day) != nil { return }
        days.insert(day)
        guard values["j\(day)-o1"] == nil else { return }
        for (i, s) in form.slots(day).prefix(2).enumerated() { self["j\(day)-o\(i + 1)"] = s.opens; self["j\(day)-c\(i + 1)"] = s.closes; if i == 1 { self["j\(day)-deux"] = "oui" } }
    }

    static func hhmm(_ t: String) -> Bool { t.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil }
    /// checkSlots (src/domain/claims.ts) : le dernier créneau seul peut passer minuit.
    static func slots(_ all: [(String, String)]) -> Bool {
        guard !all.isEmpty, all.allSatisfy({ hhmm($0.0) && hhmm($0.1) && $0.0 != $0.1 }) else { return false }
        let s = all.sorted { $0.0 < $1.0 }
        return s.count == 1 || (s.count == 2 && s[0].1 >= s[0].0 && s[0].1 <= s[1].0)
    }
    private func pairs(_ p: String) -> [(String, String)] { (self["\(p)-deux"] == "oui" ? [1, 2] : [1]).map { (self["\(p)-o\($0)"], self["\(p)-c\($0)"]) }.filter { !$0.0.isEmpty || !$0.1.isEmpty } }
    static func lastDay(_ today: String) -> String { "\((Int(today.prefix(4)) ?? 0) + 1)\(today.dropFirst(4))" }
    static func link(_ v: String) -> Bool {
        guard v.utf16.count <= 500, let u = URL(string: v), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), let host = u.host else { return false }
        return host.contains(".")
    }

    /// Le premier jour coché dont la réponse ou les heures manquent.
    var badDay: Int? { days.first { !["closed", "unknown"].contains(self["j\($0)"]) && (self["j\($0)"] != "open" || !Self.slots(pairs("j\($0)"))) } }

    /// La clé du message du site (`err.…`) ; nil : prête.
    func problem(today: String) -> String? {
        let has = { (k: String, n: Int) in self[k].tidy.utf16.count >= n }
        switch kind {
        case "hours":
            if days.isEmpty { return "err.day" }
            if badDay != nil { return "err.hours" }
        case "exception":
            if self["date"].isEmpty || self["date"] < today || self["date"] > Self.lastDay(today) { return "err.date" }
            if !["open", "closed"].contains(self["etat"]) { return "err.choice" }
            if self["etat"] == "open", !Self.slots(pairs("ex")) { return "err.hours" }
        case "closure":
            if !["temporary", "permanent", "reopened"].contains(self["etat"]) { return "err.choice" }
            if self["etat"] == "temporary", !self["du"].isEmpty, !self["au"].isEmpty, self["au"] < self["du"] { return "err.date" }
            if self["etat"] == "permanent", !has("texte", 5) { return "err.reason" }
        case "address":
            if !has("adresse", 4) { return "err.address" }
            if self["demenage"].isEmpty { return "err.choice" }
        case "attribute": if self["attribut"].isEmpty || self["valeur"].isEmpty { return "err.choice" }
        case "photo":
            if photo == nil { return "err.photo_missing" }
            if self["usage"].isEmpty { return "err.choice" }
            if self["usage"] == "gallery" {
                if !["droits", "publication", "personnes"].allSatisfy({ self[$0] == "oui" }) { return "err.rights" }
                if !has("credit", 1) { return "err.credit" }
            }
        case "new_place":
            if !has("nom", 2) || !has("ville", 2) { return "err.place" }
            if has("lien", 1), !Self.link(self["lien"].tidy) { return "err.link" }
            if !has("adresse", 1), !has("lien", 1) { return "err.where" }
        case "other": if !has("texte", 5) { return "err.text" }
        default: return "err.generic"
        }
        return nil
    }

    /// Ce qui part : seulement les champs du sujet et de l'état choisi, jamais ce qu'on avait rempli puis écarté.
    func fields(cafe: String?) -> [(String, String)] {
        var out = [("type", kind ?? ""), ("cle", key), ("lang", "fr")]
        if let cafe { out.append(("cafeId", cafe)) }
        if distinct { out.append(("autre", "oui")) }
        for name in names where !self[name].isEmpty { out.append((name, self[name])) }
        return out + days.sorted().filter { _ in kind == "hours" }.map { ("jour", String($0)) }
    }
    private var names: [String] {
        let hours = { (p: String) in ["\(p)-o1", "\(p)-c1"] + (self["\(p)-deux"] == "oui" ? ["\(p)-deux", "\(p)-o2", "\(p)-c2"] : []) }
        let own: [String] = switch kind {
        case "hours": days.sorted().flatMap { d in ["j\(d)"] + (self["j\(d)"] == "open" ? hours("j\(d)") : []) }
        case "exception": ["date", "etat"] + (self["etat"] == "open" ? ["ex-o1", "ex-c1"] : [])
        case "closure": ["etat"] + (self["etat"] == "temporary" ? ["du", "au"] : [])
        case "address": ["adresse", "cp", "demenage"]
        case "attribute": ["attribut", "valeur"]
        case "photo": ["usage"] + (self["usage"] == "gallery" ? ["droits", "publication", "personnes", "credit"] : [])
        case "new_place": ["nom", "ville", "adresse", "lien"]
        default: []
        }
        return own + ["texte"]
    }

    static func span(_ a: String, _ b: String) -> String { [a, b].map { Heure.minutes($0).map(Heure.label) ?? $0 }.joined(separator: " – ") }

    /// « On relit ? » : une ligne par réponse, avec les mots du site.
    func recap(_ f: ProposalForm) -> [(label: String, value: String)] {
        var out: [(String, String)] = []
        let add = { (label: String, value: String) in if !value.tidy.isEmpty { out.append((label, value.tidy)) } }
        let hours = { (p: String) in pairs(p).map { Self.span($0.0, $0.1) }.joined(separator: ", ") }
        switch kind {
        case "hours": for d in days.sorted() { add(Heure.jours[d].prefix(1).uppercased() + Heure.jours[d].dropFirst(), self["j\(d)"] == "open" ? hours("j\(d)") : f["day.\(self["j\(d)"])"]) }
        case "exception": add(f["date"], Jour.full(self["date"])); add(f["kind.hours"], self["etat"] == "open" ? hours("ex") : f["day.closed"])
        case "closure":
            add(f["kind.closure"], f["closure.\(self["etat"])"])
            if self["etat"] == "temporary" { for (k, label) in [("du", "closure.since"), ("au", "closure.until")] where !self[k].isEmpty { add(f[label], Jour.full(self[k])) } }
        case "address": add(f["address.new"], self["adresse"]); add(f["address.cp"], self["cp"]); add(f["address.moved"], f[self["demenage"] == "oui" ? "yes" : "no"])
        case "attribute": add(f["kind.attribute"], f.attributes.first { $0.id == self["attribut"] }?.label ?? ""); add(f["attribute.has"], f[self["valeur"]])
        case "photo": add(f["photo.use"], f[self["usage"] == "gallery" ? "photo.gallery" : "photo.proof"]); if self["usage"] == "gallery" { add(f["photo.credit"], self["credit"]) }
        case "new_place": for (k, label) in [("nom", "place.name"), ("ville", "place.city"), ("adresse", "place.address"), ("lien", "place.link")] { add(f[label], self[k]) }
        default: break
        }
        add(f[wordsLabel], self["texte"])
        return out
    }
    var wordsLabel: String { switch kind { case "closure": "closure.why"; case "new_place": "place.why"; case "other": "other.text"; default: "detail" } }
    var photoLabel: String { switch kind { case "new_place": "place.photo"; case "hours", "exception", "closure": "door"; default: "kind.photo" } }
}

// MARK: Une photo

enum PhotoPrep {
    /// Redessinée avant de partir, comme sur le site (src/scripts/photo.ts) : 1 600 px au plus, à l'endroit, sur fond blanc, en JPEG. Rien des
    /// réglages ni de la position de l'original ne suit : seuls les pixels sont repris. nil : illisible.
    static func jpeg(_ raw: Data, side: Int = 1600) -> Data? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as [CFString: Any]
        guard let source = CGImageSourceCreateWithData(raw as CFData, [kCGImageSourceShouldCache: false] as CFDictionary), let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let page = CGContext(data: nil, width: small.width, height: small.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let all = CGRect(x: 0, y: 0, width: small.width, height: small.height)
        page.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); page.fill(all)
        page.draw(small, in: all)
        let out = NSMutableData()
        guard let image = page.makeImage(), let file = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(file) ? out as Data : nil
    }
}
