import CoreGraphics
import Foundation
import ImageIO

/// Un sticker, son dessin intact, posé sur sa marge de papier clair, comme dans l'app (`StickerBlade`) : il se lit sur tout fond, de nuit comprise.
enum Decoupe {
    /// `cote` : le plus grand côté, en pixels. L'image est réduite dès la lecture : un widget n'a que 30 Mo.
    static func sticker(_ file: URL, cote: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let art = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: cote] as CFDictionary) else { return nil }
        return papier(art)
    }

    static func papier(_ art: CGImage) -> CGImage? {
        let marge = max(2, CGFloat(max(art.width, art.height)) * 0.032), pad = Int(marge) + 2, w = art.width + 2 * pad, h = art.height + 2 * pad
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = ctx.data else { return nil }
        let place = CGRect(x: pad, y: pad, width: art.width, height: art.height)
        // La lame : le dessin élargi de `marge` tout autour.
        for k in 0..<40 {
            let a = CGFloat(k) / 40 * 2 * .pi
            ctx.draw(art, in: place.offsetBy(dx: marge * cos(a), dy: marge * sin(a)))
        }
        // Ce que le bord de l'image n'atteint pas est un trou : il se remplit de papier.
        let px = raw.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var dehors = [Bool](repeating: false, count: w * h), suite = [0]
        dehors[0] = true
        while let i = suite.popLast() {
            let x = i % w
            for j in [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, i - w, i + w] where j >= 0 && j < w * h && !dehors[j] && px[j * 4 + 3] < 128 { dehors[j] = true; suite.append(j) }
        }
        for i in 0..<(w * h) where !dehors[i] && px[i * 4 + 3] < 128 { px[i * 4 + 3] = 255 }
        ctx.setBlendMode(.sourceIn)
        ctx.setFillColor(red: 1, green: 0xFD / 255, blue: 0xF7 / 255, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setBlendMode(.normal)
        ctx.draw(art, in: place)
        return ctx.makeImage()
    }
}
