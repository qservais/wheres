import SwiftUI
import UIKit

// Un sticker de la maison : le dessin tel quel, sa marge de papier découpée au plus près, son épaisseur, et la place qu'il laisse avant d'arriver.
// La découpe se calcule une fois, hors du fil principal, puis le sticker n'est plus qu'une image : une feuille de cent stickers défile sans ombre à calculer.

// MARK: La découpe

/// Un dessin découpé, prêt à poser. `span` : le côté de l'image, marge comprise, en côtés du dessin. `reach` : jusqu'où va la silhouette vers le coin bas droit.
final class DieCut {
    let image: UIImage, span: CGFloat, reach: CGFloat
    init(image: UIImage, span: CGFloat, reach: CGFloat) { self.image = image; self.span = span; self.reach = reach }
}

/// La lame. Elle suit le dessin à distance, passe droit au-dessus des petits creux et ne laisse aucun trou, comme une vraie prédécoupe.
enum StickerBlade {
    /// La marge de papier autour de l'encre, et le creux que la lame saute, en fractions du côté du dessin.
    static let margin: CGFloat = 0.032, leap: CGFloat = 0.075

    /// Le sticker en couleurs ; son emplacement en creux, rempli de Miel à cette part (0 à 1) ; ou son dessin imprimé d'avance, en une encre.
    /// `line` : le trait de coupe de cette impression, en fractions du côté ; `strong` : le contraste accru.
    enum Finish: Equatable, Sendable { case sticker, hollow(Double), oneInk(line: CGFloat, strong: Bool = false) }

    static func cut(_ art: CGImage, pixels n: Int, finish: Finish = .sticker) -> DieCut? {
        guard n > 8 else { return nil }
        let side = CGFloat(n), jump = Float(side * leap), rim = jump - Float(side * margin), pad = Int(jump.rounded(.up)) + 2, w = n + 2 * pad, count = w * w
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: w, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        let k = side / CGFloat(max(art.width, art.height, 1)), size = CGSize(width: CGFloat(art.width) * k, height: CGFloat(art.height) * k)
        ctx.draw(art, in: CGRect(x: (CGFloat(w) - size.width) / 2, y: (CGFloat(w) - size.height) / 2, width: size.width, height: size.height))
        let px = raw.bindMemory(to: UInt8.self, capacity: count * 4)

        // On élargit l'encre d'un grand pas, puis on revient : les creux étroits restent fermés, le contour garde sa marge.
        let out = distances(to: (0..<count).map { px[$0 * 4 + 3] >= 128 }, w), back = distances(to: out.map { $0 > jump }, w)
        var paper = back.map { min(1, max(0, $0 - rim + 0.5)) }
        // Ce que le bord de l'image n'atteint pas est un trou dans le sticker : la lame n'y va pas.
        var seen = [Bool](repeating: false, count: count), next = [0]
        seen[0] = true
        while let i = next.popLast() {
            let x = i % w
            for j in [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, i - w, i + w] where j >= 0 && j < count && !seen[j] && paper[j] < 0.5 { seen[j] = true; next.append(j) }
        }
        var top = w, bottom = 0, reach = 0
        for i in 0..<count {
            if paper[i] < 0.5, !seen[i] { paper[i] = 1 }
            if paper[i] >= 0.5 { top = min(top, i / w); bottom = max(bottom, i / w); reach = max(reach, i / w + i % w) }
        }

        if case .oneInk(let line, let strong) = finish {
            // Le trait suit le dehors seulement : un petit creux refermé par la lame n'en a pas.
            let rimmed = distances(to: (0..<count).map { seen[$0] && paper[$0] < 0.5 }, w)
            imprint(px, paper: paper, edge: rimmed, line: Float(side * line), strong: strong)
            return ctx.makeImage().map { DieCut(image: UIImage(cgImage: $0), span: CGFloat(w) / side, reach: CGFloat(reach) / CGFloat(w)) }
        }

        // Tout se peint en un passage. Le sticker : l'encre, sur le papier, sur la tranche. Le trou : un fond d'ombre, plus noir sous le bord d'où vient la lumière.
        let edge = max(1, Int((side * 0.008).rounded())), deep = max(1, Int((side * 0.022).rounded()))
        let hi = parts(DesignTokens.paperHi), ink = parts(DesignTokens.espresso), miel = parts(DesignTokens.miel)
        let slice = zip(parts(DesignTokens.paperLo), ink).map { 0.75 * $0 + 0.25 * $1 } // la tranche : le papier foncé, à l'ombre
        var level: Double?
        if case .hollow(let filled) = finish { level = Double(bottom) + 1 - min(1, max(0, filled)) * Double(bottom + 1 - top) }
        for i in 0..<count {
            let s = paper[i], under = (i >= edge * w ? paper[i - edge * w] : 0) * (1 - s), p = i * 4
            if s == 0, under == 0 { px[p] = 0; px[p + 1] = 0; px[p + 2] = 0; px[p + 3] = 0; continue }
            if let level {
                let shade = s * (1 - (i >= deep * w + deep / 2 ? paper[i - deep * w - deep / 2] : 0)) * 0.4, full: Float = Double(i / w) >= level ? s * 0.92 : 0, floor = (1 - full) * s * 0.18
                for c in 0..<4 {
                    let base = full * miel[c] + floor * ink[c]
                    let value: Float = shade * ink[c] + (1 - shade) * base + under * 0.7 * hi[c] // le bord du bas accroche la lumière
                    px[p + c] = UInt8(min(255, 255 * value))
                }
            } else {
                let bare = 255 - Float(px[p + 3])
                for c in 0..<4 {
                    let sheet: Float = s * hi[c] + under * slice[c]
                    px[p + c] = UInt8(min(255, Float(px[p + c]) + bare * sheet))
                }
            }
        }
        guard let made = ctx.makeImage() else { return nil }
        return DieCut(image: UIImage(cgImage: made), span: CGFloat(w) / side, reach: CGFloat(reach) / CGFloat(w))
    }

    /// La place vide : un papier un ton plus foncé que la feuille.
    private static let bed: UInt32 = 0xEBE2CD

    /// Une seule encre Cobalt sur le papier de la place. Les gris du dessin s'étirent d'abord d'un bout à l'autre : sans cela, un rouge et un vert
    /// voisins donnent le même gris, et le sticker n'est plus qu'une tache.
    private static func imprint(_ px: UnsafeMutablePointer<UInt8>, paper: [Float], edge: [Float], line: Float, strong: Bool) {
        func gray(_ p: Int) -> Int { (54 * Int(px[p]) + 183 * Int(px[p + 1]) + 19 * Int(px[p + 2])) >> 8 }
        var tally = [Int](repeating: 0, count: 256), solid = 0
        for i in 0..<paper.count where px[i * 4 + 3] > 230 { tally[gray(i * 4)] += 1; solid += 1 }
        func mark(_ share: Double) -> Float {
            var sum = 0
            for (v, n) in tally.enumerated() { sum += n; if Double(sum) >= share * Double(solid) { return Float(v) } }
            return 255
        }
        let dark = mark(0.04), light = max(mark(0.96), dark + 64)
        let sheet = parts(bed), ink = parts(DesignTokens.cobalt), load: Float = strong ? 0.8 : 0.74, stroke: Float = strong ? 1 : 0.7
        for i in 0..<paper.count {
            let p = i * 4, s = paper[i]
            if s == 0 { px[p] = 0; px[p + 1] = 0; px[p + 2] = 0; px[p + 3] = 0; continue }
            let alpha = Float(px[p + 3]) / 255, plain = alpha > 0 ? Float(gray(p)) / alpha : 255
            let g = min(1, max(0, (plain - dark) / (light - dark))), tone = g * g * (3 - 2 * g)
            let inked = load * alpha * (1 - tone), trim = stroke * min(1, max(0, line + 0.5 - edge[i]))
            for c in 0..<3 {
                let drawn: Float = sheet[c] * (1 - inked * (1 - ink[c])) // l'encre multiplie le papier
                let value: Float = drawn * (1 - trim) + ink[c] * trim
                px[p + c] = UInt8(min(255, 255 * s * value))
            }
            px[p + 3] = UInt8(min(255, 255 * s))
        }
    }

    /// Rouge, vert, bleu, et l'opacité pleine.
    private static func parts(_ hex: UInt32) -> [Float] { [16, 8, 0].map { (shift: UInt32) -> Float in Float((hex >> shift) & 0xFF) / 255 } + [1] }

    /// La distance de chaque pixel au plus proche de `seeds`, exacte, en deux passages (Felzenszwalb et Huttenlocher).
    private static func distances(to seeds: [Bool], _ w: Int) -> [Float] {
        let far = Float(4 * w)
        var g = [Float](repeating: far, count: w * w)
        for x in 0..<w {
            var d = far
            for y in 0..<w { d = seeds[y * w + x] ? 0 : min(far, d + 1); g[y * w + x] = d }
            d = far
            for y in stride(from: w - 1, through: 0, by: -1) { d = seeds[y * w + x] ? 0 : min(far, d + 1); g[y * w + x] = min(g[y * w + x], d) }
        }
        var out = g, f = [Float](repeating: 0, count: w), v = [Int](repeating: 0, count: w), z = [Float](repeating: 0, count: w + 1)
        for y in 0..<w {
            for x in 0..<w { f[x] = g[y * w + x] * g[y * w + x] }
            var k = 0
            v[0] = 0; z[0] = -.infinity; z[1] = .infinity
            for q in 1..<w {
                var s: Float = 0
                while true {
                    let r = v[k]
                    s = (f[q] + Float(q * q) - f[r] - Float(r * r)) / Float(2 * (q - r))
                    if s <= z[k], k > 0 { k -= 1 } else { break }
                }
                k += 1; v[k] = q; z[k] = s; z[k + 1] = .infinity
            }
            k = 0
            for q in 0..<w {
                while z[k + 1] < Float(q) { k += 1 }
                let d = Float(q - v[k])
                out[y * w + q] = (d * d + f[v[k]]).squareRoot()
            }
        }
        return out
    }
}

/// Les stickers découpés, gardés en mémoire à leur taille. Ceux du membre (`/api/`) ne s'y gardent pas : ils partent avec son compte.
@MainActor enum StickerPress {
    private static let kept: NSCache<NSString, DieCut> = { let c = NSCache<NSString, DieCut>(); c.totalCostLimit = 64 << 20; return c }()
    private static func pixels(_ side: CGFloat) -> Int { min(560, max(48, Int((side * 3).rounded()))) }
    static func isPrivate(_ art: String?) -> Bool { art?.hasPrefix("/api/") == true }
    static func key(_ art: String?, _ side: CGFloat, _ finish: StickerBlade.Finish) -> String {
        let end = switch finish {
        case .sticker: ""
        case .hollow(let part): "\(Int((part * 100).rounded()))"
        case .oneInk(_, let strong): strong ? "encre+" : "encre"
        }
        return "\(art ?? "")#\(pixels(side))#\(end)"
    }

    /// La part faite, entre 0 et 1. Un objectif encore sans nombre (0 sur 0) reste vide.
    static func part(_ share: Double) -> Double { share.isFinite ? min(1, max(0, share)) : 0 }

    /// Déjà découpé : montré dans la même image.
    static func known(_ art: String?, side: CGFloat, finish: StickerBlade.Finish = .sticker) -> DieCut? { kept.object(forKey: key(art, side, finish) as NSString) }

    /// Pas de dessin, ou pas de réseau : le jeton de la maison. Un emplacement n'essaie jamais de lire un dessin du membre : un secret n'a pas de silhouette.
    /// `urgent` : le sticker qu'on vient d'ouvrir passe devant toute la file.
    static func cut(_ art: String?, side: CGFloat, finish: StickerBlade.Finish = .sticker, urgent: Bool = false) async -> DieCut? {
        if let hit = known(art, side: side, finish: finish) { return hit }
        var drawn: UIImage?
        if let art, isPrivate(art) { if finish == .sticker { drawn = await AppRouter.shared.passport.image(art) } }
        else if let url = Site.media(art) { drawn = await RemoteImage.load(url, side: side) }
        let n = pixels(side), source = drawn?.cgImage ?? token(n)
        guard !Task.isCancelled, let source else { return nil }
        await take(side, urgent: urgent); defer { leave() }
        guard !Task.isCancelled else { return nil }
        let made = await Task.detached(priority: .userInitiated) { StickerBlade.cut(source, pixels: n, finish: finish) }.value
        if let made, !isPrivate(art), drawn != nil || art == nil { kept.setObject(made, forKey: key(art, side, finish) as NSString, cost: (made.image.cgImage?.bytesPerRow ?? 0) * (made.image.cgImage?.height ?? 0)) }
        return made
    }

    /// Trois découpes à la fois : une feuille entière lancée d'un coup ferait attendre les stickers qu'on regarde. Une demande urgente
    /// passe devant et y reste, puis le plus grand ; à taille égale, l'ordre d'arrivée.
    private static var busy = 0, line: [(side: CGFloat, go: CheckedContinuation<Void, Never>)] = []
    private static func take(_ side: CGFloat, urgent: Bool) async {
        if busy < 3 { busy += 1; return }
        let rank: CGFloat = urgent ? .infinity : side // un plus grand arrivé ensuite ne la double pas
        await withCheckedContinuation { go in line.insert((rank, go), at: line.firstIndex { $0.side < rank } ?? line.endIndex) }
    }
    private static func leave() { if line.isEmpty { busy -= 1 } else { line.removeFirst().go.resume() } } // sa place passe au suivant

    private static func token(_ n: Int) -> CGImage? {
        let side = CGFloat(n), format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            UIColor(hex: DesignTokens.paperLo).setFill()
            UIBezierPath(ovalIn: CGRect(x: side * 0.03, y: side * 0.03, width: side * 0.94, height: side * 0.94)).fill()
            UIImage(named: "NavBean")?.withTintColor(UIColor(hex: DesignTokens.cobalt)).draw(in: CGRect(x: side * 0.28, y: side * 0.28, width: side * 0.44, height: side * 0.44))
        }.cgImage
    }
}

// MARK: Le sticker posé

/// Où se dessine un sticker de taille optique `side` : son vrai côté, sa boîte sur la feuille, et le décalage qui l'y centre.
struct StickerGauge: Equatable {
    let side: CGFloat, size: CGSize, offset: CGSize
    init(_ art: String?, _ asked: CGFloat) {
        let fit = StickerFit.of(art), s = asked * fit.scale, m = 2 * StickerBlade.margin
        side = s
        size = CGSize(width: (fit.box.width + m) * s, height: (fit.box.height + m) * s)
        offset = CGSize(width: (0.5 - fit.box.midX) * s, height: (0.5 - fit.box.midY) * s)
    }
    /// L'angle d'un sticker collé, toujours le même (± 6°). Un partenaire est déjà dessiné de travers.
    static func tilt(_ id: String) -> Double { id.contains("partenaire-") ? 0 : Cachet.tilt(sticker: id) }
}

/// Un sticker collé : sa silhouette, son papier, son angle. `side` : la taille perçue ; deux stickers du même `side` pèsent autant à l'œil.
/// Dans un bouton `PeelStyle`, il se soulève sous le doigt. Sans `label`, il est décoratif : son nom se lit à côté.
struct StickerView: View {
    let art: String?
    let id: String
    var side: CGFloat = 96
    var tilted = true
    var label: String?
    @Environment(\.peeled) private var peeled
    @State private var cut: DieCut?

    init(art: String?, id: String, side: CGFloat = 96, tilted: Bool = true, label: String? = nil) {
        self.art = art; self.id = id; self.side = side; self.tilted = tilted; self.label = label
        _cut = State(initialValue: StickerPress.known(art, side: StickerGauge(art, side).side))
    }

    var body: some View {
        let gauge = StickerGauge(art, side), up = peeled ? 1.0 : 0
        ZStack { if let cut { StickerPrint(cut: cut, side: gauge.side).modifier(PeelModifier(lift: up, fold: up / 2, cut: cut, steep: 20)).offset(gauge.offset) } else if art != nil, !StickerPress.isPrivate(art) { EmptySlot(.round).frame(width: side * 0.9, height: side * 0.9) } }
            .frame(width: gauge.size.width, height: gauge.size.height)
            .rotationEffect(.degrees(tilted ? StickerGauge.tilt(id) : 0))
            .contentShape(Rectangle())
            .task(id: StickerPress.key(art, gauge.side, .sticker)) { if let made = await StickerPress.cut(art, side: gauge.side), !Task.isCancelled { cut = made } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(label == nil)
    }
}

/// L'image découpée, à la taille où son dessin fait `side`.
private struct StickerPrint: View {
    let cut: DieCut, side: CGFloat
    var body: some View { Image(uiImage: cut.image).resizable().frame(width: side * cut.span, height: side * cut.span) }
}

/// Un sticker qui quitte le papier : `lift` allonge l'ombre, `fold` lève le coin bas droit et montre l'envers. À zéro, rien que deux images.
struct PeelModifier: ViewModifier, Animatable {
    var lift: Double, fold: Double
    let cut: DieCut
    /// L'inclinaison de la feuille quand le coin est levé, en degrés.
    var steep = 10.0
    var animatableData: AnimatablePair<Double, Double> { get { AnimatablePair(lift, fold) } set { lift = newValue.first; fold = newValue.second } }

    func body(content: Content) -> some View {
        content.opacity(fold > 0.002 ? 0 : 1) // le dessin reste en place : c'est la même vue avant, pendant et après
            .overlay { if fold > 0.002 { FoldedCorner(cut: cut, fold: fold).transition(.identity) } }
            .background { Image(uiImage: cut.image).renderingMode(.template).resizable().foregroundStyle(T.espresso).opacity(0.3 - 0.08 * lift).offset(x: 3 * lift, y: 1.5 + 8.5 * lift) } // bord net, sans flou
            .scaleEffect(1 + 0.05 * lift)
            .rotation3DEffect(.degrees(steep * fold), axis: (x: 1, y: -1, z: 0), anchor: UnitPoint(x: 0.3, y: 0.25), perspective: 0.5)
    }
}

/// Le coin rabattu : la feuille s'arrête au pli, et son envers de papier se couche dessus.
private struct FoldedCorner: View {
    let cut: DieCut, fold: Double
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, whole = CGRect(origin: .zero, size: size)
            // Le pli est la droite x + y = k, perpendiculaire à la diagonale. Tout ce qui suit reste du côté collé.
            let k = w * (cut.reach - 0.34 * fold)
            ctx.clip(to: Path { p in p.move(to: CGPoint(x: -w, y: -w)); p.addLine(to: CGPoint(x: k + w, y: -w)); p.addLine(to: CGPoint(x: -w, y: k + w)); p.closeSubpath() })
            ctx.draw(Image(uiImage: cut.image), in: whole)
            var back = ctx.resolve(Image(uiImage: cut.image).renderingMode(.template))
            let mirror = CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: k, ty: k)
            var shade = ctx
            shade.translateBy(x: -w * 0.004, y: w * 0.022)
            shade.concatenate(mirror)
            back.shading = .color(T.espresso.opacity(0.28))
            shade.draw(back, in: whole)
            var flap = ctx
            flap.concatenate(mirror)
            back.shading = .color(T.paperLo)
            flap.draw(back, in: whole)
        }
        .allowsHitTesting(false)
    }
}

// MARK: L'emplacement

/// La place d'un sticker pas encore gagné, à la taille exacte du sticker qui viendra. Son nom est public : un secret n'a pas de place, il n'y a que
/// le jeton « ? ». Le compte (« 3/5 ») s'écrit à côté, jamais ici.
struct StickerSlot: View {
    /// `oneInk` : l'album imprimé d'avance, le dessin public en une encre Cobalt pâle, droit. `hollow` : le trou dans la feuille, de travers comme
    /// le sticker qui y tombera, avec `share` en aplat Miel qui monte.
    enum Style { case oneInk, hollow }
    let art: String?
    let id: String
    var side: CGFloat = 96
    var share = 0.0
    var style = Style.oneInk
    var label: String?
    /// Le sticker qu'on vient d'ouvrir : sa découpe n'attend pas celles de la planche.
    var urgent = false
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var cut: DieCut?

    /// Le trait de coupe fait 1,1 pt, quelle que soit la taille.
    private func finish(_ real: CGFloat) -> StickerBlade.Finish { style == .hollow ? .hollow(StickerPress.part(share)) : .oneInk(line: 1.1 / max(1, real), strong: contrast == .increased) }

    var body: some View {
        let gauge = StickerGauge(art, side), finish = finish(gauge.side)
        ZStack { if let cut = cut ?? StickerPress.known(art, side: gauge.side, finish: finish) { StickerPrint(cut: cut, side: gauge.side).offset(gauge.offset) } else if style == .oneInk { EmptySlot(.oval).frame(width: gauge.size.width * 0.94, height: gauge.size.height * 0.94) } } // le temps de la découpe : la place a déjà les proportions du dessin, large ou debout, pas un rond anonyme
            .frame(width: gauge.size.width, height: gauge.size.height)
            .rotationEffect(.degrees(style == .hollow ? StickerGauge.tilt(id) : 0))
            .contentShape(Rectangle())
            .task(id: StickerPress.key(art, gauge.side, finish)) { if let made = await StickerPress.cut(art, side: gauge.side, finish: finish, urgent: urgent), !Task.isCancelled { cut = made } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(label == nil)
    }
}

// MARK: Le collage (M16)

/// Un sticker obtenu se colle : il descend, son coin se lève, il se plaque, et la vibration tombe à ce moment-là. 0,72 s.
/// À ne jouer qu'après la réponse du serveur. « Réduire les animations » : il est à plat, la vibration reste.
struct StickDown: View {
    /// Le contact, dans le temps de la scène. Entre deux stickers qui se suivent, 0,24 s de plus (`delay`).
    static let length = 0.72, contact = 0.5, gap = 0.24
    let id: String
    let art: String?
    var side: CGFloat = 176
    /// Faux : il attend son tour, hors de vue.
    var play = true
    var delay = 0.0
    /// Vrai : un toucher a passé la scène, il est posé tout de suite.
    var done = false
    /// Montre son emplacement tant qu'il n'est pas là. Jamais pour un secret.
    var awaiting = false
    var label: String?
    /// Vrai : il se colle sans vibrer. Plusieurs stickers qui se suivent de près, une scène passée d'un toucher, un gain déjà fêté ailleurs.
    var quiet = false
    /// Au moment où il touche le papier, une seule fois.
    var onStuck: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var cut: DieCut?
    @State private var time = 0.0
    @State private var stuck = false

    private struct Cue: Equatable { let play, done: Bool }
    var body: some View {
        let gauge = StickerGauge(art, side)
        ZStack {
            if awaiting, !stuck { StickerSlot(art: art, id: id, side: side).transition(.identity) }
            if let cut, play || done {
                StickMotion(time: done ? Self.length : time, cut: cut, side: gauge.side).id(done).transition(.identity) // passé en route : une autre vue, déjà posée
                    .offset(gauge.offset).frame(width: gauge.size.width, height: gauge.size.height)
                    .rotationEffect(.degrees(StickerGauge.tilt(id))) // le pivot de `StickerView` : posé, il est au point près là où elle le dessine
            }
        }
        .frame(width: gauge.size.width, height: gauge.size.height)
        .task(id: Cue(play: play, done: done)) { await run(gauge.side) }
        .accessibilityElement(children: .ignore).accessibilityLabel(label ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(label == nil)
    }

    private func run(_ real: CGFloat) async {
        guard play || done, !stuck else { return }
        // Dessiné d'abord, sans bloquer la scène si le réseau traîne : passé trois secondes, le jeton de la maison prend sa place.
        var made = cut
        if made == nil { made = await firstAnswer(within: 3) { await StickerPress.cut(art, side: real) } }
        if made == nil { made = await StickerPress.cut(nil, side: real) }
        guard !Task.isCancelled else { return }
        if !done, !still, time == 0 {
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            cut = made
            try? await Task.sleep(nanoseconds: 30_000_000) // en l'air d'abord : né dans la même image que son départ, il apparaîtrait déjà posé
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: Self.length)) { time = Self.length }
            try? await Task.sleep(nanoseconds: UInt64(Self.contact * 1_000_000_000))
            guard !Task.isCancelled else { return }
        } else { cut = made; time = Self.length }
        stuck = true
        if !quiet { Haptic.action() }
        onStuck()
    }
}

/// Une image de la scène, à `time` secondes.
private struct StickMotion: View, Animatable {
    var time: Double
    let cut: DieCut, side: CGFloat
    var animatableData: Double { get { time } set { time = newValue } }
    var body: some View {
        let air = pow(1 - span(time, 0, 0.22), 3), up = span(time, 0.22, 0.36), down = span(time, 0.36, StickDown.contact)
        let corner = up * up * (3 - 2 * up) * (1 - down * down), press = span(time, StickDown.contact, 0.58) - span(time, 0.58, StickDown.length)
        StickerPrint(cut: cut, side: side)
            .modifier(PeelModifier(lift: max(air, corner), fold: corner, cut: cut, steep: 32))
            .scaleEffect(1 + 0.19 * air + 0.04 * press).rotationEffect(.degrees(14 * air)).offset(y: -18 * air)
    }
}

// MARK: La feuille

/// Ce qui fixe la place d'un sticker sur la feuille : son identifiant. Sans lui, son rang.
private struct SheetSeed: LayoutValueKey { static let defaultValue: String? = nil }
extension View {
    /// À poser en dernier, sur chaque enfant direct d'une `StickerSheetLayout`.
    func sheetSeed(_ id: String) -> some View { layoutValue(key: SheetSeed.self, value: id) }
}

/// Une feuille d'autocollants : rangées serrées, écarts et hauteurs inégaux, chaque sticker logé sous ses voisins du dessus. Rien n'est tiré au sort :
/// la même collection donne la même feuille. L'ordre des enfants reste celui de la lecture. Une longue planche se coupe en feuilles, une par thème, dans une `LazyVStack`.
struct StickerSheetLayout: Layout {
    /// L'écart entre deux rangées, et le plus petit entre deux stickers.
    var rowGap: CGFloat = 10
    var gap: CGFloat = 2
    /// Aux tailles de texte d'accessibilité, ou avec des légendes : les rangées s'alignent, rien ne se décale.
    var calm = false

    /// Trois tailles sur une même feuille, toujours la même pour le même sticker.
    static func side(_ id: String, base: CGFloat) -> CGFloat { base * [0.86, 1, 1.18, 1][Int(dice(hash(id), 11) * 4) % 4] }

    struct Plan { var width: CGFloat = -1, frames: [CGRect] = [], height: CGFloat = 0 }
    func makeCache(subviews: Subviews) -> Plan { Plan() } // refaite d'elle-même quand les stickers changent

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Plan) -> CGSize {
        let asked = proposal.width ?? 320, width = asked.isFinite ? max(0, asked) : 320
        plan(subviews, width, &cache)
        return CGSize(width: width, height: cache.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Plan) {
        plan(subviews, bounds.width, &cache)
        for (view, f) in zip(subviews, cache.frames) { view.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(width: f.width, height: f.height)) }
    }

    private func plan(_ views: Subviews, _ width: CGFloat, _ cache: inout Plan) {
        guard abs(cache.width - width) > 0.5 || cache.frames.count != views.count else { return }
        let sizes = views.map { v -> CGSize in
            let free = v.sizeThatFits(.unspecified)
            return free.width <= width ? free : v.sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
        let seeds = views.indices.map { Self.hash(views[$0][SheetSeed.self] ?? "\($0)") }
        let made = Self.pack(sizes, seeds: seeds, width: width, rowGap: rowGap, gap: gap, calm: calm)
        cache = Plan(width: width, frames: made.frames, height: made.height)
    }

    /// Le calcul seul. `sky` : le bas de ce qui est déjà posé, par bandes de quatre points.
    static func pack(_ sizes: [CGSize], seeds: [UInt32], width: CGFloat, rowGap: CGFloat, gap: CGFloat, calm: Bool) -> (frames: [CGRect], height: CGFloat) {
        let band: CGFloat = 4
        var frames: [CGRect] = [], sky = [CGFloat](repeating: 0, count: max(1, Int((max(0, width) / band).rounded(.up)) + 1)), start = 0
        while start < sizes.count {
            var end = start, used: CGFloat = 0
            while end < sizes.count, end == start || used + sizes[end].width + gap * CGFloat(end - start) <= width { used += sizes[end].width; end += 1 }
            let n = end - start, free = max(0, width - used - gap * CGFloat(n - 1))
            // L'écart minimal est acquis. La place qui reste se partage en parts inégales ; une dernière rangée incomplète reste groupée au milieu.
            let spread = end == sizes.count ? min(free, CGFloat(n + 1) * 22) : free
            let parts = (0...n).map { q -> CGFloat in
                if calm { return 1 }
                return (q == 0 || q == n ? 0.35 : 1) * (0.55 + 0.9 * CGFloat(dice(seeds[min(start + q, end - 1)], q == n ? 7 : 3)))
            }
            let total = parts.reduce(0, +), flat = calm ? (sky.max() ?? 0) : 0
            var x = (free - spread) / 2
            for q in 0..<n {
                let s = sizes[start + q]
                x += spread * parts[q] / total + (q > 0 ? gap : 0)
                let a = min(sky.count - 1, max(0, Int(x / band))), b = min(sky.count - 1, max(a, Int((x + s.width - 0.01) / band)))
                let roof = calm ? flat : (sky[a...b].max() ?? 0)
                let y = roof + (roof > 0 ? rowGap : 0) + (calm ? 0 : 12 * CGFloat(dice(seeds[start + q], 5)))
                frames.append(CGRect(origin: CGPoint(x: x, y: y), size: s))
                for c in a...b { sky[c] = max(sky[c], y + s.height) }
                x += s.width
            }
            start = end
        }
        return (frames, sky.max() ?? 0)
    }

    private static func hash(_ id: String) -> UInt32 { id.unicodeScalars.reduce(2_166_136_261) { ($0 ^ $1.value) &* 16_777_619 } }
    /// Un nombre de 0 à 1, toujours le même pour le même sticker et le même usage.
    private static func dice(_ seed: UInt32, _ use: UInt32) -> Double {
        var z = seed &+ use &* 0x9E37_79B9
        z = (z ^ (z >> 16)) &* 0x85EB_CA6B; z = (z ^ (z >> 13)) &* 0xC2B2_AE35
        return Double(z ^ (z >> 16)) / 4_294_967_296
    }
}

#if DEBUG
/// Toutes les pièces, sur les trois aplats : la feuille de 120, les emplacements, le collage à rejouer.
struct AmeAutocollantDemo: View {
    private struct Piece: Identifiable { let id: String, art: String }
    private static let arts = StickerFit.measured.keys.sorted().map { "/brand/stickers/png/\($0).png" }
    private static let many = (0..<120).map { Piece(id: "essai-\($0)", art: arts[$0 % arts.count]) }
    @Environment(\.dynamicTypeSize) private var size
    @State private var round = 0
    @State private var done = false
    @State private var picked: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                part("Le collage", T.crema, T.cobalt) {
                    HStack(spacing: T.s2) { ForEach(0..<3, id: \.self) { i in StickDown(id: "colle-\(i)", art: Self.arts[i * 9], side: 108, delay: Double(i) * (StickDown.length + StickDown.gap), done: done, awaiting: true) } }
                        .id(round).frame(maxWidth: .infinity)
                    Button("Rejouer") { done = false; round += 1 }.buttonStyle(ActStyle(main: true))
                    Button("Passer") { done = true }.buttonStyle(ActStyle())
                }
                part("À gagner", T.crema, T.cobalt) { slots(.oneInk) }
                part("En creux", T.paperHi, T.cobalt) { slots(.hollow) }
                part("Les emplacements sur Cobalt", T.cobalt, T.crema) { slots(.oneInk) }
                part(picked ?? "Une feuille de 120", T.cobalt, T.crema) {
                    StickerSheetLayout(calm: size.isAccessibilitySize) {
                        ForEach(Self.many) { p in
                            Button { Haptic.choice(); picked = p.id } label: { StickerView(art: p.art, id: p.id, side: StickerSheetLayout.side(p.id, base: 96), label: p.id) }
                                .buttonStyle(PeelStyle()).sheetSeed(p.id)
                        }
                    }
                }
            }
        }
        .background(T.crema.ignoresSafeArea())
    }

    private func slots(_ style: StickerSlot.Style) -> some View {
        StickerSheetLayout(rowGap: T.s4, gap: T.s2, calm: true) {
            ForEach(0..<6, id: \.self) { i in
                VStack(spacing: T.s1) {
                    StickerSlot(art: i == 5 ? nil : Self.arts[4 + i * 7], id: "vide-\(i)", share: Double(i) / 6, style: style)
                    Text("\(i) sur 6").font(.footnote.weight(.semibold).monospacedDigit())
                }
                .accessibilityElement(children: .combine).sheetSeed("vide-\(i)")
            }
        }
    }
    private func part<C: View>(_ title: String, _ ground: Color, _ ink: Color, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: T.s4) { Text(title.poster).font(.section); content() }
            .foregroundStyle(ink).padding(T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).background(ground)
    }
}

#Preview { AmeAutocollantDemo() }
#endif
