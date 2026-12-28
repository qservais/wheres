import Foundation

// Moi, sans interface : ce que répondent les lectures privées du site (docs/api-mobile.md) et ce qu'on en dit. En mémoire seulement.
// Prouvé en ligne de commande (mobile/ios/tests/me-test.swift). Les écrans sont dans App/Me/.

struct Me: Decodable, Equatable {
    struct Counts: Decodable, Equatable { let toVisit, friendRequests, gestion: Int }
    let name, initial: String
    let woffees: Int
    /// nil : le profil est privé.
    let profileUrl: String?
    let manager, admin: Bool
    let counts: Counts
}

struct Friends: Decodable, Equatable {
    struct Request: Decodable, Equatable, Identifiable { let id, name: String; let url: String? }
    struct Seen: Decodable, Hashable { let name, url, week: String }
    struct Friend: Decodable, Equatable, Identifiable {
        let id, name: String
        let url: String?
        /// nil : l'un des deux cache ses passages.
        let cafes: Int?
        let last: [Seen]
    }
    struct Rank: Decodable, Equatable { let rank: Int; let name: String; let cafes: Int; let me: Bool }
    let handle, shareUrl: String?
    let hidesVisits: Bool
    let sees: String
    let incoming, outgoing: [Request]
    let friends: [Friend]
    let board: [Rank]
}

struct Contributions: Decodable, Equatable {
    struct Said: Decodable, Equatable { let title, body: String }
    struct Item: Decodable, Equatable, Identifiable {
        let id, day, name: String
        let url: String?
        let kindLabel, status, statusLabel: String
        let message: Said?
        let canWithdraw: Bool
        var decided: Bool { ["accepted", "refused", "duplicate"].contains(status) }
        var open: Bool { ["pending", "review"].contains(status) }
        /// Le titre du groupe dit déjà « En attente » ou « Validées » ; tout autre état, « À vérifier » compris, s'écrit sur la ligne.
        var saysStatus: Bool { !["pending", "accepted"].contains(status) }
    }
    let contributions: [Item]
    /// Par état, dans l'ordre où l'on s'en soucie ; un état inconnu se range avec ce qui est refermé.
    var groups: [(title: String, items: [Item])] {
        [("En attente", contributions.filter(\.open)), ("Validées", contributions.filter { $0.status == "accepted" }), ("Refermées", contributions.filter { !$0.open && $0.status != "accepted" })].filter { !$0.1.isEmpty }
    }

    /// Une réponse de la rédaction à montrer dans Moi : la proposition a moins de deux semaines, donc la réponse aussi.
    /// shortcut: l'API ne date pas la décision ; une vieille proposition décidée hier n'est dite que dans la liste, jusqu'à ce qu'elle porte `decidedAt`.
    func news(now: Date) -> Item? {
        contributions.first { c in c.decided && c.message != nil && (Heure.date(c.day).map { now.timeIntervalSince($0) < 14 * 86400 } ?? false) }
    }
    /// « 1 en attente, 2 traitées »
    var detail: String? {
        let open = contributions.filter(\.open).count, done = contributions.filter(\.decided).count
        let said = [open == 0 ? nil : "\(open) en attente", done == 0 ? nil : done == 1 ? "1 traitée" : "\(done) traitées"].compactMap { $0 }
        return said.isEmpty ? nil : said.joined(separator: ", ")
    }
}

struct Releve: Decodable, Equatable {
    struct Line: Decodable, Equatable { let day, label: String; let amount, balance: Int }
    let woffees: Int
    let entries: [Line]
    static func figure(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "fr_BE"))) }
    static func said(_ n: Int) -> String { figure(n) + (abs(n) <= 1 ? " woffee" : " woffees") }
    /// « + 30 », « − 130 » : le signe se lit, la couleur n'y est pour rien.
    static func signed(_ n: Int) -> String { (n < 0 ? "\u{2212}" : "+") + "\u{202F}" + figure(abs(n)) }
}

struct Reglages: Decodable, Equatable {
    struct Device: Decodable, Equatable { let dhab, manies, pres: Bool; let dhabSince: String? }
    struct Blocked: Decodable, Equatable, Identifiable { let id, name, since: String }
    let handle: String?
    let publicName: String?
    let lang: String
    let profilePublic, rankingOptIn, friendsHideVisits, emailRecap, visitQuestions: Bool
    let device: Device
    let blocked: [Blocked]
}

struct Favoris: Decodable, Equatable {
    struct Item: Decodable, Equatable, Identifiable {
        let id, slug, name, citySlug, cityName, countrySlug, address, cafeStatus: String
        var route: CafeRoute { CafeRoute(city: citySlug, slug: slug) }
    }
    struct Row: Equatable, Identifiable {
        let item: Item
        /// nil : il n'est plus dans la liste du guide (fermé pour de bon), ou elle n'est pas chargée.
        let cafe: Cafe?
        var id: String { item.id }
        /// Fermé pour de bon, d'après le guide ou la liste du membre.
        var closed: Bool { item.cafeStatus == "closed" || cafe?.status == "closed" }
        static func == (a: Row, b: Row) -> Bool { a.item == b.item && a.cafe?.id == b.cafe?.id }
    }
    let toVisit: [Item]
    let visited: [Item]

    /// Ouverts d'abord, puis la prochaine ouverture, le plus proche à égalité (la règle d'Accueil) ; hors du guide, à la fin.
    func rows(_ cafes: [Cafe], now: Date, meters: (Cafe) -> Double?) -> [Row] {
        let mine = Dictionary(toVisit.map { ($0.id, $0) }) { a, _ in a }
        let known = Feed.sorted(cafes.filter { mine[$0.id] != nil }, now: now, meters: meters), ids = Set(known.map(\.id))
        return known.map { Row(item: mine[$0.id]!, cafe: $0) } + toVisit.filter { !ids.contains($0.id) }.map { Row(item: $0, cafe: nil) }
    }
    static func title(_ n: Int) -> String { n == 0 ? "Aucun café ne t’attend" : n == 1 ? "1 café t’attend" : "\(n) cafés t’attendent" }
}

/// Une réponse du site à une lecture privée. Seul un 200 qui le dit vaut déconnexion ; tout le reste est une panne.
enum MeAnswer<T: Decodable> {
    case silent, failed, guest, data(T)
    /// `guests` : la lecture a aussi un contenu sans compte (la Boutique).
    init(_ answer: (status: Int, body: [String: Any])?, guests: Bool = false) {
        guard let answer else { self = .silent; return }
        guard answer.status == 200, let signedIn = answer.body["signedIn"] as? Bool else { self = .failed; return }
        guard signedIn || guests else { self = .guest; return }
        if JSONSerialization.isValidJSONObject(answer.body), let data = try? JSONSerialization.data(withJSONObject: answer.body), let read = try? JSONDecoder().decode(T.self, from: data) { self = .data(read) } else { self = .failed }
    }
}

/// Les gestes entre amis (POST /api/friends/), et la phrase du site pour chacun (profil/amis.astro).
enum FriendAct: String {
    case request, accept, drop, block
    /// `name` : le pseudo concerné. La demande ne dit jamais si le pseudo existe.
    static func said(_ answer: (status: Int, body: [String: Any])?, name: String) -> (ok: Bool, text: String) {
        guard let answer else { return (false, "Le service ne répond pas. Regarde ta liste avant de recommencer.") }
        switch answer.status {
        case 200:
            switch answer.body["ok"] as? String {
            case "envoyee": return (true, "Demande envoyée à \(name). Si ce pseudo existe, sa réponse arrive ici.")
            case "amis": return (true, "\(name) et toi êtes amis.")
            case "annulee": return (true, "Demande annulée.")
            case "refusee": return (true, "Demande refusée. Rien n’est dit à son auteur.")
            case "retire": return (true, "Retiré de tes amis. Rien ne lui est dit.")
            case "bloque": return (true, "Membre bloqué. Rien ne lui est dit.")
            default: return (false, "Impossible pour le moment. Réessaie.")
            }
        case 401: return (false, "Reconnecte-toi pour continuer.")
        case 404, 422: return (false, answer.body["message"] as? String ?? "Impossible pour le moment. Réessaie.")
        default: return (false, "Impossible pour le moment. Réessaie.")
        }
    }
}

/// Retirer d'« À visiter », ou annuler : la route du site bascule. Si elle répond l'inverse de ce qu'on voulait (l'autre appareil était passé avant),
/// une seule bascule de plus remet les choses en place.
enum Bascule {
    enum Next: Equatable { case done, again, signIn, failed, unknown }
    static func next(wanted: Bool, status: Int?, favorite: Bool?, tries: Int) -> Next {
        guard let status, status < 500 else { return .unknown } // l'écriture a pu avoir lieu : relire
        if status == 401 { return .signIn }
        guard status == 200, let favorite else { return .failed }
        return favorite == wanted ? .done : tries < 2 ? .again : .unknown
    }
}
