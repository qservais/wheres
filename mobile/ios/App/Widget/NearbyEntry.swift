// Cibles : App, Widget
// Ce que dit « Un café près d'ici » : quel café, quel message, jusqu'à quand. Aucun dessin ici (NearbyCarte.swift) : le test se compile sans la charte.
import CoreLocation
import SwiftUI
import WidgetKit

struct NearbyEntry: TimelineEntry {
    var date = Date()
    var spot: Spot?
    var message = Message.inconnu
    var relevance: TimelineEntryRelevance?
    /// Pourquoi rien n'est proposé, quand on le sait.
    var manque: Manque?

    enum Manque { case position, reseau }

    struct Spot: Equatable {
        let name: String
        let address: String
        let meters: Double
        let url: URL
        var isClose: Bool { meters <= 400 }
        var distance: String { Cafes.label(meters: meters) }
    }

    enum Message: Equatable {
        case bonjour, pasLoin, dePlus, demain
        /// Il manque vraiment un café à ce sticker.
        case plusQuUn(String)
        /// Pas de position, pas de réseau, hors des villes du guide, horaires inconnus : on n'affirme rien.
        case inconnu

        var text: String {
            switch self {
            case .bonjour: return "Bonjour café !"
            case .pasLoin: return "Un café pas loin ?"
            case .plusQuUn: return "Plus qu’un café !"
            case .dePlus: return "Un café de plus ?"
            case .demain: return "On se retrouve demain ?"
            case .inconnu: return "Explorer"
            }
        }

        /// Dessins de public/brand/mascots, posés dans Assets.xcassets par scripts/brand-png.mjs et mobile/scripts/widgets-dessins.mjs.
        var pose: String {
            switch self {
            // Le grain qui lève son passeport est la pose de « Mes stickers » : ici, deux widgets voisins montraient le même personnage.
            case .bonjour, .dePlus: return "Pause"
            case .pasLoin, .plusQuUn: return "Guet"
            case .demain: return "Ferme"
            case .inconnu: return "Mascotte"
            }
        }
    }

    /// Sous le nom : l'adresse, ou le sticker que ce café compléterait. Sans café : ce qui manque, ou l'invitation à ouvrir la carte.
    var detail: String {
        if let spot {
            if case .plusQuUn(let goal) = message { return "Dernier pour «\u{00A0}\(goal)\u{00A0}»" }
            return spot.address
        }
        switch (manque, message) {
        case (.position, _): return "Autorise ta position pour voir le café le plus proche."
        case (.reseau, _): return "Hors ligne. Le café proche revient avec le réseau."
        case (_, .bonjour): return "Choisis ton café du jour sur la carte."
        case (_, .demain): return "En attendant, choisis ton café sur la carte."
        default: return "Nos cafés t’attendent sur la carte."
        }
    }
    /// Le même, pour la place d'un petit widget.
    var court: String {
        switch manque {
        case .position: return "Position à activer"
        case .reseau: return "Hors ligne"
        case nil: return "Ouvrir la carte"
        }
    }
    /// Avec un café, les petites places n'ont que son nom et sa distance. Une seule nouvelle y passe quand même : il complète un sticker.
    var mention: String? {
        guard spot != nil, case .plusQuUn = message else { return nil }
        return message.text
    }
    /// Ce que lit VoiceOver, d'un trait.
    var lu: String { spot.map { "\($0.name), \(Cafes.at(meters: $0.meters)). \(detail)" } ?? "\(message.text). \(detail)" }

    static let exemple = NearbyEntry(spot: .init(name: "Le café du coin", address: "À deux rues d’ici", meters: 120, url: URL(string: "https://wheres.coffee/fr/carte/")!), message: .pasLoin)

    /// Le café ouvert le plus proche et le message de l'heure, maintenant puis à chaque quart d'heure où l'un des deux change. Jamais vide.
    static func timeline(_ cafes: [Cafe], around here: CLLocation, next: StickerBook.Next?, from now: Date) -> [NearbyEntry] {
        let nearest = cafes.filter { $0.hours?.isEmpty == false && $0.meters(from: here) <= Cafes.reach }.sorted { $0.meters(from: here) < $1.meters(from: here) }
        guard !nearest.isEmpty else { return [NearbyEntry(date: now)] }
        let quarter = 900.0, first = (now.timeIntervalSince1970 / quarter).rounded(.down) * quarter
        let dates = [now] + (1...48).map { Date(timeIntervalSince1970: first + Double($0) * quarter) }
        let entries: [NearbyEntry] = dates.reduce(into: []) { entries, date in
            let hour = nearest[0].calendar.component(.hour, from: date), soir = !(5..<19).contains(hour)
            let spot = soir ? nil : nearest.first { $0.isOpen(at: date) }.map { Spot(name: $0.shortName, address: $0.address, meters: $0.meters(from: here), url: $0.url) }
            let message: Message
            if hour < 11 && !soir { message = .bonjour } // même avant l'ouverture : « demain » serait faux
            else if spot == nil { message = .demain }
            else if hour < 14 { message = .pasLoin }
            else if let next, next.oneCafeLeft { message = .plusQuUn(next.name) }
            else { message = .dePlus }
            if let last = entries.last, last.spot == spot, last.message == message { return }
            // La pile intelligente d'iOS fait remonter le widget quand un café est à portée de pas.
            entries.append(NearbyEntry(date: date, spot: spot, message: message, relevance: TimelineEntryRelevance(score: spot?.isClose == true ? 100 : 1)))
        }
        // Douze heures sans rafraîchissement : la suite n'est plus vérifiée.
        return entries + [NearbyEntry(date: dates.last!.addingTimeInterval(quarter))]
    }
}
