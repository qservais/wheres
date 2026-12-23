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
    /// nil : position refusée ou introuvable.
    var spot: Spot?
    var relevance: TimelineEntryRelevance?

    struct Spot {
        let name: String
        let address: String
        let meters: Double
        let url: URL
        var isClose: Bool { meters <= 400 }
        var distance: String { Cafes.label(meters: meters) }
    }

    var headline: String {
        guard let spot else { return "Un café près d’ici ?" }
        return spot.isClose ? "Arrête-toi pour un café" : "Ton prochain café"
    }
}

struct NearbyView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NearbyEntry
    var mascotte = Image("Mascotte")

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
        VStack(alignment: .leading, spacing: 1) {
            Text(entry.headline).font(.caption2.weight(.semibold)).lineLimit(1)
            Text(entry.spot?.name ?? "Ouvre la carte").font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            if let spot = entry.spot { Text("à \(spot.distance)").font(.caption) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        Text(entry.spot?.name ?? "Ouvre la carte")
            .font(Charte.titre(size)).foregroundColor(Charte.cobalt)
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
    }
}
