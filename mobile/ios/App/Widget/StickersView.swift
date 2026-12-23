import ImageIO
import SwiftUI
import WidgetKit

struct StickersEntry: TimelineEntry {
    var date = Date()
    var total = 0
    var next: StickerBook.Next?
    /// Les derniers obtenus, le plus récent d'abord.
    var art: [CGImage] = []
    var lastName: String?

    var count: String { "\(total) sticker\(total > 1 ? "s" : "")" }

    static func image(at file: URL) -> CGImage? {
        CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

struct StickersView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StickersEntry
    var mascotte = Image("Mascotte")

    var body: some View {
        if entry.total == 0 { empty } else if family == .systemMedium { medium } else { small }
    }

    var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            mascotte.resizable().scaledToFit().frame(width: 52, height: 52).accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Ta collection").font(.caption.weight(.semibold)).foregroundColor(Charte.espresso)
            Text("Ouvre ton passeport").font(Charte.titre(16)).foregroundColor(Charte.cobalt).lineLimit(2).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    var small: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 6) {
                sticker(0).rotationEffect(.degrees(-4)).frame(maxWidth: .infinity, maxHeight: .infinity)
                if let name = entry.lastName {
                    Text(name).font(.caption.weight(.semibold)).foregroundColor(Charte.espresso).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            chip(String(entry.total)).accessibilityLabel(entry.count)
        }
    }

    var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(0..<min(3, max(1, entry.art.count)), id: \.self) { i in
                    sticker(i).rotationEffect(.degrees([-5, 4, -3][i])).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            HStack(spacing: 8) {
                chip(entry.count)
                if let next = entry.next {
                    Text("Encore \(next.left) pour \(next.name)").font(.footnote.weight(.semibold)).foregroundColor(Charte.espresso).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
    }

    @ViewBuilder private func sticker(_ index: Int) -> some View {
        if entry.art.indices.contains(index) {
            Image(decorative: entry.art[index], scale: 1).resizable().scaledToFit()
        } else {
            mascotte.resizable().scaledToFit().accessibilityHidden(true) // dessin pas encore téléchargé
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.bold)).foregroundColor(Charte.espresso)
            .padding(.horizontal, 7).padding(.vertical, 3).background(Charte.miel).fixedSize()
    }
}
