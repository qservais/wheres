import CoreText
import SwiftUI
import UIKit

// L'affiche : un titre calé en largeur sur un aplat, une mascotte ou un sticker à cheval sur la couture. La coupe des mots est dans Shared/PosterCut.swift.

// MARK: Le grand titre

/// Le grand titre d'un écran, d'un café ou d'une ville : chaque ligne va d'une marge à l'autre. Il prend la largeur qu'on lui donne ; `budget` borne sa hauteur.
/// La coupe est choisie seule ; un retour à la ligne dans le texte l'impose. En taille d'accessibilité, le titre a une seule taille, 48 au plus, et passe à la ligne.
/// Il se découvre une fois, à son arrivée (M7). `slams: false` : posé d'emblée, l'écran y met son propre effet.
struct PosterFit: View {
    private let text: String, tone: Tone, cap: CGFloat, budget: CGFloat?, lines: ClosedRange<Int>, ink: Color?, slams: Bool, even: Bool, roof: Bool, same: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var large: CGFloat = 34
    @Environment(\.dynamicTypeSize) private var type

    /// `ink` : pour un chiffre, Miel sur Cobalt ou Espresso sur Miel ; sinon `tone.title`.
    /// `roof` : faux, l'accent mord sur l'espace du dessus et la hauteur ne dépend pas du mot. `same` : toutes les lignes à la même taille.
    /// `even` : en très grand texte, sur trois lignes ou plus, le même interligne partout (`PosterCut.baselines`).
    init(_ text: String, tone: Tone = .crema, cap: CGFloat = 104, budget: CGFloat? = nil, lines: ClosedRange<Int> = 1...3, ink: Color? = nil, slams: Bool = true, even: Bool = false, roof: Bool = true, same: Bool = false) {
        self.text = text; self.tone = tone; self.cap = cap; self.budget = budget; self.lines = lines; self.ink = ink; self.slams = slams; self.even = even; self.roof = roof; self.same = same
    }
    var body: some View {
        if slams { title.slam(em: 60) } else { title }
    }
    private var title: some View {
        let big = type.isAccessibilitySize, chiffre = text.count <= 4 && text.allSatisfy(\.isNumber) // un total reste le plus gros de sa scène
        return PosterPrint(plan: PosterPlan(text: text, mode: big ? .flow(size: chiffre ? min(cap, 96) : min(large, 48, cap), most: chiffre ? 1 : .max) : same ? .flow(size: cap, most: lines.upperBound) : .fit(cap: cap, budget: budget, lines: lines), roof: roof, even: big && even), ink: ink ?? tone.title)
            .accessibilityElement(children: .ignore).accessibilityLabel(PosterCut.spoken(text)).accessibilityAddTraits(.isHeader)
    }
}

/// Le nom d'un café sur sa photo : papier clair aux petits côtés dentelés. Deux lignes, puis il se réduit ; jamais de points de suspension.
/// Il mord de 12 à 26 pt sur le bas de la photo : `.overlay(alignment: .bottomLeading) { NameTag(…).offset(y: 14) }`. En très grand texte, le poser dessous.
struct NameTag: View {
    private let name: String, size: CGFloat
    /// Le papier laissé sous le nom, pour un trait de feutre.
    private let foot: CGFloat
    @ScaledMetric private var scaled: CGFloat

    init(_ name: String, size: CGFloat = 21, foot: CGFloat = 0) {
        self.name = name; self.size = size; self.foot = foot
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .title3)
    }

    var body: some View {
        let s = min(scaled, size * 1.85) // au-delà, l'étiquette couvrirait la photo
        PosterPrint(plan: PosterPlan(text: name, mode: .flow(size: s, most: 2), gap: 0.36, roof: false), ink: T.cobalt)
            .padding(.top, 0.556 * s).padding(.horizontal, 0.62 * s).padding(.bottom, 0.52 * s + foot)
            .background(T.paperHi).clipShape(TagEdge())
            .accessibilityElement(children: .ignore).accessibilityLabel(PosterCut.spoken(name))
    }
}

/// Le contour de l'étiquette : presque droit, trois dents par petit côté, toujours les mêmes.
private struct TagEdge: Shape {
    func path(in r: CGRect) -> Path {
        let left: [(CGFloat, CGFloat)] = [(0, 0.74), (4, 0.48), (1, 0.22)], right: [(CGFloat, CGFloat)] = [(0, 0.3), (4, 0.52), (0, 0.78)]
        var points = [CGPoint(x: r.minX + 4, y: r.minY), CGPoint(x: r.maxX - 3, y: r.minY + 1)]
        points += right.map { CGPoint(x: r.maxX - $0.0, y: r.minY + r.height * $0.1) }
        points += [CGPoint(x: r.maxX - 2, y: r.maxY), CGPoint(x: r.minX + 3, y: r.maxY - 1)]
        points += left.map { CGPoint(x: r.minX + $0.0, y: r.minY + r.height * $0.1) }
        return Path { $0.addLines(points); $0.closeSubpath() }
    }
}

// MARK: Composer et dessiner

/// Ce qu'il faut pour composer un titre dans une largeur donnée.
private struct PosterPlan: Hashable {
    enum Mode: Hashable {
        case fit(cap: CGFloat, budget: CGFloat?, lines: ClosedRange<Int>)
        case flow(size: CGFloat, most: Int)
    }
    let text: String, mode: Mode
    /// Le jour entre deux lignes, en part de la taille. nil : celui des lignes calées.
    var gap: CGFloat?
    /// La place du premier accent est comptée dans la hauteur.
    var roof = true
    /// Le même interligne entre toutes les lignes.
    var even = false
}

private final class PosterSheet {
    let lines: [PosterCut.Line], baselines: [CGFloat], size: CGSize
    init(_ plan: PosterPlan, width: CGFloat) {
        let measure: (String) -> CGFloat = { PosterPress.glyphs($0).box.width / PosterPress.em }
        let made: [PosterCut.Line]
        switch plan.mode {
        case .fit(let cap, let budget, let count): made = PosterCut.lines(plan.text, width: width, budget: budget, cap: cap, lines: count, measure: measure)
        case .flow(let size, let most): made = PosterCut.flow(plan.text, width: width, size: size, most: most, measure: measure)
        }
        let gap = plan.gap.map { $0 * (made.first?.size ?? 0) } ?? PosterCut.gap
        let tight: Bool // un nom d'une seule taille garde le jour de ses accents ; une étiquette et un titre calé restent serrés
        if case .flow = plan.mode { tight = !plan.roof && plan.gap != nil } else { tight = !plan.roof }
        lines = made
        baselines = PosterCut.baselines(made, gap: gap, roof: plan.roof, even: plan.even, tight: tight)
        size = CGSize(width: made.map { $0.size * measure($0.text) }.max() ?? 0, height: PosterCut.height(made, gap: gap, roof: plan.roof, even: plan.even, tight: tight))
    }
}

/// Les lettres d'une ligne, composées une fois, et les coupes déjà faites. SwiftUI peut dessiner hors du fil principal : NSCache s'y prête.
private enum PosterPress {
    final class Glyphs { let path: CGPath, box: CGRect; init(_ path: CGPath) { self.path = path; box = path.isEmpty ? .zero : path.boundingBoxOfPath } }
    final class Key: NSObject {
        let plan: PosterPlan, width: CGFloat
        init(_ plan: PosterPlan, _ width: CGFloat) { self.plan = plan; self.width = width }
        override var hash: Int { plan.hashValue ^ width.hashValue }
        override func isEqual(_ other: Any?) -> Bool { (other as? Key).map { $0.plan == plan && $0.width == width } ?? false }
    }
    static let em: CGFloat = 100
    private static let drawn = NSCache<NSString, Glyphs>(), sheets = NSCache<Key, PosterSheet>()

    static func sheet(_ plan: PosterPlan, _ width: CGFloat) -> PosterSheet {
        let key = Key(plan, width)
        if let hit = sheets.object(forKey: key) { return hit }
        let made = PosterSheet(plan, width: width)
        sheets.setObject(made, forKey: key)
        return made
    }
    static func glyphs(_ line: String) -> Glyphs {
        if let hit = drawn.object(forKey: line as NSString) { return hit }
        let made = Glyphs(outline(line))
        drawn.setObject(made, forKey: line as NSString)
        return made
    }
    private static func outline(_ line: String) -> CGPath {
        let font = UIFont(name: "BowlbyOne-Regular", size: em) ?? .systemFont(ofSize: em, weight: .black)
        // Bowlby laisse beaucoup d'air autour du 1 : dans un nombre, « 12 » se lirait « 1 2 ».
        let text = NSMutableAttributedString(string: line, attributes: [.font: font]), signs = Array(line.utf16), one = UInt16(49), digit = UInt16(48)...UInt16(57)
        for i in signs.indices.dropLast() where digit.contains(signs[i]) && digit.contains(signs[i + 1]) {
            let kern = (signs[i] == one ? -0.17 : 0) + (signs[i + 1] == one ? -0.06 : 0)
            if kern != 0 { text.addAttribute(.kern, value: kern * em, range: NSRange(location: i, length: 1)) }
        }
        let set = CTLineCreateWithAttributedString(text), all = CGMutablePath()
        for run in CTLineGetGlyphRuns(set) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run), used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName].map { $0 as! CTFont } ?? font as CTFont // une lettre absente de Bowlby vient d'une autre police
            var glyphs = [CGGlyph](repeating: 0, count: count), spots = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &spots)
            for (glyph, spot) in zip(glyphs, spots) {
                if let shape = CTFontCreatePathForGlyph(used, glyph, nil) { all.addPath(shape, transform: CGAffineTransform(translationX: spot.x, y: spot.y)) }
            }
        }
        return all
    }
}

/// Le titre à sa place : la largeur fait la coupe, la coupe fait la hauteur, dans la même passe. Ni mesure d'avance, ni saut.
private struct PosterPrint: View {
    let plan: PosterPlan, ink: Color
    @Environment(\.multilineTextAlignment) private var align
    var body: some View { PosterSpace(plan: plan) { PosterInk(plan: plan, align: align == .center ? 0.5 : align == .trailing ? 1 : 0).fill(ink) } }
}

private struct PosterSpace: Layout {
    let plan: PosterPlan
    private func room(_ proposal: ProposedViewSize) -> CGFloat { min(max(proposal.width ?? 4000, 0), 4000) } // sans largeur : tout sur une ligne

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { PosterPress.sheet(plan, room(proposal)).size }
    /// Le dessin reçoit la largeur offerte, pas celle de sa plus longue ligne : il refait ainsi la même coupe. Un point de plus quand
    /// il ne change rien : offerte au plus juste, elle est arrondie au pixel sous la longueur du mot, qui passerait à la ligne.
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = [room(proposal) + 1, room(proposal)], width = widths.first { abs(PosterPress.sheet(plan, $0).size.height - b.height) < 1 } ?? widths[0]
        subviews.first?.place(at: b.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: b.height))
    }
}

private struct PosterInk: Shape {
    let plan: PosterPlan
    /// 0 : à gauche ; 0,5 : au centre ; 1 : à droite.
    let align: CGFloat
    func path(in r: CGRect) -> Path {
        let sheet = PosterPress.sheet(plan, r.width)
        var path = Path()
        for (line, base) in zip(sheet.lines, sheet.baselines) {
            let glyphs = PosterPress.glyphs(line.text), k = line.size / PosterPress.em
            let x = r.minX + (sheet.size.width - glyphs.box.width * k) * align - glyphs.box.minX * k // l'encre touche la marge, pas l'approche de la lettre
            path.addPath(Path(glyphs.path), transform: CGAffineTransform(translationX: x, y: r.minY + base).scaledBy(x: k, y: -k))
        }
        return path
    }
}

// MARK: L'affiche

/// La tête d'un écran : un aplat, un titre géant, ce qui va dessous, et une mascotte qui passe la couture. L'aplat monte sous l'heure.
/// La mascotte a sa place à elle : elle ne couvre ni une lettre, ni un bouton. En taille d'accessibilité, elle s'efface : la place va aux mots.
struct Affiche<Below: View>: View {
    /// `seam` : debout sur la couture, à droite de ce qui est dessous ; `beside` : à droite du titre ; `disc` : dans un disque, à cheval sur la couture.
    typealias Place = AffichePlace
    typealias Bord = AfficheBord
    private let tone: Tone, title: String, lines: ClosedRange<Int>, pose: GrainPose?, place: Place, edge: Bord, top: CGFloat, side: CGFloat, cap: CGFloat
    private let below: Below
    @Environment(\.dynamicTypeSize) private var type

    /// `top` : du haut de l'affiche au titre. 72 laisse passer les commandes sous la zone sûre, accent compris ; un écran qui a déjà fait cette place donne 0.
    init(tone: Tone, title: String, lines: ClosedRange<Int> = 1...2, pose: GrainPose? = nil, place: Place = .seam, edge: Bord = .torn,
         top: CGFloat = 72, side: CGFloat = 132, cap: CGFloat = 66, @ViewBuilder below: () -> Below) {
        self.tone = tone; self.title = title; self.lines = lines; self.pose = pose; self.edge = edge; self.top = top; self.side = side; self.cap = cap
        self.place = tone == .cobalt ? .disc : place // au trait, le grain se perd sur le Cobalt
        self.below = below()
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: T.s3) { if type.isAccessibilitySize { column } else { head; foot } }
                .foregroundStyle(tone.ink)
                .padding(.top, type.isAccessibilitySize && top >= 64 ? max(top, 80) : top).padding(.horizontal, T.s4).padding(.bottom, edge == .torn ? 10 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { ground.ignoresSafeArea(edges: .top) }
                .zIndex(1) // le disque passe devant le damier
            if edge == .checker { Checker() }
        }
        .zIndex(1) // la mascotte passe devant ce qui suit
    }
    @ViewBuilder private var ground: some View {
        if edge == .torn { tone.ground.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(title))) } else { tone.ground }
    }
    private var name: some View { PosterFit(title, tone: tone, cap: cap, lines: lines) }

    @ViewBuilder private var head: some View {
        if let pose, place == .beside { HStack(alignment: .bottom, spacing: T.s2) { name; Spacer(minLength: 0); GrainView(pose).frame(width: side * 0.85) } } else { name }
    }
    private var foot: some View {
        HStack(alignment: .bottom, spacing: T.s2) {
            below.padding(.bottom, T.s4)
            Spacer(minLength: 0)
            if let pose, place != .beside { figure(pose).padding(.bottom, -over) }
        }
        .frame(minHeight: T.s4)
    }
    /// Ce qui passe la couture : les pieds et la marge du dessin, ou un tiers du disque. Sur un damier le grain, sans corps opaque, se perdrait : il se tient dessus.
    private var over: CGFloat { side * (place == .disc ? 0.3 : edge == .checker ? 0.05 : 0.16) }

    @ViewBuilder private func figure(_ pose: GrainPose) -> some View {
        if place == .disc {
            GrainView(pose).padding(side * 0.08).background(tone == .miel ? T.crema : T.miel, in: Circle()).frame(width: side).allowsHitTesting(false)
        } else { GrainView(pose).frame(width: side) }
    }
    @ViewBuilder private var column: some View {
        name
        below
        Color.clear.frame(height: T.s2)
    }
}

enum AffichePlace { case seam, beside, disc }
enum AfficheBord { case straight, torn, checker }

extension Affiche where Below == EmptyView {
    init(tone: Tone, title: String, lines: ClosedRange<Int> = 1...2, pose: GrainPose? = nil, place: Place = .seam, edge: Bord = .torn, top: CGFloat = 72, side: CGFloat = 132, cap: CGFloat = 66) {
        self.init(tone: tone, title: title, lines: lines, pose: pose, place: place, edge: edge, top: top, side: side, cap: cap) { EmptyView() }
    }
}

#if DEBUG
/// Les noms les plus durs du guide, calés, puis les étiquettes et les affiches.
struct AmeAfficheDemo: View {
    private let names = ["Grain", "Le Péristyle", "Constantin Café Cathédrale", "The Coffee Liège", "Utamu Coffee n’ Pastries", "Français\nà Liège"]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Affiche(tone: .miel, title: "Boutique", pose: .celebrate) { Text("woffees à dépenser").font(.headline) }
                ForEach(names, id: \.self) { name in
                    PosterFit(name, tone: .cobalt, budget: 126).padding(T.s4).frame(maxWidth: .infinity, alignment: .leading)
                        .background(T.cobalt).torn(.top, seed: TornEdge.seed(name))
                }
                VStack(alignment: .leading, spacing: T.s4) { ForEach(names, id: \.self) { NameTag($0).frame(maxWidth: 200, alignment: .leading) } }
                    .padding(T.s4).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: DesignTokens.praline))
                Affiche(tone: .cobalt, title: "Chaque café,\nune page\nde plus.", pose: .checkIn, side: 150) { Text("Ouvre ou crée ton passeport.") }
                Color.clear.frame(height: 80)
            }
        }
        .background(T.crema.ignoresSafeArea())
    }
}

#Preview("Affiche") { AmeAfficheDemo() }
#Preview("Affiche, très grand texte") { AmeAfficheDemo().environment(\.dynamicTypeSize, .accessibility5) }
#endif
