import CoreLocation
import SwiftUI
import WidgetKit

@main
struct CafeWidgets: WidgetBundle {
    var body: some Widget {
        NearbyWidget()
        StickersWidget()
        if #available(iOS 16.2, *) { TourActivity() }
    }
}

struct NearbyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "nearby", provider: NearbyProvider()) { entry in
            NearbyView(entry: entry)
                // Même chemin qu'un lien universel : App.swift (onOpenURL), puis appUrlOpen côté web.
                .widgetURL(entry.spot?.url ?? URL(string: "https://wheres.coffee/fr/explore/")!)
        }
        .configurationDisplayName("Un café près d’ici")
        .description("Le café ouvert le plus proche de toi, et l’envie de t’y arrêter.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled() // la carte pose ses marges : sa couture doit tomber juste
    }
}

struct NearbyProvider: TimelineProvider {
    func placeholder(in context: Context) -> NearbyEntry { .exemple }

    func getSnapshot(in context: Context, completion: @escaping (NearbyEntry) -> Void) {
        if context.isPreview { return completion(.exemple) }
        Task { completion(await Self.read()[0]) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NearbyEntry>) -> Void) {
        // iOS accorde quelques dizaines de rafraîchissements par jour : toutes les 20 minutes au mieux.
        Task { completion(Timeline(entries: await Self.read(), policy: .after(Date().addingTimeInterval(20 * 60)))) }
    }

    /// Maintenant, puis chaque changement des 12 prochaines heures : si iOS tarde à rafraîchir, un café qui ferme disparaît quand même à l'heure.
    private static func read() async -> [NearbyEntry] {
        let location = await MainActor.run { OneShotLocation() }
        guard await location.allowed(ask: false) else { return [NearbyEntry(manque: .position)] }
        // Une position de plus d'une heure ne dit plus ce qui est proche.
        guard let here = await location.current(), here.timestamp.timeIntervalSinceNow > -3600 else { return [NearbyEntry()] }
        guard let cafes = try? await Cafes.load() else { return [NearbyEntry(manque: .reseau)] }
        return NearbyEntry.timeline(cafes, around: here, next: StickerBook.load()?.next, from: Date())
    }
}
