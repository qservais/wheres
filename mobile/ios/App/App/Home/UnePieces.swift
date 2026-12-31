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
    /// La marge perforée d'une planche de timbres, comme sur le site.
    var perforated = false
    @ViewBuilder let picture: Picture
    @Environment(\.dynamicTypeSize) private var type
    var body: some View { picture.padding(border).background(T.paperHi).clipShape(Perfore(pitch: perforated ? border : 0), style: FillStyle(eoFill: true)).rotationEffect(.degrees(type.isAccessibilitySize ? 0 : tilt)) }
}

/// Un papier percé tout autour, un trou par pas, à cheval sur le bord. Sans pas, un papier plein.
struct Perfore: Shape {
    let pitch: CGFloat
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addRect(r)
            guard pitch > 0 else { return }
            let nx = max(1, (r.width / pitch).rounded()), ny = max(1, (r.height / pitch).rounded()), radius = pitch * 0.32
            func hole(_ x: CGFloat, _ y: CGFloat) { p.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }
            for i in 0...Int(nx) { for y in [r.minY, r.maxY] { hole(r.minX + CGFloat(i) * r.width / nx, y) } }
            for i in 1..<max(2, Int(ny)) { for x in [r.minX, r.maxX] { hole(x, r.minY + CGFloat(i) * r.height / ny) } }
        }
    }
}

/// La photo d'un café, dans un cadre qui ne bouge pas : une autre adresse change l'image, pas le papier.
struct UnePhoto: View {
    let cafe: Cafe
    let ratio: CGFloat
    /// Le cadre le plus large qu'elle accepte quand la place manque (UneColumn). nil : elle garde `ratio`.
    var widest: CGFloat?
    var tilt = -1.5
    var width = 1080
    /// La photo de la une : c'est elle que l'intro imprime. Celles d'une sélection ou d'un quartier arrivent après, et ne la remplacent pas.
    var front = false
    @State private var arrived = false
    @State private var turns = 0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if front { print.introSheet(tilt: tilt, border: 6, arrived: arrived, key: cafe.id) } else { print }
    }
    private var print: some View {
        TirageUne(tilt: tilt) {
            PhotoSouple(ratio: ratio, widest: widest ?? ratio) {
                ZStack {
                    PrintedPhoto(cafe.photo, key: cafe.slug, width: width, ratio: nil).withCup().source(of: cafe.route).onPreferenceChange(PhotoArrived.self) { arrived = $0 }
                        .id(cafe.id).transition(still ? .identity : .dechire).zIndex(-Double(turns)) // celle d'avant reste au-dessus
                }
                .clipped().onChange(of: cafe.id) { _ in turns += 1 }
            }
        }
    }
}

/// Toute la largeur, à son format ; proposée moins haute, elle s'élargit jusqu'à `widest`.
private struct PhotoSouple: Layout {
    let ratio: CGFloat, widest: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width, tall = width / ratio
        return CGSize(width: width, height: min(tall, max(width / widest, proposal.height ?? tall)))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for v in subviews { v.place(at: b.origin, proposal: ProposedViewSize(b.size)) } }
}

/// Une image entière qui rapetisse, centrée, quand la place manque : un plan ou un timbre ne se recadre pas.
struct Retrait: Layout {
    var least: CGFloat = 0.68
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width, tall = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        return CGSize(width: width, height: min(tall, max(tall * least, proposal.height ?? tall)))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let v = subviews.first else { return }
        let tall = v.sizeThatFits(ProposedViewSize(width: b.width, height: nil)).height
        v.place(at: CGPoint(x: b.midX, y: b.minY), anchor: .top, proposal: ProposedViewSize(width: tall > 0 ? b.width * min(1, b.height / tall) : b.width, height: nil))
    }
}

/// La une, pièce sous pièce. À l'arrivée, aucune commande n'est à moitié sous la barre : la photo cède d'abord, puis la ligne passe sous l'écran.
struct UneColumn: Layout {
    enum Part { case plain, photo, command, minor }
    struct Key: LayoutValueKey { static let defaultValue = Part.plain }
    /// La hauteur de l'en-tête, au-dessus.
    let from: CGFloat
    /// La même, sans le bandeau « Hors ligne ».
    let calm: CGFloat
    let screen: FirstScreen
    /// Du bas de la une au premier mot du bloc suivant.
    var tail: CGFloat = 0

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(top: CGFloat, height: CGFloat)] {
        let rows = subviews.map { v -> HeroHeight.Row in
            let tall = v.sizeThatFits(ProposedViewSize(width: width, height: nil)).height, part = v[Key.self]
            return .init(height: tall, least: part == .photo ? v.sizeThatFits(ProposedViewSize(width: width, height: 0)).height : nil, command: part == .command || part == .minor, minor: part == .minor)
        }
        return HeroHeight.column(rows, from: from, calm: calm, room: from > 0 ? screen.room : 0, below: screen.below)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width, last = rows(width, subviews).last
        return CGSize(width: width, height: last.map { HeroHeight.foot(end: $0.top + $0.height, from: from, room: from > 0 ? screen.room : 0, below: screen.below, tail: tail) } ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, row) in zip(subviews, rows(b.width, subviews)) { v.place(at: CGPoint(x: b.minX, y: b.minY + row.top), proposal: ProposedViewSize(width: b.width, height: row.height)) }
    }
}
extension View { func part(_ part: UneColumn.Part) -> some View { layoutValue(key: UneColumn.Key.self, value: part) } }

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
    /// Une chose en remplace une autre au même endroit : un seul bord net monte, la nouvelle dessous, l'ancienne dessus. Le même geste à l'aller et au retour.
    static var releve: AnyTransition { .asymmetric(insertion: .unveil(.bottom, bleed: T.s2), removal: .unveil(.top, bleed: T.s2)) } // les accents débordent du cadre
    /// La photo d'avant se déchire vers le haut, par-dessus la neuve, déjà entière dessous : la fibre claire du papier, puis une ombre courte.
    static var dechire: AnyTransition {
        .asymmetric(insertion: .identity, removal: .modifier(active: Dechire(p: 1), identity: Dechire(p: 0)).animation(.timingCurve(0.25, 0.2, 0.5, 1, duration: 0.28)))
    }
}
private struct Dechire: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View {
        content.clipShape(Bord(p: p, fibre: false)).background {
            if p > 0 { ZStack { Bord(p: p, fibre: true).fill(T.espresso.opacity(0.2)).offset(y: 4); Bord(p: p, fibre: true).fill(T.paperHi) } }
        }
    }

    private struct Bord: Shape {
        let p: Double, fibre: Bool
        func path(in r: CGRect) -> Path {
            guard p > 0 else { return Path(r) }
            let edge = IntroScore.torn(-8, r.width + 8, seed: 57, teeth: 3.4, fibre: 6, down: true), y = r.minY + r.height * (1.02 - 1.1 * p)
            return Path { q in
                q.addLines((fibre ? edge.fibre : edge.ink).map { CGPoint(x: r.minX + $0.x, y: y + $0.y) })
                q.addLine(to: CGPoint(x: r.maxX + 20, y: r.minY - 40)); q.addLine(to: CGPoint(x: r.minX - 20, y: r.minY - 40)); q.closeSubpath()
            }
        }
    }
}

/// Le grain de la une, découpé dans son papier. L'introduction vient de faire ce geste-là : il ne le refait pas dessous.
struct UneGrain: View {
    let move: GrainMove
    let side: CGFloat
    @State private var plays = false
    init(_ move: GrainMove, side: CGFloat) { self.move = move; self.side = side }
    var body: some View {
        GrainPlayer(move, playing: plays, paper: true).frame(width: side, height: side).introGrain(move)
            .task {
                guard !LaunchIntro.shared.isUp else { return }
                try? await Task.sleep(nanoseconds: 300_000_000) // les mots d'abord
                if !Task.isCancelled { plays = true }
            }
    }
}

/// Le petit saut du grain quand l'idée change : trois poses en un quart de seconde, puis il est posé.
struct Saut: ViewModifier {
    @State private var share: Double
    init(on: Bool) { _share = State(initialValue: on ? 0 : 1) }
    func body(content: Content) -> some View { content.modifier(Pose(share: share)).onAppear { if share < 1 { withAnimation(.linear(duration: 0.25)) { share = 1 } } } }

    private struct Pose: ViewModifier, Animatable {
        var share: Double
        var animatableData: Double { get { share } set { share = newValue } }
        func body(content: Content) -> some View { let n = Int(share * 3); return content.rotationEffect(.degrees(n == 1 ? -4 : n == 2 ? 3 : 0)).offset(y: n == 1 ? -7 : n == 2 ? -3 : 0) }
    }
}

/// L'ancien aplat s'enlève vers le haut, le nouveau est déjà dessous. Les commandes gardent leur identité : VoiceOver ne perd pas sa place.
/// `wait` : le temps que le bord de la page arrive jusqu'ici, pour n'en voir qu'un.
struct Rideau<C: View>: View {
    let tone: Tone
    let wait: Double
    /// Le bord part : ce qui se lit dessus change de couleur. iOS met une image ou deux à repeindre l'heure.
    var leaving: () -> Void = {}
    @ViewBuilder let content: (Tone) -> C
    @State private var old: Tone?
    @State private var p = 1.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        content(tone)
            .overlay { if let old { content(old).modifier(Unveil(p: p, from: .top)).modifier(Depart(p: p, act: leaving)).allowsHitTesting(false).accessibilityHidden(true).transition(.identity) } }
            .onChange(of: tone) { [tone] _ in
                guard !still else { return }
                old = tone; p = 1
                withAnimation(.linear(duration: 0.08).delay(wait)) { p = 0 }
            }
            .task(id: tone) { // une fois parti, il ne reste pas dans la page
                do { try await Task.sleep(nanoseconds: 400_000_000) } catch { return }
                old = nil
            }
    }
}

/// Lu dans le mouvement lui-même : un minuteur à côté ne tombe jamais sur la bonne image.
private struct Depart: ViewModifier, Animatable {
    var p: Double
    let act: () -> Void
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View { content.onChange(of: p < 0.95) { if $0 { act() } } }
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

/// La pilule de l'Accueil : Miel à plat, ou un simple trait. `quiet` : un choix à côté de l'action, plus léger, la même cible.
struct UneAct: ButtonStyle {
    var main = true
    var quiet = false
    var fill = T.miel, ink = T.cobalt
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(quiet ? .subheadline.weight(.bold) : .body.weight(.bold)).foregroundStyle(ink).multilineTextAlignment(.center)
            .padding(.horizontal, quiet ? T.s2 : T.s4).padding(.vertical, T.s2).frame(maxWidth: .infinity, minHeight: quiet ? T.tap : 50)
            .background { if main { Self.shape.fill(fill) } else { Self.shape.strokeBorder(T.cobalt, lineWidth: quiet ? 1.5 : 2) } }
            .contentShape(Self.shape).grainAside()
            .opacity(configuration.isPressed && still ? 0.8 : 1).scaleEffect(configuration.isPressed && !still ? 0.97 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
    private static let shape = RoundedRectangle(cornerRadius: 25, style: .circular)
}

/// « Voir le café », à droite du nom : un dessin, pas un bouton. Toute la pièce qui le porte ouvre déjà la fiche.
struct UnePill: View {
    let title: String
    var wide = false
    var body: some View {
        Text(title).font(.subheadline.weight(.bold)).foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(maxWidth: wide ? .infinity : nil, minHeight: T.tap)
            .background(T.miel, in: RoundedRectangle(cornerRadius: T.tap / 2, style: .circular)).fixedSize(horizontal: !wide, vertical: true).grainAside()
    }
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
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Button(action: act) {
            HStack(spacing: T.s3) {
                Text(title).font(.body.weight(.bold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if spread { Spacer(minLength: 0) }
                if !(spread && type.isAccessibilitySize) { KitIcon(.arrowRight, size: 22) } // toute la largeur aux mots : « établisse-ment » se coupait
            }
            .foregroundStyle(ink).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).grainAside()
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
    var body: some View { Text(text.poster).font(.footnote.weight(.heavy)).tracking(1.4).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel(text) } // jamais plus lourde que son titre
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
    var mark: CGFloat = 168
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
                if underline { Scribble(.underline, width: mark, tone: tone, delay: 0.5, when: lit).padding(.top, 3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize { side }
        }
    }
}

/// Le cachet du comptoir, tel que le grand tampon l'a laissé : un cadre double, un peu de travers, l'encre qui a manqué par endroits. Le petit texte se lit.
struct CachetComptoir<C: View>: View {
    var air: CGFloat = T.s4
    @ViewBuilder let content: C
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        content.padding(air).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(T.cobalt, lineWidth: 4)
                    RoundedRectangle(cornerRadius: 9).strokeBorder(T.cobalt, lineWidth: 1.3).padding(7)
                }
                .modifier(EncreUsee()).accessibilityHidden(true)
            }
            .rotationEffect(.degrees(type.isAccessibilitySize ? 0 : -1.6))
    }
}
/// L'encre manque où le papier ne l'a pas prise, toujours aux mêmes endroits.
struct EncreUsee: ViewModifier {
    func body(content: Content) -> some View { content.overlay { Image(decorative: "Usure-roundrect").renderingMode(.template).resizable().blendMode(.destinationOut) }.compositingGroup() }
}
