import SwiftUI
import WidgetKit

struct StickersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "stickers", provider: StickersProvider()) { entry in
            StickersView(entry: entry)
                .widgetURL(URL(string: "https://wheres.coffee/fr/passport/")!)
        }
        .configurationDisplayName("Mes stickers")
        .description("Un coin de ta planche, ton total et le prochain à gagner.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct StickersProvider: TimelineProvider {
    func placeholder(in context: Context) -> StickersEntry { .modele }

    func getSnapshot(in context: Context, completion: @escaping (StickersEntry) -> Void) {
        if context.isPreview { return completion(.modele) } // la galerie n'attend ni réseau ni compte
        Task { [family = context.family] in completion(await Self.read(family)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StickersEntry>) -> Void) {
        // L'app redemande un rendu à chaque changement ; ce délai ne sert qu'à rattraper un dessin non téléchargé.
        Task { [family = context.family] in completion(Timeline(entries: [await Self.read(family)], policy: .after(Date().addingTimeInterval(6 * 3600)))) }
    }

    private static func read(_ family: WidgetFamily) async -> StickersEntry {
        guard let book = StickerBook.load(), book.total > 0 else { return StickersEntry() }
        let format = Format(family), places = MiniPlanche.places(format) // écran verrouillé : aucun dessin, donc aucun téléchargement
        let poses = await book.poses(places.count) { sticker, rang, reseau -> CGImage? in
            guard let file = try? await sticker.file(reseau: reseau) else { return nil }
            return Decoupe.sticker(file, cote: rang == 0 || format == .grand ? 400 : 270) // la taille affichée ; les dessins du site font 408 px
        }
        return StickersEntry(total: book.total, next: book.next, colles: poses.map { .init(nom: $0.sticker.name, image: Image(decorative: $0.dessin, scale: 3)) })
    }
}
