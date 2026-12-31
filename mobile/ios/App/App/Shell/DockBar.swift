import SwiftUI

/// La barre basse, un autocollant découpé : une capsule de papier et le tampon Miel qui en dépasse, d'un seul contour, sans bande ni trait derrière.
/// Quatre onglets, leurs quatre mots en Cobalt sur le papier, et au milieu une action. Une petite pastille Cobalt entoure le seul picto de l'onglet
/// ouvert. Quand on descend, les mots sortent par le bas, la capsule se referme vers son bout droit et la pastille y roule en grandissant : c'est le grain,
/// l'emblème de la maison, rangé là où finissent les lignes, hors du milieu de la colonne qu'on lit (DockMetrics.shut). Sur un écran de décision, ses actions montent à la place des onglets, dans la même capsule.
///
/// Quatre nombres mènent le dessin : `p` (0 la barre, 1 le grain), `s` (la place de la pastille), `a` (les actions), `press` (le tampon sous le doigt).
/// Interrompu, chacun repart d'où il est, à la vitesse où il est. Les cotes et les fenêtres sont dans Shared/CafeGuide.swift (DockMetrics, Fold).
///
/// Le dessin ne prend pas le doigt : `DockHands`, posé dessus, ne bouge pas et ne se recalcule pas pendant le mouvement.
struct DockBar: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var dock: Dock
    @ObservedObject private var lift = DockLift.shared
    let tab: AppTab
    /// Le café de la fiche affichée : le tampon est le sien.
    let cafe: String?
    /// La zone de l'indicateur d'accueil ; zéro sur un iPhone à bouton (ShellView la lit une fois).
    let floor: CGFloat

    /// La pastille sous le doigt : son abscisse depuis le milieu de la barre. nil : personne ne la tient, ou iOS a repris le geste.
    @GestureState private var finger: CGFloat?
    @State private var press = false
    /// L'onglet, ou le grain, sous le doigt : son dessin s'enfonce avant même que le doigt se lève.
    @State private var held: DockTouch?
    /// Les touchers de chaque onglet, et les coups de tampon : leurs pictos se jouent alors, jamais au repli, au retour ni au lancement.
    @State private var arrivals: [AppTab: Int] = [:]
    @State private var stamps = 0
    /// Les replis de la barre : le grain fléchit à chacun, une fois. Jamais au défilement, ni à l'ouverture.
    @State private var folds = 0
    /// Les dernières actions, le temps qu'elles redescendent.
    @State private var last: [DockAction] = []
    @State private var rows: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    private var actions: [DockAction] { dock.actions(for: tab) }
    private var acting: Bool { !actions.isEmpty }
    private var home: Bool { floor > 0 }
    private var extra: CGFloat { lift.extra[tab] ?? 0 }

    init(router: AppRouter, dock: Dock, tab: AppTab, cafe: String?, floor: CGFloat) {
        self.router = router; self.dock = dock; self.tab = tab; self.cafe = cafe; self.floor = floor
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            message
            GeometryReader { g in
                let m = DockMetrics(screen: g.size.width, home: home)
                ZStack(alignment: .bottom) { if !dock.typing { bar(m).transition(leaving) } }
                    .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
            }
            .ignoresSafeArea(.all, edges: .bottom) // depuis le bord de l'écran ; le clavier la couvre, jamais elle ne monte dessus
            if dock.lifted, acting { typed.transition(leaving) }
        }
        .animation(Motion.change, value: dock.notice).animation(Motion.change, value: router.waiting).animation(Motion.change, value: dock.typing)
        .onAppear { last = actions; dock.set(apart: type.isAccessibilitySize) }
        .onChange(of: type.isAccessibilitySize) { dock.set(apart: $0) } // très grand texte : la navigation a sa bande, elle ne se replie plus (DockRoom)
        .onChange(of: actions) { if !$0.isEmpty { last = $0 } }
        .onChange(of: goal.p == 1) { if $0 { folds += 1 } }
        .onChange(of: goal) { _ in held = nil } // la barre change sous le doigt : rien ne reste enfoncé
        #if DEBUG
        .onChange(of: tab) { if Self.piloted { arrivals[$0, default: 0] += 1 } } // le pilote change d'onglet sans doigt : le picto joue quand même, pour le filmer
        #endif
        .onChange(of: DockLift.Need(tab: tab, extra: acting ? max(0, tall - DockMetrics.height) : 0)) { lift.tell($0) }
    }
    private var leaving: AnyTransition { still ? .opacity : .move(edge: .bottom) }
    #if DEBUG
    private static let piloted = UserDefaults.standard.string(forKey: "WCScript") != nil
    #endif

    // MARK: La barre

    private var tall: CGFloat { max(DockMetrics.height, rows + DockMetrics.inset * 2) }
    private var goal: DockGoal {
        DockGoal(p: dock.collapsed && !acting ? 1 : 0, s: AppTab.slot(tab), a: acting ? 1 : 0)
    }
    private func bar(_ m: DockMetrics) -> some View {
        var goal = goal
        if let finger { goal.s = still ? Double(m.nearest(to: finger)) : m.under(finger) }
        let look = DockLook(m: m, tab: tab, arrivals: arrivals, stamps: stamps, folds: folds, held: finger == nil ? held : nil, waiting: router.waiting != nil, still: still, pale: still && press)
        return ZStack(alignment: .bottom) {
            DockDrawing(look: look, actions: acting ? actions : last, live: acting, tall: tall, place: goal.s, p: goal.p, s: goal.s, a: goal.a, press: press && !still ? 1 : 0) { rows = $0 }
                .animation(Motion.touch, value: press)
                .animation(pace, value: goal)
            DockHands(router: router, dock: dock, m: m, tab: tab, cafe: cafe, closed: goal.p == 1, acting: acting, pace: pace, finger: finger, hold: $finger, press: $press, held: $held, arrivals: $arrivals, stamps: $stamps)
        }
        .frame(width: m.width)
        .accessibilityElement(children: .contain).accessibilitySortPriority(-1) // d'une pièce, lue après l'écran comme une barre du système
        .padding(.top, DockMetrics.rise + T.s2) // de quoi sortir tout entière, tampon compris
        .padding(.bottom, m.foot)
        .offset(y: -aside).animation(pace, value: aside)
    }
    /// Un message bref se pose au-dessus de la barre : le grain lui laisse la place.
    private var aside: CGFloat { dock.notice == nil && router.waiting == nil ? dock.aside : 0 }
    private var pace: Animation { (still ? Motion.touch : Motion.morph).speed(Self.speed) }
    /// `-WCSlow 10` (debug) : la morphose dix fois plus lente, pour la regarder.
    private static let speed: Double = {
        #if DEBUG
        return 1 / max(1, UserDefaults.standard.double(forKey: "WCSlow"))
        #else
        return 1
        #endif
    }()

    /// Pendant une saisie, les onglets s'effacent ; les actions, elles, se posent sur le clavier.
    private var typed: some View {
        DockActions(actions: actions).padding(DockMetrics.inset).frame(maxWidth: DesignTokens.dockMax)
            .cutSurface(RoundedRectangle(cornerRadius: DockMetrics.height / 2, style: .circular))
            .padding(.horizontal, DockMetrics.side).padding(.bottom, T.s2)
    }

    // MARK: Un message bref

    /// Il sort de derrière la barre et se pose 12 au-dessus d'elle, ou du clavier, et de l'action que porte l'écran.
    private var message: some View {
        ZStack {
            if let text = dock.notice ?? router.waiting {
                DockNotice(text: text, busy: dock.notice == nil).padding(.horizontal, T.s4).padding(.bottom, under + T.s3).transition(leaving)
            }
        }
    }
    private var under: CGFloat {
        let foot = dock.footing(tab)
        if dock.typing { return foot + (dock.lifted && acting ? T.s2 + tall : 0) }
        let above = acting ? extra : DockMetrics.rise // le tampon dépasse ; les actions, non
        return DockMetrics(screen: 393, home: home).foot + DockMetrics.height + above - floor + foot
    }
}

/// Ce dont des actions empilées, en très grand texte, font grandir la capsule : la réserve de l'écran suit (DockRoom).
@MainActor final class DockLift: ObservableObject {
    struct Need: Equatable { let tab: AppTab, extra: CGFloat }
    static let shared = DockLift()
    @Published private(set) var extra: [AppTab: CGFloat] = [:]
    func tell(_ need: Need) { if (extra[need.tab] ?? 0) != need.extra { extra[need.tab] = need.extra } }
}

extension AppTab {
    /// Sa place dans la barre ; 2 est celle du tampon.
    fileprivate static func slot(_ tab: AppTab) -> Double { switch tab { case .home: 0; case .map: 1; case .passport: 3; case .shop: 4 } }
    fileprivate init?(slot: Int) { switch slot { case 0: self = .home; case 1: self = .map; case 3: self = .passport; case 4: self = .shop; default: return nil } }
    fileprivate var picto: NavPicto.Kind { switch self { case .home: .home; case .map: .map; case .passport: .passport; case .shop: .shop } }
    /// Le dessin d'un seul tenant, pour la loupe de contenu.
    fileprivate var plate: String { switch self { case .home: "NavExplore"; case .map: "NavMap"; case .passport: "NavPassport"; case .shop: "NavShop" } }
}

private struct DockGoal: Equatable { var p, s, a: Double }
/// Ce que le doigt tient, hors le tampon, qui a sa semelle (`press`).
private enum DockTouch: Equatable { case tab(AppTab), grain }

// MARK: Le dessin

private struct DockLook {
    let m: DockMetrics
    let tab: AppTab
    let arrivals: [AppTab: Int]
    let stamps, folds: Int
    let held: DockTouch?
    let waiting, still, pale: Bool
}

/// Une image du trajet, dans l'ordre de la maquette (`drawDock`). L'origine est le milieu de la capsule ouverte.
private struct DockDrawing: View, Animatable {
    let look: DockLook
    let actions: [DockAction]
    /// Les actions sont là pour de bon : elles se touchent et se lisent.
    let live: Bool
    let tall: CGFloat
    /// Là où va la pastille. « Réduire les animations » : elle y est tout de suite.
    let place: Double
    var p, s, a, press: Double
    let measured: (CGFloat) -> Void
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(p, s), AnimatablePair(a, press)) }
        set { p = newValue.first.first; s = newValue.first.second; a = newValue.second.first; press = newValue.second.second }
    }

    var body: some View {
        ZStack {
            if look.still { // chaque état posé à sa place, l'un dans l'autre : rien ne glisse ni ne roule
                calm(p: 0, a: 0).compositingGroup().opacity(max(0, 1 - p - a))
                calm(p: 1, a: 0).compositingGroup().opacity(p)
                calm(p: 0, a: 1).opacity(a)
            } else { face(p: p, s: s, a: a) }
        }
        .frame(width: look.m.width, height: DockMetrics.height)
    }

    /// La pastille change de place d'un coup : l'animation du fondu ne la fait pas glisser.
    private func calm(p: Double, a: Double) -> some View { face(p: p, s: place, a: a).animation(nil, value: place) }

    private func face(p: Double, s: Double, a: Double) -> some View {
        let fold = Fold(p: p)
        let frame = DockFrame(m: look.m, fold: fold, slot: s, press: press, a: a, tall: tall)
        return ZStack {
            cut(frame)
            frame.shape.fill(T.crema).frame(width: frame.bar.width, height: frame.bar.height).offset(x: frame.x, y: frame.mid).accessibilityHidden(true)
            tabs(frame).allowsHitTesting(false).accessibilityHidden(true)
            frame.shape.strokeBorder(T.cobalt, lineWidth: T.stroke).frame(width: frame.bar.width, height: frame.bar.height).offset(x: frame.x, y: frame.mid).allowsHitTesting(false).accessibilityHidden(true)
            pill(frame).allowsHitTesting(false).accessibilityHidden(true).zIndex(fold.open ? 0 : 2) // elle passe au-dessus du tampon avant qu'ils ne se touchent
            disc(frame).accessibilityHidden(true).zIndex(1)
            row(frame).zIndex(3)
        }
        .frame(width: look.m.width, height: DockMetrics.height)
    }

    /// La marge claire et l'ombre à plat : la même découpe, deux fois.
    private func cut(_ f: DockFrame) -> some View {
        ZStack {
            silhouette(f).foregroundStyle(T.espresso).compositingGroup().opacity(0.2).offset(y: 2.5) // d'un seul tenant : l'ombre ne double pas où ils se croisent
            silhouette(f).foregroundStyle(T.paperHi)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// Le contour de l'autocollant : la capsule et le disque du tampon, réunis.
    private func silhouette(_ f: DockFrame) -> some View {
        let radius = f.bump
        return ZStack {
            RoundedRectangle(cornerRadius: f.radius + T.cut, style: .circular).frame(width: f.bar.width + T.cut * 2, height: f.bar.height + T.cut * 2).offset(x: f.x, y: f.mid)
            if f.disc { Circle().frame(width: radius * 2, height: radius * 2).offset(x: f.x, y: f.bumpY) }
        }
    }

    private func tabs(_ f: DockFrame) -> some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { t in
                // Le jumeau Cobalt de l'onglet ouvert s'efface dès qu'elle part : il réapparaîtrait derrière la pastille.
                // Il joue le même geste, au même instant, que son jumeau Crema : au bord de la pastille qui arrive, les deux moitiés du picto se raccordent.
                DockMark(tab: t, m: look.m, ink: .paper, covered: f.fold.p > 0 && abs(f.slot - AppTab.slot(t)) < 0.5, drop: f.fold.drop, count: look.arrivals[t] ?? 0, pressed: look.held == .tab(t))
                    .offset(x: look.m.x(slot: AppTab.slot(t)))
            }
        }
        .foregroundStyle(T.cobalt)
        .offset(x: -f.x, y: DockFrame.under * f.off) // les onglets ne suivent pas la capsule : son bord gauche passe dessus et les coupe
        .modifier(DockWindow(frame: f))
    }

    /// Une fenêtre Cobalt sur les mêmes onglets, en Crema. Elle s'en va au centre, où elle est le grain.
    private func pill(_ f: DockFrame) -> some View {
        let pose = f.pose, m = look.m
        return ZStack {
            ZStack {
                Capsule().fill(T.cobalt).frame(width: pose.pill.width, height: pose.pill.height).offset(x: pose.pillX, y: pose.pillY)
                ZStack {
                    ForEach(AppTab.allCases, id: \.self) { t in
                        DockMark(tab: t, m: m, ink: .pill, count: look.arrivals[t] ?? 0, pressed: look.held == .tab(t)).offset(x: m.x(slot: AppTab.slot(t)))
                    }
                }
                .offset(y: -m.leave * CGFloat(f.fold.out))
                // Le grain entre par le bas quand le picto finit de sortir par le haut : la pastille n'est jamais vide.
                // Il roule sans glisser : un tour de grain pour chaque tour de chemin.
                BeanFlex(folds: look.folds).frame(width: 26, height: 26)
                    .modifier(DockSink(on: look.held == .grain)) // le grain sous le doigt, avant de se rouvrir
                    .rotationEffect(.radians(pose.roll)).offset(x: pose.pillX, y: pose.pillY + m.enter * CGFloat(1 - f.fold.into))
                    .opacity(f.fold.into > 0 ? 1 : 0)
            }
            .foregroundStyle(T.crema)
            .frame(width: m.width, height: DockMetrics.height)
            .mask { Capsule().frame(width: pose.pill.width, height: pose.pill.height).offset(x: pose.pillX, y: pose.pillY) }
        }
        .frame(width: m.width, height: DockMetrics.height)
        .offset(x: -f.x, y: DockFrame.under * f.off) // ses abscisses partent du milieu de la barre, pas de celui de la capsule
        .modifier(DockWindow(frame: f))
    }

    /// L'un se découvre par le bas pendant que l'autre se couvre vers le haut : un seul bord, qui monte. « Réduire les animations » : `unveil` fond.
    private static let swap = AnyTransition.asymmetric(insertion: .unveil(.bottom), removal: .unveil(.top))

    /// Un disque Miel, plus haut que la barre : ni la forme, ni la couleur, ni la place d'un onglet. Il rentre dans le grain quand elle se referme.
    private func disc(_ f: DockFrame) -> some View {
        let side = look.m.stamp * f.pose.stamp
        return ZStack {
            Circle().fill(T.cobalt).frame(width: side, height: side).offset(y: f.pose.sole)
            Circle().fill(T.miel).overlay { Circle().strokeBorder(T.cobalt, lineWidth: T.stroke) }.frame(width: side, height: side)
            ZStack {
                // L'attente prend la place de l'outil derrière un bord net qui monte, et la rend de même : jamais un fondu.
                if look.waiting { GrainTurn(side: 26).dynamicTypeSize(.large).frame(width: 28, height: 28).transition(Self.swap) } else { NavPicto(.stamp, count: look.stamps, size: 28).transition(Self.swap) }
            }
            .foregroundStyle(T.cobalt).scaleEffect(f.pose.stamp)
        }
        .opacity(look.pale ? 0.8 : 1)
        .offset(x: f.x, y: f.pose.stampY + DockFrame.away * f.off) // il suit le milieu de la capsule jusqu'au grain
        .frame(width: look.m.width, height: DockMetrics.height)
        .mask { // au-dessus de la capsule et dedans : il descend derrière son bord, jamais dessous
            ZStack {
                Rectangle().frame(height: 200).offset(y: f.mid - 100)
                f.shape.frame(width: f.bar.width, height: f.bar.height).offset(x: f.x, y: f.mid)
            }
        }
        .opacity(f.disc ? 1 : 0)
        .allowsHitTesting(false)
    }

    /// Les actions montent quand les onglets sont partis. La capsule ne bouge pas ; empilées, elles la font grandir vers le haut.
    private func row(_ f: DockFrame) -> some View {
        ZStack {
            if !actions.isEmpty {
                DockActions(actions: actions)
                    .background { GeometryReader { g in Color.clear.onAppear { measured(g.size.height) }.onChange(of: g.size.height) { measured($0) } } }
                    .padding(DockMetrics.inset).frame(width: look.m.width)
                    .offset(y: (tall + 2) * CGFloat(1 - span(f.a, 0.3, 1)))
            }
        }
        .modifier(DockWindow(frame: f))
        .allowsHitTesting(live && f.a > 0.5).accessibilityHidden(!live || f.a < 0.5)
    }
}

/// Ce que chaque pièce lit d'une image du trajet.
private struct DockFrame: Equatable {
    /// Ce dont descendent les onglets, et le tampon, quand les actions arrivent.
    static let under: CGFloat = 62, away: CGFloat = 78
    let m: DockMetrics
    let fold: Fold
    let slot, a: Double
    let pose: DockMetrics.Pose
    /// La part des onglets déjà partie.
    let off: CGFloat
    let bar: CGSize
    /// Le milieu de la capsule : il descend avec le grain, il monte avec des actions empilées. Son pied, lui, ne bouge pas.
    let mid: CGFloat
    /// Ce dont il est à droite du milieu de la barre : la capsule se referme vers son bout droit, où se range le grain.
    var x: CGFloat { pose.shift }

    init(m: DockMetrics, fold: Fold, slot: Double, press: Double, a: Double, tall: CGFloat) {
        self.m = m; self.fold = fold; self.slot = slot; self.a = a
        let pose = m.pose(fold, slot: slot, press: press), grown = (tall - DockMetrics.height) * CGFloat(a)
        self.pose = pose
        off = CGFloat(span(a, 0, 0.55))
        bar = CGSize(width: pose.bar.width, height: pose.bar.height + grown)
        mid = pose.sink - grown / 2
    }
    var disc: Bool { fold.p < 1 && off < 1 }
    /// Une capsule jusqu'à 60 ; plus haute, elle garde le coin de la barre.
    var radius: CGFloat { min(bar.height, DockMetrics.height) / 2 }
    var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .circular) }
    /// La marge autour du tampon et de sa semelle.
    var bump: CGFloat { m.stamp / 2 * pose.stamp + T.cut + pose.sole / 2 }
    /// Rentré, il reste au-dessus du pied de la capsule : sa marge n'y fait pas de bosse.
    var bumpY: CGFloat { min(pose.stampY + pose.sole / 2 + DockFrame.away * off, mid + bar.height / 2 + T.cut - bump) }
}

/// Le bord de la capsule coupe net ce qui passe dessous.
private struct DockWindow: ViewModifier {
    let frame: DockFrame
    func body(content: Content) -> some View {
        content.frame(width: frame.bar.width, height: frame.bar.height).clipShape(frame.shape).offset(x: frame.x, y: frame.mid)
    }
}

/// Un onglet dessiné. Sur le papier, en Cobalt : le picto et son mot. Dans la pastille, en Crema : le picto seul, sur le tracé de son jumeau
/// Cobalt, pour que les deux moitiés se raccordent au bord de la pastille qui passe ; son trait est affiné d'un rien (`NavPicto.reversed`). `drop` : le mot sort par le bas, le picto se recentre.
private struct DockMark: View {
    enum Ink { case paper, pill }
    let tab: AppTab
    let m: DockMetrics
    let ink: Ink
    /// La pastille s'en va de cet onglet : le picto qu'elle portait ne réapparaît pas derrière elle.
    var covered = false
    var drop = 0.0
    var count = 0
    /// Sous le doigt.
    var pressed = false
    /// 13 points pour les quatre, sur une seule ligne de base. Écran de 320 : l'affichage agrandi grossit déjà tout.
    private var font: Font { (m.narrow ? Font.caption2 : Font.footnote).bold().width(.condensed) }
    var body: some View {
        let down = CGFloat(drop)
        ZStack {
            NavPicto(tab.picto, count: count, reversed: ink == .pill).offset(y: -DockMetrics.lift * (1 - down)).opacity(covered ? 0 : 1)
            if ink == .paper {
                Text(tab.title).font(font).lineLimit(1).minimumScaleFactor(0.9)
                    .frame(width: m.wordRoom).offset(y: DockMetrics.wordY + (DockMetrics.wordOut - DockMetrics.wordY) * down)
            }
        }
        .modifier(DockSink(on: pressed))
        .frame(width: m.cell, height: DockMetrics.height)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // comme une barre d'onglets du système : au-delà, la loupe de contenu (appui long)
    }
}
/// Ce que le doigt tient s'enfonce d'un cran, sur place, et revient au lâcher (`touch`). « Réduire les animations » : il pâlit, sans bouger.
/// Le grain du menu (bean.svg), qui fléchit quand la barre finit de se refermer : son sillon se creuse, se redresse et se stabilise en 325 ms.
/// Le disque et la zone à toucher ne bougent pas. Au repos, son dessin est celui de `NavBean`, au trait près.
private struct BeanFlex: View {
    let folds: Int
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Bean(turn: Double(folds)).stroke(style: StrokeStyle(lineWidth: 26 * 1.8 / 24, lineCap: .round, lineJoin: .round))
            .animation(still ? nil : .linear(duration: 0.325).delay(DesignTokens.tMorph * 0.7), value: folds) // il arrive, puis il encaisse
            .accessibilityHidden(true)
    }

    private struct Bean: Shape {
        /// D'un repli au suivant ; à un compte rond, il est au repos.
        var turn: Double
        var animatableData: Double { get { turn } set { turn = newValue } }
        /// Instant ; rotation, largeur, hauteur, x, y (en 256e du dessin), courbure du sillon. Les mêmes que le site.
        private static let keys: [(at: Double, v: [Double])] = [(0, [0, 1, 1, 0, 0, 0]), (58, [-12, 1.11, 0.87, -3, 7, -8]), (147, [14, 0.9, 1.12, 3, -8, 9]), (233, [-4, 1.025, 0.98, 0, 1, -2]), (325, [0, 1, 1, 0, 0, 0])]

        func path(in r: CGRect) -> Path {
            let ms = (turn - turn.rounded(.down)) * 325, n = max(1, Self.keys.firstIndex { $0.at >= ms } ?? Self.keys.count - 1), a = Self.keys[n - 1], b = Self.keys[n]
            let u = span(ms, a.at, b.at), soft = u * 0.24 + u * u * (3 - 2 * u) * 0.76
            let k = zip(a.v, b.v).map { $0 + ($1 - $0) * soft }, bend = k[5]
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
            var p = Path()
            p.move(to: at(17.9, 3.4))
            p.addCurve(to: at(17.8, 16.1), control1: at(21.4, 6.1), control2: at(21.2, 11.5))
            p.addCurve(to: at(6.1, 20.2), control1: at(14.4, 20.7), control2: at(9.5, 22.8))
            p.addCurve(to: at(6.2, 7.5), control1: at(2.7, 17.6), control2: at(2.8, 12.1))
            p.addCurve(to: at(17.9, 3.4), control1: at(9.6, 2.9), control2: at(14.5, 0.8))
            p.closeSubpath()
            p.move(to: at(16.3, 4.2))
            p.addCurve(to: at(7.7, 20.1), control1: at(10.5 + 0.13 * bend, 8), control2: at(13.4 - 0.09 * bend, 14.7))
            let side = r.width / 24
            return p.applying(CGAffineTransform(translationX: r.midX + k[3] / 256 * r.width, y: r.midY + k[4] / 256 * r.width).rotated(by: k[0] * .pi / 180).scaledBy(x: k[1] * side, y: k[2] * side).translatedBy(x: -12, y: -12))
        }
    }
}
private struct DockSink: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.scaleEffect(on && !still ? 0.92 : 1).opacity(on && still ? 0.8 : 1).animation(Motion.touch, value: on)
    }
}
/// Où se posent les mots, et ce que parcourt ce qui traverse la pastille. Ordonnées depuis le milieu de la capsule.
private extension DockMetrics {
    /// Le milieu des capitales. Leur pied tombe à la hauteur du bas du tampon : une seule ligne pour les quatre mots et le disque. Plus bas, les
    /// jambages de « Passeport » frôlaient le filet ; plus haut, le mot touchait la pastille.
    static let wordY: CGFloat = 14
    /// Sorti : la ligne entière sous le pied de la capsule, dont le bord la coupe net.
    static let wordOut: CGFloat = 39
    var narrow: Bool { width < 316 }
    /// Sur le papier, rien ne borde le mot : sa case, moins 2 points de chaque côté pour que deux mots voisins ne se touchent pas.
    var wordRoom: CGFloat { max(0, cell - 4) }
    /// Ce dont monte le picto pour sortir de la pastille, et d'où part le grain qui y entre : la moitié de la pastille, la moitié du dessin, et 3 d'air.
    /// Plus loin, la pastille restait vide un instant entre les deux.
    var leave: CGFloat { rest.height / 2 + 12 + 3 }
    var enter: CGFloat { rest.height / 2 + 13 + 4 }
}

/// Un message bref, découpé comme la barre. Déjà dit à VoiceOver (Dock.say).
private struct DockNotice: View {
    let text: String
    /// Une réponse se fait attendre.
    let busy: Bool
    var body: some View {
        HStack(spacing: T.s2) {
            if busy { GrainTurn(side: 18) }
            Text(text).font(.subheadline.bold()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(T.crema).padding(.horizontal, T.s4).padding(.vertical, T.s3)
        .cutSurface(RoundedRectangle(cornerRadius: T.tap / 2, style: .circular), fill: T.cobalt) // sur deux lignes, un bout rond mangerait les lettres
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Les gestes et la voix

/// Ce qui se touche, posé sur le dessin : la capsule et le disque, rien d'autre. Dans les marges, le doigt atteint la page.
private struct DockHands: View {
    let router: AppRouter
    let dock: Dock
    let m: DockMetrics
    let tab: AppTab
    let cafe: String?
    let closed, acting: Bool
    let pace: Animation
    let finger: CGFloat?
    /// Celui de DockBar : la pastille le lit là-bas.
    let hold: GestureState<CGFloat?>
    @Binding var press: Bool
    @Binding var held: DockTouch?
    @Binding var arrivals: [AppTab: Int]
    @Binding var stamps: Int

    var body: some View {
        ZStack {
            tabs.allowsHitTesting(!closed && !acting).accessibilityHidden(closed || acting)
            stamp.allowsHitTesting(!acting).accessibilityHidden(closed || acting).accessibilitySortPriority(-1) // dernier lu, donc au-dessus pour le doigt de VoiceOver
            // La place du grain, sur l'onglet du bout droit : elle arrête le doigt tant que la barre n'est pas rouverte (le trajet vrai, comme pour le tampon).
            Color.clear.frame(width: DockMetrics.grain, height: DockMetrics.grain).contentShape(Circle()).onTapGesture {}
                .modifier(GrainGate(p: closed ? 1 : 0)).animation(pace, value: closed)
                .offset(x: m.shut, y: (DockMetrics.height - DockMetrics.grain) / 2).accessibilityHidden(true)
            grain.allowsHitTesting(closed).accessibilityHidden(!closed)
        }
        .frame(width: m.width, height: DockMetrics.height)
    }

    private var tabs: some View {
        ZStack {
            Color.clear.contentShape(Capsule()).onTapGesture {}.accessibilityHidden(true) // entre deux onglets, le doigt ne traverse pas la barre
            ForEach(AppTab.allCases, id: \.self) { t in
                Button { touched(t) } label: { Color.clear.frame(width: m.cell, height: DockMetrics.height).contentShape(Rectangle()) }
                    .buttonStyle(TouchProbe(what: .tab(t), held: $held))
                    .accessibilityLabel(t.title)
                    .accessibilityAddTraits(t == tab ? .isSelected : [])
                    .accessibilityShowsLargeContentViewer { Label { Text(t.title) } icon: { Image(t.plate) } }
                    .offset(x: m.x(slot: AppTab.slot(t)))
            }
        }
        .frame(width: m.width, height: DockMetrics.height)
        .highPriorityGesture(slide) // huit points de course : en deçà, c'est un toucher
        .accessibilityElement(children: .contain).accessibilityLabel("Onglets").modifier(TabBarTrait())
        .onChange(of: finger.map { m.nearest(to: $0) }) { [finger] now in if finger != nil, now != nil { Haptic.choice() } } // un cran à chaque place franchie
    }
    private func touched(_ t: AppTab) {
        arrivals[t, default: 0] += 1 // le sien retouché répond aussi : il remonte ou dépile, et son picto le dit
        router.choose(t) // l'écran change tout de suite ; seule la pastille voyage
    }
    /// La pastille suit le doigt, l'écran attend le lâcher. Lâchée sur le tampon, sur l'onglet ouvert ou loin au-dessus de la barre, rien ne change.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating(hold) { [half = m.width / 2] value, x, _ in x = value.location.x - half }
            .onEnded { value in
                let place = m.nearest(to: value.location.x - m.width / 2)
                guard value.location.y > -DockMetrics.height, let t = AppTab(slot: place), t != tab else { return }
                if m.nearest(to: value.startLocation.x - m.width / 2) == place { Haptic.choice() } // posé et lâché sur le même : aucun cran n'a été franchi
                arrivals[t, default: 0] += 1
                router.slide(to: t)
            }
    }

    private var stamp: some View {
        Button { stamps += 1; router.stampHere() } label: { Color.clear.frame(width: m.stamp, height: m.stamp).contentShape(Circle()) }
            .buttonStyle(PressProbe(on: $press))
            // Le trajet vrai, pas son but : le second coup d'un doigt trop vif sur le grain ne tamponne pas.
            .modifier(StampGate(p: closed ? 1 : 0)).animation(pace, value: closed)
            .accessibilityLabel(cafe.map { "Tamponner \($0)" } ?? "Tamponner").accessibilityHint(dock.online ? (cafe == nil ? "Choisis d’abord le café" : "") : StampTrouble.cut)
            .accessibilityValue(router.waiting != nil ? "Un instant" : dock.online ? "" : Trouble.offline.title) // sans réseau : les mots de la fiche, avant même de toucher
            .accessibilityShowsLargeContentViewer { Label { Text("Tamponner") } icon: { Image("NavStamp") } }
            .offset(y: -DockMetrics.rise)
    }

    private var grain: some View {
        Button { Haptic.choice(); dock.open() } label: { Color.clear.frame(width: DockMetrics.grain, height: DockMetrics.grain).contentShape(Circle()) }
            .buttonStyle(TouchProbe(what: .grain, held: $held))
            .accessibilityLabel("\(tab.title). Afficher la navigation")
            .offset(x: m.shut, y: (DockMetrics.height - DockMetrics.grain) / 2)
    }
}

/// Le tampon ne prend le doigt qu'une fois découvert. Avant, sa place l'arrête : ni enfoncé, ni passé à la page.
private struct StampGate: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View {
        content.allowsHitTesting(Fold(p: p).open)
            .background { Color.clear.contentShape(Circle()).onTapGesture {}.allowsHitTesting(p < 1).accessibilityHidden(true) }
    }
}
/// Le grain vient d'être touché : sa place ne laisse passer le doigt vers l'onglet du dessous qu'une fois la barre presque rouverte. Sinon le second
/// coup d'un doigt trop vif ouvrirait la Boutique.
private struct GrainGate: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View { content.allowsHitTesting(!Fold(p: p).open) }
}
/// Dit au dessin que le tampon est sous le doigt : c'est lui qui s'enfonce sur sa semelle.
private struct PressProbe: ButtonStyle {
    @Binding var on: Bool
    func makeBody(configuration: Configuration) -> some View { configuration.label.onChange(of: configuration.isPressed) { on = $0 } }
}

/// Dit au dessin ce que le doigt tient. Un geste qui devient un glissé le lâche : la pastille prend le relais.
private struct TouchProbe: ButtonStyle {
    let what: DockTouch
    @Binding var held: DockTouch?
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { down in if down { held = what } else if held == what { held = nil } }
    }
}

/// VoiceOver annonce « onglet, 1 sur 4 » : le tampon, hors de ce groupe, reste un bouton.
private struct TabBarTrait: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) { content.accessibilityAddTraits(.isTabBar) } else { content }
    }
}
