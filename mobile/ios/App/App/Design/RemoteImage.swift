import SwiftUI
import UIKit

/// Photo du site, gardée en mémoire : au retour sur la liste, les vignettes sont déjà là, et la fiche s'ouvre sur l'image qu'on vient de toucher.
struct RemoteImage: View {
    let url: URL?
    /// Les autres tailles de la même photo, de la meilleure à la moindre : montrées tout de suite si elles sont en mémoire, chargées si `url` manque.
    var others: [URL] = []
    @State private var image: UIImage?
    @State private var missing = false

    init(url: URL?, others: [URL] = []) {
        self.url = url
        self.others = others
        _image = State(initialValue: Self.known([url].compactMap { $0 } + others))
    }

    var body: some View {
        T.paperLo
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else if missing || url == nil { Image("NavBean").resizable().frame(width: 28, height: 28).foregroundStyle(T.muted) }
            }
            .clipped()
            .task(id: url) { // l'adresse change (vignette, puis photo du détail) : l'ancienne image reste le temps que la nouvelle arrive
                guard let url else { image = nil; return }
                for candidate in [url] + others {
                    if let loaded = await Self.load(candidate) { image = loaded; missing = false; return }
                    if Task.isCancelled { return }
                }
                image = nil; missing = true
            }
            .accessibilityHidden(true)
    }

    private static let cache: NSCache<NSURL, UIImage> = { let c = NSCache<NSURL, UIImage>(); c.totalCostLimit = 96 << 20; return c }() // 96 Mo d'images décodées
    private static func known(_ urls: [URL]) -> UIImage? { for url in urls { if let hit = cache.object(forKey: url as NSURL) { return hit } }; return nil }

    /// Une session à part : la mémoire disque par défaut (20 Mo) ne garde pas les photos d'une ville pour le hors ligne.
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 120 << 20, directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("photos"))
        return URLSession(configuration: c)
    }()

    private static func load(_ url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode ?? 200 == 200,
              let image = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        cache.setObject(image, forKey: url as NSURL, cost: (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0))
        return image
    }
}

extension Cafe.Photo {
    /// Les tailles que le site fabrique pour chaque photo (PHOTO_WIDTHS, src/domain/cafes.ts). La liste ne donne que `thumb` (320) ; les autres
    /// suivent la même règle de nom. Une taille absente retombe sur la vignette.
    func sizes(_ width: Int) -> (url: URL?, others: [URL]) {
        let small = Site.media(thumb ?? url), wanted = [width, 1080, 640].compactMap { w in thumb.flatMap { $0.contains(".w320.") ? Site.media($0.replacingOccurrences(of: ".w320.", with: ".w\(w).")) : nil } }
        guard let first = wanted.first else { return (small, []) }
        return (first, wanted.dropFirst().filter { $0 != first } + [small].compactMap { $0 })
    }
}
