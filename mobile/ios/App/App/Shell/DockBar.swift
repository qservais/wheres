import SwiftUI

/// La barre basse : quatre onglets, et entre Carte et Passeport le tampon, une action. Quand on descend, la pilule se referme en grain Cobalt,
/// l'emblème de la maison ; elle se rouvre quand on remonte ou qu'on le touche. Une seule surface change de largeur et de couleur du début à la
/// fin : interrompue, elle repart d'où elle est.
struct DockBar: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var dock: Dock
    let tab: AppTab
    /// Le café de la fiche affichée : le tampon est le sien.
    let cafe: String?
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var pill
    @State private var width: CGFloat = 0

    private static let icons: [AppTab: String] = [.home: "NavExplore", .map: "NavMap", .passport: "NavPassport", .shop: "NavShop"]
    private var closed: Bool { dock.collapsed }
    private var height: CGFloat { DesignTokens.tabbarH }

    var body: some View {
        ZStack(alignment: .bottom) {
            if !dock.typing { slab.transition(.opacity) }
            chrome
        }
        .animation(Motion.change, value: dock.typing)
    }

    private var chrome: some View {
        VStack(spacing: T.s2) {
            if let notice = dock.notice ?? router.waiting {
                Notice(text: notice).transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            if !dock.typing { bar.transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity)) }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.change, value: dock.notice).animation(Motion.change, value: router.waiting)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // comme une barre d'onglets du système : au-delà, la loupe de contenu (appui long)
    }

    /// Là où la lecture s'arrête : une tranche de papier, coupée net, jusqu'au bord de l'écran. Elle descend avec le grain et rend cette hauteur à la
    /// page ; la page, elle, ne bouge pas. Un doigt posé dessus ne touche rien de ce qu'elle couvre.
    private var slab: some View {
        T.crema.frame(height: DesignTokens.dockRoom).background(T.crema).contentShape(Rectangle())
            .overlay(alignment: .top) { if !dock.footed(tab) { PaperEdge() } }
            .offset(y: closed ? DesignTokens.dockRoom - (T.s1 - sink + DesignTokens.grain + T.s2) : 0)
            .id(still && closed).transition(.opacity)
            .animation(still ? Motion.change : Motion.morph, value: closed)
            .accessibilityHidden(true)
    }
    /// Le grain se pose un peu plus bas que la barre, au-dessus de l'indicateur d'accueil. Sans indicateur, il n'y a pas où descendre.
    private var sink: CGFloat { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first.map { $0.safeAreaInsets.bottom > 0 ? DesignTokens.grainSink : 0 } ?? 0 }

    private var bar: some View {
        ZStack(alignment: .bottom) {
            surface.offset(y: closed ? sink : 0)
            stamp.accessibilitySortPriority(-1) // posé sur la barre, jamais dans son verre ; dernier lu, donc au-dessus pour le doigt de VoiceOver
        }
        .frame(maxWidth: DesignTokens.dockMax)
        .accessibilityElement(children: .contain).accessibilitySortPriority(-1) // d'une pièce, lue après l'écran comme une barre du système
        .background { GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { width = $0 } } }
        .padding(.horizontal, T.s3).padding(.bottom, T.s1)
        // Réduire les animations : la pilule et le grain se relaient sur place, sans se déplacer ni changer de taille.
        .animation(still ? Motion.change : Motion.morph, value: closed)
        .animation(still ? nil : Motion.morph, value: tab)
    }

    private var surface: some View {
        ZStack {
            // Les onglets gardent leur largeur : la surface se referme dessus comme un iris, ils ne s'écrasent pas.
            tabs.frame(width: max(0, width)).opacity(closed ? 0 : 1).scaleEffect(closed && !still ? 0.86 : 1)
                .allowsHitTesting(!closed).accessibilityHidden(closed)
            bean
        }
        .frame(width: closed ? DesignTokens.grain : width > 0 ? width : nil, height: closed ? DesignTokens.grain : height)
        .clipShape(Capsule())
        .commandSurface(Capsule(), tint: closed ? T.cobalt : nil)
        .contentShape(Capsule())
    }

    /// Le grain roule en place pendant que la barre se referme.
    private var bean: some View {
        Button { Haptic.choice(); dock.open() } label: {
            Image("NavBean").resizable().frame(width: 26, height: 26).foregroundStyle(T.crema)
                .rotationEffect(.degrees(closed || still ? 0 : -140)).scaleEffect(closed || still ? 1 : 0.4)
                .frame(width: DesignTokens.grain, height: DesignTokens.grain).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(closed ? 1 : 0).allowsHitTesting(closed).accessibilityHidden(!closed)
        .accessibilityLabel("\(tab.title). Afficher la navigation")
    }

    private var tabs: some View {
        HStack(spacing: DesignTokens.stamp + T.s2) { // au milieu, la place du tampon, posé au-dessus
            HStack(spacing: 0) { item(.home); item(.map) }
            HStack(spacing: 0) { item(.passport); item(.shop) }
        }
        .padding(.horizontal, 6)
        .accessibilityElement(children: .contain).accessibilityLabel("Onglets").modifier(TabBarTrait())
    }

    private func item(_ t: AppTab) -> some View {
        Button { router.choose(t) } label: {
            VStack(spacing: 2) {
                Image(Self.icons[t]!).resizable().frame(width: 24, height: 24)
                Text(t.title).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, width < 360 ? 4 : 8)
            }
            .foregroundStyle(t == tab ? T.crema : T.cobalt)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background { if t == tab { Capsule().fill(T.cobalt).matchedGeometryEffect(id: "pastille", in: pill).padding(.horizontal, width < 360 ? -4 : 0) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityAddTraits(t == tab ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label { Text(t.title) } icon: { Image(Self.icons[t]!) } }
    }

    /// Un disque Miel, plus haut que la barre : ni la forme, ni la couleur, ni la place d'un onglet. Il fond dans le grain quand elle se referme.
    private var stamp: some View {
        Button { router.stampHere() } label: {
            ZStack { if router.waiting != nil { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") } else { Image("NavStamp").resizable().frame(width: 28, height: 28).foregroundStyle(T.cobalt) } }
                .frame(width: DesignTokens.stamp, height: DesignTokens.stamp)
                .background(Circle().fill(T.miel)).overlay(Circle().strokeBorder(T.cobalt, lineWidth: T.stroke)).contentShape(Circle())
        }
        .buttonStyle(StampPress())
        .offset(y: closed && !still ? 0 : -DesignTokens.stampRise).scaleEffect(closed && !still ? 0.3 : 1).opacity(closed ? 0 : 1)
        .allowsHitTesting(!closed).accessibilityHidden(closed)
        .accessibilityLabel(cafe.map { "Tamponner \($0)" } ?? "Tamponner").accessibilityHint(cafe == nil ? "Choisis d’abord le café" : "")
        .accessibilityShowsLargeContentViewer { Label { Text("Tamponner") } icon: { Image("NavStamp") } }
    }
}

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
