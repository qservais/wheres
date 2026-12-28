import SwiftUI

// Les pictos de la maison. `NavPicto` redonne ceux de la barre, trait pour trait, en morceaux séparés pour que chacun ait son geste (M6).
// `KitIcon` pose les autres, tels quels, depuis public/brand/icons. Les deux prennent la couleur du texte et se taisent pour VoiceOver :
// le nom va sur le bouton. Aucune couleur, aucun fond, aucun dessin nouveau ici.

/// Un picto de la barre. `playing` qui passe à vrai joue le geste une fois ; déjà vrai à l'arrivée, il ne joue rien. `count` le rejoue à chaque
/// changement : le tampon, qui n'a pas d'état ouvert. Le repli en grain et le retour d'un écran ne touchent ni l'un ni l'autre : rien ne joue.
struct NavPicto: View {
    /// Les quatre onglets, dans l'ordre et sous les noms d'`AppTab`, puis l'action du milieu.
    enum Kind: CaseIterable { case home, map, passport, shop, stamp }
    let kind: Kind
    let playing: Bool
    let count: Int
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    /// Un tour entier par geste : à tout nombre rond, c'est le dessin d'origine.
    @State private var turn = 0.0
    @State private var over = Date.distantPast
    private static let beat = 0.38

    init(_ kind: Kind, playing: Bool = false, count: Int = 0, size: CGFloat = 24) { self.kind = kind; self.playing = playing; self.count = count; self.size = size }

    var body: some View {
        NavDrawing(kind: kind, turn: turn).frame(width: size, height: size).accessibilityHidden(true)
            .onChange(of: playing) { if $0 { play() } }
            .onChange(of: count) { _ in play() }
    }
    /// Le temps file droit, chaque étape a sa propre courbe. Un second toucher pendant le geste le laisse finir.
    private func play() {
        let now = Date()
        guard !still, now >= over else { return }
        over = now.addingTimeInterval(Self.beat)
        withAnimation(.linear(duration: Self.beat)) { turn += 1 }
    }
}

/// Le dessin à un moment du geste, recalculé à chaque image. Rien ne coupe ce qui dépasse : l'épingle sort du cadre par le haut.
private struct NavDrawing: View, Animatable {
    let kind: NavPicto.Kind
    var turn: Double
    var animatableData: Double { get { turn } set { turn = newValue } }
    var body: some View {
        let parts = NavInk.parts(kind, at: turn - turn.rounded(.down))
        ZStack { ForEach(parts.indices, id: \.self) { parts[$0].fill(style: FillStyle(eoFill: parts[$0].hollow)) } }
            .compositingGroup() // d'un seul tenant : dans un fondu, les traits qui se croisent ne se voient pas deux fois
    }
}

// MARK: Les tracés

/// Un morceau de picto, sur la grille de 24 du kit : un trait rond de 2,25, ou un aplat (`weight` à zéro). Le geste déplace le morceau, jamais ses points.
private struct NavTrace: Shape {
    let line: Path
    var weight: CGFloat = 2.25
    /// La fente de l'aiguille : dedans, le papier.
    var hollow = false
    var move = CGAffineTransform.identity
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let drawn = line.applying(move.concatenating(CGAffineTransform(scaleX: k, y: k)).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
        guard weight > 0 else { return drawn }
        let grown = abs(move.a * move.d - move.b * move.c).squareRoot() // un morceau qui grandit prend son trait avec lui, comme dans le SVG
        return drawn.strokedPath(StrokeStyle(lineWidth: weight * k * grown, lineCap: .round, lineJoin: .round))
    }
}

/// Les tracés de `wc-nav-explore`, `-map`, `-passport`, `-checkin` (sprite.svg) et de `shopping-bag.svg` au trait de la barre, découpés par morceaux.
private enum NavInk {
    /// Ce qu'on voit à `p`, de 0 à 1. Les deux bouts sont le dessin d'origine.
    static func parts(_ kind: NavPicto.Kind, at p: Double) -> [NavTrace] {
        switch kind {
        case .home: // une boussole qui se cale
            return [NavTrace(line: dial), NavTrace(line: needle, weight: 0, hollow: true, move: about(12, 12, degrees: ease(p, [(0, 40), (0.35, 75), (0.7, 28), (1, 40)])))]
        case .map: // l'épingle saute, retombe et s'enfonce ; la carte ne bouge pas
            let hop = CGAffineTransform(translationX: 0, y: ease(p, [(0, 0), (0.28, -2.5), (0.6, 0.5), (1, 0)]))
            return [NavTrace(line: sheet), NavTrace(line: stem, move: hop), NavTrace(line: head, weight: 0, move: hop)]
        case .passport: // le cachet tamponne le carnet
            let seal = about(17.2, 16.6, scale: ease(p, [(0, 1), (0.25, 1.35), (0.6, 0.92), (1, 1)]))
            return [NavTrace(line: book), NavTrace(line: rim, move: seal), NavTrace(line: core, weight: 0, move: seal)]
        case .shop: // on prend le sac par l'anse, il se balance dessous
            return [NavTrace(line: bag, move: about(12, 7, degrees: ease(p, [(0, 0), (0.2, 0), (0.5, -4), (0.78, 2), (1, 0)]))),
                    NavTrace(line: handle, move: CGAffineTransform(translationX: 0, y: ease(p, [(0, 0), (0.3, -1.2), (0.6, -1.2), (1, 0)])))]
        case .stamp: // l'outil efface en descendant, encre au contact, remonte
            let ink = p < 0.4 ? dashes(from: ease(p, [(0, 0), (0.3, 1)]), to: 1) : dashes(from: 0, to: ease(p, [(0, 0), (0.4, 0), (0.85, 1)]))
            return [NavTrace(line: tool, move: CGAffineTransform(translationX: 0, y: ease(p, [(0, 0), (0.4, 1.6), (0.52, 1.6), (1, 0)]))), NavTrace(line: ink)]
        }
    }

    /// D'une étape à la suivante, départ et arrivée adoucis. La première est à zéro.
    private static func ease(_ p: Double, _ steps: [(at: Double, to: Double)]) -> Double {
        guard let i = steps.lastIndex(where: { $0.at <= p }), i + 1 < steps.count else { return steps[steps.count - 1].to }
        let t = span(p, steps[i].at, steps[i + 1].at)
        return steps[i].to + (steps[i + 1].to - steps[i].to) * t * t * (3 - 2 * t)
    }
    private static func about(_ x: CGFloat, _ y: CGFloat, degrees: Double = 0, scale: Double = 1) -> CGAffineTransform {
        CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180).scaledBy(x: scale, y: scale).translatedBy(x: -x, y: -y)
    }
    private static func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private static func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }

    // Accueil : le cadran et ses quatre repères, puis le grain fendu qui sert d'aiguille, debout ; il repose à 40°.
    private static let dial = Path { p in
        p.addPath(disc(12, 12, 9.4))
        for (a, b) in [(at(12, 5.2), at(12, 6.6)), (at(12, 17.4), at(12, 18.8)), (at(5.2, 12), at(6.6, 12)), (at(17.4, 12), at(18.8, 12))] { p.move(to: a); p.addLine(to: b) }
    }
    private static let needle = Path { p in
        p.addEllipse(in: CGRect(x: 9.4, y: 7.6, width: 5.2, height: 8.8))
        p.move(to: at(12.7, 8.6))
        p.addCurve(to: at(11.3, 15.4), control1: at(10.6, 10.6), control2: at(13.6, 13.4))
        p.addCurve(to: at(12.7, 8.6), control1: at(12.6, 13.2), control2: at(9.9, 10.8))
        p.closeSubpath()
    }

    // Carte : la feuille et ses deux plis, puis l'épingle. Sa tête est pleine et cernée : un seul disque, cerne compris (2,4 + 1,125).
    private static let sheet = Path { p in
        p.addLines([at(2.8, 9.6), at(8.6, 7.8), at(15.4, 9.6), at(21.2, 7.8), at(21.2, 18.8), at(15.4, 20.6), at(8.6, 18.8), at(2.8, 20.6)]); p.closeSubpath()
        p.move(to: at(8.6, 7.8)); p.addLine(to: at(8.6, 18.8))
        p.move(to: at(15.4, 9.6)); p.addLine(to: at(15.4, 20.6))
    }
    private static let stem = Path { p in p.move(to: at(12, 6.6)); p.addLine(to: at(12, 12.8)) }
    private static let head = disc(12, 4.4, 3.525)

    // Passeport : le carnet, ouvert là où se pose le cachet, puis le cachet et son point.
    private static let book = Path { p in
        p.move(to: at(14.8, 21.2))
        p.addArc(tangent1End: at(4.8, 21.2), tangent2End: at(4.8, 19.8), radius: 1.4)
        p.addArc(tangent1End: at(4.8, 2.8), tangent2End: at(6.2, 2.8), radius: 1.4)
        p.addArc(tangent1End: at(18.2, 2.8), tangent2End: at(18.2, 4.2), radius: 1.4)
        p.addLine(to: at(18.2, 10.4))
        p.move(to: at(8.4, 3)); p.addLine(to: at(8.4, 21))
    }
    private static let rim = disc(17.2, 16.6, 4.4), core = disc(17.2, 16.6, 1.1)

    // Boutique : le sac, puis son anse.
    private static let bag = Path { p in p.addLines([at(5, 7), at(19, 7), at(21, 21), at(3, 21)]); p.closeSubpath() }
    private static let handle = Path { p in
        p.move(to: at(8, 7)); p.addLine(to: at(8, 5))
        p.addArc(center: at(12, 5), radius: 4, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: at(16, 7))
    }

    // Tampon : la boule, le manche et la semelle d'une pièce, puis les trois tirets d'encre.
    private static let tool = Path { p in
        p.addPath(disc(12, 5.2, 2.6))
        p.addLines([at(10.6, 7.6), at(10, 11.6), at(14, 11.6), at(13.4, 7.6)])
        p.move(to: at(4.6, 13.4))
        p.addArc(tangent1End: at(4.6, 11.6), tangent2End: at(6.4, 11.6), radius: 1.8)
        p.addArc(tangent1End: at(19.4, 11.6), tangent2End: at(19.4, 13.4), radius: 1.8)
        p.addLine(to: at(19.4, 15.8)); p.addLine(to: at(4.6, 15.8)); p.closeSubpath()
    }
    /// Les tirets font 3,2 chacun : la part de `from` à `to` se compte sur les trois mis bout à bout, l'espace entre eux ne prend pas de temps.
    private static func dashes(from: Double, to: Double) -> Path {
        Path { p in
            for (i, x) in [5, 10.4, 15.8].enumerated() {
                let a = min(1, max(0, from * 3 - Double(i))), b = min(1, max(0, to * 3 - Double(i)))
                if b > a { p.move(to: at(x + 3.2 * a, 20.4)); p.addLine(to: at(x + 3.2 * b, 20.4)) }
            }
        }
    }
}

// MARK: Les icônes du kit

/// Une icône du kit, telle que dessinée (grille de 24, trait de 1,8), à la couleur du texte. Comme sur le site : 16 pour une précision, 20 pour une
/// action, 24 seule dans un bouton. Elle grandit avec le texte ; un `dynamicTypeSize(...)` posé dessus la borne comme lui.
struct KitIcon: View {
    let name: Name
    @ScaledMetric private var side: CGFloat
    init(_ name: Name, size: CGFloat = 20, relativeTo style: Font.TextStyle = .body) { self.name = name; _side = ScaledMetric(wrappedValue: size, relativeTo: style) }

    var body: some View {
        Image(decorative: name.rawValue).renderingMode(.template).resizable().frame(width: side, height: side).onCapitals()
    }

    /// Le nom du fichier dans public/brand/icons ; la valeur est celui du catalogue d'images (Ame/Pictos, ou l'icône déjà là).
    enum Name: String, CaseIterable {
        // Aller, ouvrir, fermer.
        case chevronRight = "KitChevronRight", chevronLeft = "KitChevronLeft", chevronDown = "KitChevronDown"
        case arrowRight = "KitArrowRight", arrowLeft = "KitArrowLeft", arrowUpRight = "KitArrowUpRight", externalLink = "KitExternalLink", close = "KitClose"
        // Dire un état.
        case check = "KitCheck", checkCircle = "KitCheckCircle", error = "KitError", alert = "KitAlert", info = "KitInfo", lock = "KitLock", eye = "KitEye", verified = "KitVerified"
        // Agir.
        case search = "IconSearch", sliders = "IconSliders", heart = "IconHeart", heartFilled = "IconHeartFilled", bookmark = "IconBookmark", bookmarkFilled = "IconBookmarkFilled"
        case share = "KitShare", edit = "KitEdit", trash = "KitTrash", plus = "KitPlus", minus = "KitMinus", refresh = "KitRefresh", sort = "KitSort", list = "KitList", grid = "KitGrid"
        case camera = "KitCamera", photo = "KitPhoto", noPhoto = "KitNoPhoto", qr = "KitQr", bell = "KitBell", settings = "KitSettings", logout = "KitLogout"
        // Le lieu et le temps.
        case map = "KitMap", pin = "KitPin", locate = "KitLocate", route = "KitRoute", explore = "KitExplore", clock = "KitClock", calendar = "KitCalendar", history = "KitHistory", door = "KitDoor"
        // Joindre un café, le tenir.
        case phone = "KitPhone", email = "KitEmail", website = "KitWebsite", instagram = "KitInstagram", facebook = "KitFacebook", store = "KitStore", claim = "KitClaim", review = "KitReview", star = "KitStar"
        // Le passeport et ses gains.
        case passport = "KitPassport", stamp = "KitStamp", profile = "KitProfile", flag = "KitFlag", trophy = "KitTrophy", crown = "KitCrown", medal = "KitMedal", package = "KitPackage", shoppingBag = "KitShoppingBag"
        case visitOnsite = "KitVisitOnsite", visitDeclared = "KitVisitDeclared", visitMemory = "KitVisitMemory", visibilityRanking = "KitVisibilityRanking"
        // Ce qu'on trouve au café.
        case bean = "NavBean", coffee = "KitCoffee", filterCoffee = "KitFilterCoffee", matcha = "KitMatcha", mug = "KitMug", brunch = "KitBrunch", pastry = "KitPastry", roaster = "KitRoaster", takeaway = "KitTakeaway"
        case terrace = "KitTerrace", sun = "KitSun", laptop = "KitLaptop", wifi = "KitWifi", bike = "KitBike", dog = "KitDog", plant = "KitPlant", accessibility = "KitAccessibility"
    }
}

private extension View {
    /// Le milieu de l'icône au milieu des capitales, dans un Label comme dans une ligne alignée sur le texte.
    func onCapitals() -> some View { alignmentGuide(.firstTextBaseline) { $0.height * 0.79 }.alignmentGuide(.lastTextBaseline) { $0.height * 0.79 } }
}

extension Label where Title == Text, Icon == KitIcon {
    /// `Label("Partager", kit: .share)`, à la place de `systemImage:`.
    init(_ title: String, kit: KitIcon.Name, size: CGFloat = 20) { self.init { Text(title) } icon: { KitIcon(kit, size: size) } }
}

/// Coché ou non, dans une liste de choix : `check-circle` du kit, et son seul cercle quand rien n'est choisi. L'état se dit sur la ligne (`.isSelected`).
struct KitTick: View {
    let on: Bool
    @ScaledMetric private var side: CGFloat
    init(on: Bool, size: CGFloat = 24, relativeTo style: Font.TextStyle = .body) { self.on = on; _side = ScaledMetric(wrappedValue: size, relativeTo: style) }
    var body: some View {
        ZStack {
            if on { Image(decorative: KitIcon.Name.checkCircle.rawValue).renderingMode(.template).resizable() }
            else { Circle().inset(by: side * 2.1 / 24).strokeBorder(lineWidth: side * 1.8 / 24) } // rayon 9, trait de 1,8
        }
        .frame(width: side, height: side).onCapitals().accessibilityHidden(true)
    }
}

#if DEBUG
/// Les gestes au doigt, puis image par image, et tout le kit avec ses noms.
struct AmePictosDemo: View {
    @State private var on = NavPicto.Kind.home
    @State private var taps = 0
    @State private var p = 0.0
    private let names: [(kind: NavPicto.Kind, label: String)] = [(.home, "Accueil"), (.map, "Carte"), (.stamp, "Tamponner"), (.passport, "Passeport"), (.shop, "Boutique")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                SectionTitle(text: "Pictos de la barre")
                HStack(spacing: 0) {
                    ForEach(names, id: \.kind) { item in
                        Button { touch(item.kind) } label: { NavPicto(item.kind, playing: on == item.kind, count: item.kind == .stamp ? taps : 0, size: 32).frame(maxWidth: .infinity, minHeight: 64).contentShape(Rectangle()) }
                            .buttonStyle(.plain).foregroundStyle(on == item.kind ? T.crema : T.cobalt)
                            .background(Capsule().fill(item.kind == .stamp ? T.miel : on == item.kind ? T.cobalt : .clear))
                            .accessibilityLabel(item.label).accessibilityAddTraits(on == item.kind ? .isSelected : [])
                    }
                }
                Flow(spacing: T.s4) { ForEach(names, id: \.kind) { NavDrawing(kind: $0.kind, turn: min(p, 0.999)).frame(width: 96, height: 96) } }
                Slider(value: $p) { Text("Moment du geste") }.tint(T.cobalt)
                HStack(spacing: T.s4) { Label("Partager", kit: .share).font(.body.bold()); KitTick(on: true); KitTick(on: false) }
                SectionTitle(text: "Icônes du kit")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: T.s2)], spacing: T.s4) {
                    ForEach(KitIcon.Name.allCases, id: \.self) { name in VStack(spacing: T.s1) { KitIcon(name, size: 28); Text(verbatim: "\(name)").font(.footnote).lineLimit(1).minimumScaleFactor(0.6) } }
                }
            }
            .padding(T.s4)
        }
        .foregroundStyle(T.cobalt).background(T.crema.ignoresSafeArea())
    }
    /// Le tampon joue sans prendre la place de l'onglet ouvert.
    private func touch(_ kind: NavPicto.Kind) { if kind == .stamp { Haptic.action(); taps += 1 } else { Haptic.choice(); on = kind } }
}

#Preview { AmePictosDemo() }
#endif
