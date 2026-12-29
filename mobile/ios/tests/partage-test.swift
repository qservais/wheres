import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

// Ce qui sort de l'app avec un sticker, sans simulateur (README.md). Membres et stickers inventés.
@main struct PartageTest {
    static func sticker(_ id: String, _ family: String, art: String? = nil) -> [String: Any] { ["id": id, "name": "Été à \(id)", "description": "Test.", "family": family, "art": art ?? "/brand/stickers/png/\(id).png", "seen": true, "awardedOn": "2026-11-02"] }
    static func some(_ n: Int, _ family: String) -> [[String: Any]] { (0..<n).map { sticker("\(family)-\($0)", family) } }
    static func passport(_ stickers: [[String: Any]], goals: [[String: Any]] = []) -> Passport { Passport(["signedIn": true, "counts": [String: Any](), "cities": [[String: Any]](), "stickers": stickers, "goals": goals])! }
    static func all(_ stickers: [[String: Any]]) -> [StickerObtenu] { let p = passport(stickers); return StickerObtenu.collection(p, stuck: p.stickers) }

    static func main() {
        garde(); secret(); lots(); papier(); png(); webp(); encres()
        print("partage des stickers : ok")
    }

    static func garde() {
        let goal: [String: Any] = ["id": "but", "name": "But", "family": "ville", "current": 1, "target": 5]
        let p = passport([sticker("a", "ville"), sticker("b", "ville"), sticker("but", "ville"), sticker("nu", "ville", art: "https://ailleurs.example/x.png"), sticker("haut", "ville", art: "/brand/stickers/png/../../secret.png"), ["id": "sans", "name": "Sans dessin", "family": "ville"]], goals: [goal])
        let stuck = p.stickers.filter { $0.id != "b" }
        precondition(StickerObtenu.collection(p, stuck: stuck).map(\.id) == ["a"], "ni un sticker à révéler, ni un objectif, ni un dessin d'ailleurs, ni un sticker sans dessin")
        precondition(StickerObtenu.collection(p, stuck: []).isEmpty)
        let other = passport([sticker("z", "ville")])
        precondition(StickerObtenu.collection(p, stuck: other.stickers).isEmpty, "ce que montrait un autre passeport n'ouvre rien")
        let a = all([sticker("quartiers/x", "quartier")])[0]
        precondition(a.fine == "/brand/stickers/hd/quartiers/x.png" && a.fileName == "wheres-coffee-ete-a-quartiers-x.png", "\(a.fileName)")
    }

    static func secret() {
        for s in all([sticker("s1", "secret", art: "/api/me/secrets/s1.png"), sticker("s2", "ville", art: "/api/me/secrets/s2.png")]) {
            precondition(s.isSecret && s.fine == nil, "aucune adresse publique ne se devine")
            precondition(s.fileName == "wheres-coffee.png" && !s.publicName.contains("Été"), "son nom reste dans l'app")
        }
        let lots = StickerLot.lots(all(some(4, "ville") + (0..<3).map { sticker("s\($0)", "secret", art: "/api/me/secrets/s\($0).png") }))
        precondition(lots.map(\.title) == ["Villes", "Un peu de tout"] && !lots.contains { $0.id.contains("secret") || $0.name.lowercased().contains("secret") }, "aucun lot ne dit qu'il y a des secrets")
        let paper = String(data: try! WhatsAppPaper.data(lots[1], tray: Data([1]), webp: Array(repeating: Data([1]), count: 3)), encoding: .utf8)!
        precondition(!paper.contains("\u{00C9}t\u{00E9}") && !paper.contains("2026") && !paper.contains("Test."), "ni nom de secret, ni date, ni règle")
    }

    static func lots() {
        func sizes(_ s: [[String: Any]]) -> [Int] { StickerLot.lots(all(s)).map(\.stickers.count) }
        precondition(sizes([]).isEmpty && sizes(some(2, "ville")).isEmpty && sizes(some(1, "ville") + some(1, "avis")).isEmpty, "moins de trois : pas de lot")
        precondition(StickerLot.lots(all(some(1, "ville") + some(1, "avis") + some(1, "quartier"))).map(\.title) == ["Ma planche"])
        precondition(StickerLot.lots(all(some(3, "ville") + some(5, "quartier"))).map(\.title) == ["Quartiers", "Villes"], "l'ordre de la planche")
        precondition(sizes(some(3, "ville") + some(1, "avis")) == [4], "un sticker seul rejoint la plus petite famille")
        precondition(sizes(some(6, "ville") + some(3, "avis") + some(2, "theme")) == [6, 5])
        precondition(sizes(some(31, "quartier")) == [15, 16] && sizes(some(61, "quartier")) == [20, 20, 21] && sizes(some(30, "quartier")) == [30])
        precondition(sizes([sticker("a", "ville", art: "/brand/stickers/png/x.png"), sticker("b", "ville", art: "/brand/stickers/png/x.png"), sticker("c", "ville")]).isEmpty, "deux fois le même dessin ne font pas deux stickers")
        for n in 3...75 { // rien ne se perd, rien ne se double, tout lot est valable
            let mine = all(some(n / 2, "quartier") + some(n - n / 2 - n / 5, "ville") + some(n / 5, "avis")), lots = StickerLot.lots(mine), out = lots.flatMap(\.stickers)
            precondition(Set(out.map(\.id)) == Set(mine.map(\.id)) && out.count == mine.count && lots.allSatisfy { (3...30).contains($0.stickers.count) } && Set(lots.map(\.id)).count == lots.count, "\(n)")
        }
        let three = StickerLot.lots(all(some(3, "ville")))[0], four = StickerLot.lots(all(some(4, "ville")))[0], turned = StickerLot.lots(all(some(3, "ville").reversed()))[0]
        precondition(three.id != four.id && three.id == turned.id, "un lot qui grandit est un autre lot ; l'ordre ne compte pas")
        precondition(three.id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_. ".contains($0)) }, "les lettres que WhatsApp accepte")
    }

    static func papier() {
        let lot = StickerLot.lots(all(some(3, "ville")))[0], image = Data([1, 2, 3])
        func refusal(_ tray: Data, _ webp: [Data]) -> WhatsAppPaper.Refusal? { do { _ = try WhatsAppPaper.data(lot, tray: tray, webp: webp); return nil } catch { return error as? WhatsAppPaper.Refusal } }
        precondition(refusal(image, [image, image]) == .count && refusal(image, [image, image, Data()]) == .sticker && refusal(image, [image, image, Data(count: 102_401)]) == .sticker)
        precondition(refusal(Data(), [image, image, image]) == .tray && refusal(Data(count: 51_201), [image, image, image]) == .tray && refusal(image, [image, image, Data(count: 102_400)]) == nil)
        let json = try! JSONSerialization.jsonObject(with: try! WhatsAppPaper.data(lot, tray: image, webp: [image, image, image])) as! [String: Any], one = (json["stickers"] as! [[String: Any]])[0]
        precondition(Set(json.keys) == ["identifier", "name", "publisher", "tray_image", "stickers"] && json["name"] as? String == "Where’s Coffee? Villes")
        precondition(one["image_data"] as? String == image.base64EncodedString() && one["emojis"] as? [String] == ["☕"] && one["accessibility_text"] as? String == "Été à ville-0")
    }

    static func png() {
        func chunk(_ name: String, _ body: [UInt8]) -> [UInt8] {
            var out: [UInt8] = [0, 0, 0, UInt8(body.count)]
            out += Array(name.utf8); out += body; out += [9, 9, 9, 9]
            return out
        }
        func file(_ parts: [UInt8]...) -> Data { Data(parts.reduce([137, 80, 78, 71, 13, 10, 26, 10], +)) }
        let ihdr = chunk("IHDR", [1]), idat = chunk("IDAT", [2, 3]), end = chunk("IEND", [])
        let clean = PlainPNG.clean(file(ihdr, chunk("tEXt", [4]), chunk("eXIf", [5]), idat, chunk("tIME", [6]), end, [7, 7]))
        precondition(clean == file(ihdr, idat, end), "ni texte, ni date, ni donnée d'appareil")
        precondition(PlainPNG.clean(Data("<!doctype html>".utf8)) == nil && PlainPNG.clean(file(ihdr, idat)) == nil && PlainPNG.clean(file([255, 255, 255, 255, 73, 68, 65, 84, 0, 0, 0, 0])) == nil, "une page d'erreur ou un fichier coupé ne sort pas")
    }

    /// Des images aux bords du format : peu de couleurs (plusieurs pixels par case), 256, bruit, longues répétitions, une seule couleur.
    static func webp() {
        var seed: UInt32 = 7
        func dice() -> Int { seed = seed &* 1_664_525 &+ 1_013_904_223; return Int(seed >> 8) }
        for (w, h, n) in [(1, 1, 1), (7, 5, 2), (33, 17, 4), (40, 31, 16), (41, 31, 17), (64, 64, 256), (300, 40, 1), (512, 512, 40)] {
            let inks = (0..<n).map { k -> [UInt8] in k == 0 ? [0, 0, 0, 0] : [UInt8(dice() & 255), UInt8(dice() & 255), UInt8(k), 255] }
            for noisy in [true, false] {
                var px: [UInt8] = []
                for i in 0..<w * h { px += inks[(noisy ? dice() : i / 9) % n] }
                let file = [UInt8](StickerWebP.encode(premultiplied: px, width: w, height: h)!)
                func number(_ at: Int) -> Int { (0..<4).reduce(0) { (sum: Int, k: Int) -> Int in sum | (Int(file[at + k]) << (8 * k)) } }
                let size = number(4), bits = number(21)
                precondition(Array(file[0..<4]) == Array("RIFF".utf8) && Array(file[8..<16]) == Array("WEBPVP8L".utf8) && size == file.count - 8 && file.count % 2 == 0 && file[20] == 0x2F, "l'enveloppe")
                precondition(bits & 0x3FFF == w - 1 && (bits >> 14) & 0x3FFF == h - 1 && bits >> 28 == 1, "la taille, et la transparence annoncée")
                #if canImport(ImageIO)
                precondition(lu(Data(file)) == px, "iOS relit le même dessin, au pixel près : \(w) × \(h), \(n) couleurs")
                #endif
            }
        }
        precondition(StickerWebP.encode(premultiplied: [0, 0, 0], width: 1, height: 1) == nil && StickerWebP.encode(premultiplied: [], width: 0, height: 0) == nil)
    }
    #if canImport(ImageIO)
    static func lu(_ data: Data) -> [UInt8]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var out = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let done = out.withUnsafeMutableBytes { raw -> Bool in
            guard let page = CGContext(data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            page.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return done ? out : nil
    }
    #endif

    static func encres() {
        let cobalt: [UInt8] = [0x20, 0x44, 0xB8, 255]
        var px: [UInt8] = []
        for i in 0..<10_000 { px += i < 9_000 ? cobalt : [UInt8(i % 250), UInt8(i / 40 % 250), 90, 255] }
        px += [0, 0, 0, 0]
        let (palette, pixels) = StickerInks.reduce(px)
        precondition(palette.count <= 256 && pixels.count == 10_001 && palette[Int(pixels[0])] == cobalt, "l'aplat garde sa couleur exacte")
        precondition(palette[Int(pixels[10_000])] == [0, 0, 0, 0], "le vide reste vide")
        precondition(StickerInks.reduce([64, 0, 0, 128]).palette == [[128, 0, 0, 128]], "l'opacité n'assombrit pas la couleur")
    }
}
