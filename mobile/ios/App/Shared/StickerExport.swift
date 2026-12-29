import Foundation

// Un sticker obtenu qui sort de l'app : qui a le droit de sortir, sous quel nom, dans quel lot WhatsApp, et dans quel format.
// Sans interface : mobile/ios/tests/partage-test.swift.

// MARK: Qui a le droit de sortir

/// Un sticker que le membre a, et dont il a déjà vu la révélation. Il ne se construit que depuis sa collection : tout ce qui partage, enregistre ou
/// exporte demande ce type, donc un objectif ou un secret pas encore gagné ne peut pas y entrer. Il ne porte ni membre, ni date, ni règle.
struct StickerObtenu: Equatable, Identifiable {
    let id: String, name: String, family: String
    /// Chemin du dessin sur le site.
    let art: String
    private init(id: String, name: String, family: String, art: String) { self.id = id; self.name = name; self.family = family; self.art = art }

    /// La seule porte. `stuck` : ce que la planche montre (PassportModel.stickers) ; un sticker qui attend d'être collé n'en est pas.
    static func collection(_ passport: Passport, stuck: [Passport.Sticker]) -> [StickerObtenu] {
        let shown = Set(stuck.map(\.id)), toWin = Set(passport.goals.map(\.id))
        return passport.stickers.compactMap { s in
            guard shown.contains(s.id), !toWin.contains(s.id), let art = s.art, Self.known(art) else { return nil }
            return StickerObtenu(id: s.id, name: s.name, family: art.hasPrefix(Self.session) ? "secret" : s.family, art: art)
        }
    }

    private static let session = "/api/me/secrets/", library = "/brand/stickers/png/"
    /// Un dessin de la maison, ou celui d'un secret que le site ne sert qu'à qui l'a. Rien d'autre ne se télécharge.
    private static func known(_ art: String) -> Bool { [session, library, "/brand/city-stamps/png/"].contains { art.hasPrefix($0) } && art.hasSuffix(".png") && !art.contains("..") }

    var isSecret: Bool { family == "secret" }
    /// Le même dessin en 1024 px (scripts/stickers-hd.mjs). Un secret n'en a pas : son dessin n'a aucune adresse publique.
    var fine: String? { art.hasPrefix(Self.library) ? "/brand/stickers/hd/" + art.dropFirst(Self.library.count) : nil }
    /// Ce qui se lit hors de l'app : dans la feuille d'iOS, sur le fichier, dans WhatsApp. Un secret ne s'y nomme pas.
    var publicName: String { isSecret ? "Sticker Where’s Coffee?" : name }
    var fileName: String {
        let plain = (isSecret ? "" : name).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
        let words = plain.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return (["wheres-coffee"] + words.map(String.init)).joined(separator: "-").prefix(60) + ".png"
    }
}

// MARK: Les lots WhatsApp

/// Un lot que WhatsApp accepte : de 3 à 30 stickers, un nom, un identifiant (github.com/WhatsApp/stickers, iOS/README.md).
struct StickerLot: Equatable, Identifiable {
    static let least = 3, most = 30
    let id: String, title: String, stickers: [StickerObtenu]
    /// Le nom affiché dans WhatsApp.
    var name: String { "Where’s Coffee? " + title }

    /// Les familles, dans l'ordre de la planche. Les secrets n'ont pas de lot à leur nom : ils se rangent dans « Un peu de tout ».
    private static let families = [("quartier", "Quartiers"), ("ville", "Villes"), ("theme", "Envies"), ("voyage", "Voyage"), ("habitudes", "Habitudes"), ("avis", "Avis"), ("bienvenue", "Bienvenue"), ("eclaireurs", "Les Éclaireurs"), ("boutique", "Boutique")]
    private static let mixed = "Un peu de tout"

    /// Une famille d'au moins trois stickers fait son lot. Le reste se réunit ; s'il n'y en a qu'un ou deux, la plus petite famille les rejoint.
    /// Vide sous trois stickers : WhatsApp refuse, et on ne complète jamais avec un sticker que le membre n'a pas.
    static func lots(_ all: [StickerObtenu]) -> [StickerLot] {
        var seen = Set<String>()
        let mine = all.filter { seen.insert($0.art).inserted } // un dessin peut servir à deux stickers : une fois dans WhatsApp
        guard mine.count >= least else { return [] }
        var groups = families.map { f in (key: f.0, title: f.1, stickers: mine.filter { $0.family == f.0 }) }.filter { $0.stickers.count >= least }
        let taken = Set(groups.map(\.key))
        var rest = mine.filter { !taken.contains($0.family) }
        if !rest.isEmpty, rest.count < least, let small = groups.indices.min(by: { groups[$0].stickers.count < groups[$1].stickers.count }) { rest = groups.remove(at: small).stickers + rest }
        if !rest.isEmpty { groups.append((key: "melange", title: groups.isEmpty ? "Ma planche" : mixed, stickers: rest)) }
        return groups.flatMap { g -> [StickerLot] in
            let parts = (g.stickers.count + most - 1) / most, n = g.stickers.count
            return (0..<parts).map { p in
                let some = Array(g.stickers[(n * p / parts)..<(n * (p + 1) / parts)]) // parts égales : 31 font 15 et 16, jamais 30 et 1
                return StickerLot(id: "coffee.wheres.\(g.key).\(mark(some))", title: parts == 1 ? g.title : "\(g.title) \(p + 1)", stickers: some)
            }
        }
    }
    /// WhatsApp reconnaît un lot à son identifiant et ne met pas à jour un lot déjà ajouté : un lot qui a grandi porte donc un autre identifiant.
    private static func mark(_ stickers: [StickerObtenu]) -> String {
        String(stickers.map(\.art).sorted().joined(separator: "|").utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }, radix: 16)
    }
}

/// Ce que WhatsApp lit dans le presse-papiers : du JSON, chaque sticker en WebP et l'icône du lot en PNG, en base 64.
enum WhatsAppPaper {
    static let type = "net.whatsapp.third-party.sticker-pack"
    static let side = 512, tray = 96, room = 16
    static let maxSticker = 100 * 1024, maxTray = 50 * 1024
    enum Refusal: Error, Equatable { case count, sticker, tray, text }

    /// Les mêmes contrôles que le code officiel, avant d'ouvrir WhatsApp : un lot refusé là-bas ne dit pas pourquoi.
    static func data(_ lot: StickerLot, tray icon: Data, webp: [Data]) throws -> Data {
        guard (StickerLot.least...StickerLot.most).contains(webp.count), webp.count == lot.stickers.count else { throw Refusal.count }
        guard webp.allSatisfy({ !$0.isEmpty && $0.count <= maxSticker }) else { throw Refusal.sticker }
        guard !icon.isEmpty, icon.count <= maxTray else { throw Refusal.tray }
        guard lot.name.count <= 128, lot.id.count <= 128 else { throw Refusal.text }
        let stickers = zip(lot.stickers, webp).map { s, image -> [String: Any] in
            ["image_data": image.base64EncodedString(), "emojis": ["☕"], "accessibility_text": String(s.publicName.prefix(125))]
        }
        return try JSONSerialization.data(withJSONObject: ["identifier": lot.id, "name": lot.name, "publisher": "Where’s Coffee?", "tray_image": icon.base64EncodedString(), "stickers": stickers])
    }
}

// MARK: Le PNG

enum PlainPNG {
    private static let kept: Set<String> = ["IHDR", "PLTE", "tRNS", "IDAT", "IEND", "sRGB", "gAMA", "cHRM", "iCCP", "sBIT"]
    /// Le même PNG, au pixel près, sans texte, date ni donnée d'appareil. nil : ce n'est pas un PNG entier.
    static func clean(_ png: Data) -> Data? {
        let b = [UInt8](png), head: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
        guard b.count > 8, Array(b[0..<8]) == head else { return nil }
        var out = head, at = 8
        while at + 12 <= b.count {
            let size: Int = b[at..<at + 4].reduce(0) { (sum: Int, byte: UInt8) -> Int in (sum << 8) | Int(byte) }, end = at + 12 + size
            guard end <= b.count, let name = String(bytes: b[at + 4..<at + 8], encoding: .ascii) else { return nil }
            if kept.contains(name) { out += b[at..<end] }
            if name == "IEND" { return Data(out) }
            at = end
        }
        return nil
    }
}

// MARK: Le WebP

/// Un sticker en WebP sans perte, format « VP8L » (RFC 9649). iOS lit le WebP mais ne sait pas l'écrire, et WhatsApp n'accepte que lui.
/// Ne sait faire qu'une chose : une image de 256 couleurs au plus, transparence comprise. Un dessin en aplats n'en demande pas plus, et pèse trois
/// à dix fois moins que la limite de WhatsApp.
enum StickerWebP {
    /// `rgba` : rouge, vert, bleu déjà multipliés par l'opacité, puis l'opacité, ligne par ligne, comme les rend Core Graphics.
    static func encode(premultiplied rgba: [UInt8], width w: Int, height h: Int) -> Data? {
        guard w > 0, h > 0, w <= 16_384, h <= 16_384, rgba.count == w * h * 4 else { return nil }
        let (palette, pixels) = StickerInks.reduce(rgba)
        var bits = Bits()
        bits.put(0x2F, 8); bits.put(w - 1, 14); bits.put(h - 1, 14); bits.put(1, 1); bits.put(0, 3)
        // Une seule transformation : la palette. Chaque couleur s'écrit comme sa différence avec la précédente.
        bits.put(1, 1); bits.put(3, 2); bits.put(palette.count - 1, 8)
        var last: [UInt8] = [0, 0, 0, 0]
        let steps = palette.map { (c: [UInt8]) -> [UInt8] in defer { last = c }; return (0..<4).map { (k: Int) -> UInt8 in c[k] &- last[k] } }
        bits.put(0, 1) // pas de cache de couleurs
        let trees = (0..<4).map { (c: Int) -> Tree in Tree(count(steps.map { (s: [UInt8]) -> Int in Int(s[c]) }, c == 1 ? 280 : 256)) }, none = Tree([Int](repeating: 0, count: 40))
        for tree in [trees[1], trees[0], trees[2], trees[3], none] { tree.write(to: &bits) }
        for s in steps { trees[1].put(Int(s[1]), &bits); trees[0].put(Int(s[0]), &bits); trees[2].put(Int(s[2]), &bits); trees[3].put(Int(s[3]), &bits) }
        bits.put(0, 1) // plus de transformation

        // L'image : des numéros de couleur, rangés dans le vert. En dessous de 17 couleurs, le format en met plusieurs par pixel.
        let bundle = palette.count <= 2 ? 3 : palette.count <= 4 ? 2 : palette.count <= 16 ? 1 : 0, wide = (w + (1 << bundle) - 1) >> bundle
        var cells = pixels
        if bundle > 0 {
            cells = [UInt8](repeating: 0, count: wide * h)
            let mask = (1 << bundle) - 1, step = 8 >> bundle
            for y in 0..<h {
                for x in 0..<w {
                    let shift = UInt8((x & mask) * step)
                    cells[y * wide + (x >> bundle)] |= pixels[y * w + x] << shift
                }
            }
        }
        let tokens = matches(cells, width: wide)
        var green = [Int](repeating: 0, count: 280), far = [Int](repeating: 0, count: 40)
        for t in tokens { if t.length == 0 { green[Int(t.value)] += 1 } else { green[256 + prefix(t.length).code] += 1; far[prefix(t.distance).code] += 1 } }
        let greens = Tree(green), fars = Tree(far), zero = Tree(count([0], 256)), full = Tree(count([255], 256))
        bits.put(0, 1); bits.put(0, 1) // ni cache, ni codes par zone
        for tree in [greens, zero, zero, full, fars] { tree.write(to: &bits) }
        for t in tokens {
            if t.length == 0 { greens.put(Int(t.value), &bits); continue }
            let l = prefix(t.length), d = prefix(t.distance)
            greens.put(256 + l.code, &bits); bits.put(l.extra, l.bits)
            fars.put(d.code, &bits); bits.put(d.extra, d.bits)
        }

        let body = bits.bytes, odd = body.count & 1
        func size(_ n: Int) -> [UInt8] { (0..<4).map { (k: Int) -> UInt8 in UInt8(truncatingIfNeeded: n >> (k * 8)) } }
        var file = Data("RIFF".utf8)
        file.append(contentsOf: size(12 + body.count + odd))
        file.append(contentsOf: "WEBPVP8L".utf8)
        file.append(contentsOf: size(body.count))
        file.append(contentsOf: body)
        if odd == 1 { file.append(0) }
        return file
    }

    private static func count(_ values: [Int], _ size: Int) -> [Int] { var n = [Int](repeating: 0, count: size); for v in values { n[v] += 1 }; return n }

    /// Une valeur en préfixe et bits supplémentaires (RFC 9649, 5.2.2).
    private static func prefix(_ value: Int) -> (code: Int, bits: Int, extra: Int) {
        let v = value - 1
        if v < 4 { return (v, 0, 0) }
        let high = Int.bitWidth - 1 - v.leadingZeroBitCount, second = v >> (high - 1) & 1
        return (2 * high + second, high - 1, v & ((1 << (high - 1)) - 1))
    }

    /// Un numéro de couleur (longueur nulle), ou la copie de ce qui a déjà été écrit.
    private struct Token { var value: UInt8 = 0, length = 0, distance = 0 }

    private static func matches(_ px: [UInt8], width w: Int) -> [Token] {
        let n = px.count, least = 4, most = 4096, tries = 48
        // Les écarts proches ont leur propre numéro : la ligne du dessus, le pixel d'avant, puis leurs voisins.
        let near = [w, 1, w + 1, w - 1, 2 * w, 2, 2 * w + 1, 2 * w - 1, w + 2, w - 2]
        var out: [Token] = [], head = [Int32](repeating: -1, count: 1 << 15), before = [Int32](repeating: -1, count: n)
        px.withUnsafeBufferPointer { p in
            func hash(_ i: Int) -> Int { Int((StickerInks.join(p[i], p[i + 1], p[i + 2], p[i + 3]) &* 0x9E37_79B1) >> 17) }
            func note(_ i: Int) { if i + least <= n { let k = hash(i); before[i] = head[k]; head[k] = Int32(i) } }
            func best(_ i: Int) -> (length: Int, from: Int) {
                guard i + least <= n else { return (0, 0) }
                let room = min(most, n - i)
                var length = 0, from = 0
                func look(_ back: Int) {
                    guard back > 0, back <= i, length < room, p[i - back + length] == p[i + length] else { return }
                    var l = 0
                    while l < room, p[i - back + l] == p[i + l] { l += 1 }
                    if l > length { length = l; from = back }
                }
                look(w); look(1); look(w + 1); look(w - 1)
                var k = head[hash(i)], left = tries
                while k >= 0, left > 0, length < room, i - Int(k) < (1 << 20) - 120 { look(i - Int(k)); k = before[Int(k)]; left -= 1 }
                return length >= least ? (length, from) : (0, 0)
            }
            var i = 0
            while i < n {
                let now = best(i)
                note(i)
                if now.length > 0, now.length >= 32 || best(i + 1).length <= now.length + 1 { // sinon, la copie qui commence au pixel suivant est meilleure
                    let code = near.firstIndex(of: now.from).map { $0 + 1 } ?? now.from + 120
                    out.append(Token(length: now.length, distance: code))
                    for q in i + 1..<i + now.length { note(q) }
                    i += now.length
                } else { out.append(Token(value: p[i])); i += 1 }
            }
        }
        return out
    }

    private struct Bits {
        var bytes: [UInt8] = []
        private var used = 0
        mutating func put(_ value: Int, _ count: Int) {
            for k in 0..<count {
                if used == 0 { bytes.append(0) }
                bytes[bytes.count - 1] |= UInt8(value >> k & 1) << UInt8(used)
                used = (used + 1) & 7
            }
        }
    }

    /// Un code de Huffman canonique et la façon dont le format l'écrit.
    private struct Tree {
        private let lengths: [Int], codes: [Int]
        /// Un seul symbole : il ne prend aucun bit. Aucun : le code du zéro.
        private let only: Int?
        init(_ counts: [Int], limit: Int = 15) {
            let used = counts.indices.filter { counts[$0] > 0 }
            guard used.count > 1 else { only = used.first ?? 0; lengths = counts.map { $0 > 0 ? 1 : 0 }; codes = counts.map { _ in 0 }; return }
            only = nil; lengths = Self.lengths(counts, used, limit); codes = Self.codes(lengths)
        }
        func put(_ symbol: Int, _ bits: inout Bits) { if only == nil { bits.put(codes[symbol], lengths[symbol]) } }

        func write(to bits: inout Bits) {
            if let only, only < 256 { // code simple, un symbole
                bits.put(1, 1); bits.put(0, 1); bits.put(only > 1 ? 1 : 0, 1); bits.put(only, only > 1 ? 8 : 1)
                return
            }
            // Les longueurs, avec leurs répétitions : 16 redit la dernière non nulle, 17 et 18 sont des suites de zéros.
            var runs: [(symbol: Int, extra: Int, bits: Int)] = [], i = 0, last = 8
            while i < lengths.count {
                let v = lengths[i]
                var n = 1
                while i + n < lengths.count, lengths[i + n] == v { n += 1 }
                i += n
                if v == 0 {
                    while n >= 11 { let k = min(n, 138); runs.append((18, k - 11, 7)); n -= k }
                    if n >= 3 { runs.append((17, n - 3, 3)); n = 0 }
                } else {
                    if v != last { runs.append((v, 0, 0)); n -= 1; last = v }
                    while n >= 3 { let k = min(n, 6); runs.append((16, k - 3, 2)); n -= k }
                }
                for _ in 0..<n { runs.append((v, 0, 0)) }
            }
            var counts = [Int](repeating: 0, count: 19)
            for r in runs { counts[r.symbol] += 1 }
            let small = Tree(counts, limit: 7), order = [17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
            let kept = max(4, (order.lastIndex { small.lengths[$0] > 0 } ?? 0) + 1)
            bits.put(0, 1); bits.put(kept - 4, 4)
            for s in order.prefix(kept) { bits.put(small.lengths[s], 3) }
            bits.put(0, 1) // toutes les longueurs suivent
            for r in runs { small.put(r.symbol, &bits); bits.put(r.extra, r.bits) }
        }

        /// Les deux plus rares se réunissent jusqu'à la dernière. Trop profond pour le format : on rapproche les poids et on recommence.
        private static func lengths(_ counts: [Int], _ used: [Int], _ limit: Int) -> [Int] {
            var floor = 1
            while true {
                var nodes = used.map { (weight: max(counts[$0], floor), leaves: [$0]) }, out = [Int](repeating: 0, count: counts.count)
                while nodes.count > 1 {
                    nodes.sort { $0.weight > $1.weight }
                    let a = nodes.removeLast(), b = nodes.removeLast()
                    for leaf in a.leaves + b.leaves { out[leaf] += 1 }
                    nodes.append((a.weight + b.weight, a.leaves + b.leaves))
                }
                if out.max()! <= limit { return out }
                floor *= 2
            }
        }
        /// Codes canoniques, à l'envers : le format lit le bit de poids faible d'abord.
        private static func codes(_ lengths: [Int]) -> [Int] {
            var next = 0, out = [Int](repeating: 0, count: lengths.count)
            for l in 1...15 {
                for s in lengths.indices where lengths[s] == l {
                    for k in 0..<l where (next >> k) & 1 == 1 { out[s] |= 1 << (l - 1 - k) }
                    next += 1
                }
                next <<= 1
            }
            return out
        }
    }
}

/// Les encres d'un dessin : ses 256 couleurs, transparences du bord comprises. Un dessin qui en a moins ne change pas d'un pixel.
enum StickerInks {
    static func reduce(_ rgba: [UInt8]) -> (palette: [[UInt8]], pixels: [UInt8]) {
        var tally: [UInt32: Int] = [:]
        let colors = stride(from: 0, to: rgba.count, by: 4).map { (i: Int) -> UInt32 in rgba[i + 3] == 0 ? 0 : join(rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3]) }
        for c in colors { tally[c, default: 0] += 1 }
        var boxes: [[Ink]] = [tally.map { Ink(color: $0.key, count: $0.value) }.sorted { $0.color < $1.color }]
        // On coupe toujours la boîte dont les couleurs s'écartent le plus, pondérées par leur place dans l'image.
        func spread(_ box: [Ink]) -> (score: Double, axis: Int) {
            guard box.count > 1 else { return (0, 0) }
            let total = Double(box.reduce(0) { $0 + $1.count })
            var most: (score: Double, axis: Int) = (0, 0)
            for k in 0..<4 {
                var sum = 0.0, score = 0.0
                for c in box { sum += Double(part(c.color, k) * c.count) }
                for c in box { let d = Double(part(c.color, k)) - sum / total; score += d * d * Double(c.count) }
                if score > most.score { most = (score, k) }
            }
            return most
        }
        var spreads = boxes.map(spread)
        while boxes.count < 256, let i = spreads.indices.max(by: { spreads[$0].score < spreads[$1].score }), spreads[i].score > 0 {
            let axis = spreads[i].axis, box = boxes[i].sorted { (a: Ink, b: Ink) -> Bool in (part(a.color, axis), a.color) < (part(b.color, axis), b.color) }
            let mean = average(box, axis)
            let cut = min(box.count - 1, max(1, box.firstIndex { part($0.color, axis) > mean } ?? 1))
            boxes[i] = Array(box[..<cut]); boxes.append(Array(box[cut...]))
            spreads[i] = spread(boxes[i]); spreads.append(spread(boxes[boxes.count - 1]))
        }
        // La couleur d'une boîte est celle qui y domine, exacte : le Cobalt de la maison reste le Cobalt. Sinon, la moyenne.
        let inks = boxes.map { (box: [Ink]) -> UInt32 in
            let total = box.reduce(0) { $0 + $1.count }, top = box.max { $0.count < $1.count }!
            if top.count * 2 >= total { return top.color }
            let mean = (0..<4).map { (k: Int) -> UInt8 in UInt8(average(box, k)) }
            return join(mean[0], mean[1], mean[2], mean[3])
        }
        var unique: [UInt32] = [], place: [UInt32: Int] = [:]
        for c in inks.sorted() where place[c] == nil { place[c] = unique.count; unique.append(c) }
        var number: [UInt32: UInt8] = [:]
        for c in tally.keys {
            if let exact = place[c] { number[c] = UInt8(exact); continue }
            var nearest = 0, least = Int.max
            for i in unique.indices { let g = gap(c, unique[i]); if g < least { least = g; nearest = i } }
            number[c] = UInt8(nearest)
        }
        let palette = unique.map { (c: UInt32) -> [UInt8] in // le format veut des couleurs que l'opacité n'a pas déjà éteintes
            let a = part(c, 3)
            guard a > 0 else { return [0, 0, 0, 0] }
            let plain = (0..<3).map { (k: Int) -> UInt8 in UInt8(min(255, (part(c, k) * 255 + a / 2) / a)) }
            return plain + [UInt8(a)]
        }
        return (palette, colors.map { number[$0]! })
    }
    private struct Ink { let color: UInt32, count: Int }
    static func join(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> UInt32 {
        let low = UInt32(r) | (UInt32(g) << 8), high = UInt32(b) | (UInt32(a) << 8)
        return low | (high << 16)
    }
    private static func part(_ c: UInt32, _ k: Int) -> Int { Int((c >> UInt32(k * 8)) & 0xFF) }
    private static func average(_ box: [Ink], _ k: Int) -> Int {
        var sum = 0, total = 0
        for c in box { sum += part(c.color, k) * c.count; total += c.count }
        return (sum + total / 2) / total
    }
    private static func gap(_ a: UInt32, _ b: UInt32) -> Int {
        var sum = 0
        for k in 0..<4 { let d = part(a, k) - part(b, k); sum += d * d }
        return sum
    }
}
