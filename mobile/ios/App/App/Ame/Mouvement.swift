import SwiftUI
import UIKit

// Les temps et les masques communs. Rien n'apparaît : l'encre monte, le papier se pose, le tampon frappe, le grain roule.
// Une scène est menée par un seul nombre, `p`, de 0 à 1 ; chaque pièce y lit sa part avec `span`, ou ses étapes avec `Keys`.
// Avec « Réduire les animations », tout est posé, à son état final.

/// La part jouée entre a et b, pour un temps p de 0 à 1.
func span(_ p: Double, _ a: Double, _ b: Double) -> Double { b > a ? min(1, max(0, (p - a) / (b - a))) : p >= b ? 1 : 0 }

/// Une courbe du site, `cubic-bezier(x1, y1, x2, y2)` : elle fait une animation (`over`), ou se lit à un instant (`Ease.pose(0.3)`).
struct Ease {
    let x1, y1, x2, y2: Double
    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }

    /// `--ease-out` : presque tout. Vive au départ, elle se pose longtemps.
    static let pose = Ease(DesignTokens.easeOut.x1, DesignTokens.easeOut.y1, DesignTokens.easeOut.x2, DesignTokens.easeOut.y2)
    /// Un aplat qui traverse l'écran.
    static let flat = Ease(0.76, 0, 0.24, 1)
    /// Une feuille, à l'entrée comme à la sortie.
    static let sheet = Ease(0.2, 0, 0, 1)
    /// Un papier ou un scotch qui touche.
    static let contact = Ease(0.2, 0.8, 0.2, 1)
    /// Le feutre.
    static let marker = Ease(0.65, 0, 0.35, 1)
    /// Une page ou une couverture qui tourne.
    static let turn = Ease(0.45, 0.05, 0.2, 1)
    /// `ease-out` et `ease-in-out` de CSS : le balancement d'un papier.
    static let out = Ease(0, 0, 0.58, 1), inOut = Ease(0.42, 0, 0.58, 1)

    func over(_ seconds: Double) -> Animation { .timingCurve(x1, y1, x2, y2, duration: seconds) }

    func callAsFunction(_ t: Double) -> Double {
        guard t > 0, t < 1 else { return min(1, max(0, t)) }
        var lo = 0.0, hi = 1.0, u = t
        for _ in 0..<16 { // x monte toujours : on resserre, à moins d'un dix-millième
            let x = Self.at(u, x1, x2)
            if abs(x - t) < 0.0001 { break }
            if x < t { lo = u } else { hi = u }
            u = (lo + hi) / 2
        }
        return Self.at(u, y1, y2)
    }
    private static func at(_ u: Double, _ a: Double, _ b: Double) -> Double {
        let v = 1 - u, first = 3 * v * v * u, second = 3 * v * u * u
        return first * a + second * b + u * u * u
    }
}

/// Les étapes d'un `@keyframes` : le moment (0 à 1), la valeur, et la courbe qui mène à l'étape suivante.
struct Keys {
    let stops: [(at: Double, value: Double, ease: Ease)]
    init(_ stops: [(at: Double, value: Double, ease: Ease)]) { self.stops = stops }
    func callAsFunction(_ p: Double) -> Double {
        guard let next = stops.firstIndex(where: { $0.at > p }) else { return stops.last?.value ?? 0 }
        guard next > 0 else { return stops[0].value }
        let a = stops[next - 1], b = stops[next]
        return a.value + (b.value - a.value) * a.ease(span(p, a.at, b.at))
    }
}

/// Les jetons du mouvement qui se regarde. Ceux du doigt (`touch`, `change`, `press`, `morph`, `beat`) sont dans Design/Tokens.swift.
extension Motion {
    /// Une photo ou une ligne de ticket qui s'imprime.
    static let print = Ease.pose.over(0.32)
    /// Un sous-titre ou un aplat qui se découvre.
    static let unveil = Ease.pose.over(0.4)
    /// Un papier qui se pose.
    static let land = Ease.pose.over(0.55)
    /// Le grand titre d'un écran.
    static let slam = Ease.pose.over(0.7)
    /// Un aplat plein écran.
    static let flat = Ease.flat.over(0.31)
    /// Une couverture qui s'ouvre, puis une page qui se tourne.
    static let turn = Ease.turn.over(0.75), page = Ease.turn.over(0.55)
    /// Une feuille ou un panneau : il monte, et repart plus vite.
    static let sheetIn = Ease.sheet.over(0.38), sheetOut = Ease.sheet.over(0.2)
    /// Le temps nu d'une scène dont chaque pièce porte sa propre courbe (`span`, `Keys`).
    static func scene(_ seconds: Double) -> Animation { .linear(duration: seconds) }
}

// MARK: Les masques

/// Un bord net découvre le contenu, depuis `from`. À 1, plus aucune découpe : ce qui dépasse (accent, scotch, ombre) reste entier.
struct Unveil: ViewModifier, Animatable {
    var p: Double
    /// `.top` : le titre d'accueil ; `.bottom` : un dévoilement, une photo ; `.leading` : un aplat sous un mot.
    var from: Edge = .bottom
    /// Le chemin que fait le contenu vers le haut en se découvrant.
    var rise: CGFloat = 0
    /// La place des accents et des descendantes, au-delà du cadre.
    var bleed: CGFloat = 0
    var animatableData: Double { get { p } set { p = newValue } }

    func body(content: Content) -> some View { content.clipShape(Pane(p: p, from: from, bleed: bleed)).offset(y: rise * CGFloat(1 - p)) }

    private struct Pane: Shape {
        var p: Double
        let from: Edge
        let bleed: CGFloat
        var animatableData: Double { get { p } set { p = newValue } }
        func path(in r: CGRect) -> Path {
            guard p < 1 else { return Path(r.insetBy(dx: -r.width - 400, dy: -r.height - 400)) }
            let k = CGFloat(max(0, p)), full = r.insetBy(dx: -bleed, dy: -bleed), w = full.width * k, h = full.height * k
            switch from { // le sens de la course se découpe, l'autre reste libre
            case .top: return Path(CGRect(x: r.minX - r.width, y: full.minY, width: r.width * 3, height: h))
            case .bottom: return Path(CGRect(x: r.minX - r.width, y: full.maxY - h, width: r.width * 3, height: h))
            case .leading: return Path(CGRect(x: full.minX, y: full.minY, width: w, height: full.height))
            case .trailing: return Path(CGRect(x: full.maxX - w, y: full.minY, width: w, height: full.height))
            }
        }
    }
}

extension AnyTransition {
    /// À la place d'un fondu : la vue entre et sort derrière un bord net. Avec « Réduire les animations », rien ne se déplace : un fondu, à la durée de l'appelant.
    static func unveil(_ from: Edge = .bottom, bleed: CGFloat = 0) -> AnyTransition { .modifier(active: Veil(p: 0, from: from, bleed: bleed), identity: Veil(p: 1, from: from, bleed: bleed)) }
}

private struct Veil: ViewModifier {
    let p: Double
    let from: Edge
    let bleed: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View { content.modifier(Unveil(p: still ? 1 : p, from: from, bleed: bleed)).opacity(still ? p : 1) }
}

extension View {
    /// Le grand titre d'un écran, à son arrivée : découvert de haut en bas, il monte de 0,4 cadratin. Une seule fois ; un seul par écran.
    /// `em` : la taille de sa police. `when: false` le garde couvert, ou le retire.
    func slam(when on: Bool = true, em: CGFloat = DesignTokens.fsPoster) -> some View {
        modifier(Covered(on: on, from: .top, em: em, rise: 0.4, bleed: 0.12, share: 0, motion: Motion.slam))
    }
    /// Un sous-titre, un aplat, une image : découvert une seule fois, quand il entre à l'écran et que `when` est vrai.
    func unveil(when on: Bool = true, from: Edge = .bottom, em: CGFloat = DesignTokens.fsMd) -> some View {
        modifier(Covered(on: on, from: from, em: em, rise: 0, bleed: 0.24, share: 0.3, motion: Motion.unveil))
    }
    /// Dit si cette part de la vue (en hauteur) est à l'écran : une fois à l'arrivée, puis à chaque changement.
    /// Un tableau plus haut que l'écran compte dès qu'il en prend un tiers.
    func onSight(_ share: Double = 0.5, _ act: @escaping (Bool) -> Void) -> some View { modifier(Sight(share: share, act: act)) }
}

private struct Covered: ViewModifier {
    let on: Bool
    let from: Edge
    let rise, bleed: CGFloat
    let share: Double
    let motion: Animation
    @ScaledMetric private var em: CGFloat
    @State private var p = 0.0
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var still

    init(on: Bool, from: Edge, em: CGFloat, rise: CGFloat, bleed: CGFloat, share: Double, motion: Animation) {
        self.on = on; self.from = from; self.rise = rise; self.bleed = bleed; self.share = share; self.motion = motion
        _em = ScaledMetric(wrappedValue: em, relativeTo: .title)
    }
    func body(content: Content) -> some View {
        content.modifier(Unveil(p: still ? (on ? 1 : 0) : p, from: from, rise: rise * em, bleed: bleed * em))
            .onSight(share) { seen = $0; play(on, seen: $0) }
            .onChange(of: on) { play($0, seen: seen) }
    }
    /// Sorti de l'écran, il reste découvert : seul `when` le recouvre, plus vite qu'il n'est venu.
    private func play(_ on: Bool, seen: Bool) {
        let to = on ? (seen ? 1 : p) : 0
        guard to != p else { return }
        withAnimation(still ? nil : on ? motion : Motion.change) { p = to }
    }
}

private struct Sight: ViewModifier {
    let share: Double
    let act: (Bool) -> Void
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { g in
                let seen = shows(g.frame(in: .global))
                Color.clear.onAppear { act(seen) }.onChange(of: seen) { act($0) }.onDisappear { act(false) }
            }
            .accessibilityHidden(true)
        }
    }
    /// Comme le site : les 8 % du bas ne comptent pas, la barre y est.
    private func shows(_ f: CGRect) -> Bool {
        let screen = UIScreen.main.bounds.height, shown = min(f.maxY, screen * 0.92) - max(f.minY, 0)
        return shown > 0 && shown >= min(f.height * CGFloat(share), screen / 3)
    }
}

#if DEBUG
/// Les masques et les courbes, à rejouer.
struct AmeMouvementDemo: View {
    @State private var on = true
    @State private var p = 1.0
    @State private var line = true
    private let eases: [(String, Ease)] = [("pose", .pose), ("aplat", .flat), ("feuille", .sheet), ("contact", .contact), ("feutre", .marker), ("page", .turn)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                PosterText(text: "Trouve ton prochain café préféré.", font: .poster).slam(when: on)
                Text("Le guide indépendant des cafés de spécialité").font(.headline).unveil(when: on)
                Button(on ? "Recouvrir" : "Rejouer") { on.toggle() }.buttonStyle(ActStyle(main: true))
                ForEach([("bas", Edge.bottom), ("haut", .top), ("gauche", .leading), ("droite", .trailing)], id: \.0) { name, edge in
                    Text(name.poster).font(.section).padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel).modifier(Unveil(p: p, from: edge))
                }
                Slider(value: $p).accessibilityLabel("Part découverte")
                ForEach(eases, id: \.0) { name, ease in
                    HStack { Text(name).font(.footnote).frame(width: 64, alignment: .leading); Curve(ease: ease).stroke(T.cobalt, lineWidth: T.stroke).frame(height: 48) }
                }
                Button("Une ligne") { withAnimation(line ? Motion.change : Motion.print) { line.toggle() } }.buttonStyle(ActStyle())
                if line { Text("Elle entre et sort derrière un bord net.").padding(T.s3).background(T.paperHi).transition(.unveil(.top)) }
            }
            .padding(T.s4)
        }
        .foregroundStyle(T.cobalt).background(T.crema.ignoresSafeArea())
    }
    private struct Curve: Shape {
        let ease: Ease
        func path(in r: CGRect) -> Path {
            Path { path in path.addLines((0...40).map { n in let t = Double(n) / 40; return CGPoint(x: r.minX + r.width * CGFloat(t), y: r.maxY - r.height * CGFloat(ease(t))) }) }
        }
    }
}

#Preview("Mouvement") { AmeMouvementDemo() }
#endif
