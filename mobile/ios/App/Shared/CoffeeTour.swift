import Foundation

/// Ce qu'affiche l'activité en direct d'un Coffee Tour. Ni compte, ni position.
struct TourState: Codable, Hashable {
    struct Stop: Codable, Hashable { let name: String; let url: URL }

    let done: Int
    let total: Int
    /// Le premier café pas encore visité, dans l'ordre de marche, sauf ceux qu'on sait fermés.
    let next: Stop?

    var isFinished: Bool { done >= total }
    var count: String { "\(done) café\(done > 1 ? "s" : "") sur \(total)" }

    /// `until` : à partir de quand « prochain café » n'est plus sûr (il ferme). nil : horaires inconnus, ou pas de prochain café.
    static func at(_ now: Date, ids: [String], seen: Set<String>, cafes: [Cafe]) -> (state: TourState, until: Date?) {
        let left = ids.filter { !seen.contains($0) }
        let next = left.lazy.compactMap { id in cafes.first { $0.id == id } }.first { $0.isOpen(at: now) || !$0.hasHours }
        let state = TourState(done: ids.count - left.count, total: ids.count, next: next.map { Stop(name: $0.shortName, url: $0.url) })
        guard let next, next.hasHours else { return (state, nil) }
        // Un tour dure 8 heures au plus (coffee-tour.ts) : on cherche la fermeture minute par minute jusque-là.
        let minute = (now.timeIntervalSince1970 / 60).rounded(.down) * 60
        let closing = (1...480).lazy.map { Date(timeIntervalSince1970: minute + Double($0) * 60) }.first { !next.isOpen(at: $0) }
        return (state, closing)
    }
}

private extension Cafe {
    var hasHours: Bool { !(hours ?? []).isEmpty || !(exceptions ?? []).isEmpty }
}

#if os(iOS)
import ActivityKit

@available(iOS 16.2, *)
struct TourAttributes: ActivityAttributes {
    typealias ContentState = TourState
    let label: String
    /// La page du tour, où se trouve « Arrêter le tour ».
    let url: URL
}
#endif
