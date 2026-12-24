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
                .paperBackground()
                // Même chemin qu'un lien universel : App.swift (onOpenURL), puis appUrlOpen côté web.
                .widgetURL(entry.spot?.url ?? URL(string: "https://wheres.coffee/fr/explore/")!)
        }
        .configurationDisplayName("Un café près d’ici")
        .description("Le café ouvert le plus proche de toi, et l’envie de t’y arrêter.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

extension View {
    @ViewBuilder func paperBackground() -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { Papier() }
        } else {
            padding().frame(maxWidth: .infinity, maxHeight: .infinity).background { Papier() }
        }
    }
}

private struct Papier: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { Charte.papier(scheme) }
}

struct NearbyProvider: TimelineProvider {
    static let exemple = NearbyEntry(spot: .init(name: "Le café du coin", address: "À deux rues d’ici", meters: 120, url: URL(string: "https://wheres.coffee/fr/carte/")!), message: .pasLoin)

    func placeholder(in context: Context) -> NearbyEntry { Self.exemple }

    func getSnapshot(in context: Context, completion: @escaping (NearbyEntry) -> Void) {
        if context.isPreview { return completion(Self.exemple) }
        Task { completion(await Self.read()[0]) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NearbyEntry>) -> Void) {
        // iOS accorde quelques dizaines de rafraîchissements par jour : toutes les 20 minutes au mieux.
        Task { completion(Timeline(entries: await Self.read(), policy: .after(Date().addingTimeInterval(20 * 60)))) }
    }

    /// Maintenant, puis chaque changement des 12 prochaines heures : si iOS tarde à rafraîchir, un café qui ferme disparaît quand même à l'heure.
    private static func read() async -> [NearbyEntry] {
        let location = await MainActor.run { OneShotLocation() }
        // Une position de plus d'une heure ne dit plus ce qui est proche.
        guard await location.allowed(ask: false), let here = await location.current(), here.timestamp.timeIntervalSinceNow > -3600,
              let cafes = try? await Cafes.load() else { return [NearbyEntry()] }
        return NearbyEntry.timeline(cafes, around: here, next: StickerBook.load()?.next, from: Date())
    }
}
