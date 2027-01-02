import SwiftUI

// Les pictos de la maison, pris au kit wheres-coffee-icons (grille de 24, trait de 1,65). `NavPicto` redonne ceux de la barre, trait pour trait,
// en morceaux séparés pour que chacun ait son geste (M6). `KitIcon` pose les autres, tels quels, depuis le catalogue.
// Les deux prennent la couleur du texte et se taisent pour VoiceOver : le nom va sur le bouton. Aucune couleur, aucun fond, aucun dessin nouveau ici.

/// Un picto de la barre. `playing` qui passe à vrai joue le geste une fois ; déjà vrai à l'arrivée, il ne joue rien. `count` le rejoue à chaque
/// changement : le tampon, qui n'a pas d'état ouvert. Le repli en grain et le retour d'un écran ne touchent ni l'un ni l'autre : rien ne joue.
struct NavPicto: View {
    /// Les quatre onglets, dans l'ordre et sous les noms d'`AppTab`, puis l'action du milieu.
    enum Kind: CaseIterable { case home, map, passport, shop, stamp }
    let kind: Kind
    let playing: Bool
    let count: Int
    let size: CGFloat
    /// Encre claire sur fond sombre (le picto de l'onglet ouvert, Crema dans sa pastille Cobalt) : un trait clair paraît plus gras que le même en
    /// sombre. Il s'affine de 7 %, sur le même tracé, pour se lire de la graisse de ses trois voisins.
    let reversed: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    /// Un tour entier par geste : à tout nombre rond, c'est le dessin d'origine.
    @State private var turn = 0.0
    @State private var over = Date.distantPast
    private static let beat = 0.38

    init(_ kind: Kind, playing: Bool = false, count: Int = 0, size: CGFloat = 24, reversed: Bool = false) { self.kind = kind; self.playing = playing; self.count = count; self.size = size; self.reversed = reversed }

    var body: some View {
        NavDrawing(kind: kind, turn: turn, fine: reversed ? 0.93 : 1).frame(width: size, height: size).accessibilityHidden(true)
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
    /// Ce qu'il reste de la graisse du kit (`NavPicto.reversed`).
    var fine: CGFloat = 1
    var animatableData: Double { get { turn } set { turn = newValue } }
    var body: some View {
        let parts = NavInk.parts(kind, at: turn - turn.rounded(.down)).map { $0.thinned(fine) }
        ZStack { ForEach(parts.indices, id: \.self) { parts[$0] } }
            .compositingGroup() // d'un seul tenant : dans un fondu, les traits qui se croisent ne se voient pas deux fois
    }
}

// MARK: Les tracés

/// Un morceau de picto, sur la grille de 24 du kit : un trait rond de 1,65, plus fin pour un détail, ou un aplat (`weight` à zéro). Le geste déplace le morceau, jamais ses points.
private struct NavTrace: Shape {
    let line: Path
    var weight: CGFloat = 1.65
    var move = CGAffineTransform.identity
    func thinned(_ k: CGFloat) -> NavTrace { NavTrace(line: line, weight: weight * k, move: move) }
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let drawn = line.applying(move.concatenating(CGAffineTransform(scaleX: k, y: k)).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
        guard weight > 0 else { return drawn }
        let grown = abs(move.a * move.d - move.b * move.c).squareRoot() // un morceau qui grandit prend son trait avec lui, comme dans le SVG
        return drawn.strokedPath(StrokeStyle(lineWidth: weight * k * grown, lineCap: .round, lineJoin: .round))
    }
}

/// Les tracés de nav-explore, nav-map, nav-checkin, nav-passport et nav-shop : le `d` de chaque SVG recopié tel quel, découpé par morceaux, lu une fois.
private enum NavInk {
    /// Ce qu'on voit à `p`, de 0 à 1. Les deux bouts sont le dessin d'origine.
    static func parts(_ kind: NavPicto.Kind, at p: Double) -> [NavTrace] {
        switch kind {
        case .home: // la boussole : le grain sert d'aiguille, il dévie, revient trop loin et se cale
            let swing = about(12, 12, degrees: ease(p, [(0, 0), (0.3, 20), (0.62, -14), (0.84, 5), (1, 0)]))
            return [NavTrace(line: dial), NavTrace(line: ticks, weight: 1.35), NavTrace(line: bean, move: swing), NavTrace(line: crease, weight: 1.25, move: swing)]
        case .map: // l'épingle saute et se plante dans le pli, un peu tassée sur sa pointe ; la carte ne bouge pas
            let squash = ease(p, [(0, 1), (0.3, 1.06), (0.52, 1), (0.64, 0.92), (1, 1)])
            let hop = about(15.3, 7, x: 1 / squash, y: squash).concatenating(CGAffineTransform(translationX: 0, y: ease(p, [(0, 0), (0.3, -2.6), (0.6, 0.9), (1, 0)])))
            return [NavTrace(line: sheet), NavTrace(line: marks, weight: 1.1), NavTrace(line: pin, weight: 1.45, move: hop)]
        case .passport: // le sceau se lève, un peu de biais, et s'imprime dans le livret
            let lift = ease(p, [(0, 1), (0.3, 1.14), (0.6, 0.86), (1, 1)])
            let seal = about(13.3, 10.1, degrees: ease(p, [(0, 0), (0.3, -12), (0.6, 0)]), x: lift, y: lift)
            return [NavTrace(line: book), NavTrace(line: seed, move: seal), NavTrace(line: slit, weight: 1.1, move: seal)]
        case .shop: // on tient l'anse par le haut ; le sac pend dessous et suit avec un temps de retard
            let held = about(12, 2.5, degrees: ease(p, [(0, 0), (0.25, 3), (0.58, -2.5), (0.84, 1), (1, 0)]))
            let hung = about(12, 7.6, degrees: ease(p, [(0, 0), (0.36, 4), (0.68, -3), (1, 0)])).concatenating(held)
            return [NavTrace(line: handle, move: held), NavTrace(line: bag, move: hung), NavTrace(line: fold, weight: 1.15, move: hung), NavTrace(line: eyelets, weight: 0, move: hung)]
        case .stamp: // la ligne s'efface, le tampon descend jusqu'à elle et la laisse entière en remontant
            let press = CGAffineTransform(translationX: 0, y: ease(p, [(0, 0), (0.36, 3.7), (0.48, 3.7), (0.82, -0.5), (1, 0)]))
            return [NavTrace(line: tool, move: press), NavTrace(line: band, weight: 1.05, move: press), NavTrace(line: ink(p < 0.36 ? ease(p, [(0, 1), (0.24, 0)]) : 1))]
        }
    }

    /// D'une étape à la suivante, départ et arrivée adoucis. La première est à zéro.
    private static func ease(_ p: Double, _ steps: [(at: Double, to: Double)]) -> Double {
        guard let i = steps.lastIndex(where: { $0.at <= p }), i + 1 < steps.count else { return steps[steps.count - 1].to }
        let t = span(p, steps[i].at, steps[i + 1].at)
        return steps[i].to + (steps[i + 1].to - steps[i].to) * t * t * (3 - 2 * t)
    }
    /// Tourner ou étirer autour d'un point.
    private static func about(_ cx: CGFloat, _ cy: CGFloat, degrees: Double = 0, x: Double = 1, y: Double = 1) -> CGAffineTransform {
        CGAffineTransform(translationX: cx, y: cy).rotated(by: degrees * .pi / 180).scaledBy(x: x, y: y).translatedBy(x: -cx, y: -cy)
    }
    private static func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect { CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2) }

    // Accueil : le cadran, ses quatre repères, le grain et sa fente.
    private static let dial = Path(ellipseIn: disc(12, 12, 9.1))
    private static let ticks = svg("M12 4.8v.8M12 18.4v.8M4.8 12h.8M18.4 12h.8")
    private static let bean = svg("M15.1 8.1c1.7 1.2 1.3 3.7-.5 5.9-1.9 2.4-4.2 3.3-5.8 2.0-1.7-1.3-1.3-3.7.5-6 1.9-2.4 4.2-3.2 5.8-1.9Z")
    private static let crease = svg("M14.7 8.3c-2.9 2-1.8 4.3-5.4 7.4")

    // Carte : la feuille et ses plis, les chemins, l'épingle.
    private static let sheet = svg("M3.3 8.8 8.7 7l6.6 1.8 5.4-1.8v12.6l-5.4 1.8-6.6-1.8-5.4 1.8zM8.7 7v12.6M15.3 8.8v12.6")
    private static let marks = svg("M4.9 15.5 6.8 14M10.7 14.3l2.5 1.1M17 15l1.8-1.8")
    private static let pin = svg("M15.3 7c-1.6-1.4-2.5-2.6-2.5-3.8a2.5 2.5 0 0 1 5 0c0 1.2-.9 2.4-2.5 3.8Z")

    // Passeport : le livret et son dos, le sceau et sa fente.
    private static let book = svg("M18.5 20.9H6.5a2 2 0 0 1-2-2v-14a2 2 0 0 1 2-2h12a1 1 0 0 1 1 1v13.6H6.5a1.7 1.7 0 0 0 0 3.4h12zM7.7 3v14.5")
    private static let seed = svg("M15.7 7.1c1.4 1 .8 3.1-.5 4.7-1.4 1.7-3.3 2.2-4.5 1.2-1.3-1-.8-3.1.6-4.7 1.4-1.7 3.2-2.2 4.4-1.2Z")
    private static let slit = svg("M15.3 7.2c-2.5 1.7-1.3 3.8-4 5.6")

    // Boutique : l'anse, le sac, son pli et ses deux œillets.
    private static let handle = svg("M8.7 8V5.8a3.3 3.3 0 1 1 6.6 0V8")
    private static let bag = svg("M5.2 7.6h13.6l1.5 13.2H3.7L5.2 7.6Z")
    private static let fold = svg("M7.5 18.1h9")
    private static let eyelets = Path { p in p.addEllipse(in: disc(8.7, 9.6, 0.65)); p.addEllipse(in: disc(15.3, 9.6, 0.65)) }

    // Tampon : le manche et la semelle, le filet de la semelle, puis la ligne d'encre (M5.8 20.3h12.4), qui se retire vers son milieu.
    // Au contact, le bas de la semelle la recouvre exactement : elle revient sans qu'on la voie apparaître.
    private static let tool = svg("M9.8 11.6 10.1 8.3C8.7 7.6 8 6.6 8 5a4 4 0 0 1 8 0c0 1.6-.7 2.6-2.1 3.3l.3 3.3M4.2 14a2.4 2.4 0 0 1 2.4-2.4h10.8a2.4 2.4 0 0 1 2.4 2.4v2.6H4.2z")
    private static let band = svg("M7.8 14.1h8.4")
    private static func ink(_ part: Double) -> Path {
        Path { p in if part > 0 { p.move(to: CGPoint(x: 12 - 6.2 * part, y: 20.3)); p.addLine(to: CGPoint(x: 12 + 6.2 * part, y: 20.3)) } }
    }

    /// Lit un `d` de SVG : M, L, H, V, C, A (cercle seulement) et Z, absolus ou relatifs. Ni S, ni Q, ni T : le kit de la barre n'en a pas.
    private static func svg(_ d: String) -> Path {
        let s = Array(d)
        var i = 0
        func skip() { while i < s.count, s[i] == " " || s[i] == "," { i += 1 } }
        func number() -> CGFloat {
            skip()
            let from = i
            var dot = false
            if i < s.count, s[i] == "-" { i += 1 }
            while i < s.count, s[i].isNumber || (s[i] == "." && !dot) { if s[i] == "." { dot = true }; i += 1 }
            return CGFloat(Double(String(s[from..<i])) ?? 0)
        }
        return Path { p in
            var command: Character = "M", now = CGPoint.zero, start = CGPoint.zero
            while true {
                skip()
                guard i < s.count else { return }
                if s[i].isLetter { command = s[i]; i += 1 } else if command == "M" { command = "L" } else if command == "m" { command = "l" }
                let from = command.isLowercase ? now : .zero
                func point() -> CGPoint { let x = number(), y = number(); return CGPoint(x: from.x + x, y: from.y + y) }
                switch command {
                case "M", "m": now = point(); start = now; p.move(to: now)
                case "L", "l": now = point(); p.addLine(to: now)
                case "H", "h": now.x = from.x + number(); p.addLine(to: now)
                case "V", "v": now.y = from.y + number(); p.addLine(to: now)
                case "C", "c": let a = point(), b = point(); now = point(); p.addCurve(to: now, control1: a, control2: b)
                case "A", "a":
                    let r = number(); _ = number(); _ = number()
                    let large = number() == 1, sweep = number() == 1, end = point()
                    arc(&p, from: now, to: end, radius: r, large: large, sweep: sweep)
                    now = end
                case "Z", "z": p.closeSubpath(); now = start
                default: return assertionFailure("Commande SVG inconnue : \(command)")
                }
            }
        }
    }
    /// Un arc de cercle, en courbes d'un quart de tour au plus.
    private static func arc(_ p: inout Path, from a: CGPoint, to b: CGPoint, radius: CGFloat, large: Bool, sweep: Bool) {
        let hx = (a.x - b.x) / 2, hy = (a.y - b.y) / 2, half = hx * hx + hy * hy
        guard half > 0 else { return }
        let r = max(radius, half.squareRoot()), k = (large == sweep ? -1 : 1) * (max(0, r * r - half) / half).squareRoot()
        let cx = (a.x + b.x) / 2 + k * hy, cy = (a.y + b.y) / 2 - k * hx
        var angle = atan2(a.y - cy, a.x - cx), turn = atan2(b.y - cy, b.x - cx) - angle
        if sweep, turn < 0 { turn += 2 * .pi } else if !sweep, turn > 0 { turn -= 2 * .pi }
        let quarters: CGFloat = abs(turn) / (CGFloat.pi / 2)
        let n = max(1, Int(ceil(quarters - 0.001)))
        let step: CGFloat = turn / CGFloat(n), pull: CGFloat = r * tan(step / 4) * 4 / 3
        for i in 1...n {
            let next = angle + step
            let to = i == n ? b : CGPoint(x: cx + r * cos(next), y: cy + r * sin(next))
            p.addCurve(to: to, control1: CGPoint(x: cx + r * cos(angle) - pull * sin(angle), y: cy + r * sin(angle) + pull * cos(angle)),
                       control2: CGPoint(x: cx + r * cos(next) + pull * sin(next), y: cy + r * sin(next) - pull * cos(next)))
            angle = next
        }
    }
}

// MARK: Les icônes du kit

/// Une icône du kit, telle que dessinée (grille de 24, trait de 1,65), à la couleur du texte : 16 pour une précision, 20 pour une
/// action, 24 seule dans un bouton. Elle grandit avec le texte ; un `dynamicTypeSize(...)` posé dessus la borne comme lui.
struct KitIcon: View {
    let name: Name
    @ScaledMetric private var side: CGFloat
    init(_ name: Name, size: CGFloat = 20, relativeTo style: Font.TextStyle = .body) { self.name = name; _side = ScaledMetric(wrappedValue: size, relativeTo: style) }

    var body: some View {
        Image(decorative: name.rawValue).renderingMode(.template).resizable().frame(width: side, height: side).onCapitals()
    }

    /// Le nom du fichier dans le kit ; la valeur est celui du catalogue d'images (Ame/Pictos, ou l'icône déjà là).
    enum Name: String, CaseIterable {
        // Aller, ouvrir, fermer.
        case chevronRight = "KitChevronRight", chevronLeft = "KitChevronLeft", chevronDown = "KitChevronDown"
        case arrowRight = "KitArrowRight", arrowLeft = "KitArrowLeft", arrowUpRight = "KitArrowUpRight", externalLink = "KitExternalLink", close = "KitClose"
        // Dire un état.
        case check = "KitCheck", checkCircle = "KitCheckCircle", circle = "KitCircle", offline = "KitOffline", error = "KitError", alert = "KitAlert", info = "KitInfo", lock = "KitLock", eye = "KitEye", verified = "KitVerified"
        // Agir.
        case search = "IconSearch", sliders = "IconSliders", heart = "IconHeart", heartFilled = "IconHeartFilled", bookmark = "IconBookmark", bookmarkFilled = "IconBookmarkFilled"
        case share = "KitShare", edit = "KitEdit", trash = "KitTrash", plus = "KitPlus", minus = "KitMinus", refresh = "KitRefresh", sort = "KitSort", list = "KitList", grid = "KitGrid"
        case camera = "KitCamera", photo = "KitPhoto", noPhoto = "KitNoPhoto", qr = "KitQr", bell = "KitBell", settings = "KitSettings", logout = "KitLogout", copy = "KitCopy", dice = "KitDice"
        // Le lieu et le temps.
        case map = "KitMap", pin = "KitPin", locate = "KitLocate", route = "KitRoute", explore = "KitExplore", clock = "KitClock", calendar = "KitCalendar", history = "KitHistory", door = "KitDoor"
        // Joindre un café, le tenir.
        case phone = "KitPhone", email = "KitEmail", website = "KitWebsite", instagram = "KitInstagram", facebook = "KitFacebook", store = "KitStore", claim = "KitClaim", review = "KitReview", star = "KitStar"
        // Le passeport et ses gains.
        case passport = "KitPassport", stamp = "KitStamp", profile = "KitProfile", guest = "NavProfile", flag = "KitFlag", trophy = "KitTrophy", crown = "KitCrown", medal = "KitMedal", package = "KitPackage", shoppingBag = "KitShoppingBag"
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

/// Coché ou non, dans une liste de choix : `check-circle` du kit, et `circle`, le même cercle vide, quand rien n'est choisi. L'état se dit sur la ligne (`.isSelected`).
struct KitTick: View {
    let on: Bool
    @ScaledMetric private var side: CGFloat
    init(on: Bool, size: CGFloat = 24, relativeTo style: Font.TextStyle = .body) { self.on = on; _side = ScaledMetric(wrappedValue: size, relativeTo: style) }
    var body: some View {
        Image(decorative: (on ? KitIcon.Name.checkCircle : .circle).rawValue).renderingMode(.template).resizable()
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
