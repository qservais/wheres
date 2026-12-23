import CoreLocation
import SwiftUI
import WidgetKit

@main
struct NearbyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "nearby", provider: NearbyProvider()) { entry in
            NearbyView(entry: entry)
                .paperBackground()
                // Même chemin qu'un lien universel : App.swift (onOpenURL), puis appUrlOpen côté web.
                .widgetURL(entry.spot?.url ?? URL(string: "https://wheres.coffee/fr/carte/")!)
        }
        .configurationDisplayName("Un café près d’ici")
        .description("Le café le plus proche de toi, et l’envie de t’y arrêter.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

private extension View {
    @ViewBuilder func paperBackground() -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(Charte.crema, for: .widget)
        } else {
            padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Charte.crema)
        }
    }
}

struct NearbyProvider: TimelineProvider {
    static let exemple = NearbyEntry(spot: .init(name: "Le café du coin", address: "À deux rues d’ici", meters: 120, url: URL(string: "https://wheres.coffee/fr/carte/")!))

    func placeholder(in context: Context) -> NearbyEntry { Self.exemple }

    func getSnapshot(in context: Context, completion: @escaping (NearbyEntry) -> Void) {
        if context.isPreview { return completion(Self.exemple) }
        Task { completion(await Self.read()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NearbyEntry>) -> Void) {
        // iOS accorde quelques dizaines de rafraîchissements par jour : toutes les 20 minutes au mieux.
        Task { completion(Timeline(entries: [await Self.read()], policy: .after(Date().addingTimeInterval(20 * 60)))) }
    }

    private static func read() async -> NearbyEntry {
        let location = await MainActor.run { OneShotLocation() }
        guard await location.allowed(ask: false),
              let here = await location.current(),
              let cafe = (try? await Cafes.load())?.min(by: { $0.meters(from: here) < $1.meters(from: here) }) else { return NearbyEntry() }
        let spot = NearbyEntry.Spot(name: cafe.shortName, address: cafe.address, meters: cafe.meters(from: here), url: cafe.url)
        // La pile intelligente d'iOS fait remonter le widget quand un café est à portée de pas.
        return NearbyEntry(spot: spot, relevance: TimelineEntryRelevance(score: spot.isClose ? 100 : 1))
    }
}
