import CoreLocation
import SwiftUI
import WidgetKit

enum Charte { // src/styles/tokens.css
    static let crema = Color(red: 0xF5 / 255, green: 0xED / 255, blue: 0xDA / 255)
    static let espresso = Color(red: 0x1B / 255, green: 0x17 / 255, blue: 0x14 / 255)
    static let cobalt = Color(red: 0x20 / 255, green: 0x44 / 255, blue: 0xB8 / 255)
    static let miel = Color(red: 0xF5 / 255, green: 0xC2 / 255, blue: 0x32 / 255)
    static func titre(_ size: CGFloat) -> Font { .custom("BowlbyOne-Regular", size: size, relativeTo: .headline) }
    /// Le cadre d'un widget ne grandit pas : au-delà, le nom du café et la distance seraient coupés.
    static let texteMax = DynamicTypeSize.xLarge
    // De nuit : papier Espresso, encre Crema, titres Miel (le Cobalt y serait illisible).
    static func papier(_ scheme: ColorScheme) -> Color { scheme == .dark ? espresso : crema }
    static func encre(_ scheme: ColorScheme) -> Color { scheme == .dark ? crema : espresso }
    static func accent(_ scheme: ColorScheme) -> Color { scheme == .dark ? miel : cobalt }
}

/// Étiquette Miel. En teinté, iOS ramène toutes les couleurs à une seule : l'aplat avalerait le texte, il devient un filet.
struct Pastille: View {
    @Environment(\.widgetRenderingMode) private var mode
    let text: String

    var body: some View {
        let plein = mode == .fullColor
        Text(text).font(.footnote.weight(.bold)).foregroundStyle(plein ? Charte.espresso : Color.primary)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(plein ? Charte.miel : Color.clear)
            .overlay { if !plein { Rectangle().strokeBorder(.primary, lineWidth: 1) } }
            .fixedSize()
    }
}

struct NearbyEntry: TimelineEntry {
    var date = Date()
    var spot: Spot?
    var message = Message.inconnu
    var relevance: TimelineEntryRelevance?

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

        /// Dessins de public/brand/mascots, posés dans Assets.xcassets par scripts/brand-png.mjs.
        var pose: String {
            switch self {
            case .bonjour: return "Pause"
            case .pasLoin: return "Guet"
            case .plusQuUn, .dePlus: return "Collection"
            case .demain: return "Ferme"
            case .inconnu: return "Mascotte"
            }
        }
    }

    /// Le café ouvert le plus proche et le message de l'heure, maintenant puis à chaque quart d'heure où l'un des deux change. Jamais vide.
    static func timeline(_ cafes: [Cafe], around here: CLLocation, next: StickerBook.Next?, from now: Date) -> [NearbyEntry] {
        let nearest = cafes.filter { $0.hours?.isEmpty == false && $0.meters(from: here) <= Cafes.reach }.sorted { $0.meters(from: here) < $1.meters(from: here) }
        guard !nearest.isEmpty else { return [NearbyEntry(date: now)] }
        let quarter = 900.0, first = (now.timeIntervalSince1970 / quarter).rounded(.down) * quarter
        let dates = [now] + (1...48).map { Date(timeIntervalSince1970: first + Double($0) * quarter) }
        let entries: [NearbyEntry] = dates.reduce(into: []) { entries, date in
            let hour = Cafe.calendar.component(.hour, from: date), soir = !(5..<19).contains(hour)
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

struct NearbyView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: NearbyEntry

    /// Avec un café : le message puis son nom. Sans café : le message seul, en titre.
    private var headline: String { entry.spot == nil ? "Where’s Coffee?" : entry.message.text }
    private var title: String { entry.spot?.name ?? entry.message.text }

    private var detail: String? {
        if case .plusQuUn(let goal) = entry.message { return "Il en manque un pour « \(goal) »" }
        return entry.spot?.address
    }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryInline: Text(entry.spot.map { "\($0.name), \($0.distance)" } ?? title)
            case .accessoryRectangular: lockScreen
            #endif
            case .systemMedium: medium
            default: small
            }
        }
        .dynamicTypeSize(...Charte.texteMax)
    }

    /// Écran verrouillé : iOS n'y garde que l'opacité, donc une silhouette blanche aux traits évidés.
    var lockScreen: some View {
        HStack(spacing: 6) {
            Image(decorative: "Silhouette").resizable().scaledToFit().frame(width: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(headline).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(title).font(.headline).lineLimit(entry.spot == nil ? 2 : 1).minimumScaleFactor(0.65)
                if let spot = entry.spot { Text("à \(spot.distance)").font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 4) {
                pose(entry.spot == nil ? 72 : 60)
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
            pose(104)
            VStack(alignment: .leading, spacing: 6) {
                badge
                texts(size: 18)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(Charte.encre(scheme)).lineLimit(2).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Dessin au trait, teinté par l'encre du moment : lisible de jour, de nuit et en teinté.
    private func pose(_ size: CGFloat) -> some View {
        Image(decorative: entry.message.pose).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
            .foregroundStyle(Charte.encre(scheme))
    }

    @ViewBuilder private var badge: some View {
        if let spot = entry.spot { Pastille(text: spot.distance).accessibilityLabel("à \(spot.distance)") }
    }

    @ViewBuilder private func texts(size: CGFloat) -> some View {
        Text(headline).font(.caption.weight(.semibold)).foregroundStyle(Charte.encre(scheme)).lineLimit(1).minimumScaleFactor(0.8)
        Text(title)
            .font(Charte.titre(size)).foregroundStyle(Charte.accent(scheme)).widgetAccentable()
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
    }
}
