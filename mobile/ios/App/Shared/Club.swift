import Foundation

// Membres, classement et villes, sans interface : ce que répond le site (docs/api-mobile.md) et ce qu'on en dit. En mémoire seulement.
// Prouvé en ligne de commande (mobile/ios/tests/club-test.swift). Les écrans sont dans App/Club/.

func decoded<Value: Decodable>(_ body: [String: Any]) -> Value? {
    guard JSONSerialization.isValidJSONObject(body), let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
    return try? JSONDecoder().decode(Value.self, from: data)
}

/// Ce qu'une réponse du site change à l'écran. Le statut d'abord : les refus des gardes arrivent en texte simple, ou sans corps.
enum Lu: Equatable {
    /// À lire (200), ou une panne : Heard fait la différence.
    case heard
    case guest
    /// Privé, inconnu, ou sans droit : le site ne dit pas lequel, l'app non plus.
    case absent
    init(status: Int) { self = switch status { case 401: .guest; case 403, 404: .absent; default: .heard } }
}

/// Ce que le site a fait d'un envoi. `unknown` : il a pu aboutir ; on relit, on n'annonce rien et on ne renvoie rien de soi-même.
enum Sent: Equatable {
    case done, refused(String), signIn, confirm(String), unknown
    init(_ answer: SiteAnswer?) {
        guard let answer, answer.status < 500 else { self = .unknown; return }
        let error = answer.body["error"] as? String, message = answer.body["message"] as? String
        switch answer.status {
        case 200..<300: self = .done
        case 401: self = .signIn
        case 403 where error == "confirmer": self = .confirm(message ?? "Reconnecte-toi avant de continuer.")
        case 403 where error == nil: self = .refused("Tu n’as pas le droit de faire ça avec ce compte.")
        case 429: self = .refused("Trop d’essais d’affilée. Attends une minute, puis réessaie.")
        default: self = .refused(message ?? error.flatMap { $0 == "not_found" ? nil : $0 } ?? "Impossible pour le moment. Réessaie.")
        }
    }
    static let lost = "Le service ne répond pas. L’envoi a peut-être abouti\u{00A0}: vérifie avant de recommencer."
}

extension Passport {
    /// Pour la tête de Moi : les derniers stickers collés. Un sticker gagné mais pas encore découvert ne se montre pas ici.
    var latest: [Sticker] { Array(stickers.filter { $0.seen && $0.art != nil }.sorted { ($0.awardedOn ?? "") > ($1.awardedOn ?? "") }.prefix(3)) }
}

/// La page publique d'un membre (GET /api/members/{pseudo}/), et où en est l'amitié pour qui la lit.
struct ClubMember: Decodable, Equatable {
    struct Friend: Decodable, Equatable {
        enum State: String, Decodable { case me = "self", none, out, `in`, friends, blocked }
        let state: State
        /// Seulement pour une demande reçue.
        let id: String?
    }
    struct Crown: Decodable, Equatable { let name, address, cityName, url: String; let art: String? }
    struct Visa: Decodable, Equatable { let slug, name, countryName: String; let cafes: Int; let complete: Bool; let stamp: String? }
    struct Sticker: Decodable, Equatable { let id, name, description, family: String; let art: String? }
    struct Stamp: Decodable, Equatable { let name, url: String }
    struct Review: Decodable, Equatable { let id, body, month: String; let cafe: Stamp }
    let handle: String
    let rank: Int?
    let cafes, stickerCount: Int
    /// nil : invité.
    let friend: Friend?
    /// Ce que chacun voit de l'autre une fois amis : à lire avant de demander.
    let sees: String
    let crowns: [Crown]
    let visas: [Visa]
    let stickers: [Sticker]
    let stamps: [Stamp]
    let reviews: [Review]
}

/// GET /api/me/crowns/ : mes couronnes, profil public ou non.
struct MyCrowns: Decodable, Equatable {
    /// Faux : sans pseudo, ou ni profil public ni classement. On ne peut pas en porter.
    let listed: Bool
    let hasHandle: Bool
    let crowns: [ClubMember.Crown]
    /// Ce qui manque pour en porter une, quand `listed` est faux. Le pseudo d'abord : le reste en dépend.
    var missing: String { hasHandle ? "Pour porter une couronne, participe au classement ou rends ton profil public." : "Choisis un pseudo dans les réglages pour participer." }
}

/// GET /api/leaderboard/ : une vue à la fois.
struct Ranking: Decodable, Equatable {
    struct City: Decodable, Equatable { let slug, name: String }
    struct Row: Decodable, Equatable { let rank: Int; let handle: String; let cafes, woffees: Int; let url: String?; let me: Bool }
    struct Next: Decodable, Equatable { let handle: String; let cafes: Int; let passes: Bool }
    struct Mine: Decodable, Equatable { let rank: Int?; let cafes, woffees: Int; let rankingOptIn: Bool; let next: Next? }
    let cities: [City]
    let rows: [Row]
    let me: Mine?
}
extension Ranking.Next {
    /// Sans point final : c'est aussi un grand titre.
    var said: String { "\(cafes == 1 ? "Plus qu’un\u{00A0}café" : "Plus que \(plural(cafes, "café", "cafés"))") pour \(passes ? "passer devant" : "rejoindre") \(handle)" }
}

/// GET /api/cities/{ville}.json : public.
struct CityGuide: Decodable, Equatable {
    struct Link: Decodable, Equatable { let name, url: String }
    struct Question: Decodable, Equatable { let q, a: String; let links: [Link]? }
    struct Hours: Decodable, Equatable { let day: String; let slots: [String] }
    struct Stop: Decodable, Equatable, Identifiable { let id, name, fact: String; let note: String?; let hours: [Hours]? }
    struct Page: Decodable, Equatable {
        enum Kind: String, Decodable { case cafes, quartier }
        let kind: Kind
        let slug, url, label, title, intro: String
        /// La longueur du tour, dans l'ordre de marche ; nil hors quartier.
        let tourMeters: Double?
        let sticker: String?
        let faq: [Question]
        let cafes: [Stop]
        var path: String { "\(kind.rawValue)/\(slug)" }
    }
    let slug, name, countryName, url: String
    let cafeCount: Int
    let intro, method: [String]
    let faq: [Question]
    let pages: [Page]
    func pages(_ kind: Page.Kind) -> [Page] { pages.filter { $0.kind == kind } }
    /// Les cafés de la ville déjà vus, comptés dans le guide comme ceux de ses quartiers : jamais dans la liste de l'Accueil, qui peut être vide ou d'un autre jour.
    /// shortcut: un café qu'aucune page du guide ne cite n'est pas compté ; donner au guide la liste entière des cafés si cela arrive.
    func visited(_ seen: Set<String>) -> Int { seen.intersection(pages.flatMap(\.cafes).map(\.id)).count }
}

/// « Ouverts aujourd'hui », calculé sur le téléphone avec la règle de la fiche (Cafe.slots, Cafe.status), comme dayLine (src/lib/open-status.ts).
enum OpenDay {
    enum Group: Int, CaseIterable {
        case now, later, open, unsure, closed
        /// `saved` : la liste vient du téléphone. L'heure se lit, le présent ne s'affirme pas.
        func title(saved: Bool) -> String { switch self { case .now: saved ? "Ouverts selon l’horaire" : "Ouverts maintenant"; case .later: "Ouvrent plus tard"; case .open: "Ouverts"; case .unsure: "Horaires à confirmer"; case .closed: saved ? "Fermés selon l’horaire" : "Fermés" } }
    }
    struct Row: Identifiable { let cafe: Cafe; let group: Group; let text: String; var id: String { cafe.id } }

    static func row(_ cafe: Cafe, on day: Date, now: Date) -> Row {
        let status = cafe.status(at: now)
        if status.state == .tempClosed { return Row(cafe: cafe, group: .closed, text: status.lead) }
        let cal = cafe.calendar, key = Heure.key(day, in: cal), silent = Feries.name(day, country: cafe.countrySlug, in: cal) != nil && (cafe.exceptions ?? []).allSatisfy { $0.date != key } && (cafe.hours ?? []).contains { $0.weekday == Heure.weekday(day, in: cal) }
        let slots = silent ? nil : cafe.slots(on: day), hours = (slots ?? []).map { "\(Heure.label($0.0))–\(Heure.label($0.1))" }.joined(separator: ", ")
        if key == Heure.key(now, in: cal) {
            let min = cafe.clock(at: now)
            if status.isOpen { return Row(cafe: cafe, group: .now, text: [status.state == .soon ? nil : status.lead, status.rest].compactMap { $0 }.joined(separator: " ")) }
            if let next = slots?.first(where: { $0.0 > min }) { return Row(cafe: cafe, group: .later, text: "Ouvre à \(Heure.label(next.0))") }
            if slots == nil || status.state == .unsure { return Row(cafe: cafe, group: .unsure, text: "") } // la nuit qui suit un férié non confirmé aussi
            return Row(cafe: cafe, group: .closed, text: slots!.isEmpty ? "Fermé aujourd’hui" : "Fermé pour aujourd’hui")
        }
        return slots == nil ? Row(cafe: cafe, group: .unsure, text: "") : Row(cafe: cafe, group: hours.isEmpty ? .closed : .open, text: hours)
    }
    static func groups(_ cafes: [Cafe], on day: Date, now: Date) -> [(group: Group, rows: [Row])] {
        let rows = cafes.filter { $0.status != "closed" }.map { row($0, on: day, now: now) }.sorted { $0.cafe.name.localizedStandardCompare($1.cafe.name) == .orderedAscending }
        return Group.allCases.compactMap { g in let r = rows.filter { $0.group == g }; return r.isEmpty ? nil : (g, r) }
    }
    /// Aujourd'hui, les six jours suivants, puis les jours fériés des soixante jours à venir (dayChoices, src/lib/open-status.ts).
    static func days(from now: Date, country: String = "belgique", in calendar: Calendar = Cafe.calendar) -> [Date] {
        (0...60).compactMap { n in calendar.date(byAdding: .day, value: n, to: now).flatMap { n < 7 || Feries.name($0, country: country, in: calendar) != nil ? $0 : nil } }
    }
}

/// Les jours fériés légaux, comme src/lib/jours-feries.ts : la liste du site ne les annonce qu'à trente jours. Un pays sans liste
/// n'en a aucun : on n'en invente pas.
enum Feries {
    static func name(_ date: Date, country: String, in calendar: Calendar = Cafe.calendar) -> String? {
        let c = calendar.dateComponents([.year, .month, .day], from: date), year = c.year!, dutch = country == "pays-bas"
        guard dutch || country == "belgique" else { return nil }
        if dutch {
            switch (c.month!, c.day!) {
            case (1, 1): return "Nouvel An"
            case (4, 26) where calendar.component(.weekday, from: date) == 7, (4, 27) where calendar.component(.weekday, from: date) != 1: return "Fête du Roi" // avancée au samedi quand le 27 est un dimanche
            case (5, 5): return "Fête de la Libération"
            case (12, 25): return "Noël"
            case (12, 26): return "Lendemain de Noël"
            default: break
            }
        } else {
        switch (c.month!, c.day!) {
        case (1, 1): return "Nouvel An"
        case (5, 1): return "Fête du Travail"
        case (7, 21): return "Fête nationale"
        case (8, 15): return "Assomption"
        case (11, 1): return "Toussaint"
        case (11, 11): return "Armistice"
        case (12, 25): return "Noël"
        default: break
        }
        }
        // Pâques par l'algorithme de Meeus.
        let a = year % 19, b = year / 100, d = year % 100, h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (d / 4) - h - d % 4) % 7, m = (a + 11 * h + 22 * l) / 451, n = h + l - 7 * m + 114
        let easter = Heure.date("\(year)-\(n / 31)-\(n % 31 + 1)")!, key = Heure.key(date, in: calendar)
        return [1: "Lundi de Pâques", 39: "Ascension", 50: "Lundi de Pentecôte"].first { Heure.key(Cafe.calendar.date(byAdding: .day, value: $0.key, to: easter)!) == key }?.value
    }
}

/// Ce que « Commencer » dit avant un Coffee Tour (tourWarning, src/lib/open-status.ts) ; nil si rien n'empêche de le finir aujourd'hui.
enum TourStart {
    static func warning(_ cafes: [Cafe], seen: Set<String>, now: Date) -> String? {
        let left = cafes.filter { !seen.contains($0.id) }, closed = left.filter { OpenDay.row($0, on: now, now: now).group == .closed }.count
        if closed == 0 { return nil }
        if closed < left.count { return (closed > 1 ? "\(closed) adresses du tour sont fermées" : "Une adresse du tour est fermée") + " pour aujourd’hui. Tu peux commencer et finir une autre fois." }
        return closed > 1 ? "Toutes les adresses qui te restent sont fermées pour aujourd’hui. Tu peux commencer et les visiter une autre fois." : "L’adresse qui te reste est fermée pour aujourd’hui. Tu peux commencer et la visiter une autre fois."
    }
    /// « 850 m », « 1,2 km »
    static func length(_ meters: Double) -> String { meters < 1000 ? "\(Int((meters / 10).rounded()) * 10)\u{00A0}m" : String(format: "%.1f\u{00A0}km", meters / 1000).replacingOccurrences(of: ".", with: ",") }
}
