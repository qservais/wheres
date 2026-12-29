import Foundation

// L'espace gérant, la revendication et la Gestion, sans interface. Le droit est vérifié par le site à chaque appel ; l'app n'en déduit aucun.
// Prouvé en ligne de commande (mobile/ios/tests/club-test.swift). Les écrans sont dans App/Manage/.

/// Un champ de formulaire. Une liste, pas un dictionnaire : le site lit des champs répétés (`jour`, `avec`).
typealias FormFields = [(String, String)]

// MARK: Horaires

/// Ce qui empêche d'envoyer, et le champ concerné, par son intitulé : la phrase s'affiche dessous, et l'écran y va. Sans champ, elle est en fin de page.
struct Fault: Equatable {
    let text: String
    var at: String?
    /// Chaque essai compte : la même erreur, touchée deux fois, ramène encore à son champ et se redit.
    private let essai = UUID()
    init(_ text: String, at: String? = nil) { self.text = text; self.at = at }
}

/// Un jour particulier : férié, congé, horaire d'exception. Rien n'est choisi d'avance, sauf la date du jour.
struct SpecialDay: Equatable {
    var day: String, closed: Bool?, slot = Slot(), note = ""
    init(day: String) { self.day = day }
    var problem: String? { closed == nil ? "Ouvert ou fermé ce jour-là\u{00A0}?" : closed == false ? Slot.problem([slot]) : nil }
    var fields: FormFields {
        [("section", "exception"), ("date", day)] + (closed == true ? [("closed", "on")] : [("opens", Slot.field(slot.opens)), ("closes", Slot.field(slot.closes))]) + (note.isEmpty ? [] : [("note", note)])
    }
}

/// Un créneau, en minutes. Une fermeture avant l'ouverture tombe le lendemain.
struct Slot: Hashable, Identifiable {
    var id = UUID()
    var opens = 8 * 60, closes = 18 * 60
    static func == (a: Slot, b: Slot) -> Bool { a.opens == b.opens && a.closes == b.closes }
    func hash(into h: inout Hasher) { h.combine(opens); h.combine(closes) }
    init(opens: Int = 8 * 60, closes: Int = 18 * 60) { self.opens = opens; self.closes = closes }
    init?(_ opens: String?, _ closes: String?) {
        guard let o = opens.flatMap(Heure.minutes), let c = closes.flatMap(Heure.minutes) else { return nil }
        self.init(opens: o, closes: c)
    }
    static func field(_ m: Int) -> String { String(format: "%02d:%02d", m / 60 % 24, m % 60) }
    var said: String { "\(Heure.label(opens))–\(Heure.label(closes))" }
    static func said(_ slots: [Slot]) -> String { slots.isEmpty ? "Fermé" : slots.map(\.said).joined(separator: ", ") }
    /// Ce qui empêche d'envoyer ; le site garde le dernier mot.
    static func problem(_ slots: [Slot]) -> String? {
        if slots.contains(where: { $0.opens == $0.closes }) { return "L’ouverture et la fermeture sont à la même heure." }
        let s = slots.sorted { $0.opens < $1.opens }
        if s.count > 1, zip(s, s.dropFirst()).contains(where: { $0.closes < $0.opens || $0.closes > $1.opens }) { return "Les deux créneaux se chevauchent." }
        return nil
    }
}

struct OwnerHome: Decodable, Equatable {
    struct Cafe: Decodable, Equatable, Identifiable { let id, name, address: String }
    struct Claim: Decodable, Equatable, Identifiable { let id, cafeId, cafeName, sentOn, status, statusLabel: String }
    let cafes: [Cafe]
    let claims: [Claim]
}

struct OwnerCafe: Decodable, Equatable {
    /// Une adresse web telle qu'on la lit : « cafe-exemple.be/fr ». Un numéro ou un pseudo reste tel quel.
    static func short(_ link: String) -> String { link.replacingOccurrences(of: "^https?://(www\\.)?|/$", with: "", options: .regularExpression) }
    struct Facts: Decodable, Equatable { let id, name, address: String; let website, phone, instagram, facebook: String?; let url: String }
    struct Pending: Decodable, Equatable { let name, address: String?; let photos: Int }
    struct Hours: Decodable, Equatable { let weekday: Int; let opens, closes: String }
    struct Special: Decodable, Equatable { let date: String; let closed: Bool; let opens, closes, note: String? }
    struct Review: Decodable, Equatable, Identifiable { let id, author, body: String; var reply: String? }
    let cafe: Facts
    let pending: Pending
    let hours: [Hours]
    let exceptions: [Special]
    private(set) var reviews: [Review]
    /// Réponse confirmée par le site : l'avis quitte « Avis sans réponse » tout de suite, même si la relecture n'aboutit pas.
    mutating func answered(_ id: String, _ text: String) { if let i = reviews.firstIndex(where: { $0.id == id }) { reviews[i].reply = text } }
    /// L'état lu, à renvoyer tel quel (`vu`) : le site refuse d'écraser autre chose. nil : un site qui ne le dit pas encore.
    struct Seen: Decodable, Equatable { let infos, hours: String }
    let seen: Seen?
    var week: Week { Week(hours) }
}
extension OwnerCafe {
    static func moved(_ news: [String]) -> String { "La fiche a changé depuis que tu l’as ouverte\u{00A0}: \(news.joined(separator: ", ")). Rien n’est parti. Ferme, relis la fiche, puis recommence." }
}
extension OwnerCafe.Special { var said: String { (closed ? "Fermé" : Slot(opens, closes)?.said ?? "Horaires à confirmer") + (note.flatMap { $0.isEmpty ? nil : ", \($0)" } ?? "") } }

/// La semaine d'un café. L'envoi la remplace entière : un jour oublié passerait pour fermé, elle part donc toujours avec ses sept jours.
struct Week: Equatable {
    /// nil : la fiche n'a pas encore d'horaires, et ce jour n'a pas été rempli. Ce n'est pas « fermé ».
    var days: [[Slot]?]
    init(_ hours: [OwnerCafe.Hours]) {
        days = (0..<7).map { d in hours.isEmpty ? nil : hours.filter { $0.weekday == d }.compactMap { Slot($0.opens, $0.closes) }.sorted { $0.opens < $1.opens } }
    }
    /// Le premier jour à revoir. Le site n'accepte que deux créneaux par jour : au-delà, l'app n'envoie rien plutôt que d'en perdre un.
    var faulty: (day: Int, why: String)? {
        for (d, slots) in days.enumerated() {
            guard let slots else { return (d, "Il manque \(Heure.jours[d])\u{00A0}: donne ses horaires, ou «\u{00A0}Fermé\u{00A0}».") }
            if slots.count > 2 { return (d, "\(Heure.jours[d].capitalized) a plus de deux créneaux\u{00A0}: garde-en deux.") }
            if let p = Slot.problem(slots) { return (d, "\(Heure.jours[d].capitalized)\u{00A0}: \(p.prefix(1).lowercased())\(p.dropFirst())") }
        }
        return nil
    }
    var problem: String? { faulty?.why }
    /// Vide tant que la semaine n'est pas complète et juste.
    var fields: FormFields {
        if problem != nil { return [] }
        return [("section", "hours")] + days.enumerated().flatMap { d, slots -> FormFields in
            let slots = (slots ?? []).sorted { $0.opens < $1.opens }
            return slots.isEmpty ? [("closed-\(d)", "on")] : slots.enumerated().flatMap { i, s in
                [("opens-\(d)\(i == 0 ? "" : "-2")", Slot.field(s.opens)), ("closes-\(d)\(i == 0 ? "" : "-2")", Slot.field(s.closes))]
            }
        }
    }
    func changed(_ day: Int, from old: Week) -> Bool { days[day] != old.days[day] }
    /// Ce qui a bougé en ligne depuis `old` ; nil : rien.
    func moved(since old: Week) -> String? {
        let news = (0..<7).filter { changed($0, from: old) }.map { "\(Heure.jours[$0]) (\(days[$0].map(Slot.said) ?? "sans horaires"))" }
        return news.isEmpty ? nil : OwnerCafe.moved(news)
    }
}

/// Les coordonnées : seul ce qui a changé part. Nom et adresse sont vérifiés avant d'être publiés.
struct OwnerInfos: Equatable {
    var phone, website, instagram, facebook, name, address: String
    init(_ c: OwnerCafe.Facts) { phone = c.phone ?? ""; website = c.website ?? ""; instagram = c.instagram ?? ""; facebook = c.facebook ?? ""; name = c.name; address = c.address }
    private static let all: [(String, String, KeyPath<OwnerInfos, String>)] = [("phone", "téléphone", \.phone), ("website", "site", \.website), ("instagram", "Instagram", \.instagram), ("facebook", "Facebook", \.facebook), ("name", "nom", \.name), ("address", "adresse", \.address)]
    /// Ce qui a bougé en ligne depuis `old` ; nil : rien.
    func moved(since old: OwnerInfos) -> String? {
        let news = Self.all.filter { self[keyPath: $0.2] != old[keyPath: $0.2] }.map { "\($0.1) (\(self[keyPath: $0.2].isEmpty ? "effacé" : self[keyPath: $0.2]))" }
        return news.isEmpty ? nil : OwnerCafe.moved(news)
    }
    func fields(since old: OwnerInfos) -> FormFields {
        let new = Self.all.compactMap { k, _, p -> (String, String)? in let v = self[keyPath: p].trimmingCharacters(in: .whitespacesAndNewlines); return v == old[keyPath: p] ? nil : (k, v) }
        return new.isEmpty ? [] : [("section", "infos")] + new
    }
    var problem: String? { [name, address].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty } ? "Le nom et l’adresse ne peuvent pas rester vides." : nil }
}

/// Un code du comptoir, tel que le client le montre : « K7MZ-3QXA ».
enum VoucherCode {
    static func clean(_ typed: String) -> String {
        let raw = String(typed.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
        return raw.count > 4 ? raw.prefix(4) + "-" + raw.dropFirst(4) : raw
    }
    static func isWhole(_ code: String) -> Bool { code.count == 9 }
}

// MARK: Revendication

struct ClaimState: Decodable, Equatable {
    struct Cafe: Decodable, Equatable { let id, name: String }
    struct Claim: Decodable, Equatable { let id, proEmail, proofType: String; let challengeToken: String?; let sentOn: String }
    enum State: String, Decodable { case none, pending, manager }
    let cafe: Cafe
    /// Le site officiel du café, seule voie de la preuve par le domaine.
    let domain: String?
    let email: String
    let state: State
    let claim: Claim?
}
enum ClaimProof: String, CaseIterable {
    case domain = "domain_challenge", phone = "phone_callback", document
    static func offered(_ s: ClaimState) -> [ClaimProof] { allCases.filter { $0 != .domain || s.domain != nil } }
}

// MARK: Gestion

struct GestionQueue: Decodable, Equatable {
    struct Choice: Decodable, Hashable { let id, label: String }
    struct Filters: Decodable, Equatable { let statut, type: [Choice]; let ville: [String]; let cafe: [Choice] }
    struct Reopen: Decodable, Equatable { let cafe: String; let until, id: String? }
    struct Item: Decodable, Equatable, Identifiable {
        let id, name: String
        let city: String?
        let kindLabel, statusLabel, says: String
        let reports: Int
        let conflict, photo, late: Bool
        let receivedAt: String
    }
    let total: Int
    let reopen: [Reopen]
    let filters: Filters
    let contributions: [Item]
}

struct GestionHistory: Decodable, Equatable {
    struct Line: Decodable, Equatable { let id, action, name, kindLabel, by, at: String }
    var decisions: [Line]
    var next: Int?
}

struct GestionCase: Decodable, Equatable {
    struct Hours: Decodable, Equatable { let weekday: Int; let opens, closes: String }
    struct Cafe: Decodable, Equatable { let id, name, address: String; let postalCode: String?; let status, city, url: String; let hours: [Hours] }
    struct Author: Decodable, Equatable { let accepted: Int }
    struct Row: Decodable, Equatable { let label, before, after: String; let changed: Bool }
    struct Near: Decodable, Equatable { let name, address, url: String }
    struct Twin: Decodable, Equatable, Identifiable { let id: String; let same, open: Bool; let says, at: String; let photo: String? }
    struct Done: Decodable, Equatable { let action, by, at: String }
    enum Act: String, Decodable { case review, accept, correct, refuse, duplicate, undo, reopen }
    struct Decision: Decodable, Equatable {
        /// Vrai : connexion de plus de 24 h, aucune décision ne passe.
        let confirm: Bool
        let blocked, warning: String?
        let managerMustKnow: Bool
        let undoNote: String?
        let actions: [Act]
        private enum K: String, CodingKey { case confirm, blocked, warning, managerMustKnow, undoNote, actions }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            confirm = try c.decode(Bool.self, forKey: .confirm); managerMustKnow = try c.decode(Bool.self, forKey: .managerMustKnow)
            blocked = try c.decodeIfPresent(String.self, forKey: .blocked); warning = try c.decodeIfPresent(String.self, forKey: .warning); undoNote = try c.decodeIfPresent(String.self, forKey: .undoNote)
            actions = try c.decode([String].self, forKey: .actions).compactMap(Act.init) // une action que cette version ne connaît pas se fait sur le site
        }
    }
    /// Ce que le membre a proposé, dans la forme du site (Payload, src/domain/contributions.ts).
    struct Value: Decodable, Equatable {
        struct Hours: Decodable, Equatable { let opens, closes: String }
        let kind: String
        var days: [String: [Hours]?]?
        var date: String?, closed: Bool?, opens: String?, closes: String?
        var state: String?, from: String?, to: String?
        var address: String?, postalCode: String?, moved: Bool?
        var attribute: String?, value: String?
        var use: String?, credit: String?, link: String?, text: String?
    }
    let id, name, kindLabel, status, statusLabel, receivedAt: String
    let cafe: Cafe?
    let author: Author?
    let photo: String?
    let stale: Bool
    let says: String?
    let rows: [Row]
    let text: String?
    let value: Value
    let near: [Near]
    let twins: [Twin]
    let history: [Done]
    let source, memberReason: String?
    let decision: Decision
    let next: String?
    var isOpen: Bool { ["pending", "review"].contains(status) }
}

/// Une décision en cours d'écriture : ce que chaque action exige, et ce qui part.
struct GestionVerdict: Equatable {
    let act: GestionCase.Act
    let about: GestionCase
    var source = "", reason = "", keep: String?, managerKnows = false
    /// Les signalements identiques, réglés du même coup. Rien n'est coché d'avance.
    var twins: Set<String> = []
    var fix: Correction
    init(_ act: GestionCase.Act, _ about: GestionCase) { self.act = act; self.about = about; fix = Correction(about) }
    /// La même décision, reprise sur la proposition relue : ce qui était écrit reste, sauf ce que la relecture a rendu faux.
    func again(_ now: GestionCase) -> GestionVerdict {
        var v = GestionVerdict(act, now)
        let known = Set(now.twins.map(\.id))
        v.source = source; v.reason = reason; v.managerKnows = managerKnows; v.twins = twins.intersection(known); v.keep = keep.flatMap { known.contains($0) ? $0 : nil }
        if now.value == about.value, now.cafe == about.cafe { v.fix = fix }
        return v
    }

    /// Quelque chose est écrit ou coché. Repris après une reconnexion, le texte compte encore.
    var touched: Bool { self != GestionVerdict(act, about) }
    /// Prendre cette autre décision ferait perdre ce qui est écrit : on demande d'abord.
    func lost(to other: GestionCase.Act) -> Bool { touched && other != act }
    var needsSource: Bool { act == .accept || act == .correct }
    var needsManager: Bool { about.decision.managerMustKnow && (needsSource || act == .undo && about.value.kind != "photo") }
    var openTwins: [GestionCase.Twin] { needsSource || act == .refuse ? about.twins.filter(\.open) : [] }
    static let askSource = "Comment as-tu vérifié\u{00A0}?", askReason = "Pourquoi\u{00A0}? Le membre le lira.", askManager = "Le gérant de cette fiche est prévenu."
    /// Ce qui manque, et le champ où le dire.
    var faulty: (why: String, at: String?)? {
        let empty = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if act == .correct, let p = fix.problem { return (p, nil) }
        if needsSource, empty(source) { return ("Dis comment tu as vérifié.", Self.askSource) }
        if act == .refuse, empty(reason) { return ("Donne une raison\u{00A0}: le membre la lira.", Self.askReason) }
        if act == .duplicate, keep == nil { return ("Choisis la proposition à garder.", nil) }
        if needsManager, !managerKnows { return ("Confirme que le gérant est prévenu.", Self.askManager) }
        return nil
    }
    var problem: String? { faulty?.why }
    var fields: FormFields {
        let trim = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        var f: FormFields = [("id", about.id), ("action", act.rawValue)]
        if act == .correct { f += fix.fields }
        if needsSource { f.append(("source", trim(source))) }
        if act == .refuse || act == .undo, !trim(reason).isEmpty { f.append(("raison", trim(reason))) }
        if act == .duplicate, let keep { f.append(("de", keep)) }
        if needsManager, managerKnows { f.append(("gerant", "oui")) }
        return f + openTwins.filter { twins.contains($0.id) }.map { ("avec", $0.id) }
    }
}

/// La valeur que la rédaction corrige avant de publier : elle part de ce que le membre a proposé, aux noms de champs du site (ContribFields.astro).
struct Correction: Equatable {
    let kind: String
    /// Les jours concernés ; vide : fermé ce jour-là.
    var days: [Int: [Slot]] = [:]
    /// Les horaires de la fiche, pour un jour qu'on ajoute.
    private(set) var known: [Int: [Slot]] = [:]
    /// Le membre sait que c'est faux, pas ce qui est juste : à remplir avant d'envoyer.
    var unknown: Set<Int> = []
    var date = "", closed: Bool?, slot = Slot()
    var state = "", from: String?, to: String?, text = ""
    var address = "", postalCode = "", moved: Bool?
    let attribute: String
    var value = "", credit = ""

    init(_ c: GestionCase) {
        let v = c.value
        kind = v.kind; attribute = v.attribute ?? ""
        for h in c.cafe?.hours ?? [] { if let s = Slot(h.opens, h.closes) { known[h.weekday, default: []].append(s) } }
        for (k, slots) in v.days ?? [:] {
            guard let d = Int(k), 0...6 ~= d else { continue }
            if let slots { days[d] = slots.compactMap { Slot($0.opens, $0.closes) } } else { days[d] = known[d] ?? []; unknown.insert(d) }
        }
        date = v.date ?? ""; closed = v.closed; slot = Slot(v.opens, v.closes) ?? Slot()
        state = v.state ?? ""; from = v.from; to = v.to; text = v.text ?? ""
        address = v.address ?? ""; postalCode = v.postalCode ?? ""; moved = v.moved
        value = v.value ?? ""; credit = v.credit ?? ""
    }
    mutating func set(_ day: Int, _ slots: [Slot]) { days[day] = slots; unknown.remove(day) }

    var problem: String? {
        switch kind {
        case "hours":
            if days.isEmpty { return "Choisis au moins un jour." }
            if let d = unknown.min() { return "Donne les horaires de \(Heure.jours[d])." }
            for d in days.keys.sorted() {
                if days[d]!.count > 2 { return "\(Heure.jours[d].capitalized) a plus de deux créneaux." }
                if let p = Slot.problem(days[d]!) { return "\(Heure.jours[d].capitalized)\u{00A0}: \(p.prefix(1).lowercased())\(p.dropFirst())" }
            }
        case "exception":
            if Heure.date(date) == nil { return "Choisis la date." }
            if closed == nil { return "Ouvert ou fermé ce jour-là\u{00A0}?" }
            if closed == false { return Slot.problem([slot]) }
        case "closure":
            if state.isEmpty { return "Choisis ce qui se passe." }
            if state == "temporary", let from, let to, to < from { return "La fin tombe avant le début." }
            if state == "permanent", text.trimmingCharacters(in: .whitespacesAndNewlines).count < 5 { return "Dis pourquoi le café est fermé pour de bon." }
        case "address":
            if address.trimmingCharacters(in: .whitespaces).count < 4 { return "Écris l’adresse." }
            if moved == nil { return "Le café a-t-il déménagé\u{00A0}?" }
        case "attribute": if value.isEmpty { return "Choisis une réponse." }
        case "photo": if credit.trimmingCharacters(in: .whitespaces).isEmpty { return "Écris le crédit de la photo." }
        default: break
        }
        return nil
    }
    var fields: FormFields {
        switch kind {
        case "hours":
            return days.keys.sorted().flatMap { d -> FormFields in
                let s = days[d]!.sorted { $0.opens < $1.opens }
                var f: FormFields = [("jour", "\(d)"), ("j\(d)", s.isEmpty ? "closed" : "open")]
                for (i, x) in s.prefix(2).enumerated() { f += [("j\(d)-o\(i + 1)", Slot.field(x.opens)), ("j\(d)-c\(i + 1)", Slot.field(x.closes))] }
                return s.count > 1 ? f + [("j\(d)-deux", "oui")] : f
            }
        case "exception": return [("date", date), ("etat", closed == true ? "closed" : "open")] + (closed == true ? [] : [("ex-o1", Slot.field(slot.opens)), ("ex-c1", Slot.field(slot.closes))])
        case "closure": return [("etat", state)] + (state == "temporary" ? [("du", from ?? ""), ("au", to ?? "")] : []) + (text.isEmpty ? [] : [("texte", text)])
        case "address": return [("adresse", address), ("cp", postalCode), ("demenage", moved == true ? "oui" : "non")]
        case "attribute": return [("attribut", attribute), ("valeur", value)]
        case "photo": return [("credit", credit)]
        default: return []
        }
    }
}

/// Les dates du site (ISO, UTC), à l'heure de Bruxelles : « 27 décembre, 14 h 05 ».
enum Moment {
    static func said(_ iso: String, now: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let d = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return Heure.date(iso).map { Heure.day($0, now: now) } ?? iso }
        let c = Cafe.calendar.dateComponents([.hour, .minute], from: d)
        return "\(Heure.day(d, now: now)), \(Heure.label(c.hour! * 60 + c.minute!))"
    }
}
