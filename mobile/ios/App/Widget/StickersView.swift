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
    @Environment(\.colorScheme) private var scheme
    let entry: StickersEntry

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryRectangular: lockScreen
            #endif
            case _ where entry.total == 0: empty
            case .systemMedium: medium
            default: small
            }
        }
        .dynamicTypeSize(...Charte.texteMax)
    }

    var lockScreen: some View {
        HStack(spacing: 6) {
            Image(decorative: "Silhouette").resizable().scaledToFit().frame(width: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.total == 0 ? "Ta collection" : entry.count).font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                Text(entry.total == 0 ? "Ouvre ton passeport" : entry.next?.line ?? entry.lastName ?? "").font(.caption).lineLimit(2).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var mascotte: some View {
        Image(decorative: "Collection").renderingMode(.template).resizable().scaledToFit().foregroundStyle(Charte.encre(scheme))
    }

    var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            mascotte.frame(width: 72, height: 72)
            Spacer(minLength: 0)
            Text("Ta collection").font(.caption.weight(.semibold)).foregroundStyle(Charte.encre(scheme))
            Text("Ouvre ton passeport").font(Charte.titre(16)).foregroundStyle(Charte.accent(scheme)).widgetAccentable().lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    var small: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 6) {
                sticker(0).rotationEffect(.degrees(-4)).frame(maxWidth: .infinity, maxHeight: .infinity)
                if let name = entry.lastName {
                    Text(name).font(.caption.weight(.semibold)).foregroundStyle(Charte.encre(scheme)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Pastille(text: String(entry.total)).accessibilityLabel(entry.count)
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
                Pastille(text: entry.count)
                if let next = entry.next {
                    Text(next.line).font(.footnote.weight(.semibold)).foregroundStyle(Charte.encre(scheme)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
    }

    @ViewBuilder private func sticker(_ index: Int) -> some View {
        if entry.art.indices.contains(index) {
            let art = Image(decorative: entry.art[index], scale: 1).resizable()
            // Teinté : le sticker garde ses couleurs, sinon iOS le remplit d’un aplat.
            if #available(iOS 18.0, macOS 15.0, *) { art.widgetAccentedRenderingMode(.fullColor).scaledToFit() } else { art.scaledToFit() }
        } else {
            mascotte // dessin pas encore téléchargé
        }
    }
}
