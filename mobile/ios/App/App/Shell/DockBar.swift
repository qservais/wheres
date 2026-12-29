import SwiftUI

/// La barre basse, un autocollant découpé : une capsule de papier et le tampon Miel qui en dépasse, d'un seul contour, sans bande ni trait derrière.
/// Quatre onglets, et au milieu une action. Quand on descend, la capsule se referme et la pastille Cobalt de l'onglet roule jusqu'au centre : c'est le
/// grain, l'emblème de la maison. Sur un écran de décision, ses actions montent à la place des onglets, dans la même capsule.
///
/// Quatre nombres mènent le dessin : `p` (0 la barre, 1 le grain), `s` (la place de la pastille), `a` (les actions), `press` (le tampon sous le doigt).
/// Interrompu, chacun repart d'où il est, à la vitesse où il est. Les cotes et les fenêtres sont dans Shared/CafeGuide.swift (DockMetrics, Fold).
///
/// Le dessin ne prend pas le doigt : `DockHands`, posé dessus, ne bouge pas et ne se recalcule pas pendant le mouvement.
///
/// Trois dessins du même composant (`DockMetrics.Style`), pour les comparer : seules changent la pastille, la place des mots et la hauteur de la capsule.
struct DockBar: View {
    /// `-WCBarre A|B|C` (debug), lu une fois. A : la pastille porte le picto et le mot. B : elle n'entoure que le picto, les quatre mots sont sur le
    /// papier. C : les pictos seuls ; les noms restent dits par VoiceOver et montrés par la loupe de contenu.
    static let style: DockMetrics.Style = {
        #if DEBUG
        if let asked = UserDefaults.standard.string(forKey: "WCBarre"), let style = DockMetrics.Style(rawValue: asked.uppercased()) { return style }
        #endif
        return .a
    }()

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
                let m = DockMetrics(screen: g.size.width, home: home, style: Self.style)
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
        let look = DockLook(m: m, tab: tab, arrivals: arrivals, stamps: stamps, held: finger == nil ? held : nil, waiting: router.waiting != nil, still: still, pale: still && press)
        return ZStack(alignment: .bottom) {
            DockDrawing(look: look, actions: acting ? actions : last, live: acting, tall: tall, place: goal.s, p: goal.p, s: goal.s, a: goal.a, press: press && !still ? 1 : 0) { rows = $0 }
                .animation(Motion.touch, value: press)
                .animation(pace, value: goal)
            DockHands(router: router, dock: dock, m: m, tab: tab, cafe: cafe, closed: goal.p == 1, acting: acting, pace: pace, finger: finger, hold: $finger, press: $press, held: $held, arrivals: $arrivals, stamps: $stamps)
        }
        .frame(width: m.wide)
        .accessibilityElement(children: .contain).accessibilitySortPriority(-1) // d'une pièce, lue après l'écran comme une barre du système
        .padding(.top, DockMetrics.rise + T.s2) // de quoi sortir tout entière, tampon compris
        .padding(.bottom, m.foot)
    }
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
        return DockMetrics(screen: 393, home: home).foot + DockMetrics.height + above - floor + foot // au large : le sommet du tampon est à 2 points près le même dans les trois dessins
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
    let stamps: Int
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
        .frame(width: look.m.wide, height: DockMetrics.height)
    }

    /// La pastille change de place d'un coup : l'animation du fondu ne la fait pas glisser.
    private func calm(p: Double, a: Double) -> some View { face(p: p, s: place, a: a).animation(nil, value: place) }

    private func face(p: Double, s: Double, a: Double) -> some View {
        let fold = Fold(p: p)
        let frame = DockFrame(m: look.m, fold: fold, slot: s, press: press, a: a, tall: tall)
        return ZStack {
            cut(frame)
            frame.shape.fill(T.crema).frame(width: frame.bar.width, height: frame.bar.height).offset(y: frame.mid).accessibilityHidden(true)
            tabs(frame).allowsHitTesting(false).accessibilityHidden(true)
            frame.shape.strokeBorder(T.cobalt, lineWidth: T.stroke).frame(width: frame.bar.width, height: frame.bar.height).offset(y: frame.mid).allowsHitTesting(false).accessibilityHidden(true)
            pill(frame).allowsHitTesting(false).accessibilityHidden(true).zIndex(fold.open ? 0 : 2) // elle passe au-dessus du tampon avant qu'ils ne se touchent
            disc(frame).accessibilityHidden(true).zIndex(1)
            row(frame).zIndex(3)
        }
        .frame(width: look.m.wide, height: DockMetrics.height)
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
            RoundedRectangle(cornerRadius: f.radius + T.cut, style: .circular).frame(width: f.bar.width + T.cut * 2, height: f.bar.height + T.cut * 2).offset(y: f.mid)
            if f.disc { Circle().frame(width: radius * 2, height: radius * 2).offset(y: f.bumpY) }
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
        .offset(y: DockFrame.under * f.off)
        .modifier(DockWindow(frame: f))
    }

    /// Une fenêtre Cobalt sur les mêmes onglets, en Crema. Elle s'en va au centre, où elle est le grain.
    private func pill(_ f: DockFrame) -> some View {
        let pose = f.pose, m = look.m
        return ZStack {
            // C : la pastille est un sticker posé sur la barre, avec son ombre à plat. Elle la perd en devenant la barre elle-même.
            if m.shade > 0 { Capsule().fill(T.espresso).opacity(0.2).frame(width: pose.pill.width, height: pose.pill.height).offset(x: pose.pillX, y: pose.pillY + m.shade * (1 - CGFloat(f.fold.close))) }
            ZStack {
                Capsule().fill(T.cobalt).frame(width: pose.pill.width, height: pose.pill.height).offset(x: pose.pillX, y: pose.pillY)
                ZStack {
                    ForEach(AppTab.allCases, id: \.self) { t in
                        DockMark(tab: t, m: m, ink: .pill, count: look.arrivals[t] ?? 0, pressed: look.held == .tab(t)).offset(x: m.x(slot: AppTab.slot(t)))
                    }
                }
                .offset(y: -54 * CGFloat(f.fold.out))
                // Il roule sans glisser : un tour de grain pour chaque tour de chemin.
                Image(decorative: "NavBean").renderingMode(.template).resizable().frame(width: 26, height: 26)
                    .modifier(DockSink(on: look.held == .grain)) // le grain sous le doigt, avant de se rouvrir
                    .rotationEffect(.radians(pose.roll)).offset(x: pose.pillX, y: pose.pillY + 50 * CGFloat(1 - f.fold.into))
                    .opacity(f.fold.into > 0 ? 1 : 0)
            }
            .foregroundStyle(T.crema)
            .frame(width: m.wide, height: DockMetrics.height)
            .mask { Capsule().frame(width: pose.pill.width, height: pose.pill.height).offset(x: pose.pillX, y: pose.pillY) }
        }
        .frame(width: m.wide, height: DockMetrics.height)
        .offset(y: DockFrame.under * f.off)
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
        .offset(y: f.pose.stampY + DockFrame.away * f.off)
        .frame(width: look.m.wide, height: DockMetrics.height)
        .mask { // au-dessus de la capsule et dedans : il descend derrière son bord, jamais dessous
            ZStack {
                Rectangle().frame(height: 200).offset(y: f.mid - 100)
                f.shape.frame(width: f.bar.width, height: f.bar.height).offset(y: f.mid)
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
                    .padding(DockMetrics.inset).frame(width: look.m.wide)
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

    init(m: DockMetrics, fold: Fold, slot: Double, press: Double, a: Double, tall: CGFloat) {
        self.m = m; self.fold = fold; self.slot = slot; self.a = a
        let pose = m.pose(fold, slot: slot, press: press), grown = (tall - m.tall) * CGFloat(a) // C : la capsule reprend la taille de A pour porter des actions
        self.pose = pose
        off = CGFloat(span(a, 0, 0.55))
        bar = CGSize(width: pose.bar.width + (m.wide - m.width) * CGFloat(a), height: pose.bar.height + grown)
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
        content.frame(width: frame.bar.width, height: frame.bar.height).clipShape(frame.shape).offset(y: frame.mid)
    }
}

/// Un onglet dessiné : le picto, puis le mot quand le dessin en a un. `drop` : le mot sort par le bas, le picto se recentre.
private struct DockMark: View {
    /// Sur le papier de la barre, en Cobalt ; ou dans la pastille, en Crema.
    enum Ink { case paper, pill }
    let tab: AppTab
    let m: DockMetrics
    let ink: Ink
    /// La pastille s'en va de cet onglet : ce qu'elle portait ne réapparaît pas derrière elle.
    var covered = false
    var drop = 0.0
    var count = 0
    /// Sous le doigt.
    var pressed = false
    /// 13 points pour les quatre, sans qu'aucun ne rétrécisse : c'est la place du mot qui s'adapte. Écran de 320 : l'affichage agrandi grossit déjà tout.
    private var font: Font { (m.narrow ? Font.caption2 : Font.footnote).bold().width(.condensed) }
    /// Le mot est-il de cette encre ? A : dans la pastille comme sur le papier. B : sur le papier seulement, pour les quatre. C : nulle part.
    private var worded: Bool { switch m.style { case .a: !covered; case .b: ink == .paper; case .c: false } }
    var body: some View {
        let down = CGFloat(drop)
        ZStack {
            // C : dans la pastille, le dessin gagne un cran, comme sous une loupe.
            NavPicto(tab.picto, count: count, size: ink == .pill ? m.inked : 24).offset(y: m.pictoY * (1 - down)).opacity(covered ? 0 : 1)
            if worded {
                Text(tab.title).font(font).lineLimit(1).minimumScaleFactor(0.9)
                    .frame(width: max(0, m.wordRoom)).offset(y: m.wordY + (39 - m.wordY) * down)
            }
        }
        .modifier(DockSink(on: pressed))
        .frame(width: m.cell, height: DockMetrics.height)
        .dynamicTypeSize(...m.wordCap) // comme une barre d'onglets du système : au-delà, la loupe de contenu (appui long)
    }
}
/// Ce que le doigt tient s'enfonce d'un cran, sur place, et revient au lâcher (`touch`). « Réduire les animations » : il pâlit, sans bouger.
private struct DockSink: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.scaleEffect(on && !still ? 0.92 : 1).opacity(on && still ? 0.8 : 1).animation(Motion.touch, value: on)
    }
}
/// Où se posent le picto et le mot, dessin par dessin. Ordonnées depuis le milieu de la capsule.
private extension DockMetrics {
    var narrow: Bool { wide < 316 }
    /// A : un demi-point plus haut qu'au centre, le mot remonte avec lui. B : au milieu de sa pastille. C : au milieu de la capsule.
    var pictoY: CGFloat { switch style { case .a: -10.5; case .b: -lift; case .c: 0 } }
    /// A : la pastille finit en demi-cercle. Au pied des lettres (4,7 sous ce milieu), elle a déjà perdu 4,6 pt de chaque côté ; « Passeport » y garde
    /// 3 pt à 375, 5 à 393. Plus bas, le P et le t touchaient l'arrondi ; plus étroit, le mot rétrécissait seul. B : sur le papier, rien ne le borde.
    /// B : 1,5 pt plus haut qu'au pied de la capsule, où les jambages de « Passeport » frôlaient le filet ; la cible reste la case entière, 60 de haut.
    var wordY: CGFloat { style == .b ? 14 : 9.5 }
    var wordRoom: CGFloat { style == .b ? cell - 4 : cell - 13 }
    /// Un cran de texte en plus tant que « Passeport » tient à son corps : les quatre mots gardent la même taille.
    var wordCap: DynamicTypeSize { style == .a && cell < 72 ? .large : .xLarge }
    var inked: CGFloat { style == .c ? 26 : 24 }
    var shade: CGFloat { style == .c ? 2.5 : 0 }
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
            .accessibilityLabel(cafe.map { "Tamponner \($0)" } ?? "Tamponner").accessibilityHint(cafe == nil ? "Choisis d’abord le café" : "")
            .accessibilityValue(router.waiting == nil ? "" : "Un instant")
            .accessibilityShowsLargeContentViewer { Label { Text("Tamponner") } icon: { Image("NavStamp") } }
            .offset(y: -m.peak)
    }

    private var grain: some View {
        Button { Haptic.choice(); dock.open() } label: { Color.clear.frame(width: DockMetrics.grain, height: DockMetrics.grain).contentShape(Circle()) }
            .buttonStyle(TouchProbe(what: .grain, held: $held))
            .accessibilityLabel("\(tab.title). Afficher la navigation")
            .offset(y: (DockMetrics.height - DockMetrics.grain) / 2)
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
