import SwiftUI

// Les pièces de l'Accueil : le tirage scotché, l'étiquette déchirée, la pilule, les filets. À plat : ni ombre, ni coin rond sur un cadre.

/// Un bout de scotch, ses petits côtés dentelés.
struct Scotch: View {
    var width: CGFloat = 76
    var tilt = -8.0
    var body: some View { Color(hex: 0xF3CB67).frame(width: width, height: width * 0.27).clipShape(Dents()).rotationEffect(.degrees(tilt)).allowsHitTesting(false).accessibilityHidden(true) }
}

/// Les petits côtés d'un ruban coupé : des dents serrées, de 2 à 3 points.
struct Dents: Shape {
    func path(in r: CGRect) -> Path {
        let n = max(4, Int((r.height / 5.5).rounded())), step = r.height / CGFloat(n)
        let down = (0...2 * n).map { (y: r.minY + CGFloat($0) * step / 2, bite: $0 % 2 == 0 ? 0 : 2 + CGFloat($0 / 2 % 2)) }
        return Path { p in
            p.addLines(down.map { CGPoint(x: r.minX + $0.bite, y: $0.y) } + down.reversed().map { CGPoint(x: r.maxX - $0.bite, y: $0.y) })
            p.closeSubpath()
        }
    }
}

/// Un papier au bord blanc, un peu de travers : une photo, un plan, un timbre. En très grand texte, droit.
struct TirageUne<Picture: View>: View {
    var tilt = -1.5
    var border: CGFloat = 6
    @ViewBuilder let picture: Picture
    @Environment(\.dynamicTypeSize) private var type
    var body: some View { picture.padding(border).background(T.paperHi).rotationEffect(.degrees(type.isAccessibilitySize ? 0 : tilt)) }
}

/// La photo d'un café, dans un cadre qui ne bouge pas : une autre adresse change l'image, pas le papier.
struct UnePhoto: View {
    let cafe: Cafe
    let ratio: CGFloat
    var tilt = -1.5
    var width = 1080
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TirageUne(tilt: tilt) {
            ZStack {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: width, ratio: ratio).source(of: cafe.route)
                    .id(cafe.id).transition(still ? .identity : .idea)
            }
            .aspectRatio(ratio, contentMode: .fit).clipped()
        }
    }
}

/// Un titre d'affiche de l'Accueil. En très grand texte il grandit aussi : il reste plus gros que la phrase qui le suit.
struct UnePoster: View {
    let text: String
    let cap: CGFloat
    var tone = Tone.crema
    var lines = 1...3
    var ink: Color?
    /// Faux : un accent ne pousse pas la page (le nom change avec l'idée).
    var roof = true
    var same = false
    @Environment(\.dynamicTypeSize) private var type
    init(_ text: String, cap: CGFloat, tone: Tone = .crema, lines: ClosedRange<Int> = 1...3, ink: Color? = nil, roof: Bool = true, same: Bool = false) { self.roof = roof; self.same = same; self.text = text; self.cap = cap; self.tone = tone; self.lines = lines; self.ink = ink }
    var body: some View {
        PosterFit(text, tone: tone, cap: size, lines: lines, ink: ink, slams: false, roof: roof, same: same)
    }
    private var size: CGFloat { type.isAccessibilitySize ? cap * 1.6 : cap }
}

extension AnyTransition {
    /// Une idée en remplace une autre : un fondu court, et 8 points de chemin. Jamais un fondu seul.
    static var idea: AnyTransition { .asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity) }
}

/// Un mot en affiche sur un papier déchiré.
struct Etiquette: View {
    let text: String
    var fill = T.tomate, ink = T.paperHi
    var size: CGFloat = 19
    var tilt = -5.0
    var air: CGFloat = 2.5
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Text(text.poster).font(.custom("BowlbyOne-Regular", size: size, relativeTo: .headline)).dynamicTypeSize(...DynamicTypeSize.accessibility2).foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, size * 0.75).padding(.vertical, air)
            .background(fill).clipShape(Dents())
            .rotationEffect(.degrees(type.isAccessibilitySize ? 0 : tilt))
    }
}

/// La pilule de l'Accueil : Miel à plat, ou un simple trait.
struct UneAct: ButtonStyle {
    var main = true
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.bold()).foregroundStyle(T.cobalt).multilineTextAlignment(.center)
            .padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(maxWidth: .infinity, minHeight: 50)
            .background { if main { Self.shape.fill(T.miel) } else { Self.shape.strokeBorder(T.cobalt, lineWidth: 2) } }
            .contentShape(Self.shape)
            .opacity(configuration.isPressed && still ? 0.8 : 1).scaleEffect(configuration.isPressed && !still ? 0.97 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
    private static let shape = RoundedRectangle(cornerRadius: 25, style: .circular)
}

/// « Voir le café → », sur toute la largeur.
struct UneMain: View {
    let title: String
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Button(action: act) {
            Text(title).frame(maxWidth: .infinity).padding(.horizontal, type.isAccessibilitySize ? 0 : 26)
                .overlay(alignment: .trailing) { if !type.isAccessibilitySize { KitIcon(.arrowRight, size: 22) } }
        }
        .buttonStyle(UneAct())
    }
}

/// Un lien en gras et sa flèche.
struct UneLink: View {
    let title: String
    var ink = T.cobalt
    var spread = false
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: T.s3) {
                Text(title).font(.body.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if spread { Spacer(minLength: 0) }
                KitIcon(.arrowRight, size: 22)
            }
            .foregroundStyle(ink).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

struct Pointille: View {
    var body: some View {
        Line().stroke(T.cobalt, style: StrokeStyle(lineWidth: 1.3, dash: [6, 5])).frame(height: 1.3).accessibilityHidden(true)
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// « LA SÉLECTION » : une petite ligne en capitales, espacée.
struct Surtitre: View {
    let text: String
    var ink = T.cobalt
    var body: some View { Text(text.poster).font(.footnote.bold()).tracking(1.4).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true).accessibilityLabel(text) }
}

/// Un titre en lignes d'affiche, chacune à sa taille, et le grain à côté.
struct UneTitle<Side: View>: View {
    struct Line { let text: String; var ink = T.cobalt; var cap: CGFloat = 42 }
    let spoken: String
    let lines: [Line]
    var kicker: String?
    var kickerSmall = false
    var tone = Tone.crema
    var underline = false
    var lit = true
    var air: CGFloat = 6
    var step: CGFloat = 9
    @ViewBuilder let side: Side
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .center, spacing: T.s2) {
            VStack(alignment: .leading, spacing: type.isAccessibilitySize ? T.s4 : air) {
                if let kicker {
                    if kickerSmall { Surtitre(text: kicker, ink: tone.ink) } else { Text(kicker).font(.body).foregroundStyle(tone.ink).fixedSize(horizontal: false, vertical: true) }
                }
                VStack(alignment: .leading, spacing: type.isAccessibilitySize ? T.s4 : step) {
                    ForEach(lines.indices, id: \.self) { UnePoster(lines[$0].text, cap: lines[$0].cap, tone: tone, lines: 1...1, ink: lines[$0].ink) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(.isHeader)
                if underline { Scribble(.underline, width: 168, tone: tone, delay: 0.5, when: lit).padding(.top, -2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize { side }
        }
    }
}
