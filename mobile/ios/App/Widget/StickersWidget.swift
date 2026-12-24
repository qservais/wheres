import SwiftUI
import WidgetKit

struct StickersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "stickers", provider: StickersProvider()) { entry in
            StickersView(entry: entry)
                .paperBackground()
                .widgetURL(URL(string: "https://wheres.coffee/fr/passport/")!)
        }
        .configurationDisplayName("Mes stickers")
        .description("Tes derniers stickers, ton total et le prochain à gagner.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct StickersProvider: TimelineProvider {
    func placeholder(in context: Context) -> StickersEntry { StickersEntry() }
    func getSnapshot(in context: Context, completion: @escaping (StickersEntry) -> Void) { Task { completion(await Self.read()) } }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StickersEntry>) -> Void) {
        // L'app redemande un rendu à chaque changement ; ce délai ne sert qu'à rattraper un dessin non téléchargé.
        Task { completion(Timeline(entries: [await Self.read()], policy: .after(Date().addingTimeInterval(6 * 3600)))) }
    }

    private static func read() async -> StickersEntry {
        guard let book = StickerBook.load() else { return StickersEntry() }
        var entry = StickersEntry(total: book.total, next: book.next, lastName: book.stickers.first?.name)
        for sticker in book.stickers.prefix(3) {
            if let file = try? await sticker.file(), let image = StickersEntry.image(at: file) { entry.art.append(image) }
        }
        return entry
    }
}
