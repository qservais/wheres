import SwiftUI

/// La barre basse : quatre onglets, et entre Carte et Passeport le tampon, une action. Quand on descend, le papier se referme et la pilule
/// Cobalt de l'onglet roule jusqu'au centre : c'est le grain, l'emblème de la maison. Il retourne à son onglet quand on remonte ou qu'on le touche.
struct DockBar: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var dock: Dock
    let tab: AppTab
    /// Le café de la fiche affichée : le tampon est le sien.
    let cafe: String?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        // Un seul nombre mène la barre au grain et retour : interrompu, tout repart d'où il est, à la vitesse où il est.
        DockFace(router: router, dock: dock, tab: tab, cafe: cafe).modifier(Folding(p: dock.collapsed ? 1 : 0))
            .animation((still ? Motion.change : Motion.morph).speed(Self.speed), value: dock.collapsed)
            .animation(Motion.change, value: dock.notice).animation(Motion.change, value: router.waiting).animation(Motion.change, value: dock.typing)
    }
    /// `-WCSlow 10` (debug) : la morphose dix fois plus lente, pour la regarder.
    private static let speed: Double = {
        #if DEBUG
        return 1 / max(1, UserDefaults.standard.double(forKey: "WCSlow"))
        #else
        return 1
        #endif
    }()
}

/// Ce qui se dessine à un moment du trajet : 0, la barre ; 1, le grain. Redessinée à chaque image.
private struct DockFace: View {
    @Environment(\.fold) private var fold
    @ObservedObject var router: AppRouter
    @ObservedObject var dock: Dock
    let tab: AppTab
    let cafe: String?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var width: CGFloat = 0
    /// La zone de l'indicateur d'accueil ; zéro sur un iPhone à bouton. Lue à l'apparition : interrogée pendant le rendu, la fenêtre fige la barre.
    @State private var foot: CGFloat = 0

    private static let icons: [AppTab: String] = [.home: "NavExplore", .map: "NavMap", .passport: "NavPassport", .shop: "NavShop"]
    private var closed: Bool { dock.collapsed }
    private var height: CGFloat { DesignTokens.tabbarH }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                if !dock.typing {
                    slab(fold).transition(.opacity)
                    bar(fold).transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom).ignoresSafeArea(.keyboard, edges: .bottom) // le clavier la couvre : jamais elle ne monte dessus
            Group {
                if let notice = dock.notice ?? router.waiting {
                    Notice(text: notice).transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, (dock.typing ? 0 : height + T.s1 + T.s2) + dock.footing(tab)) // au-dessus de la barre ou du clavier, et de l'action de l'écran
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // comme une barre d'onglets du système : au-delà, la loupe de contenu (appui long)
    }

    /// Là où la lecture s'arrête : une tranche de papier, coupée net, jusqu'au bord de l'écran. Elle descend avec le grain et rend cette hauteur à la
    /// page ; la page, elle, ne bouge pas. Un doigt posé dessus ne touche rien de ce qu'elle couvre.
    private func slab(_ fold: Fold) -> some View {
        let open = foot + DesignTokens.dockRoom, low = rest + DesignTokens.grain + T.s1 + 2
        return ZStack(alignment: .bottom) {
            if still { paper(low); paper(open).opacity(1 - fold.p) } // la haute s'efface devant la basse : derrière le grain, jamais la page
            else { paper(open + (low - open) * fold.close) }
        }
        .padding(.bottom, -foot).accessibilityHidden(true)
    }
    /// Sous une feuille, pas de coupe : à la même hauteur que celle de son action, elle semblait la traverser.
    private func paper(_ height: CGFloat) -> some View {
        T.crema.frame(height: height).contentShape(Rectangle()).overlay(alignment: .top) { if !dock.footed(tab), router.sheet == nil { PaperEdge() } }
    }
    private static var home: CGFloat {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "WCHeight") != nil { return 0 }
        #endif
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.bottom ?? 0
    }
    /// Le bas du grain posé, depuis le bord : juste au-dessus de l'indicateur.
    private var rest: CGFloat { foot > 0 ? DesignTokens.grainFoot : T.s1 }
    private var sink: CGFloat { foot + T.s1 - rest }

    private func bar(_ fold: Fold) -> some View {
        ZStack {
            if still { // Réduire les animations : la barre et le grain se fondent l'un dans l'autre, chacun à sa place. Rien ne glisse ni ne roule.
                if fold.p < 1 { surface(Fold(p: 0)).opacity(1 - fold.p).allowsHitTesting(!closed).accessibilityHidden(closed).transition(.identity) }
                if fold.p > 0 { surface(Fold(p: 1)).opacity(fold.p).allowsHitTesting(closed).accessibilityHidden(!closed).transition(.identity) }
            } else { surface(fold) }
        }
        .frame(maxWidth: DesignTokens.dockMax)
        .accessibilityElement(children: .contain).accessibilitySortPriority(-1) // d'une pièce, lue après l'écran comme une barre du système
        .background { GeometryReader { g in Color.clear.onAppear { width = g.size.width; foot = Self.home }.onChange(of: g.size.width) { width = $0 } } }
        .padding(.horizontal, T.s3).padding(.bottom, T.s1)
    }

    /// Le papier se referme, opaque, et la pilule Cobalt de l'onglet va au centre d'une pièce : c'est elle, le grain. Le tampon l'y attend, et elle le couvre.
    private func surface(_ fold: Fold) -> some View {
        let k = fold.close
        return ZStack {
            tabs(fold).frame(width: max(0, width))
                .frame(width: width > 0 ? width + (DesignTokens.grain - width) * k : nil, height: height + (DesignTokens.grain - height) * k)
                .clipShape(Capsule()).commandSurface(Capsule())
                .allowsHitTesting(!closed).accessibilityHidden(closed)
            stamp(fold).accessibilitySortPriority(-1) // posé sur la barre, jamais dans son verre ; dernier lu, donc au-dessus pour le doigt de VoiceOver
            pill(fold)
        }
        .offset(y: sink * k)
    }

    /// La pilule de l'onglet : une fenêtre Cobalt sur les mêmes onglets, en Crème. Repliée, elle va jusqu'au centre, où elle est le grain.
    private func pill(_ fold: Fold) -> some View {
        let k = fold.close, cell = max(0, (width - 12 - DesignTokens.stamp - T.s2) / 4), from = place(cell)
        let size = CGSize(width: cell + (width < 360 ? 8 : 0), height: DesignTokens.grain), wide = size.width + (DesignTokens.grain - size.width) * k
        return ZStack {
            Capsule().fill(T.cobalt).frame(width: wide, height: size.height).offset(x: from * (1 - k))
            row { mark($0).foregroundStyle(T.crema) }.frame(width: max(0, width)).opacity(fold.word)
                .mask { Capsule().frame(width: wide, height: size.height).offset(x: from * (1 - k)) }
                .accessibilityHidden(true) // le même mot que l'onglet dessous
            Button { Haptic.choice(); dock.open() } label: {
                // Il roule sans glisser : un tour de grain pour chaque tour de chemin.
                Image("NavBean").resizable().frame(width: 26, height: 26).foregroundStyle(T.crema)
                    .rotationEffect(.radians(from * (1 - k) / (DesignTokens.grain / 2)))
                    .frame(width: DesignTokens.grain, height: DesignTokens.grain).contentShape(Circle())
            }
            .buttonStyle(.plain).offset(x: from * (1 - k)).opacity(fold.bean)
            .accessibilityHidden(!closed).accessibilityLabel("\(tab.title). Afficher la navigation")
        }
        .animation(nil, value: tab).allowsHitTesting(closed) // l'onglet change dans la même image que la page
    }
    /// Le milieu de l'onglet ouvert, depuis le milieu de la barre.
    private func place(_ cell: CGFloat) -> CGFloat {
        let edge = width / 2 - 6
        switch tab {
        case .home: return cell / 2 - edge
        case .map: return cell * 1.5 - edge
        case .passport: return edge - cell * 1.5
        case .shop: return edge - cell / 2
        }
    }

    private func tabs(_ fold: Fold) -> some View {
        row { t in
            Button { router.choose(t) } label: { mark(t).foregroundStyle(T.cobalt).opacity(fold.p > 0 && t == tab ? 0 : 1).contentShape(Rectangle()) } // sous la pilule : rien ne reste quand elle part
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(t == tab ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label { Text(t.title) } icon: { Image(Self.icons[t]!) } }
        }
        .opacity(fold.tabs)
        .accessibilityElement(children: .contain).accessibilityLabel("Onglets").modifier(TabBarTrait())
    }
    private func row<Item: View>(@ViewBuilder _ item: (AppTab) -> Item) -> some View {
        HStack(spacing: DesignTokens.stamp + T.s2) { // au milieu, la place du tampon, posé au-dessus
            HStack(spacing: 0) { item(.home); item(.map) }
            HStack(spacing: 0) { item(.passport); item(.shop) }
        }
        .padding(.horizontal, 6)
    }
    private func mark(_ t: AppTab) -> some View {
        VStack(spacing: 2) {
            Image(Self.icons[t]!).resizable().frame(width: 24, height: 24)
            Text(t.title).font(width < 360 ? .caption2.bold() : .caption.bold()).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, width < 360 ? 1 : 8) // petit écran : les quatre noms à la même taille
        }
        .frame(maxWidth: .infinity, minHeight: DesignTokens.grain)
    }

    /// Un disque Miel, plus haut que la barre : ni la forme, ni la couleur, ni la place d'un onglet. Il fond dans le grain quand elle se referme.
    private func stamp(_ fold: Fold) -> some View {
        Button { router.stampHere() } label: {
            ZStack { if router.waiting != nil { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") } else { Image("NavStamp").resizable().frame(width: 28, height: 28).foregroundStyle(T.cobalt) } }
                .frame(width: DesignTokens.stamp, height: DesignTokens.stamp)
                .background(Circle().fill(T.miel)).overlay(Circle().strokeBorder(T.cobalt, lineWidth: T.stroke)).contentShape(Circle())
        }
        .buttonStyle(StampPress())
        .allowsHitTesting(self.fold.open) // `self` : le trajet vrai, le fondu calme dessine toujours la barre posée
        .background { Color.clear.contentShape(Circle()).onTapGesture {}.accessibilityHidden(true) } // avant, le disque prend le doigt : ni enfoncé, ni passé à la page
        // Il descend dans la barre, à peine plus petit que le grain, et reste plein et jaune jusqu'à ce que le grain le couvre.
        .scaleEffect(1 - (1 - (DesignTokens.grain - 4) / DesignTokens.stamp) * fold.dive).offset(y: -DesignTokens.stampRise * (1 - fold.dive))
        .opacity(fold.p < 1 ? 1 : 0)
        .allowsHitTesting(!closed).accessibilityHidden(closed)
        .accessibilityLabel(cafe.map { "Tamponner \($0)" } ?? "Tamponner").accessibilityHint(cafe == nil ? "Choisis d’abord le café" : "")
        .accessibilityShowsLargeContentViewer { Label { Text("Tamponner") } icon: { Image("NavStamp") } }
    }
}

/// Donne à la barre son état de chaque image, plutôt que ses deux bouts.
private struct Folding: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View { content.environment(\.fold, Fold(p: p)) }
}
extension EnvironmentValues { @Entry fileprivate var fold = Fold(p: 0) }

/// Le tampon s'enfonce sous le doigt.
private struct StampPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !still ? 0.92 : 1).opacity(configuration.isPressed && still ? 0.7 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
}

/// VoiceOver annonce « onglet, 1 sur 4 » : le tampon, hors de ce groupe, reste un bouton.
private struct TabBarTrait: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) { content.accessibilityAddTraits(.isTabBar) } else { content }
    }
}
