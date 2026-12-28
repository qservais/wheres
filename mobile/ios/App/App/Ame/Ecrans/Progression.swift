import SwiftUI

// Où j'en suis, compté et non jaugé : un grain par café à l'Accueil, une case par café au Passeport et dans une ville.
// Les deux disent combien, jamais lesquels : aucun lien, aucun ordre. Un seul Canvas chacun.

/// Les encres d'une progression, selon l'aplat où elle est imprimée.
private struct CountInk {
    /// Le contour d'une place vide, l'aplat d'une place gagnée, son contour, et le grain ou le sillon dessus.
    let empty, full, edge, bean, goal: Color

    init(_ tone: Tone) {
        let praline = Color(hex: DesignTokens.praline)
        switch tone {
        case .cobalt: self.init(empty: T.crema, full: T.miel, edge: T.miel, bean: T.cobalt, goal: praline)
        case .crema: self.init(empty: T.cobalt, full: T.miel, edge: T.cobalt, bean: T.cobalt, goal: praline)
        case .miel: self.init(empty: T.cobalt, full: T.cobalt, edge: T.cobalt, bean: T.miel, goal: T.espresso)
        case .praline: self.init(empty: T.cobalt, full: T.cobalt, edge: T.cobalt, bean: praline, goal: T.espresso)
        case .tomate: self.init(empty: T.espresso, full: T.espresso, edge: T.espresso, bean: T.tomate, goal: T.crema)
        }
    }
    private init(empty: Color, full: Color, edge: Color, bean: Color, goal: Color) { self.empty = empty; self.full = full; self.edge = edge; self.bean = bean; self.goal = goal }
}

/// Une place gagnée se remplit par le bas (M8), l'une après l'autre : à `shown` 2,5, deux places et demie.
private extension GraphicsContext {
    func rising(_ share: Double, in box: CGRect, _ draw: (GraphicsContext) -> Void) {
        guard share > 0 else { return }
        guard share < 1 else { draw(self); return }
        var part = self
        part.clip(to: Path(CGRect(x: box.minX, y: box.maxY - box.height * CGFloat(share), width: box.width, height: box.height * CGFloat(share))))
        draw(part)
    }
}

/// Remplit jusqu'à `done` quand la pièce se voit. `shown` part de zéro (les grains, à l'arrivée) ou du compte déjà gagné (les cases : seul un gain se joue).
private struct Filling: ViewModifier {
    let done: Int
    @Binding var shown: Double
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content.onSight { seen = $0; fill($0, done) }.onChange(of: done) { fill(seen, $0) }
    }
    private func fill(_ seen: Bool, _ done: Int) {
        let gap = abs(Double(done) - shown)
        guard seen, gap > 0 else { return }
        // 0,03 s par grain ; un seul prend le temps d'être vu.
        withAnimation(still ? nil : gap <= 1 ? Motion.change : Motion.scene(min(1.2, max(0.24, gap * 0.03)))) { shown = Double(done) }
    }
}

// MARK: Les grains

/// L'Accueil d'un membre : un grain par café, treize par rangée, pleins jusqu'à `done`. Un décor : le compte est écrit à côté, VoiceOver ne le relit pas.
/// Au-delà de 52, les rangées prendraient l'écran : ce sont les cases du Passeport.
struct BeanCount: View {
    let done: Int
    let of: Int
    let tone: Tone
    @State private var shown = 0.0

    init(done: Int, of: Int, tone: Tone = .cobalt) { self.of = max(0, of); self.done = min(max(0, done), max(0, of)); self.tone = tone }

    var body: some View {
        if of > 52 { CityCells(done: done, of: of, goal: nil, tone: tone).accessibilityHidden(true) }
        else if of > 0 {
            BeanRows(of: of, ink: CountInk(tone), shown: shown)
                .aspectRatio(BeanRows.box(of).width / BeanRows.box(of).height, contentMode: .fit).frame(maxWidth: 440)
                .modifier(Filling(done: done, shown: $shown))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct BeanRows: View, Animatable {
    let of: Int
    let ink: CountInk
    var shown: Double
    var animatableData: Double { get { shown } set { shown = newValue } }

    private static let columns = 13, side: CGFloat = 24, gap = CGSize(width: 49.0 / 12, height: 5)
    /// Cinq inclinaisons, toujours les mêmes, en écart à celle du dessin.
    private static let lean: [Double] = [-8, -54, -24, 2, -66]

    /// La planche de grains à sa taille de dessin : 361 pt de large, la page d'un iPhone de 393.
    static func box(_ of: Int) -> CGSize {
        let rows = CGFloat((of + columns - 1) / columns)
        return CGSize(width: 361, height: rows * side + (rows - 1) * gap.height)
    }

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / Self.box(of).width
            ctx.scaleBy(x: k, y: k)
            for n in 0..<of { Self.bean(ctx, n, share: min(1, max(0, shown - Double(n))), ink: ink) }
        }
    }
    private static func bean(_ ctx: GraphicsContext, _ n: Int, share: Double, ink: CountInk) {
        let x = CGFloat(n % columns) * (side + gap.width), y = CGFloat(n / columns) * (side + gap.height)
        let place = CGAffineTransform(translationX: -12, y: -12)
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(lean[n % lean.count] * Double.pi / 180)))
            .concatenating(CGAffineTransform(translationX: x + side / 2, y: y + side / 2))
        let shell = BeanTrace.shell.applying(place), pen = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
        if share < 1 { ctx.stroke(shell, with: .color(ink.empty), style: pen) }
        ctx.rising(share, in: CGRect(x: x - 1, y: y - 1, width: side + 2, height: side + 2)) { c in
            c.fill(shell, with: .color(ink.full))
            c.stroke(shell, with: .color(ink.edge), style: pen)
            c.stroke(BeanTrace.groove.applying(place), with: .color(ink.bean), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }
}

/// `public/brand/icons/bean.svg`, sur sa grille de 24 : le contour, puis le sillon, pour les encrer séparément.
private enum BeanTrace {
    static let shell = Path { p in
        p.move(to: CGPoint(x: 17.9, y: 3.4))
        p.addCurve(to: CGPoint(x: 17.8, y: 16.1), control1: CGPoint(x: 21.4, y: 6.1), control2: CGPoint(x: 21.2, y: 11.5))
        p.addCurve(to: CGPoint(x: 6.1, y: 20.2), control1: CGPoint(x: 14.4, y: 20.7), control2: CGPoint(x: 9.5, y: 22.8))
        p.addCurve(to: CGPoint(x: 6.2, y: 7.5), control1: CGPoint(x: 2.7, y: 17.6), control2: CGPoint(x: 2.8, y: 12.1))
        p.addCurve(to: CGPoint(x: 17.9, y: 3.4), control1: CGPoint(x: 9.6, y: 2.9), control2: CGPoint(x: 14.5, y: 0.8))
        p.closeSubpath()
    }
    static let groove = Path { p in
        p.move(to: CGPoint(x: 16.3, y: 4.2))
        p.addCurve(to: CGPoint(x: 7.7, y: 20.1), control1: CGPoint(x: 10.5, y: 8), control2: CGPoint(x: 13.4, y: 14.7))
    }
}

// MARK: Les cases

/// Une ville au Passeport : une case par café, celles qui sont gagnées tamponnées d'un grain. La case du prochain palier est cernée.
/// `goal` : son rang (`goal.target` de l'API), seulement si ce palier est celui de la ville montrée. `columns` : le moins de cases par rangée.
/// `label` : la phrase de VoiceOver, « 12 cafés sur 38 à Liège » ; sans elle, « 12 cafés sur 38 ».
struct CityCells: View {
    let done: Int
    let of: Int
    let goal: Int?
    let columns: Int
    let tone: Tone
    let label: String?
    /// Déjà gagnées à l'ouverture, elles sont là. Un café de plus, et sa case seule se remplit quand la page se revoit.
    @State private var shown: Double

    init(done: Int, of: Int, goal: Int?, columns: Int = 19, tone: Tone = .cobalt, label: String? = nil) {
        let all = max(0, of), won = min(max(0, done), all)
        self.done = won; self.of = all; self.columns = columns; self.tone = tone; self.label = label
        self.goal = goal.flatMap { (1...max(1, all)).contains($0) ? $0 : nil }
        _shown = State(initialValue: Double(won))
    }

    var body: some View {
        if of > 0 {
            let grid = CellGrid(of: of, columns: columns)
            Color.clear.frame(height: grid.tall)
                .overlay { CellRows(grid: grid, goal: goal, ink: CountInk(tone), shown: shown).padding(-CellGrid.bleed) }
                .modifier(Filling(done: done, shown: $shown))
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore).accessibilityLabel(label ?? "\(plural(done, "café", "cafés")) sur \(of)")
        }
    }
}

/// Une rangée jusqu'à 20 cafés, deux jusqu'à 40, trois jusqu'à 78. Au-delà, un ruban.
private struct CellGrid {
    let of, rows, columns: Int
    /// La place du cerne, hors du cadre : un Canvas coupe à ses bords.
    static let bleed: CGFloat = 4
    static let gap: CGFloat = 3

    init(of: Int, columns: Int) {
        let rows = of > 78 ? 1 : of > 40 ? 3 : of > 20 ? 2 : 1
        self.of = of; self.rows = rows; self.columns = max(1, columns, (of + rows - 1) / rows)
    }
    var ribbon: Bool { of > 78 }
    var side: CGFloat { rows == 3 ? 15 : 19 }
    var tall: CGFloat { CGFloat(rows) * side + CGFloat(rows - 1) * Self.gap }

    func cell(_ n: Int, _ width: CGFloat) -> CGRect {
        let w = (width - Self.gap * CGFloat(columns - 1)) / CGFloat(columns)
        return CGRect(x: CGFloat(n % columns) * (w + Self.gap), y: CGFloat(n / columns) * (side + Self.gap), width: w, height: side)
    }
}

private struct CellRows: View, Animatable {
    let grid: CellGrid
    let goal: Int?
    let ink: CountInk
    var shown: Double
    var animatableData: Double { get { shown } set { shown = newValue } }

    var body: some View {
        Canvas { ctx, size in
            ctx.translateBy(x: CellGrid.bleed, y: CellGrid.bleed)
            let width = size.width - CellGrid.bleed * 2
            if grid.ribbon { ribbon(ctx, width) } else { cells(ctx, width) }
        }
    }
    private func cells(_ ctx: GraphicsContext, _ width: CGFloat) {
        for n in 0..<grid.of {
            let box = grid.cell(n, width), edge = Path(box.insetBy(dx: 0.65, dy: 0.65)), share = min(1, max(0, shown - Double(n)))
            if share < 1 { ctx.stroke(edge, with: .color(ink.empty), lineWidth: 1.3) }
            ctx.rising(share, in: box) { c in
                c.fill(Path(box), with: .color(ink.full))
                c.stroke(edge, with: .color(ink.edge), lineWidth: 1.3)
                c.fill(Self.seed(in: box), with: .color(ink.bean))
            }
        }
        if let goal { ctx.stroke(Path(grid.cell(goal - 1, width).insetBy(dx: -2.5, dy: -2.5)), with: .color(ink.goal), lineWidth: 2) }
    }
    private func ribbon(_ ctx: GraphicsContext, _ width: CGFloat) {
        let box = CGRect(x: 0, y: 0, width: width, height: grid.tall), one = width / CGFloat(grid.of)
        ctx.fill(Path(CGRect(x: 0, y: 0, width: one * CGFloat(shown), height: grid.tall)), with: .color(ink.full))
        ctx.stroke(Path(box.insetBy(dx: 0.65, dy: 0.65)), with: .color(ink.empty), lineWidth: 1.3)
        if let goal { ctx.fill(Path(CGRect(x: min(width - 3, one * CGFloat(goal) - 1.5), y: -3, width: 3, height: grid.tall + 6)), with: .color(ink.goal)) }
    }
    /// Un grain de 5 × 9, à 30°. Dans une case très étroite, il se serre.
    private static func seed(in box: CGRect) -> Path {
        let k = min(1, box.width / 8)
        return Path(ellipseIn: CGRect(x: -2.5 * k, y: -4.5 * k, width: 5 * k, height: 9 * k))
            .applying(CGAffineTransform(rotationAngle: .pi / 6).concatenating(CGAffineTransform(translationX: box.midX, y: box.midY)))
    }
}
