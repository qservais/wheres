import Foundation

// Ce que la planche imprime, sans interface (mobile/ios/tests/planche-test.swift). L'album est tiré d'avance : chaque objectif public y a sa place,
// et le sticker gagné prend exactement celle de son dessin pâle.

/// La planche d'un membre : ses familles, dans l'ordre où elles se lisent. Un secret n'y entre qu'une fois obtenu et révélé.
struct PlancheAlbum: Equatable {
    /// Combien de places sont prises, sur combien.
    struct Tally: Equatable { let held: Int, all: Int }
    struct Family: Equatable, Identifiable { let id: String, title: String, slots: [Passport.Slot], tally: Tally? }

    let families: [Family]
    /// Le dernier collé : celui qui passe la couture, en tête.
    let newest: Passport.Sticker?
    /// Aucun sticker collé : la planche est vierge.
    let blank: Bool
    /// Il reste un objectif à gagner.
    let open: Bool
    /// L'objectif public le plus avancé : c'est lui que « À gagner » montre en tête. nil : plus rien à gagner, ou aucun objectif chiffré.
    let nearest: Passport.Goal?

    /// `stickers` : ceux qui sont déjà collés (PassportModel.stickers). Un gain qui attend sa révélation n'est ni dans la feuille, ni dans les places.
    init(_ passport: Passport, stickers: [Passport.Sticker]) {
        let held = Set(passport.stickers.map(\.id)).union(stickers.map(\.id))
        let goals = passport.goals.filter { !held.contains($0.id) && !Self.isSecret(family: $0.family, art: $0.art) }
        let slots = stickers.map(Passport.Slot.held) + goals.map(Passport.Slot.toWin)
        let sorted = Dictionary(grouping: slots, by: Self.family)
        families = Self.order.compactMap { id, title in
            guard let some = sorted[id], !some.isEmpty else { return nil }
            let won = some.filter(\.isHeld).count
            return Family(id: id, title: title, slots: some.sorted(by: Self.before), tally: Self.uncounted.contains(id) ? nil : Tally(held: won, all: some.count))
        }
        newest = Self.newest(stickers)
        blank = stickers.isEmpty
        open = !goals.isEmpty
        nearest = Self.nearest(goals)
    }

    /// Une famille garde son compte, quoi qu'on en montre.
    func shown(_ view: BoardView) -> [Family] {
        guard view != .all else { return families }
        return families.compactMap { f in
            let some = f.slots.filter { $0.isHeld == (view == .held) }
            return some.isEmpty ? nil : Family(id: f.id, title: f.title, slots: some, tally: f.tally)
        }
    }

    // MARK: La composition

    /// Une rangée : le rang de chaque sticker dans sa famille, et son côté en part de la largeur de la feuille.
    struct Row: Equatable, Identifiable {
        struct Place: Equatable, Identifiable { let id: Int, share: Double }
        let id: Int, places: [Place]
    }
    /// Deux, trois, deux, trois : un grand et un moyen, puis trois petits, le grand changeant de côté. Jamais un sticker seul en bout de famille.
    /// Le dessin le plus large fait 1,17 fois son côté : la somme des parts reste sous 1 / 1,17. `flip` : la famille voisine commence de l'autre côté.
    static func rows(_ count: Int, flip: Bool) -> [Row] {
        guard count > 1 else { return count == 1 ? [Row(id: 0, places: [.init(id: 0, share: 0.42)])] : [] }
        var rows: [Row] = [], next = 0
        while next < count {
            let left = count - next
            var n = min(left, rows.count.isMultiple(of: 2) ? 2 : 3)
            if left - n == 1 { n = n == 2 ? 3 : 2 }
            let two = [0.47, 0.37], three = [0.27, 0.32, 0.26], shares = n == 2 ? two : three
            let turned = flip != ((rows.count / 2).isMultiple(of: 2) == false)
            let start = next
            rows.append(Row(id: start, places: (turned ? shares.reversed() : shares).enumerated().map { .init(id: start + $0.offset, share: $0.element) }))
            next += n
        }
        return rows
    }

    // MARK: Les familles

    /// Les quartiers d'abord : les plus illustrés. Puis l'ordre du site, ce qui n'a pas de famille connue, les secrets, la Boutique et les partenaires.
    private static let order: [(String, String)] = {
        let known = Passport.families
        return known.filter { $0.0 == "quartier" } + known.filter { $0.0 != "quartier" } + [(other, "Autres"), (secret, "Secrets"), (shop, "Boutique"), (partner, "Partenaires")]
    }()
    private static let other = "autres", secret = "secret", shop = "boutique", partner = "partenaires"
    /// « 4/9 » dirait combien il en reste : jamais pour les secrets, et la Boutique n'a pas de fin.
    private static let uncounted: Set<String> = [secret, shop, partner]
    private static let known = Set(Passport.families.map(\.0))

    private static func family(_ slot: Passport.Slot) -> String {
        let (id, family, art) = switch slot { case .held(let s): (s.id, s.family, s.art); case .toWin(let g): (g.id, g.family, g.art) }
        if isSecret(family: family, art: art) { return secret }
        if isPartner(id) { return partner }
        if family == shop { return shop }
        return known.contains(family) ? family : other
    }
    /// Le site les nomme « boutique:partenaire-… » depuis qu'ils passent par la Boutique, « partenaire-… » avant.
    static func isPartner(_ id: String) -> Bool { id.hasPrefix("partenaire-") || id.hasPrefix("boutique:partenaire-") }
    /// Sa famille le dit, ou son dessin, que le site ne sert qu'à qui l'a.
    static func isSecret(family: String, art: String?) -> Bool { family == secret || art?.hasPrefix("/api/") == true }

    /// L'alphabet, sans les accents, gagnés et à gagner mêlés : la place ne bouge pas au gain. À nom égal, l'identifiant tranche.
    private static func before(_ a: Passport.Slot, _ b: Passport.Slot) -> Bool {
        switch a.name.compare(b.name, options: [.diacriticInsensitive, .caseInsensitive]) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: a.id < b.id
        }
    }
    /// La plus grande part faite ; à part égale, celui qui demande le moins de pas, puis l'alphabet. Un objectif sans nombre, ou déjà plein, n'est pas « à gagner ».
    private static func nearest(_ goals: [Passport.Goal]) -> Passport.Goal? {
        goals.filter { $0.target > 0 && $0.current < $0.target }.min { a, b in
            if a.share != b.share { return a.share > b.share }
            let left = (a.target - a.current, b.target - b.current)
            return left.0 != left.1 ? left.0 < left.1 : before(.toWin(a), .toWin(b))
        }
    }
    /// Le plus récent ; le même jour, ou sans date, le premier reçu.
    private static func newest(_ stickers: [Passport.Sticker]) -> Passport.Sticker? {
        guard var last = stickers.first else { return nil }
        for s in stickers.dropFirst() where (s.awardedOn ?? "") > (last.awardedOn ?? "") { last = s }
        return last
    }
}

/// Les stickers qui viennent de se coller sous les yeux du membre (StickerReveal). La planche les recolle une fois, chacun à la place de son dessin
/// pâle, puis les oublie. En mémoire seulement, cinq minutes au plus : passé ce temps, ce n'est plus une nouvelle.
@MainActor enum PlancheFresh {
    private static var stuck: [String: Date] = [:]
    static func note(_ id: String) { stuck[id] = Date() }
    static func has(_ id: String) -> Bool { stuck[id].map { Date().timeIntervalSince($0) < 300 } ?? false }
    static func clear(_ id: String) { stuck[id] = nil }
    /// Un autre membre : rien de l'ancien ne se rejoue.
    static func reset() { stuck = [:] }
}

extension Passport.Slot {
    var isHeld: Bool { if case .held = self { true } else { false } }
    /// Ce que VoiceOver en dit sur la planche.
    var onBoard: String { switch self { case .held(let s): "\(s.name), obtenu"; case .toWin(let g): "\(g.name), à gagner, \(g.current) sur \(g.target)" } }
}

extension Passport.Sticker {
    /// « Obtenu le 2 novembre 2026 », « Obtenu en novembre 2026 ». nil : sans date, l'étiquette ne se pose pas.
    var obtained: String? {
        let day = Jour.cachet(awardedOn), full = Jour.full(awardedOn)
        guard day.year.first?.isNumber == true else { return nil }
        return (day.day == nil ? "Obtenu en " : "Obtenu le ") + full
    }
}

extension Passport.Goal {
    /// Le bouton dit où mène le lien du site : une liste déjà triée sur ce qui compte, ou tout le guide. nil : pas de lien, pas de bouton.
    var step: String? { href.map { $0.contains("nonvisites=1") ? "Voir les cafés qui comptent" : "Explorer" } }
    /// « 4/6 », pour la police d'affiche.
    var fraction: String { "\(current)/\(target)" }
    /// « 4 sur 6, encore 2 ».
    var spoken: String { "\(current) sur \(target)" + (target > current ? ", encore \(target - current)" : "") }
}
