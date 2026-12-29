import ImageIO
import UIKit

// Le dessin d'un sticker obtenu, prêt à sortir de l'app. Aucun contour, aucun fond, aucun texte ajouté : l'illustration telle quelle.

enum StickerImage {
    /// Le PNG transparent : 1024 px pour les dessins de la maison, sinon la meilleure taille que le site donne (408 px pour un secret).
    /// Hors ligne, celui que la planche a déjà chargé. nil : rien à envoyer, et l'écran le dit.
    @MainActor static func png(_ sticker: StickerObtenu, from passport: PassportModel) async -> Data? {
        if sticker.isSecret { return await passport.image(sticker.art)?.pngData().flatMap(PlainPNG.clean) } // il se lit avec la session du membre
        for path in [sticker.fine, sticker.art].compactMap({ $0 }) { if let data = await read(path) { return data } }
        guard let url = Site.media(sticker.art) else { return nil }
        return await RemoteImage.load(url)?.pngData().flatMap(PlainPNG.clean)
    }

    private static func read(_ path: String) async -> Data? {
        guard let url = Site.media(path) else { return nil }
        let request = URLRequest(url: url, timeoutInterval: 12) // la règle de cache du site : un « introuvable » d'hier ne reste pas
        guard let (data, answer) = try? await URLSession.shared.data(for: request), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return PlainPNG.clean(data) // une page d'erreur n'est pas un PNG : elle s'arrête ici
    }

    // MARK: Pour WhatsApp

    /// 512 px, 16 px d'air autour. Le travail se fait hors de l'écran : quelques dixièmes de seconde par sticker.
    static func webp(_ png: Data) -> Data? {
        guard let page = posed(png, side: WhatsAppPaper.side, room: WhatsAppPaper.room), let data = page.data else { return nil }
        let bytes = [UInt8](UnsafeRawBufferPointer(start: data, count: page.bytesPerRow * page.height))
        return StickerWebP.encode(premultiplied: bytes, width: page.width, height: page.height)
    }

    /// L'icône du lot, 96 px : son premier sticker.
    static func tray(_ png: Data) -> Data? {
        posed(png, side: WhatsAppPaper.tray, room: 2)?.makeImage().flatMap { UIImage(cgImage: $0).pngData() }.flatMap(PlainPNG.clean)
    }

    /// Le dessin sans son vide, au milieu d'un carré transparent.
    private static func posed(_ png: Data, side: Int, room: Int) -> CGContext? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let whole = page(image.width, image.height) else { return nil }
        whole.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let ink = inked(whole), let drawing = whole.makeImage()?.cropping(to: ink), let out = page(side, side) else { return nil }
        let k = CGFloat(side - 2 * room) / max(ink.width, ink.height), size = CGSize(width: ink.width * k, height: ink.height * k)
        out.interpolationQuality = .high
        out.draw(drawing, in: CGRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width, height: size.height))
        return out
    }

    private static func page(_ width: Int, _ height: Int) -> CGContext? {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Le plus petit cadre qui contient toute l'encre. nil : image vide.
    private static func inked(_ page: CGContext) -> CGRect? {
        guard let data = page.data else { return nil }
        let px = data.assumingMemoryBound(to: UInt8.self), row = page.bytesPerRow
        var left = page.width, right = -1, top = page.height, bottom = -1
        for y in 0..<page.height {
            for x in 0..<page.width where px[y * row + x * 4 + 3] > 8 {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = y
            }
        }
        return right < 0 ? nil : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    }
}
