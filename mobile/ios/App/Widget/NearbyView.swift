import CoreLocation
import SwiftUI
import WidgetKit

enum Charte { // src/styles/tokens.css
    static let crema = Color(red: 0xF5 / 255, green: 0xED / 255, blue: 0xDA / 255)
    static let espresso = Color(red: 0x1B / 255, green: 0x17 / 255, blue: 0x14 / 255)
    static let cobalt = Color(red: 0x20 / 255, green: 0x44 / 255, blue: 0xB8 / 255)
    static let miel = Color(red: 0xF5 / 255, green: 0xC2 / 255, blue: 0x32 / 255)
    static func titre(_ size: CGFloat) -> Font { .custom("BowlbyOne-Regular", size: size, relativeTo: .headline) }
}

struct NearbyEntry: TimelineEntry {
    var date = Date()
    var spot: Spot?
    /// Pourquoi il n'y a pas de café à montrer.
    var empty = Empty.unknown
    var relevance: TimelineEntryRelevance?

    enum Empty { case location, closed, unknown }

    struct Spot: Equatable {
        let name: String
        let address: String
        let meters: Double
        let url: URL
        var isClose: Bool { meters <= 400 }
        var distance: String { Cafes.label(meters: meters) }
    }

    var headline: String {
        guard let spot else { return empty == .closed ? "Tout est fermé ici" : "Un café près d’ici ?" }
        return spot.isClose ? "Arrête-toi pour un café" : "Ton prochain café"
    }

    var title: String {
        if let spot { return spot.name }
        return empty == .location ? "Active ta position" : "Ouvre la carte"
    }

    /// Le café ouvert le plus proche, maintenant puis à chaque quart d'heure où il change. Jamais vide.
    static func timeline(_ cafes: [Cafe], around here: CLLocation, from now: Date) -> [NearbyEntry] {
        let nearest = cafes.sorted { $0.meters(from: here) < $1.meters(from: here) }
        let quarter = 900.0, next = (now.timeIntervalSince1970 / quarter).rounded(.down) * quarter
        let dates = [now] + (1...48).map { Date(timeIntervalSince1970: next + Double($0) * quarter) }
        return dates.reduce(into: []) { entries, date in
            let spot = nearest.first { $0.isOpen(at: date) }.map { Spot(name: $0.shortName, address: $0.address, meters: $0.meters(from: here), url: $0.url) }
            if let last = entries.last, last.spot == spot { return }
            // La pile intelligente d'iOS fait remonter le widget quand un café est à portée de pas.
            entries.append(NearbyEntry(date: date, spot: spot, empty: .closed, relevance: TimelineEntryRelevance(score: spot?.isClose == true ? 100 : 1)))
        }
    }
}

struct NearbyView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NearbyEntry
    var mascotte = Image("Mascotte")
    /// Écran verrouillé : iOS n'y garde que l'opacité, donc une silhouette blanche aux traits évidés.
    var silhouette = Image("Silhouette")

    var body: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline: Text(entry.spot.map { "\($0.name), \($0.distance)" } ?? entry.headline)
        case .accessoryRectangular: lockScreen
        #endif
        case .systemMedium: medium
        default: small
        }
    }

    var lockScreen: some View {
        HStack(spacing: 6) {
            silhouette.resizable().scaledToFit().frame(width: 46).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.headline).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(entry.title).font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                if let spot = entry.spot { Text("à \(spot.distance)").font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                mascotte.resizable().scaledToFit().frame(width: 52, height: 52).accessibilityHidden(true)
                Spacer(minLength: 0)
                badge
            }
            Spacer(minLength: 0)
            texts(size: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    var medium: some View {
        HStack(spacing: 14) {
            mascotte.resizable().scaledToFit().frame(width: 96, height: 96).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                badge
                texts(size: 18)
                if let spot = entry.spot {
                    Text(spot.address).font(.footnote).foregroundColor(Charte.espresso).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var badge: some View {
        if let spot = entry.spot {
            Text(spot.distance)
                .font(.footnote.weight(.bold))
                .foregroundColor(Charte.espresso)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Charte.miel)
                .accessibilityLabel("à \(spot.distance)")
        }
    }

    @ViewBuilder private func texts(size: CGFloat) -> some View {
        Text(entry.headline).font(.caption.weight(.semibold)).foregroundColor(Charte.espresso).lineLimit(1).minimumScaleFactor(0.8)
        Text(entry.title)
            .font(Charte.titre(size)).foregroundColor(Charte.cobalt)
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
    }
}
