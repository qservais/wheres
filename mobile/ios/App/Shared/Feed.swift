import Foundation

/// La composition d'Accueil, sans interface : les cafés rangés par quartier, ouverts d'abord, un café en tête d'affiche puis deux par rangée.
enum Feed {
    enum Item: Identifiable {
        case title(quartier: String, count: Int, open: Int)
        case lead(Cafe)
        case row([Cafe])
        var id: String {
            switch self { case .title(let q, _, _): "q:" + q; case .lead(let c): c.id; case .row(let r): r[0].id }
        }
    }

    /// Ouvert, puis fermé avec une réouverture connue (la plus proche d'abord), puis horaires à confirmer, puis fermé pour un temps.
    /// À égalité : le plus proche si on sait où l'on est, sinon l'ordre du site.
    static func sorted(_ cafes: [Cafe], now: Date, meters: (Cafe) -> Double?) -> [Cafe] {
        let ranked = cafes.enumerated().map { i, cafe -> (cafe: Cafe, key: [Double]) in
            let s = cafe.status(at: now)
            let rank: Double = s.isOpen ? 0 : s.next != nil ? 1 : s.state == .unsure ? 2 : 3
            return (cafe, [rank, Double(rank == 1 ? s.next ?? 0 : 0), meters(cafe) ?? 0, Double(i)])
        }
        return ranked.sorted { $0.key.lexicographicallyPrecedes($1.key) }.map(\.cafe)
    }

    /// `grouped` : par quartier, le plus proche d'abord si on sait où l'on est, sinon le plus fourni. Sinon une seule suite de résultats.
    /// `lead` : une tête d'affiche par quartier, sur l'accueil sans filtre seulement ; un résultat ne se met pas en avant.
    /// `sortedAt` : l'heure du rangement, quand il date d'avant `now` (rien ne bouge sous le doigt) ; les comptes, eux, sont ceux de `now`, et se taisent sur un horaire enregistré.
    static func items(_ cafes: [Cafe], grouped: Bool, lead: Bool = true, now: Date, sortedAt: Date? = nil, meters: (Cafe) -> Double?) -> [Item] {
        let all = sorted(cafes, now: sortedAt ?? now, meters: meters)
        guard grouped else { return rows(all) }
        let by = Dictionary(grouping: all) { $0.quartier.flatMap { $0.isEmpty ? nil : $0 } ?? "Ailleurs" }
        let near = by.mapValues { $0.compactMap(meters).min() ?? 0 }
        let names = by.keys.sorted { (near[$0]!, -by[$0]!.count, $0) < (near[$1]!, -by[$1]!.count, $1) }
        return names.flatMap { q -> [Item] in
            let here = by[q]!
            return [.title(quartier: q, count: here.count, open: here.filter { let s = $0.status(at: now); return s.isOpen && !s.saved }.count)] + (lead ? [.lead(here[0])] + rows(Array(here.dropFirst())) : rows(here))
        }
    }
    private static func rows(_ cafes: [Cafe]) -> [Item] { stride(from: 0, to: cafes.count, by: 2).map { .row(Array(cafes[$0..<min($0 + 2, cafes.count)])) } }

    /// « Ouverts maintenant » ne laisse rien : on ne dit fermés que ceux qui le sont. `cafes` : les mêmes critères, sans l'ouverture.
    static func noneOpen(_ cafes: [Cafe], now: Date) -> (title: String, text: String) {
        if cafes.contains(where: { $0.status(at: now).saved }) { return ("Aucun café selon l’horaire", "Les horaires enregistrés ont pu changer.") }
        return switch cafes.filter({ $0.status(at: now).state == .unsure }).count {
        case 0: ("Aucun café ouvert", "Aucun n’est ouvert en ce moment avec ces critères.")
        case 1: ("Aucun café ouvert pour sûr", "Un café correspond, mais ses horaires sont à confirmer.")
        case let n: ("Aucun café ouvert pour sûr", "\(n) cafés correspondent, mais leurs horaires sont à confirmer.")
        }
    }

    /// Aucun café ouvert : lequel ouvre le premier. nil s'il y en a un d'ouvert, ou un seul aux horaires à confirmer : il l'est peut-être, rien n'est affirmé. Un horaire enregistré n'affirme rien non plus.
    static func closedNote(_ cafes: [Cafe], now: Date) -> String? {
        let states = cafes.map { ($0, $0.status(at: now)) }
        guard !states.contains(where: { $0.1.isOpen || $0.1.saved || $0.1.state == .unsure }), let first = states.filter({ $0.1.next != nil }).min(by: { $0.1.next! < $1.1.next! }), let rest = first.1.rest else { return nil }
        return "Tout est fermé. \(first.0.shortName) ouvre en premier, \(rest.replacingOccurrences(of: "Rouvre ", with: "").replacingOccurrences(of: "à ", with: "à\u{00A0}"))."
    }
}
