import SwiftUI
import UIKit

// Le haut d'un écran : des autocollants découpés, posés sur la page. Rond, on appuie ; bords nets, on lit. Aucun bandeau, sauf le papier sous l'heure.
//
// Un écran poussé prend tout d'un coup : `.screenTop(title: "Mes bons") { … ses commandes … }`, et `.topTitle()` sur son grand titre.
// Une racine compose elle-même : `StatusPaper` par-dessus, et `TopActions` à 8 sous la zone sûre, à 16 du bord.
//
// Le retour. La barre du système est masquée : le bouton est à nous, avec son nom, son geste VoiceOver (deux doigts en Z) et sa largeur. Masquée, elle
// refuse le geste du bord gauche ; `EdgeBack` le rend. Un café ouvert par zoom (iOS 18) garde les gestes du système.

// MARK: L'autocollant découpé

/// Papier opaque, filet, marge de vinyle claire, ombre à plat. La marge le détache d'une photo, du papier et d'un aplat Cobalt.
struct CutSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var fill = T.crema
    func body(content: Content) -> some View {
        content
            .background { layers.allowsHitTesting(false).accessibilityHidden(true) }
            .overlay { shape.strokeBorder(T.cobalt, lineWidth: T.stroke).allowsHitTesting(false).accessibilityHidden(true) }
    }
    private var layers: some View {
        ZStack {
            shape.inset(by: -T.cut).fill(T.espresso.opacity(0.2)).offset(y: 2.5)
            shape.inset(by: -T.cut).fill(T.paperHi)
            shape.fill(fill)
        }
    }
}

extension View {
    /// Pour tout ce qui se touche et flotte : retour, commandes, fermeture, « me situer ». Jamais autour d'un contenu.
    func cutSurface<S: InsettableShape>(_ shape: S, fill: Color = T.crema) -> some View { modifier(CutSurface(shape: shape, fill: fill)) }
}

/// Une commande découpée se resserre d'une pièce sous le doigt, opaque : on lirait la photo au travers. Animations réduites : elle pâlit, sans bouger.
struct CutPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed && still ? 0.8 : 1).scaleEffect(configuration.isPressed && !still ? 0.96 : 1)
            .animation(Motion.touch, value: configuration.isPressed)
    }
}

// MARK: L'heure

/// Le papier sous l'heure, de la hauteur de la zone sûre, sans trait. À poser en `.overlay(alignment: .top)`, hors de tout `ignoresSafeArea`.
/// `tone` : l'aplat de la page monte jusqu'en haut ; `covered` : il a défilé, le papier Crema revient par-dessus.
struct StatusPaper: View {
    var tone = Tone.crema
    var covered = false
    @Environment(\.accessibilityReduceMotion) private var still
    /// Le ton sous l'heure : elle change quand le bord de l'aplat la croise, à l'aller comme au retour. Elle est tout en haut : son tour vient après l'en-tête (`HomePage`, 0,2 s).
    @State private var reached: Tone?
    /// Le ton posé pour de bon : jusque-là l'heure reste demandée sombre, sinon iOS la choisit seul, en retard, et la montre blanche sur Crema.
    @State private var settled: Tone?
    var body: some View {
        ZStack {
            Rideau(tone: tone, wait: 0.27, crosses: turn) { $0.ground }
            if tone != .crema { T.crema.modifier(Unveil(p: covered ? 1 : 0, from: .bottom)).animation(still ? nil : Motion.change, value: covered).transition(.identity) }
        }
        .ignoresSafeArea(edges: .top).frame(height: 0)
        .background { if tone == .cobalt || reached == .cobalt || settled == .cobalt { ClockInk(light: !covered && reached ?? tone == .cobalt) } }
        .task(id: tone) {
            if reached != nil, reached != tone, !still { do { try await Task.sleep(nanoseconds: 480_000_000) } catch { return } } // d'ordinaire, le bord l'a déjà croisée (`turn`)
            turn()
            do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
            settled = tone
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func turn() {
        guard reached != tone else { return }
        reached = tone
        if tone == .cobalt { settled = tone }
    }
}

/// Un plein écran posé par une page (`stickerPage`) la couvre, mais elle reste dans la fenêtre : tant qu'il est là, l'heure est à lui.
@MainActor final class ClockCover: ObservableObject {
    static let shared = ClockCover()
    @Published var up = false
}

/// L'heure en clair sur le Cobalt : en noir, elle n'y ferait que 2,6:1. Seulement pour l'onglet affiché, et pas sous un sticker qui se révèle, ni sous
/// un plein écran : le tampon, le bon au comptoir et le sticker sorti de la planche ont leur propre haut.
private struct ClockInk: View {
    let light: Bool
    @Environment(\.shellTab) private var tab
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var passport = AppRouter.shared.passport
    @ObservedObject private var shop = AppRouter.shared.shop
    @ObservedObject private var cover = ClockCover.shared
    /// Combien d'écrans dans la pile quand celui-ci est au-dessus. Dès qu'un autre le recouvre, il rend l'heure, sans attendre la fin de la poussée :
    /// en clair sur le papier Crema de l'écran qui arrive, elle ne se lisait plus.
    @State private var place: Int?
    /// L'aplat d'un sticker qui se révèle est monté jusqu'à l'heure : d'ici là, elle est encore sur le Cobalt.
    @State private var flooded = false
    @Environment(\.accessibilityReduceMotion) private var still
    private var depth: Int { tab.map { router.nav[$0].count } ?? 0 }
    /// Hors des onglets (`tab` nil), c'est le plein écran lui-même qui demande.
    private var covered: Bool {
        guard tab != nil else { return false }
        if case .stamp? = router.sheet { return true }
        return cover.up || shop.counter != nil
    }
    private var shown: Bool { (tab == nil || tab == router.nav.tab) && depth <= (place ?? depth) && !flooded && !covered }
    var body: some View {
        ClockAsk(light: shown ? light : nil).frame(width: 0, height: 0)
            .task(id: passport.revealing) {
                if passport.revealing, !still { do { try await Task.sleep(nanoseconds: 200_000_000) } catch { return } }
                flooded = passport.revealing
            }
            .onAppear { place = min(place ?? depth, depth) }
            .onChange(of: depth) { now in place = min(place ?? now, now) }
    }
}
/// `nil` : cet écran ne demande rien.
private struct ClockAsk: UIViewRepresentable {
    let light: Bool?
    func makeUIView(context: Context) -> Probe { let view = Probe(); view.isUserInteractionEnabled = false; return view }
    func updateUIView(_ view: Probe, context: Context) { view.light = light }
    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.light = nil }
    /// Sortie de la fenêtre (écran recouvert, retour), la demande tombe d'elle-même.
    final class Probe: UIView {
        var light: Bool? { didSet { if light != oldValue { tell() } } }
        override func didMoveToWindow() { super.didMoveToWindow(); tell() }
        private func tell() { LightClock.ask(self, window == nil ? nil : light) }
    }
}
/// La barre d'état suit la fenêtre du dessus, et SwiftUI ne sait la régler qu'avec la barre qu'on masque, ou en passant toute l'app en sombre.
/// D'où une fenêtre vide, sous celle de l'intro, qui ne prend ni le doigt ni VoiceOver, et n'existe que le temps d'un haut Cobalt.
@MainActor private enum LightClock {
    private static let askers = NSHashTable<UIView>.weakObjects(), bright = NSHashTable<UIView>.weakObjects()
    private static let root = Root()
    private static var window: UIWindow?
    private static let edge = IntroEdge()

    static func ask(_ view: UIView, _ light: Bool?) {
        if light == nil { askers.remove(view) } else { askers.add(view) }
        if light == true { bright.add(view) } else { bright.remove(view) }
        guard !askers.allObjects.isEmpty else { window?.isHidden = true; window = nil; return }
        root.light = !bright.allObjects.isEmpty
        guard window == nil, let scene = view.window?.windowScene else { return }
        let top = UIWindow(windowScene: scene)
        top.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 0.5)
        top.isUserInteractionEnabled = false
        top.accessibilityElementsHidden = true
        top.backgroundColor = .clear
        top.rootViewController = root
        top.isHidden = false // jamais `makeKey` : la fenêtre de l'app garde le clavier et les feuilles
        window = top
        edge.watch(scene)
    }
    /// L'intro a sa barre d'état, sombre sur Crema, et sa fenêtre passe devant : dès que son papier découvre l'heure, celle-ci prend le dessus.
    /// Lu image par image, le temps de l'intro seulement.
    @MainActor private final class IntroEdge: NSObject {
        private weak var scene: UIWindowScene?
        private var link: CADisplayLink?
        private var asleep: NSObjectProtocol?
        func watch(_ scene: UIWindowScene) {
            self.scene = scene
            // Au retour après une pause, l'intro rejoue par-dessus une page déjà Cobalt.
            if asleep == nil { asleep = NotificationCenter.default.addObserver(forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main) { [weak self] note in MainActor.assumeIsolated { if (note.object as? UIWindow)?.windowLevel == .normal + 1 { self?.start() } } } }
            start()
        }
        private func start() {
            guard link == nil, LaunchIntro.shared.isUp || scene?.windows.contains(where: { $0.windowLevel == .normal + 1 && !$0.isHidden }) == true else { return }
            level(0.5)
            link = CADisplayLink(target: self, selector: #selector(look)); link?.add(to: .main, forMode: .common)
        }
        @objc private func look() {
            guard scene?.windows.contains(where: { $0.windowLevel == .normal + 1 && !$0.isHidden }) == true else { return stop() }
            if LaunchIntro.shared.uncovered { level(1.5) }
        }
        private func stop() { link?.invalidate(); link = nil; level(0.5) }
        private func level(_ over: CGFloat) {
            let wanted = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + over)
            if let window = LightClock.window, window.windowLevel != wanted { window.windowLevel = wanted; window.rootViewController?.setNeedsStatusBarAppearanceUpdate() }
        }
    }
    private final class Root: UIViewController {
        var light = true { didSet { if light != oldValue { setNeedsStatusBarAppearanceUpdate() } } }
        override var preferredStatusBarStyle: UIStatusBarStyle { light ? .lightContent : .darkContent }
    }
}

// MARK: Les pièces

/// La flèche et le nom de l'écran d'avant. `p` : 0, la pastille ; 1, un rond de 44. La flèche ne bouge pas, le bord vient couper le nom.
struct BackPill: View {
    let title: String
    let p: Double
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    init(title: String, p: Double, act: @escaping () -> Void) { self.title = title; self.p = p; self.act = act }

    private static let lead: CGFloat = 11, gap: CGFloat = 7, longest: CGFloat = 130
    var body: some View {
        Button(action: act) {
            Shrink(p: p, least: T.tap) { face }.cutSurface(Capsule()).contentShape(Capsule())
        }
        .buttonStyle(CutPress())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(title == Previous.plain ? title : "\(Previous.plain), \(title)").accessibilityInputLabels([Previous.plain, title])
        .accessibilityShowsLargeContentViewer { Label(title, kit: .arrowLeft) }
    }
    private var face: some View {
        HStack(spacing: Self.gap) {
            KitIcon(.arrowLeft, size: 22).dynamicTypeSize(.large)
            Text(name).font(.subheadline.bold()).lineLimit(1).fixedSize().modifier(Unveil(p: 1 - p, from: .leading))
        }
        .foregroundStyle(T.cobalt).padding(.leading, Self.lead).padding(.trailing, T.s4).frame(height: T.tap)
    }
    /// Un nom trop long prendrait la place des commandes : « Retour » dit la même chose. VoiceOver garde le nom entier.
    private var name: String {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(size, .xxLarge)))
        let plain = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits), bold = UIFont.boldSystemFont(ofSize: plain.pointSize)
        return (title as NSString).size(withAttributes: [.font: bold]).width > Self.longest ? Previous.plain : title
    }
}

/// La largeur, de celle du contenu à `least`, sans jamais recomposer ce qu'il y a dedans.
private struct Shrink: Layout {
    var p: Double
    let least: CGFloat
    var animatableData: Double { get { p } set { p = newValue } }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let full = subviews.first?.sizeThatFits(.unspecified) else { return .zero }
        return CGSize(width: full.width + (least - full.width) * CGFloat(p), height: full.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }
}

/// Le titre compact : une plaque Cobalt à bords nets, qui descend de sous le papier de l'heure et y remonte.
struct TitlePlate: View {
    /// `scrolled` : quand le grand titre a quitté la page. `always` : un écran sans grand titre. `never` : l'écran a son propre en-tête (la fiche).
    enum When { case scrolled, always, never }
    let text: String
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    init(_ text: String, shown: Bool) { self.text = text; self.shown = shown }

    var body: some View {
        Text(text.poster).font(.bar).foregroundStyle(T.crema)
            .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 13).frame(minHeight: 34).cutSurface(Rectangle(), fill: T.cobalt)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .offset(y: shown ? 0 : -76) // plus que sa hauteur et sa marge : entière sous le papier, même sur un iPhone à bouton
            .animation(still ? nil : Motion.change, value: shown)
            .allowsHitTesting(false).accessibilityHidden(!shown).accessibilityLabel(text).accessibilityAddTraits(.isHeader)
    }
}

/// Les commandes du haut, dans une seule capsule. Chaque bouton fait 44 et dit son nom.
struct TopActions<Buttons: View>: View {
    private let buttons: Buttons
    /// Des boutons conditionnels peuvent tous manquer (invité, mois pas encore lu) : la capsule ne se dessine pas vide.
    @State private var none = false
    init(@ViewBuilder _ buttons: () -> Buttons) { self.buttons = buttons() }
    var body: some View {
        HStack(spacing: 0) { buttons }.buttonStyle(PressStyle()).foregroundStyle(T.cobalt)
            .background { GeometryReader { g in Color.clear.onAppear { none = g.size.width < 1 }.onChange(of: g.size.width) { none = $0 < 1 } }.accessibilityHidden(true) }
            .padding(.horizontal, 3).frame(minHeight: T.tap).fixedSize().cutSurface(Capsule())
            .dynamicTypeSize(...DynamicTypeSize.xxLarge).opacity(none ? 0 : 1)
            .accessibilityElement(children: .contain).accessibilityHidden(none)
    }
}

/// Fermer une feuille ou une image : la croix, découpée comme le reste.
struct CloseCut: View {
    let act: () -> Void
    init(act: @escaping () -> Void) { self.act = act }
    var body: some View {
        Button(action: act) {
            CloseFace().contentShape(Circle())
        }
        .buttonStyle(CutPress()).dynamicTypeSize(.large).accessibilityLabel("Fermer")
    }
}
/// Inactive pendant un envoi, elle reste opaque, comme un bouton inactif de la maison. L'écran n'a que `.disabled` à poser.
private struct CloseFace: View {
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        KitIcon(.close, size: 22).foregroundStyle(enabled ? T.cobalt : T.muted).frame(width: T.tap, height: T.tap).cutSurface(Circle(), fill: enabled ? T.crema : T.paperLo)
    }
}

// MARK: L'écran d'avant

/// Ce que dit la pastille : l'onglet, le café, la liste.
enum Previous {
    static let plain = "Retour"
    /// Le nom de l'écran juste sous celui du dessus. À lire à l'arrivée : la pile change ensuite, le nom non (`screenTop(title:)` s'en charge).
    @MainActor static func title(_ router: AppRouter) -> String {
        let path = router.nav.path
        guard path.count > 1 else { return router.nav.tab.title }
        return name(path[path.count - 2], router)
    }
    /// Le nom de l'écran sous celui qui est à cette place dans sa pile (0 : la racine). Sûr aussi quand la pile est arrivée d'un bloc (reprise, lien reçu) :
    /// l'écran du dessous naît alors pendant le retour, et « celui sous le dernier », ce serait lui-même.
    @MainActor static func title(_ router: AppRouter, at depth: Int, in tab: AppTab?) -> String {
        guard let tab else { return plain }
        guard depth > 1 else { return tab.title }
        let path = router.nav[tab]
        return path.indices.contains(depth - 2) ? name(path[depth - 2], router) : plain
    }
    @MainActor private static func name(_ screen: Screen, _ router: AppRouter) -> String {
        let name = screen.backName(router)
        return name.isEmpty ? plain : name
    }
}

private extension Screen {
    /// Court, et sans nom de membre. Vide : « Retour ».
    @MainActor func backName(_ router: AppRouter) -> String {
        switch self {
        case .cafe(let route): router.cafe(route)?.shortName ?? ""
        case .list(let list): list.title
        case .catalogue: "Les cafés"
        case .web: ""
        case .me(let screen): screen.backName
        case .passport(let screen): screen.backName
        case .shop(.bons): "Mes bons"
        case .shop(.bon): "Mon bon"
        case .club(let screen): screen.backName
        }
    }
}
private extension MeScreen {
    var backName: String {
        switch self {
        case .me: "Moi"
        case .friends: "Mes amis"
        case .contributions: "Contributions"
        case .settings: "Réglages"
        case .toVisit: "À visiter"
        case .woffees: "Portefeuille"
        case .help: "Aide et infos"
        case .identity: "Pseudo et nom"
        case .crowns: "Couronnes"
        case .blocked: "Bloqués"
        case .reminders: "Rappels"
        case .erase: ""
        }
    }
}
private extension PassportScreen {
    var backName: String {
        switch self {
        case .journal: "Mon journal"
        case .board: "Ma planche"
        case .month: "Mes manies"
        case .year: "Mon année"
        case .document: "Mon document"
        case .fill: ""
        case .city: "Mon passeport"
        }
    }
}
private extension ClubScreen {
    var backName: String {
        switch self {
        case .member: "Profil"
        case .ranking: "Classement"
        case .text(let page, _): page.bar
        case .city: "Guide"
        case .theme: "Sélection"
        case .openDay: "Ouverts"
        case .owner: "Espace gérant"
        case .managed: "Ma fiche"
        case .claim: ""
        case .queue: "Gestion"
        case .proposal: "Proposition"
        case .decisions: "Historique"
        }
    }
}

// MARK: Le haut d'un écran

extension EnvironmentValues {
    /// L'écran est arrivé en zoom depuis une photo (`PhotoZoom`) : ses gestes de retour sont ceux du système.
    @Entry var zoomedIn = false
}

extension View {
    /// Le haut d'un écran, à poser autour de son défilement. La barre du système s'efface ; le contenu garde 64 libres sous l'heure.
    /// - `back` : le nom de l'écran d'avant, lu une fois. nil : pas de retour (une racine, une feuille).
    /// - `tone` : l'aplat monte jusqu'en haut. L'écran le dessine dès la zone sûre, sous les commandes : la place de 64 est alors à lui.
    /// - `room` : pour choisir soi-même (la photo de la fiche commence sous l'heure : `false`).
    /// - `leave` : un retour à soi (`flight.back(route) { … }`, avant iOS 18). Sinon, l'écran se dépile.
    func screenTop(back: String?, title: String, tone: Tone? = nil, plate: TitlePlate.When = .scrolled, room: Bool? = nil, leave: (() -> Void)? = nil) -> some View {
        screenTop(back: back, title: title, tone: tone, plate: plate, room: room, leave: leave) { EmptyView() }
    }
    func screenTop<Buttons: View>(back: String?, title: String, tone: Tone? = nil, plate: TitlePlate.When = .scrolled, room: Bool? = nil, leave: (() -> Void)? = nil, @ViewBuilder actions: () -> Buttons) -> some View {
        modifier(ScreenTop(back: back, reads: false, title: title, tone: tone, plate: plate, room: room ?? (tone == nil), leave: leave, actions: actions()))
    }
    /// Un écran poussé dans un onglet : le nom d'avant se lit tout seul dans la pile. Dans une feuille qui a sa propre pile, passer `back`.
    @MainActor func screenTop(title: String, tone: Tone? = nil, plate: TitlePlate.When = .scrolled, room: Bool? = nil, leave: (() -> Void)? = nil) -> some View {
        screenTop(title: title, tone: tone, plate: plate, room: room, leave: leave) { EmptyView() }
    }
    @MainActor func screenTop<Buttons: View>(title: String, tone: Tone? = nil, plate: TitlePlate.When = .scrolled, room: Bool? = nil, leave: (() -> Void)? = nil, @ViewBuilder actions: () -> Buttons) -> some View {
        modifier(ScreenTop(back: Previous.title(.shared), reads: true, title: title, tone: tone, plate: plate, room: room ?? (tone == nil), leave: leave, actions: actions()))
    }
    /// Sur le grand titre de la page : quand il passe sous les commandes, la plaque descend. Un seul par écran.
    func topTitle() -> some View {
        background { GeometryReader { g in Color.clear.preference(key: TitlePast.self, value: g.frame(in: .named(TopSpace.name)).maxY < TopSpace.row) }.accessibilityHidden(true) }
    }
}

private enum TopSpace {
    static let name = "haut", above: CGFloat = 8, room: CGFloat = 64
    /// Le bas des commandes, sous la zone sûre.
    static let row = above + T.tap
}
/// nil : le titre n'est pas (ou plus) dans la page.
private struct TitlePast: PreferenceKey {
    static var defaultValue: Bool? { nil }
    static func reduce(value: inout Bool?, nextValue: () -> Bool?) { if let next = nextValue() { value = value == true || next } }
}

private struct ScreenTop<Buttons: View>: ViewModifier {
    /// Le nom lu à l'arrivée : la pile qui s'allonge ensuite ne le change pas.
    @State private var back: String?
    /// Le nom se relit une fois, quand l'écran sait à quelle place il est.
    let reads: Bool
    let title: String, tone: Tone?, plate: TitlePlate.When, room: Bool, leave: (() -> Void)?, actions: Buttons
    @State private var past = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.zoomedIn) private var zoomed
    @Environment(\.shellTab) private var tab

    init(back: String?, reads: Bool, title: String, tone: Tone?, plate: TitlePlate.When, room: Bool, leave: (() -> Void)?, actions: Buttons) {
        _back = State(initialValue: back)
        self.reads = reads; self.title = title; self.tone = tone; self.plate = plate; self.room = room; self.leave = leave; self.actions = actions
    }

    func body(content: Content) -> some View {
        page(content)
            .overlay(alignment: .top) { TopRow(dock: AppRouter.shared.dock, back: back, title: title, plate: plate, past: past, go: go, actions: actions) }
            .overlay(alignment: .top) { StatusPaper(tone: tone ?? .crema, covered: past) }
            .background { if back != nil { EdgeProbe(zoomed: zoomed, placed: placed).frame(width: 0, height: 0).accessibilityHidden(true) } }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .navigationBar)
            .modifier(Escape(act: back == nil ? nil : go)) // autour de tout : le doigt de VoiceOver peut être sur les commandes
    }
    private func placed(_ depth: Int) {
        guard reads else { return }
        let name = Previous.title(.shared, at: depth, in: tab)
        if name != back { back = name }
    }
    private func page(_ content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: room ? TopSpace.room : 0).allowsHitTesting(false).accessibilityHidden(true) }
            .modifier(HardEdge())
            .coordinateSpace(name: TopSpace.name)
            .onPreferenceChange(TitlePast.self) { if let now = $0, now != past { past = now } } // nil : une page paresseuse l'a rangé, il reste où il était
    }
    private func go() { if let leave { leave() } else { dismiss() } }
}

/// iOS 26 floute le haut de ce qui défile : ici, le papier coupe net.
private struct HardEdge: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 26.0, *) { content.scrollEdgeEffectHidden(true, for: .top) } else { content } }
}
/// Deux doigts en Z : le retour de VoiceOver, que la barre masquée ne donne plus.
private struct Escape: ViewModifier {
    let act: (() -> Void)?
    func body(content: Content) -> some View { if let act { content.accessibilityAction(.escape, act) } else { content } }
}

/// La rangée suit le grain : elle seule observe la barre, jamais l'écran.
private struct TopCompactKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Vrai sur la fiche, dont la photo passe sous les commandes : le retour se range en rond pour ne pas couvrir l'enseigne. À poser après `screenTop`.
    var topCompact: Bool { get { self[TopCompactKey.self] } set { self[TopCompactKey.self] = newValue } }
}

private struct TopRow<Buttons: View>: View {
    @ObservedObject var dock: Dock
    let back: String?, title: String, plate: TitlePlate.When, past: Bool, go: () -> Void, actions: Buttons
    /// La largeur des commandes : la plaque s'arrête avant.
    @State private var taken: CGFloat = 0
    @Environment(\.shellTab) private var tab
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.topCompact) private var compact

    private var named: Bool { plate == .always || (plate == .scrolled && past) }
    /// Ronde à côté de la plaque, avec le grain, sur un écran de 320 et en très grand texte.
    private var round: Bool { named || compact || (tab != nil && dock.collapsed) || size.isAccessibilitySize || UIScreen.main.bounds.width < 340 }
    private var bare: Bool { Buttons.self == EmptyView.self }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if plate != .never { plaque }
            HStack(spacing: 0) {
                if let back { BackPill(title: back, p: round ? 1 : 0, act: go).animation(still ? nil : Motion.morph, value: round) }
                Spacer(minLength: T.s2)
                if !bare { TopActions { actions }.background { width } }
            }
        }
        .padding(.horizontal, T.s4).padding(.top, TopSpace.above)
        .accessibilityElement(children: .contain).accessibilitySortPriority(1) // lue avant la page, comme la barre du système
    }
    private var plaque: some View {
        TitlePlate(title, shown: named).accessibilityHidden(plate != .always) // le grand titre est déjà lu dans la page
            .padding(.top, 5).padding(.leading, back == nil ? 0 : T.tap + 11).padding(.trailing, bare ? 0 : taken + 11)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var width: some View {
        GeometryReader { g in Color.clear.onAppear { taken = g.size.width }.onChange(of: g.size.width) { taken = $0 } }.accessibilityHidden(true)
    }
}

// MARK: Le geste du bord gauche

/// Un repère dans l'écran, pour trouver sa pile.
private struct EdgeProbe: UIViewRepresentable {
    let zoomed: Bool
    /// La place de l'écran dans sa pile, dite une fois.
    let placed: (Int) -> Void
    func makeUIView(context: Context) -> Probe { let view = Probe(); view.isUserInteractionEnabled = false; return view }
    func updateUIView(_ view: Probe, context: Context) { view.zoomed = zoomed; view.placed = placed; view.hold() }
    final class Probe: UIView {
        var zoomed = false
        var placed: (Int) -> Void = { _ in }
        private var depth: Int?
        override func didMoveToWindow() { super.didMoveToWindow(); hold() }
        func hold() {
            guard window != nil, let now = EdgeBack.hold(self, zoomed: zoomed), now != depth else { return }
            depth = now
            DispatchQueue.main.async { [weak self] in self?.placed(now) } // hors du rendu en cours : SwiftUI refuse d'y changer un état
        }
    }
}

/// `interactivePopGestureRecognizer` est public, et son délégué aussi : celui du système dit non dès que la barre est masquée, le nôtre dit oui tant
/// qu'il y a un écran dessous et que rien ne bouge déjà (à la racine ou en pleine transition, la pile resterait figée).
/// Un écran arrivé en zoom rend la main au système : le zoom a ses propres gestes, bord gauche compris, que la barre masquée ne coupe pas.
@MainActor private final class EdgeBack: NSObject, UIGestureRecognizerDelegate {
    private static let held = NSMapTable<UINavigationController, EdgeBack>.weakToStrongObjects()
    private weak var stack: UINavigationController?
    private weak var system: UIGestureRecognizerDelegate?
    private let zooms = NSHashTable<UIViewController>.weakObjects()

    /// Tient le geste de la pile où vit cette vue, et rend la place de son écran (0 : la racine).
    static func hold(_ view: UIView, zoomed: Bool) -> Int? {
        let chain = Array(sequence(first: view as UIResponder, next: { $0.next }))
        guard let stack = chain.lazy.compactMap({ $0 as? UINavigationController }).first, let gesture = stack.interactivePopGestureRecognizer else { return nil }
        let own = held.object(forKey: stack) ?? EdgeBack()
        held.setObject(own, forKey: stack)
        own.stack = stack
        if gesture.delegate !== own { own.system = gesture.delegate; gesture.delegate = own }
        if !gesture.isEnabled { gesture.isEnabled = true }
        guard let screen = chain.lazy.compactMap({ $0 as? UIViewController }).first(where: { stack.viewControllers.contains($0) }) else { return nil }
        if zoomed { own.zooms.add(screen) } else { own.zooms.remove(screen) }
        return stack.viewControllers.firstIndex(of: screen)
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let stack, let top = stack.topViewController, stack.viewControllers.count > 1, stack.transitionCoordinator == nil else { return false }
        return zoomed(top) ? system?.gestureRecognizerShouldBegin?(gesture) ?? false : true
    }
    private func zoomed(_ screen: UIViewController) -> Bool {
        if zooms.contains(screen) { return true }
        if #available(iOS 18.0, *) { return screen.preferredTransition != nil } else { return false }
    }
    /// Au bord, le retour passe avant une galerie ou une rangée qui glisse. Ailleurs il échoue aussitôt, et ne retient personne.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        gesture is UIScreenEdgePanGestureRecognizer && other is UIPanGestureRecognizer && other.view is UIScrollView
    }
}

#if DEBUG
/// Une vraie pile, pour l'essai du retour : au bord gauche lentement, repris à mi-course, puis à la racine, puis avec VoiceOver.
struct AmeChromeDemo: View {
    @State private var path: [Int] = []
    @Namespace private var space
    private let tones: [Tone?] = [nil, .cobalt, .miel, .praline]

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: T.s4) {
                Button("Pousser un écran") { path.append(1) }.buttonStyle(ActStyle(main: true))
                Button { path.append(100) } label: { zoomSource }.buttonStyle(PressStyle())
            }
            .padding(T.s4).frame(maxWidth: .infinity, maxHeight: .infinity).background(T.crema.ignoresSafeArea())
            .screenTop(back: nil, title: "Racine", plate: .never) { button(.bookmark, "À visiter"); button(.profile, "Moi") }
            .navigationDestination(for: Int.self) { n in if n >= 100 { zoomTarget(n) } else { page(n) } }
        }
    }
    private func button(_ icon: KitIcon.Name, _ name: String) -> some View {
        Button {} label: { KitIcon(icon, size: 24).frame(width: T.tap, height: T.tap) }.accessibilityLabel(name)
    }
    private func page(_ n: Int) -> some View {
        let tone = tones[n % tones.count]
        return ScrollView {
            VStack(alignment: .leading, spacing: T.s4) {
                PosterText(text: "Écran \(n)", font: .poster).topTitle().foregroundStyle((tone ?? .crema).ink)
                    .padding(.top, tone == nil ? 0 : 70).padding(.bottom, T.s5).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).background((tone ?? .crema).ground)
                Button("Encore un") { path.append(n + 1) }.buttonStyle(ActStyle()).padding(.horizontal, T.s4)
                ForEach(0..<30, id: \.self) { Text("Ligne \($0)").padding(.horizontal, T.s4) }
            }
        }
        .background(T.crema.ignoresSafeArea())
        .screenTop(back: n == 1 ? "Racine" : "Écran \(n - 1)", title: "Écran \(n)", tone: tone) { button(.share, "Partager") }
    }
    private var zoomSource: some View {
        let tile = T.miel.frame(height: 160).overlay(Text("Ouvrir en zoom").font(.section))
        return Group { if #available(iOS 18.0, *) { tile.matchedTransitionSource(id: "zoom", in: space) } else { tile } }
    }
    @ViewBuilder private func zoomTarget(_ n: Int) -> some View {
        if #available(iOS 18.0, *) { page(n).environment(\.zoomedIn, true).navigationTransition(.zoom(sourceID: "zoom", in: space)) } else { page(n) }
    }
}

#Preview("Chrome") { AmeChromeDemo() }
#endif
