import SwiftUI
import UIKit

// Le papier de la maison : titres scotchés, feutre, damier, bandeau, trame, bord déchiré. Tout est repris du site
// (SectionLabel.astro, Scribble.astro, .checker, .marquee, .hero-art), en aplats et à bords nets. Tout, sauf le titre, est un décor : VoiceOver l'ignore.

/// L'aplat sur lequel on pose, et les encres qui s'y lisent (src/lib/rubriques.ts).
enum Tone: CaseIterable {
    case crema, cobalt, miel, praline, tomate
    var ground: Color {
        switch self {
        case .crema: T.crema
        case .cobalt: T.cobalt
        case .miel: T.miel
        case .praline: Color(hex: DesignTokens.praline)
        case .tomate: T.tomate
        }
    }
    /// Le texte et le trait.
    var ink: Color {
        switch self {
        case .crema, .miel: T.cobalt
        case .cobalt: T.crema
        case .praline, .tomate: T.espresso
        }
    }
    /// Un titre en Bowlby, à partir de 20 pt. Seule différence avec `ink` : le Cobalt est permis sur Praline (4,23:1), pas en petit texte.
    var title: Color {
        switch self {
        case .crema, .miel, .praline: T.cobalt
        case .cobalt: T.crema
        case .tomate: T.espresso
        }
    }
    /// Le feutre : tomate sur le papier, et ce qui tranche ailleurs.
    var mark: Color {
        switch self {
        case .crema: T.tomate
        case .cobalt: T.miel
        case .miel, .praline: T.cobalt
        case .tomate: T.crema
        }
    }
}

// MARK: Le titre scotché

/// Les tailles d'un titre scotché. `section` est celle des h2 du site ; `lead` et `poster`, celles de ses rubriques en aplat ;
/// `points`, une taille de Bowlby One donnée par la composition (13 à 62).
enum TapedSize: Equatable {
    case section, lead, poster, points(CGFloat)
    fileprivate var font: Font { switch self { case .section: .section; case .lead: .lead; case .poster: .poster; case .points(let n): .custom("BowlbyOne-Regular", size: n, relativeTo: style) } }
    fileprivate var points: CGFloat { switch self { case .section: DesignTokens.fsSection; case .lead: DesignTokens.fsLg; case .poster: DesignTokens.fsPoster; case .points(let n): n } }
    fileprivate var style: Font.TextStyle { switch self { case .section: .title3; case .lead: .title2; case .poster: .title; case .points(let n): n < DesignTokens.fsLg ? .title3 : n < DesignTokens.fsPoster ? .title2 : .title } }
}

/// Un titre de section : une étiquette de papier déchiré, scotchée de travers. Papier clair et encre Cobalt sur tous les aplats, comme sur le site.
/// Trop long, il passe à la ligne et s'équilibre ; un retour à la ligne dans le texte impose la coupe.
/// Il se pose quand il entre à l'écran ; déjà là à l'ouverture, il se balance seulement. Sous le doigt, il se balance encore : dans un bouton,
/// ajouter `.allowsHitTesting(false)`. `when: false` le fait attendre son tour dans une scène.
struct TapedTitle: View {
    private let text: String, tilt: Double, size: TapedSize, when: Bool
    private enum Stage { case fresh, waiting, posed }
    @State private var stage = Stage.fresh
    @State private var scene = Hang.Scene.swing
    /// Les scènes jouées : sa partie décimale est le temps de celle en cours, un nombre entier est le repos.
    @State private var turn = 0.0
    @State private var seen = false
    @State private var calm = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    /// `tone` : l'aplat dessous. Le scotch, opaque, n'en dépend plus.
    init(_ text: String, tone _: Tone = .crema, tilt: Double = -2, size: TapedSize = .section, when: Bool = true) {
        self.text = text; self.tilt = tilt; self.size = size; self.when = when
    }

    var body: some View {
        Group {
            // Très grand texte : la plus grande taille où aucun mot ne se coupe ; le titre, lui, passe à la ligne.
            if type > .xLarge { ViewThatFits(in: .horizontal) { label(min(type, .accessibility2), tight: true); label(.accessibility1, tight: true); label(.xLarge) } }
            else { label(type) }
        }
        .onTapGesture { if stage == .posed, !still, calm < Date() { play(.swing, 0.55) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(PosterCut.spoken(text)).accessibilityAddTraits(.isHeader)
        .onSight { seen = $0; settle(seen: $0, when: when) }
        .onChange(of: when) { settle(seen: seen, when: $0) }
    }
    private func label(_ limit: DynamicTypeSize, tight: Bool = false) -> some View {
        TapedLabel(text: text, tilt: type.isAccessibilitySize ? 0 : tilt, size: size, tight: tight, scene: scene, turn: turn, sway: type.isAccessibilitySize ? 0.5 : 1)
            .opacity((stage == .waiting || stage == .fresh && !when) && !still ? 0 : 1).dynamicTypeSize(...limit)
    }
    private func settle(seen: Bool, when: Bool) {
        switch stage {
        case .fresh: if seen, when { play(.swing, 0.7) } else { stage = .waiting; turn = 0.0001 } // au bord de la scène : sa première image est la chute, pas l'étiquette déjà posée
        case .waiting: if seen, when { play(.land, 0.78) }
        case .posed: break
        }
    }
    private func play(_ next: Hang.Scene, _ seconds: Double) {
        stage = .posed
        guard !still else { return }
        scene = next
        calm = Date().addingTimeInterval(seconds)
        withAnimation(Motion.scene(seconds)) { turn = turn.rounded(.down) + 1 }
    }
}

/// L'étiquette elle-même. Les mesures du site sont en cadratins de sa police, réduite à 84 % (`size-adjust`) : ici, en tailles de Bowlby One.
private struct TapedLabel: View {
    let text: String, tilt: Double, size: TapedSize, tight: Bool, scene: Hang.Scene, turn, sway: Double
    @ScaledMetric private var s: CGFloat
    @Environment(\.multilineTextAlignment) private var align

    init(text: String, tilt: Double, size: TapedSize, tight: Bool, scene: Hang.Scene, turn: Double, sway: Double) {
        self.text = text; self.tilt = tilt; self.size = size; self.tight = tight; self.scene = scene; self.turn = turn; self.sway = sway
        _s = ScaledMetric(wrappedValue: size.points, relativeTo: size.style)
    }
    var body: some View {
        let rows = PosterCut.words(text), words = rows.flatMap { $0 }
        TitleLines(align: align, tight: tight, rows: rows.map(\.count), step: PosterCut.hasAccent(text) ? 0.83 : 0.766) { ForEach(words.indices, id: \.self) { Text(words[$0]).lineLimit(1).minimumScaleFactor(0.5) } }
            .font(size.font).foregroundStyle(T.cobalt)
            .padding(.top, 0.548 * s).padding(.horizontal, 0.655 * s).padding(.bottom, 0.238 * s)
            .background(T.paperHi).clipShape(TornEdge(.horizontal, depth: 6 * max(1, s / DesignTokens.fsSection)))
            .modifier(Hang(turn: turn, scene: scene, part: .paper, sway: sway))
            .overlay {
                GeometryReader { g in
                    // À cheval sur le haut : il ne mord que sur la marge, jamais sur l'accent d'un É. Opaque : translucide,
                    // il virait au gris sur le Cobalt et sur un plan.
                    Color(hex: 0xF9E1A8) // celui du site, tel qu'il se voit sur le Crema
                        .overlay(TapeEnds().stroke(T.cobalt.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                        .frame(width: min(4.05 * s, g.size.width * 0.6), height: 0.667 * s)
                        .modifier(Hang(turn: turn, scene: scene, part: .tape, sway: sway))
                        .rotationEffect(.degrees(1 - 1.5 * tilt)).offset(y: -0.548 * s)
                        .frame(width: g.size.width)
                }
            }
            .rotationEffect(.degrees(tilt))
            .padding(.top, 0.6 * s) // la place du scotch
    }
}

private struct TapeEnds: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in for x in [r.minX + 0.5, r.maxX - 0.5] { p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY)) } }
    }
}

/// Un papier tenu par un bout de scotch : `sl-land`, `sl-tape` et `sl-swing` du site. Pendule amorti, qui pivote sous le scotch.
private struct Hang: ViewModifier, Animatable {
    enum Scene { case land, swing }
    enum Part { case paper, tape }
    var turn: Double
    let scene: Scene, part: Part, sway: Double
    var animatableData: Double { get { turn } set { turn = newValue } }

    private static let land = Keys([(0, -7, .contact), (0.26, 0, .out), (0.42, 2.6, .inOut), (0.6, -1.4, .inOut), (0.78, 0.7, .inOut), (0.9, -0.3, .inOut), (1, 0, .inOut)])
    private static let drop = Keys([(0, -14, .contact), (0.26, 0, .out), (1, 0, .out)])
    private static let swing = Keys([(0, 0, .out), (0.18, 3, .inOut), (0.42, -1.7, .inOut), (0.64, 0.9, .inOut), (0.84, -0.4, .inOut), (1, 0, .inOut)])

    func body(content: Content) -> some View {
        let part = turn - turn.rounded(.down), p = part == 0 ? 1 : part, falls = scene == .land, paper = self.part == .paper
        let tape = falls && !paper ? span(p, 0.2 / 0.78, 0.36 / 0.78) : 1 // le scotch claque quand le papier touche
        content
            .scaleEffect(CGFloat(1.5 - 0.5 * Ease.contact(tape))).opacity(tape > 0 ? 1 : 0)
            .rotationEffect(.degrees(paper ? (falls ? Self.land(p) : Self.swing(p)) * sway : 0), anchor: .top)
            .offset(y: paper && falls ? CGFloat(Self.drop(p)) : 0)
    }
}

/// Les mots d'un titre : lignes équilibrées (`text-wrap: balance`) et interligne du site, que SwiftUI ne sait pas serrer sous celui de la police.
private struct TitleLines: Layout {
    let align: TextAlignment
    /// Sans largeur imposée : celle du mot le plus long, ce que ViewThatFits compare, plutôt que tout sur une ligne.
    let tight: Bool
    /// Les mots de chaque ligne écrite : une coupe demandée ne se referme pas.
    let rows: [Int]
    /// D'une ligne à la suivante, en hauteurs de ligne : 1,2 fois la taille, ou 1,3 si le titre porte un accent, pour qu'un É ne touche pas la ligne du dessus.
    let step: CGFloat
    /// En hauteurs de ligne de Bowlby One (1,566 fois sa taille) : la première ligne, 1,12 cadratin du site ; et l'espace.
    private static let line: CGFloat = 0.851, gap: CGFloat = 0.223
    private typealias Row = (words: Range<Int>, width: CGFloat)

    func makeCache(subviews: Subviews) -> [CGSize] { subviews.map { $0.sizeThatFits(.unspecified) } }

    private func tall(_ words: [CGSize]) -> CGFloat { words.map(\.height).max() ?? 0 }
    private func fill(_ words: [CGSize], _ width: CGFloat) -> [Row] {
        let gap = tall(words) * Self.gap
        var rows: [Row] = [], first = Set<Int>(), n = 0
        for count in self.rows { first.insert(n); n += count }
        for i in words.indices {
            if let last = rows.last, !first.contains(i), last.width + gap + words[i].width <= width { rows[rows.count - 1] = (last.words.lowerBound..<(i + 1), last.width + gap + words[i].width) }
            else { rows.append((i..<(i + 1), words[i].width)) }
        }
        return rows
    }
    /// La plus petite largeur qui garde le même nombre de lignes.
    private func balance(_ words: [CGSize], _ width: CGFloat) -> [Row] {
        let rows = fill(words, width)
        guard rows.count > 1, var hi = rows.map(\.width).max(), var lo = words.map(\.width).max() else { return rows }
        for _ in 0..<8 { let mid = (lo + hi) / 2; if fill(words, mid).count > rows.count { lo = mid } else { hi = mid } }
        return fill(words, hi)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize {
        let room = proposal.width ?? (tight ? 0 : .infinity), rows = balance(cache, room), h = tall(cache), widest = rows.map(\.width).max() ?? 0
        return CGSize(width: tight ? widest : min(widest, max(room, h)), height: h * (Self.line + step * CGFloat(max(0, rows.count - 1))))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {
        let h = tall(cache), over = h * (1 - Self.line) / 2
        for (n, row) in balance(cache, b.width + 0.5).enumerated() {
            let free = max(0, b.width - row.width)
            var x = b.minX + (align == .center ? free / 2 : align == .trailing ? free : 0)
            for i in row.words {
                let long = cache[i].width > b.width + 0.5 // un mot plus large que l'écran : il se réduit
                subviews[i].place(at: CGPoint(x: x, y: b.minY + h * step * CGFloat(n) - over), proposal: long ? ProposedViewSize(width: b.width, height: h) : .unspecified)
                x += cache[i].width + h * Self.gap
            }
        }
    }
}

// MARK: Le bord déchiré

/// Un papier déchiré sur les bords choisis, net sur les autres. Les dents sont celles de l'étiquette du site, répétées sur un long bord :
/// toujours les mêmes, d'une ouverture à l'autre. `T.cobalt.clipShape(TornEdge(.bottom))` ferme un aplat.
/// Avec `seed`, une déchirure plus libre, propre à un café ou à un titre, et toujours la même pour lui : `TornEdge.seed(cafe.id)`.
/// Pour voir la fibre du papier le long du bord : `.torn(…)`.
struct TornEdge: Shape {
    let edges: Edge.Set
    /// La plus grande dent, prise dans le cadre.
    let depth: CGFloat
    let seed: Int?
    /// La feuille du dessus s'arrête 4 pt avant le bord ; celle du dessous s'effiloche de 0 à 2 pt : il en paraît 2 à 4.
    fileprivate enum Sheet { case only, over, under }
    fileprivate var sheet = Sheet.only

    init(_ edges: Edge.Set = .bottom, depth: CGFloat = 6, seed: Int? = nil) { self.edges = edges; self.depth = depth; self.seed = seed }
    fileprivate init(_ edges: Edge.Set, depth: CGFloat, seed: Int?, sheet: Sheet) { self.init(edges, depth: depth, seed: seed); self.sheet = sheet }

    /// La graine d'un identifiant, la même d'un lancement à l'autre, ce que `hashValue` n'est pas.
    static func seed(_ id: String) -> Int { id.utf16.reduce(7) { ($0 * 31 + Int($1)) % 99_991 } }

    /// Où, le long du bord, et combien de la profondeur.
    private static let right: [(CGFloat, CGFloat)] = [(0, 4), (0.16, 0), (0.33, 5), (0.5, 1), (0.68, 6), (0.84, 0), (1, 3)]
    private static let left: [(CGFloat, CGFloat)] = [(0, 5), (0.18, 0), (0.35, 6), (0.52, 1), (0.7, 5), (0.86, 0), (1, 4)]
    private func teeth(_ torn: Bool, _ bites: [(CGFloat, CGFloat)], _ length: CGFloat, _ side: Int) -> [CGPoint] {
        guard torn else { return [CGPoint(x: 0, y: 0), CGPoint(x: length, y: 0)] }
        let edge = seed.map { rip($0 &+ side, length) } ?? regular(bites, length)
        switch sheet {
        case .only: return edge
        case .over: return edge.map { CGPoint(x: $0.x, y: $0.y + 4) }
        case .under: return edge.enumerated().map { CGPoint(x: $1.x, y: $1.y + CGFloat($0 * 37 % 5) * 0.5) }
        }
    }
    /// Une main qui déchire : le bord dérive, et tremble tous les 4 à 16 pt.
    private func rip(_ seed: Int, _ length: CGFloat) -> [CGPoint] {
        var state = abs(seed % 200_003) * 7919 + 13, x: CGFloat = 0, drift: CGFloat = 0, points: [CGPoint] = []
        func next() -> CGFloat { state = state * 16_807 % 2_147_483_647; return CGFloat(state) / 2_147_483_647 }
        while x < length {
            drift = max(-1, min(1, drift + (next() - 0.5) * 0.9))
            let bite = 0.5 + drift * 0.36 + (next() - 0.5) * 0.34
            points.append(CGPoint(x: x, y: max(0, min(1, bite)) * depth))
            x += 11 * (0.35 + next() * 1.1)
        }
        return points + [CGPoint(x: length, y: depth / 2)]
    }
    private func regular(_ bites: [(CGFloat, CGFloat)], _ length: CGFloat) -> [CGPoint] {
        let turns = max(1, Int((length / 160).rounded())), step = length / CGFloat(turns)
        return (0..<turns).flatMap { n -> [CGPoint] in
            let start = CGFloat(n) * step, part = n == turns - 1 ? bites[...] : bites.dropLast()
            return part.map { CGPoint(x: start + $0.0 * step, y: $0.1 / 6 * depth) }
        }
    }
    func path(in r: CGRect) -> Path {
        let leading = edges.contains(.leading), trailing = edges.contains(.trailing)
        // Un coin appartient au côté déchiré ; sinon, au haut ou au bas.
        func across(_ torn: Bool, _ bites: [(CGFloat, CGFloat)], _ side: Int) -> ArraySlice<CGPoint> { teeth(torn, bites, r.width, side).dropFirst(leading ? 1 : 0).dropLast(trailing ? 1 : 0) }
        var points = across(edges.contains(.top), Self.left, 0).map { CGPoint(x: r.minX + $0.x, y: r.minY + $0.y) }
        if trailing { points += teeth(true, Self.right, r.height, 1).map { CGPoint(x: r.maxX - $0.y, y: r.minY + $0.x) } }
        points += across(edges.contains(.bottom), Self.right, 2).reversed().map { CGPoint(x: r.minX + $0.x, y: r.maxY - $0.y) }
        if leading { points += teeth(true, Self.left, r.height, 3).reversed().map { CGPoint(x: r.minX + $0.y, y: r.minY + $0.x) } }
        return Path { $0.addLines(points); $0.closeSubpath() }
    }
}

extension View {
    /// Déchire la vue sur ces bords, et laisse voir la fibre claire du papier. `fibre: nil` : l'encre va jusqu'au bord.
    /// Le bandeau d'une fiche : `T.cobalt.torn(.top, depth: 12, seed: TornEdge.seed(cafe.id))`.
    func torn(_ edges: Edge.Set = .bottom, depth: CGFloat = 12, seed: Int? = nil, fibre: Color? = T.paperHi) -> some View {
        clipShape(TornEdge(edges, depth: depth, seed: seed, sheet: fibre == nil ? .only : .over))
            .background { if let fibre { TornEdge(edges, depth: depth, seed: seed, sheet: .under).fill(fibre) } }
    }
}

// MARK: Le feutre

/// Un trait de feutre (flèche, soulignement, entourage, étoile), tracé une fois. Un seul par écran, après le titre : `delay: 0.6`.
struct Scribble: View {
    enum Kind: CaseIterable { case arrowDown, arrowLeft, underline, circle, star }
    private let kind: Kind, width: CGFloat, tone: Tone, flip: Bool, delay: Double, when: Bool
    @State private var p = 0.0
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var still

    /// `flip` retourne le dessin (une flèche vers la droite). La hauteur suit la largeur.
    init(_ kind: Kind = .underline, width: CGFloat = 200, tone: Tone = .crema, flip: Bool = false, delay: Double = 0.35, when: Bool = true) {
        self.kind = kind; self.width = width; self.tone = tone; self.flip = flip; self.delay = delay; self.when = when
    }
    var body: some View {
        let p = still ? 1 : self.p, ink = tone.mark
        ZStack {
            if kind == .star { Felt(kind: kind, n: 0, p: p, whole: true).fill(ink.opacity(0.18)) }
            ForEach(kind.strokes.indices, id: \.self) { n in
                Felt(kind: kind, n: n, p: p).stroke(ink.opacity(0.92), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: width, height: width * kind.box.height / kind.box.width).scaleEffect(x: flip ? -1 : 1)
        .allowsHitTesting(false).accessibilityHidden(true)
        .onSight { seen = $0; draw(seen: $0, when: when, after: delay) }
        .onChange(of: when) { draw(seen: seen, when: $0, after: 0) } // l'attente est finie : il part tout de suite
    }
    private func draw(seen: Bool, when: Bool, after delay: Double) {
        guard seen, when, p == 0 else { return }
        withAnimation(still ? nil : Motion.scene(kind.seconds).delay(delay)) { p = 1 }
    }
}

private extension Scribble.Kind {
    var box: CGSize {
        switch self {
        case .arrowDown: CGSize(width: 60, height: 84)
        case .arrowLeft: CGSize(width: 84, height: 32)
        case .underline: CGSize(width: 200, height: 18)
        case .circle: CGSize(width: 200, height: 84)
        case .star: CGSize(width: 40, height: 40)
        }
    }
    /// 0,55 s par trait, le suivant part 0,4 s après.
    var seconds: Double { 0.55 + 0.4 * Double(strokes.count - 1) }
    /// Les tracés de Scribble.astro, en coordonnées absolues : un départ, puis des courbes (six nombres) ou des droites (deux).
    var strokes: [[[Double]]] {
        switch self {
        case .arrowDown: [[[50, 4], [36, 8, 19, 19, 16, 37], [13, 53, 21, 65, 25, 78]], [[13, 66], [17, 70, 21, 75, 25, 79], [28, 73, 31, 68, 35, 64]]]
        case .arrowLeft: [[[80, 19], [66, 12, 47, 16, 31, 15], [22, 15, 14, 14, 7, 13]], [[17, 4], [13, 8, 9, 11, 5, 13], [10, 16, 15, 20, 18, 26]]]
        case .underline: [[[3, 11], [41, 5, 87, 5, 129, 8], [153, 10, 176, 11, 197, 4]], [[24, 15], [70, 10, 123, 10, 175, 12]]]
        case .circle: [[[152, 9], [108, -1, 24, 7, 9, 38], [-2, 63, 83, 80, 157, 72], [198, 67, 201, 35, 170, 20], [156, 13, 137, 10, 118, 9]]]
        case .star: [[[20, 3], [24, 16], [39, 16], [27, 25], [32, 38], [20, 30], [9, 39], [13, 25], [2, 16], [17, 15]]]
        }
    }
}

private struct Felt: Shape {
    let kind: Scribble.Kind, n: Int
    var p: Double
    /// Le fond d'une étoile : entier dès que le feutre se pose.
    var whole = false
    var animatableData: Double { get { p } set { p = newValue } }
    func path(in r: CGRect) -> Path {
        let start = 0.4 * Double(n), drawn = Ease.marker(span(p * kind.seconds, start, start + 0.55))
        guard drawn > 0 else { return Path() }
        let box = kind.box, k = min(r.width / box.width, r.height / box.height)
        let line = Path { path in
            for (i, s) in kind.strokes[n].enumerated() {
                if s.count == 6 { path.addCurve(to: CGPoint(x: s[4], y: s[5]), control1: CGPoint(x: s[0], y: s[1]), control2: CGPoint(x: s[2], y: s[3])) }
                else if i == 0 { path.move(to: CGPoint(x: s[0], y: s[1])) }
                else { path.addLine(to: CGPoint(x: s[0], y: s[1])) }
            }
            if kind == .star { path.closeSubpath() }
        }
        .applying(CGAffineTransform(translationX: r.midX - box.width * k / 2, y: r.midY - box.height * k / 2).scaledBy(x: k, y: k))
        return whole || drawn >= 1 ? line : line.trimmedPath(from: 0, to: drawn)
    }
}

// MARK: Le damier et la trame

/// La nappe : deux rangées de carreaux de 15 pt, entre deux aplats.
struct Checker: View {
    private let rows: Int, tone: Tone, side: CGFloat
    init(rows: Int = 2, tone: Tone = .crema, side: CGFloat = 15) { self.rows = rows; self.tone = tone; self.side = side }
    var body: some View {
        Squares(side: side).fill(tone.ink).background(tone.ground).frame(height: side * CGFloat(rows)).accessibilityHidden(true)
    }
    private struct Squares: Shape {
        let side: CGFloat
        func path(in r: CGRect) -> Path {
            Path { p in
                for row in 0..<Int((r.height / side).rounded()) {
                    for x in stride(from: r.minX + (row.isMultiple(of: 2) ? side : 0), to: r.maxX, by: side * 2) { // le premier carreau, en haut à gauche, est du papier
                        p.addRect(CGRect(x: x, y: r.minY + CGFloat(row) * side, width: min(side, r.maxX - x), height: side))
                    }
                }
            }
        }
    }
}

/// Une trame d'impression, à l'encre de l'aplat : un petit carreau répété, dessiné une fois. Derrière ou sur un aplat, jamais sous un texte.
struct Trame: View {
    /// `dots` : les points d'impression ; `hatch` : l'ombre hachurée d'un cadre ; `grain` : le papier de l'intro ; `fillet` : l'attente d'une photo.
    enum Kind: CaseIterable { case dots, hatch, grain, fillet }
    private let kind: Kind, tone: Tone
    init(_ kind: Kind = .dots, tone: Tone = .crema) { self.kind = kind; self.tone = tone }
    var body: some View {
        Image(uiImage: kind.tile).renderingMode(.template).resizable(resizingMode: .tile)
            .foregroundStyle(tone.ink.opacity(kind.alpha)).allowsHitTesting(false).accessibilityHidden(true)
    }
}

private extension Trame.Kind {
    var alpha: Double { switch self { case .dots: 1; case .hatch: 0.45; case .grain: 0.1; case .fillet: 0.07 } }
    @MainActor private static var made: [Trame.Kind: UIImage] = [:]
    @MainActor var tile: UIImage {
        if let hit = Self.made[self] { return hit }
        let image: UIImage
        switch self {
        case .dots: image = Self.dot(every: 13, radius: 2.25)
        case .grain: image = Self.dot(every: 8, radius: 0.54)
        case .hatch: image = Self.lines(every: 9, width: 2)
        case .fillet: image = Self.lines(every: 12, width: 1)
        }
        Self.made[self] = image
        return image
    }
    @MainActor private static func dot(every step: CGFloat, radius: CGFloat) -> UIImage {
        draw(step) { ctx, side in ctx.fillEllipse(in: CGRect(x: side / 2 - radius, y: side / 2 - radius, width: radius * 2, height: radius * 2)) }
    }
    /// Des filets qui montent vers la droite : une diagonale du carreau, et les deux coins qu'elle laisse à ses voisins.
    @MainActor private static func lines(every step: CGFloat, width: CGFloat) -> UIImage {
        draw(step * 2.0.squareRoot()) { ctx, side in
            ctx.setLineWidth(width)
            for k in 0...2 { let c = CGFloat(k) * side; ctx.move(to: CGPoint(x: c + side, y: -side)); ctx.addLine(to: CGPoint(x: c - 2 * side, y: 2 * side)) }
            ctx.strokePath()
        }
    }
    /// Le côté tombe sur un pixel entier : sans cela, le raccord entre deux carreaux se verrait.
    @MainActor private static func draw(_ wanted: CGFloat, _ ink: (CGContext, CGFloat) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        let side = (wanted * format.scale).rounded() / format.scale
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            UIColor.black.set()
            ink(c.cgContext, side)
        }
    }
}

// MARK: Le bandeau défilant

/// Des noms qui défilent, un grain entre deux. Une seule fois par écran, entre deux aplats. Il s'arrête sous le doigt et hors de l'écran.
/// Un décor : les mêmes noms doivent se lire ailleurs.
struct Ticker: View {
    private let items: [String], tone: Tone, loop: Double
    @ScaledMetric(relativeTo: .title3) private var points = DesignTokens.fsSection
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var still

    /// `loop` : le temps d'un tour, en secondes. Avec peu de noms, le raccourcir : la vitesse vient de la longueur.
    init(items: [String], tone: Tone = .crema, loop: Double = 60) { self.items = items; self.tone = tone; self.loop = loop }

    var body: some View {
        if !items.isEmpty {
            let points = min(self.points, DesignTokens.fsSection * 1.8) // un décor n'a pas à prendre l'écran en très grand texte
            Belt(items: items, tone: tone, points: points, loop: loop, still: still, seen: seen)
                .frame(height: (points * 2.34).rounded()).frame(maxWidth: .infinity).background(tone.ground)
                .overlay(alignment: .top) { rule }.overlay(alignment: .bottom) { rule }
                .onSight(0) { seen = $0 }
                .accessibilityHidden(true)
        }
    }
    private var rule: some View { Rectangle().fill(tone.ink).frame(height: 1).allowsHitTesting(false) }
}

private struct Belt: UIViewRepresentable {
    let items: [String], tone: Tone, points: CGFloat, loop: Double, still, seen: Bool
    func makeUIView(context: Context) -> BeltView { BeltView() }
    func updateUIView(_ view: BeltView, context: Context) {
        view.fill(items, tone: tone, points: points, loop: loop)
        view.still = still; view.seen = seen
        view.settle()
    }
}

/// Un tour de noms, répété par un CAReplicatorLayer ; une seule CABasicAnimation le décale d'un tour. Ni SwiftUI ni l'app ne dessinent d'image.
private final class BeltView: UIView {
    private final class Track: UIView { override class var layerClass: AnyClass { CAReplicatorLayer.self } }
    private let track = Track()
    private var items: [String] = [], tone = Tone.crema, points: CGFloat = 0, loop = 60.0
    private var run: CGFloat = 0
    var still = false, seen = false
    private var held = false

    init() { super.init(frame: .zero); clipsToBounds = true; addSubview(track) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:)") }

    func fill(_ items: [String], tone: Tone, points: CGFloat, loop: Double) {
        guard items != self.items || tone != self.tone || points != self.points || loop != self.loop else { return }
        self.items = items; self.tone = tone; self.points = points; self.loop = loop
        track.subviews.forEach { $0.removeFromSuperview() }
        let font = UIFont(name: "BowlbyOne-Regular", size: points) ?? .systemFont(ofSize: points, weight: .black)
        let em = points / 0.84, ink = UIColor(tone.ink) // le cadratin du site
        run = 0
        for item in items {
            let label = UILabel(), grain = UIImageView(image: UIImage(named: "NavBean")?.withRenderingMode(.alwaysTemplate))
            label.font = font; label.textColor = ink; label.text = item.poster
            label.sizeToFit()
            label.frame.origin.x = run
            grain.tintColor = ink; grain.contentMode = .scaleAspectFit
            grain.frame = CGRect(x: label.frame.maxX + em / 2, y: 0, width: em * 0.8, height: em * 0.8)
            run = (grain.frame.maxX + em / 2).rounded(.up)
            track.addSubview(label); track.addSubview(grain)
        }
        stop()
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        track.frame = CGRect(x: 0, y: 0, width: run, height: bounds.height)
        for view in track.subviews { view.frame.origin.y = ((bounds.height - view.frame.height) / 2).rounded() }
        guard run > 0, let copies = track.layer as? CAReplicatorLayer else { return }
        copies.instanceCount = Int((bounds.width / run).rounded(.up)) + 1
        copies.instanceTransform = CATransform3DMakeTranslation(run, 0, 0)
        settle()
    }
    override func didMoveToWindow() { super.didMoveToWindow(); settle() }

    // Le doigt posé l'arrête, levé ou parti en défilement le relance. Pas de geste : la page défile comme avant.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { hold(true) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { hold(false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { hold(false) }
    private func hold(_ on: Bool) { held = on; settle() }

    func settle() {
        guard !still, window != nil, run > 0, loop > 0 else { stop(); return }
        if track.layer.animation(forKey: "belt") == nil {
            let move = CABasicAnimation(keyPath: "transform.translation.x")
            move.fromValue = 0; move.toValue = -run
            move.duration = loop; move.repeatCount = .infinity
            move.isRemovedOnCompletion = false // elle survit à un passage en arrière-plan
            track.layer.add(move, forKey: "belt")
        }
        freeze(held || !seen)
    }
    private func stop() {
        track.layer.removeAnimation(forKey: "belt")
        track.layer.speed = 1; track.layer.timeOffset = 0; track.layer.beginTime = 0
    }
    /// Le temps de la piste s'arrête, puis repart de la même place.
    private func freeze(_ on: Bool) {
        let layer = track.layer
        guard on != (layer.speed == 0) else { return }
        if on {
            let now = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0; layer.timeOffset = now
        } else {
            let paused = layer.timeOffset
            layer.speed = 1; layer.timeOffset = 0; layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - paused
        }
    }
}

#if DEBUG
/// Tout le papier, sur chaque aplat. À voir aussi en très grand texte et avec « Réduire les animations ».
struct AmePapierDemo: View {
    @State private var again = 0
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Tone.allCases, id: \.self) { tone in
                    PaperSheet(tone: tone)
                    Checker(tone: tone)
                }
                T.cobalt.frame(height: 90).clipShape(TornEdge(.bottom, depth: 10))
                T.miel.frame(height: 60)
                T.cobalt.frame(height: 90).torn(.top, seed: TornEdge.seed("kito-cafe")).padding(.top, -12)
                Button("Rejouer") { again += 1 }.buttonStyle(ActStyle(main: true)).padding(T.s4)
                Color.clear.frame(height: 700) // sous la ligne : le dernier titre se pose en arrivant
                TapedTitle("Les villes du guide").padding(T.s4)
            }
            .id(again)
        }
        .background(T.crema.ignoresSafeArea())
    }
}

private struct PaperSheet: View {
    let tone: Tone
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            TapedTitle("Offres", tone: tone)
            TapedTitle("Pour le café de spécialité", tone: tone, size: .poster)
            TapedTitle("Comme d’hab ?", tone: tone, tilt: 1.5, size: .lead)
            TapedTitle("À découvrir\nà Liège", tone: tone, size: .points(26))
            TapedTitle("Un café au nom vraiment très long, antenne de la rue Saint-Adalbert", tone: tone)
            Flow(spacing: T.s5) { ForEach(Scribble.Kind.allCases, id: \.self) { Scribble($0, width: $0 == .underline || $0 == .circle ? 160 : 48, tone: tone, delay: 0.6) } }
            HStack(spacing: T.s4) { ForEach(Trame.Kind.allCases, id: \.self) { Trame($0, tone: tone).frame(height: 72) } }
            Ticker(items: ["Grand Maison", "Café Persona", "8grams Store", "Yosh Club"], tone: tone, loop: 16).padding(.horizontal, -T.s4)
        }
        .padding(T.s4).frame(maxWidth: .infinity, alignment: .leading).background(tone.ground)
    }
}

#Preview("Papier") { AmePapierDemo() }
#Preview("Papier, très grand texte") { AmePapierDemo().environment(\.dynamicTypeSize, .accessibility3) }
#endif
