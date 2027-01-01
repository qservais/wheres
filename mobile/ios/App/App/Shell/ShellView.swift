import SwiftUI

/// La V3 : quatre onglets, une pile chacun, une barre.
///
/// Les piles sont gardées vivantes dans une ZStack plutôt que dans une TabView à barre masquée : masquer la barre du système est un réglage que
/// chaque écran poussé doit répéter (elle réapparaît sinon, selon la version d'iOS), et la nôtre doit rester seule, d'une pièce, pendant les
/// transitions, pour se changer en grain. Un onglet naît à sa première visite et ne se détruit plus : sa pile, ses filtres et sa position
/// restent là ; `Resume` les rend après un arrêt.
struct ShellView: View {
    @ObservedObject private var router = AppRouter.shared
    @State private var rows = RowTracker()
    @State private var restored = false
    /// Le tampon demandé d'emblée prend tout l'écran. Choisi dans « Où es-tu ? », il garde la feuille déjà ouverte : son contenu change sur place.
    /// Décidé à l'ouverture, et jusqu'à la suivante : une présentation ne se change pas en l'autre.
    @State private var whole = false
    /// La zone de l'indicateur d'accueil, lue une fois : interrogée pendant le rendu, la fenêtre fige la barre. D'ici là, celle de presque tous les iPhone.
    @State private var floor: CGFloat = 34
    @Environment(\.scenePhase) private var phase

    /// Cette coquille a la barre qui dessine les actions d'un écran : ils les lui envoient (actionFooter).

    #if DEBUG
    static func asked(_ key: String) -> CGFloat { UserDefaults.standard.object(forKey: key) == nil ? .infinity : UserDefaults.standard.double(forKey: key) }
    #endif
    /// Un écran court (iPhone SE) : le seul test de l'app, pour que toutes les pages se resserrent au même endroit.
    static var short: Bool {
        #if DEBUG
        min(UIScreen.main.bounds.height, asked("WCHeight")) < 700
        #else
        UIScreen.main.bounds.height < 700
        #endif
    }

    /// La largeur où l'app se dessine.
    private static var width: CGFloat {
        #if DEBUG
        min(UIScreen.main.bounds.width, asked("WCWidth"))
        #else
        UIScreen.main.bounds.width
        #endif
    }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if router.opened.contains(tab) {
                    let on = tab == router.nav.tab
                    TabStack(tab: tab, path: $router.nav[tab], rows: rows)
                        .animation(nil, value: on) // l'écran change dans l'image du toucher ; seule la pastille voyage
                        .opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on) // sans zIndex : il ôtait à VoiceOver les boutons de la barre du haut
                }
            }
        }
        .overlay(alignment: .bottom) { DockBar(router: router, dock: router.dock, tab: router.nav.tab, cafe: router.path.last?.cafe.flatMap(router.cafe)?.shortName, floor: floor) }
        .environment(\.dockFloor, floor)
        .environment(\.dockCrest, DockMetrics(screen: Self.width, home: floor > 0).crest)
        .overlay { RevealLayer(model: router.passport, active: router.nav.tab == .passport && router.nav.page == nil && router.sheet == nil) }
        #if DEBUG
        .frame(maxWidth: Self.asked("WCWidth"), maxHeight: Self.asked("WCHeight")).frame(maxHeight: .infinity, alignment: .top) // un écran plus petit que celui du simulateur
        #endif
        .tint(T.cobalt)
        .modifier(CounterCover(model: router.shop, router: router))
        .onReceive(router.$sheet) { next in // avant que `router.sheet` change : seule une ouverture décide
            guard router.sheet == nil, let next else { return }
            switch next { case .stamp, .login: whole = true; default: whole = false } // deux affiches : jusqu'en haut de l'écran
        }
        .fullScreenCover(item: shown(whole: true), onDismiss: { router.uncovered(Covers.sheet) }) { page($0, whole: true) }
        .sheet(item: shown(whole: false), onDismiss: { router.uncovered(Covers.sheet) }) { page($0, whole: false) }
        .environmentObject(router)
        #if DEBUG
        .overlay { if UserDefaults.standard.bool(forKey: "WCKit") { KitGallery() } }
        .overlay { if let piece = UserDefaults.standard.string(forKey: "WCAme") { AmeGalerie(piece: piece) } }
        .overlay { SurfacesReglages() }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in withAnimation(Self.pace(note)) { router.dock.keyboard(up: true, inSheet: router.sheet != nil || AppRouter.typingInSheet) } } // une feuille posée par un écran compte aussi
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in withAnimation(Self.pace(note)) { router.dock.keyboard(up: false, inSheet: false) } }
        .onAppear {
            guard !restored else { return }
            restored = true
            let bottom = Dock.safeBottom
            if bottom != floor { floor = bottom }
            rows.restore = router.restore()
            router.watchNetwork()
            AppRouter.dropExport()
            StickerSending.drop()
        }
        .task { await router.watchApple() }
        .background(VisitsKeeper(passport: router.passport, router: router, asked: router.filter.tags.contains(Envies.unvisited)))
        .onChange(of: phase) { now in // iOS 16 : la forme à un paramètre est la seule disponible
            if now == .active { router.activeAt = Date(); router.passport.outdated(); router.reminders.keep(); router.tidyExport(); router.login.recheck() } else { router.keep(top: router.store.cafes.isEmpty ? nil : rows.note()) }
        }
        .onReceive(router.$nav) { _ in rows.note() } // avant que l'écran change : ensuite Accueil n'est plus dans la fenêtre
        .onReceive(router.store.$phase) { if $0 != .loading { LaunchIntro.shared.ready() } }
        .task {
            // La webview se crée après la liste : sa mise en route occupe le fil principal et retarderait la première image. Une page du site
            // déjà demandée (reprise, lien) l'a créée elle-même.
            // Un membre sans copie du jour : sa une passe par elle, elle se crée dès l'intro partie.
            if !router.accueil.expected { try? await Task.sleep(nanoseconds: 1_500_000_000) }
            if LaunchIntro.shared.isUp { // elle figeait la sortie de l'intro, puis le trait de feutre du titre
                while LaunchIntro.shared.isUp { try? await Task.sleep(nanoseconds: 100_000_000) }
                if !router.accueil.expected { try? await Task.sleep(nanoseconds: 800_000_000) }
            }
            Perf.mark("web-create")
            router.web.loadViewIfNeeded()
            Perf.mark("web-created")
            await router.checkApple()
        }
    }
}

extension ShellView {
    /// La feuille du routeur, pour celle des deux présentations qui la montre.
    private func shown(whole mine: Bool) -> Binding<AppRouter.Sheet?> {
        Binding(get: { whole == mine ? router.sheet : nil }, set: { if whole == mine { router.sheet = $0 } })
    }
    private func page(_ sheet: AppRouter.Sheet, whole: Bool) -> some View {
        ZStack {
            Group {
                switch sheet {
                case .stamp(let cafe, let day, _): StampSheet(cafe: cafe, before: day, whole: whole)
                case .nearby(let near): NearbySheet(near: near)
                case .choose: CafePicker(store: router.store)
                case .cities: VillesSheet(model: router.accueil)
                case .filters: FilterSheet(store: router.store, filter: $router.filter)
                case .exchange(let id): ExchangeSheet(id: id, model: router.shop)
                case .login(let turn): LoginSheet(model: router.login, turn: turn, whole: whole)
                case .write(let what): WriteSheet(what: what, model: router.write)
                }
            }
            .id(sheet.what).transition(.relay)
        }
        .animation(Motion.change, value: sheet.what)
        .onChange(of: sheet.what) { _ in UIAccessibility.post(notification: .screenChanged, argument: nil) }
        .environmentObject(router)
        .onAppear { router.covers.opened(Covers.sheet) }
    }

    /// Le clavier emporte l'action de l'écran ; la place de la barre part d'abord, en moitié moins de temps : elle ne monte pas trop haut pour redescendre.
    fileprivate static func pace(_ note: Notification) -> Animation { .linear(duration: (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? DesignTokens.tChange) / 2) }
}

/// Une feuille qui en remplace une autre à la même place : la nouvelle monte, d'un bord net, sur ce qui reste de l'ancienne. Jamais un trou entre les deux.
private struct Relay: ViewModifier {
    let p: Double
    let from: Edge
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View { content.modifier(Unveil(p: still ? 1 : p, from: from, bleed: 60)).opacity(still ? p : 1) } // `bleed` : jusque sous l'indicateur d'accueil
}
private extension AnyTransition {
    static var relay: AnyTransition {
        .asymmetric(insertion: .modifier(active: Relay(p: 0, from: .bottom), identity: Relay(p: 1, from: .bottom)),
                    removal: .modifier(active: Relay(p: 0, from: .top), identity: Relay(p: 1, from: .top)))
    }
}

// MARK: Un plein écran qui se ferme comme une feuille

extension View {
    /// Tirée vers le bas depuis le haut de la page, ou par le geste d'échappement de VoiceOver, elle se ferme. `locked` : rien ne la ferme.
    /// Présentée en feuille, elle garde le geste du système. À poser avant l'aplat, qui ne bouge pas : sous un plein écran, iOS ne garde rien à montrer.
    func pullsDown(locked: Bool = false) -> some View { modifier(PullDown(locked: locked)) }
}
private struct PullDown: ViewModifier {
    let locked: Bool
    @State private var pull: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.offset(y: pull)
            .background { PullProbe(locked: locked, pulled: pulled).accessibilityHidden(true) }
            .accessibilityAction(.escape) { if !locked { dismiss() } }
    }
    /// De combien, puis la vitesse quand le doigt se lève. Les seuils de la photo en grand (Galerie.swift).
    private func pulled(_ y: CGFloat, _ speed: CGFloat?) {
        guard let speed else { pull = max(0, y); return }
        if !locked, speed > 900 || y > 120 && speed >= 0 { dismiss() } else { withAnimation(still ? nil : Motion.morph) { pull = 0 } }
    }
}
/// Le geste est posé sur la page présentée, pas dans SwiftUI : lui seul sait si ce qui défile sous le doigt est tout en haut, et passer après.
private struct PullProbe: UIViewRepresentable {
    let locked: Bool
    let pulled: (CGFloat, CGFloat?) -> Void
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) { view.locked = locked; view.pulled = pulled }
    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.hold(nil) }

    final class Probe: UIView, UIGestureRecognizerDelegate {
        var locked = false
        var pulled: (CGFloat, CGFloat?) -> Void = { _, _ in }
        private let tug = UIPanGestureRecognizer()
        private weak var page: UIViewController?
        private weak var roll: UIScrollView?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            tug.maximumNumberOfTouches = 1
            tug.delegate = self
            tug.addTarget(self, action: #selector(tugged))
        }
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return hold(nil) }
            var host = sequence(first: self as UIResponder, next: { $0.next }).first { $0 is UIViewController } as? UIViewController
            while let up = host?.parent { host = up }
            hold(host)
        }
        func hold(_ host: UIViewController?) {
            guard host !== page || host == nil else { return }
            tug.view?.removeGestureRecognizer(tug)
            page = host
            host?.view.addGestureRecognizer(tug)
        }

        /// Franchement vers le bas, et rien à remonter sous le doigt.
        override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard gesture === tug else { return super.gestureRecognizerShouldBegin(gesture) }
            guard !locked, let page, let view = page.view, page.presentingViewController != nil, !page.isBeingDismissed, !(page.presentationController is UISheetPresentationController) else { return false }
            let speed = tug.velocity(in: view)
            guard speed.y > 0, speed.y > abs(speed.x) * 1.5 else { return false }
            roll = nil
            var under = view.hitTest(tug.location(in: view), with: nil)
            while let v = under { // une rangée couchée (les boissons du ticket) est toujours en haut : c'est la page autour d'elle qui décide
                if let found = v as? UIScrollView {
                    guard found.contentOffset.y <= 1 - found.adjustedContentInset.top else { return false }
                    roll = found
                }
                under = v.superview
            }
            return true
        }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { other.view is UIScrollView }

        @objc private func tugged() {
            let y = tug.translation(in: tug.view).y
            switch tug.state {
            case .began:
                if let pan = roll?.panGestureRecognizer { pan.isEnabled = false; pan.isEnabled = true } // la page suit le doigt, son contenu ne rebondit pas en plus
                pulled(y, nil)
            case .changed: pulled(y, nil)
            case .ended: pulled(y, tug.velocity(in: tug.view).y)
            case .cancelled, .failed: pulled(0, 0)
            default: break
            }
        }
    }
}

/// « Pas encore visités » suit le passeport : relu à chaque changement, oublié avec le membre. Sa propre vue : la coquille n'observe pas le passeport.
private struct VisitsKeeper: View {
    @ObservedObject var passport: PassportModel
    let router: AppRouter
    let asked: Bool
    var body: some View {
        Color.clear.accessibilityHidden(true)
            .onChange(of: passport.life) { _ in router.store.learn(Heard()) }
            .task(id: asked ? passport.round : -1) { await router.readVisits() }
    }
}

/// La pile d'un onglet.
private struct TabStack: View {
    let tab: AppTab
    @Binding var path: [Screen]
    let rows: RowTracker
    @EnvironmentObject private var router: AppRouter
    @Namespace private var photos

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if tab == .map { CarteView(store: router.store, filter: $router.filter, map: router.map, passport: router.passport, active: router.nav.tab == .map && path.isEmpty, toTop: router.toTop, signedIn: router.signedIn == true, filtering: router.sheet?.id == AppRouter.Sheet.filters.id).modifier(DockRoom(dock: router.dock)) }
                else if tab == .passport { PassportView(model: router.passport, active: router.nav.tab == .passport && path.isEmpty, toTop: router.toTop).modifier(DockRoom(dock: router.dock)) }
                else if tab == .shop { ShopView(model: router.shop, active: router.nav.tab == .shop && path.isEmpty, toTop: router.toTop).modifier(DockRoom(dock: router.dock)) }
                else { HomeView(store: router.store, model: router.accueil, filter: $router.filter, rows: rows, active: router.nav.tab == .home && path.isEmpty, toTop: router.toTop, anchor: path.isEmpty ? router.anchor : nil).modifier(DockRoom(dock: router.dock)) }
            }
            .modifier(RootBar(tab: tab))
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .cafe(let route): CafeView(route: route, member: router.member(route), store: router.store).id(route).modifier(DockRoom(dock: router.dock)).modifier(PhotoZoom(id: route)) // un autre café : un autre écran
                case .list(let list): ListScreen(list: list, store: router.store).modifier(DockRoom(dock: router.dock))
                case .catalogue: catalogue.modifier(DockRoom(dock: router.dock, band: true))
                case .passport(let screen): PassportDestination(screen: screen, active: router.nav.tab == tab && path.last == .passport(screen), model: router.passport).modifier(DockRoom(dock: router.dock))
                case .web(let page): UnknownPage(path: router.nav.address(page)).modifier(DockRoom(dock: router.dock))
                case .me(let screen): MeDestination(screen: screen, model: router.mine, store: router.store).modifier(DockRoom(dock: router.dock))
                case .shop(let screen): ShopDestination(screen: screen, active: router.nav.tab == tab && path.last == .shop(screen), model: router.shop).modifier(DockRoom(dock: router.dock))
                case .club(let screen): ClubDestination(screen: screen, active: router.nav.tab == tab && path.last == .club(screen), store: router.store).id(screen.page).modifier(DockRoom(dock: router.dock, band: { if case .theme = screen { true } else { false } }())) // un lien reçu remplace une page par une autre à la même place
                }
            }
        }
        .photoFlights() // avant iOS 18, la photo voyage par-dessus la pile (Ame/Photo.swift)
        .environment(\.photoSpace, photos).environment(\.shellTab, tab)
    }

    /// Tous les cafés, avec la recherche, les filtres et la place où on les a laissés.
    private var catalogue: some View {
        let shown = path.last == .catalogue
        return CatalogueView(store: router.store, filter: $router.filter, rows: rows, active: router.nav.tab == tab && shown, toTop: router.toTop, anchor: shown ? router.anchor : nil)
    }
}

/// La place de la barre, toujours la même, repliée ou non : rien ne bouge quand elle change, et rien ne finit dessous. Posée dans chaque écran natif :
/// autour de la pile, elle ne descend pas jusqu'aux écrans. Des actions empilées, en très grand texte, l'agrandissent d'autant. Pendant une saisie la
/// barre s'efface : il ne reste que la place des actions, posées sur le clavier. Une page du site reçoit la sienne par `--shell-bottom`.
///
/// À taille normale, la page passe derrière la capsule : la réserve n'est qu'une fin de défilement. Un premier écran qui doit se lire en entier se
/// compose dans la zone sûre, qui s'arrête au-dessus du tampon (`dockCrest`).
/// En très grand texte, une ligne fait la hauteur de la barre : ce qui passait derrière ne se lisait plus. La réserve devient une bande de papier,
/// sans trait, déchirée en haut : le contenu s'arrête à son bord, à toutes les positions de défilement, et la barre y reste ouverte.
private struct DockRoom: ViewModifier {
    @ObservedObject var dock: Dock
    @ObservedObject private var lift = DockLift.shared
    @Environment(\.shellTab) private var tab
    @Environment(\.dockFloor) private var floor
    @Environment(\.dynamicTypeSize) private var type
    /// Une liste à lire ligne par ligne (une sélection, les résultats d’Explorer) : la bande à toutes les tailles, aucun mot derrière la capsule, aucune ligne touchée à travers.
    var band = false
    init(dock: Dock, band: Bool = false) { self.dock = dock; self.band = band }
    /// La déchirure de la bande : elle mord d'autant sur le bas de la page.
    private static let tear: CGFloat = 8

    private var height: CGFloat {
        let extra = tab.flatMap { lift.extra[$0] } ?? 0
        guard dock.lifted else { return DockMetrics(screen: 393, home: floor > 0).room(safeBottom: floor) + extra }
        let acting = tab.map { !dock.actions(for: $0).isEmpty } ?? false
        return acting ? DockMetrics.height + extra + T.s2 + DesignTokens.dockAir : 0
    }
    func body(content: Content) -> some View {
        let apart = type.isAccessibilitySize || band
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: height)
                    // Jusqu'au bord de l'écran, jamais sous le clavier. Son haut est un bord de papier déchiré, fibre claire : une coupe droite, Crema sur
                    // Crema, tranchait les lignes à mi-hauteur sans raison lisible, comme un défaut d'affichage. Pendant une saisie, la bande n'a plus de
                    // hauteur : pas de lambeau au-dessus du clavier.
                    .background {
                        if apart, height > 0 { T.crema.torn(.top, depth: Self.tear, seed: 23).padding(.top, -Self.tear).ignoresSafeArea(.container, edges: .bottom) }
                        else if apart { T.crema.ignoresSafeArea(.container, edges: .bottom) }
                    }
                    .allowsHitTesting(apart) // le doigt posé sur la bande n'atteint pas ce qu'elle cache
                    .accessibilityHidden(true)
            }
            .environment(\.dockApart, apart)
    }
}
extension EnvironmentValues {
    @Entry fileprivate var dockFloor: CGFloat = 34
    /// Du bord bas de l'écran au sommet de la barre ouverte (le haut du tampon, marge de vinyle comprise) : 93 avec un indicateur d'accueil, 83 sans.
    /// Dans un écran natif, la zone sûre s'arrête 9 points plus haut (`DockMetrics.room`) : ce qui tient dans la zone sûre ne passe sous rien.
    /// À lire pour ce qui se place depuis le bord de l'écran (une carte, une photo à fond perdu) et doit rester dégagé.
    @Entry var dockCrest: CGFloat = 93
    /// Très grand texte : la barre a sa bande de papier, le contenu s'arrête à son bord. Rien à réserver de plus dans l'écran.
    @Entry var dockApart = false
}

/// Le haut du Passeport : son nom, et à droite une seule capsule découpée, avec le solde, À visiter et Moi. Le livret passe dessous, sous un bord net.
/// Les trois autres racines composent leur haut elles-mêmes (`screenTop`, CarteView).
private struct RootBar: ViewModifier {
    let tab: AppTab
    @EnvironmentObject private var router: AppRouter
    /// La largeur de la capsule : le titre s'arrête avant.
    @State private var taken: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        if tab == .passport { dressed(content) } else { content.navigationTitle(tab.title).toolbar(.hidden, for: .navigationBar) }
    }
    private func dressed(_ content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { name }
            .modifier(CleanTop())
            .overlay(alignment: .topTrailing) { commands }
            .overlay(alignment: .top) { StatusPaper() }
            .navigationTitle(tab.title).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .navigationBar)
    }
    private var name: some View {
        Text(tab.title.poster).font(.custom("BowlbyOne-Regular", size: 26, relativeTo: .title2)).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60, alignment: .leading)
            .padding(.leading, T.s4).padding(.trailing, taken + T.s4 + T.s3).background(T.crema)
    }
    private var commands: some View {
        TopActions {
            if let woffees = router.woffees { Balance(woffees: woffees, active: router.nav.tab == .passport && router.sheet == nil, passport: router.passport).transition(still ? .identity : .unveil(.trailing)) }
            RootActions()
        }
        .animation(still ? nil : Motion.morph, value: router.woffees == nil)
        .background { GeometryReader { g in Color.clear.onAppear { taken = g.size.width }.onChange(of: g.size.width) { taken = $0 } }.accessibilityHidden(true) }
        .padding(.top, T.s2).padding(.trailing, T.s4)
        .accessibilitySortPriority(1) // lue avant la page, comme la barre du système
    }
}
/// iOS 26 floute le haut de ce qui défile : ici, le papier coupe net.
private struct CleanTop: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 26.0, *) { content.scrollEdgeEffectHidden(true, for: .top) } else { content } }
}

/// Le solde. Il compte d'un montant à l'autre quand il change vraiment, sous les yeux : gagné ailleurs, il part de ce qu'on avait vu ici.
struct Balance: View {
    let woffees: Int
    let active: Bool
    @ObservedObject var passport: PassportModel
    @State private var seen: Int?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    /// Rien par-dessus : ni feuille, ni sticker en train de se coller. Le solde change quand on le voit.
    private var clear: Bool { active && !passport.revealing && passport.reveal.queue.isEmpty }

    var body: some View {
        Button { router.choose(.shop) } label: {
            HStack(spacing: T.s1) { KitIcon(.bean, size: 18, relativeTo: .subheadline); Text("\(seen ?? woffees)").font(.subheadline.bold().monospacedDigit()).contentTransition(still ? .identity : .numericText()) }
                .foregroundStyle(T.cobalt).padding(.leading, 9).padding(.trailing, T.s1).frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .accessibilityLabel(Releve.said(woffees)).accessibilityHint("Ouvre la Boutique")
        .onAppear { if clear { seen = woffees } }
        .onChange(of: [clear ? 1 : 0, woffees]) { now in if now[0] == 1 { withAnimation(still ? nil : Motion.morph) { seen = now[1] } } } // `now` : la fermeture garde les anciennes valeurs
    }
}

/// À visiter et Moi, les mêmes sur les quatre racines. À poser dans une capsule (TopActions).
struct RootActions: View {
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        HStack(spacing: 0) {
            Button { router.open(.toVisit) } label: { KitIcon(.bookmark, size: 24).dynamicTypeSize(.large).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                .accessibilityLabel("À visiter").accessibilityShowsLargeContentViewer { Label("À visiter", kit: .bookmark) }
            Button { router.open(.me) } label: { MeBadge(signedIn: router.signedIn, initial: router.initial, dock: router.dock).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                .accessibilityLabel("Moi").accessibilityShowsLargeContentViewer { Label("Moi", kit: .profile) }
        }
        .foregroundStyle(T.cobalt).buttonStyle(PressStyle()).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxLarge) // au-delà, l'initiale sortirait de son disque
    }
}

/// L'initiale du membre, ou la casquette du grain pour un invité. Tant que le site n'a pas dit qui est là, ni l'une ni l'autre : le grain attend dans le disque.
/// Un membre ne se voit jamais invité, même un instant ; sans prénom (`initial` vide), il porte la casquette dans son disque.
struct MeBadge: View {
    let signedIn: Bool?
    let initial: String?
    @ObservedObject var dock: Dock
    /// L'Accueil le veut plus grand, Miel sur Cobalt, et plein pour un invité aussi.
    var side: CGFloat = 28
    var disc = T.cobalt, ink = T.crema
    /// Personne ne répond : le grain s'arrête, il ne tourne pas sans fin.
    @State private var tired = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            if signedIn == false, side == 28 { KitIcon(.guest, size: 26).dynamicTypeSize(.large).transition(arrival) } else {
                Circle().fill(disc).transition(arrival)
                if signedIn == false || initial == "" { KitIcon(.guest, size: 24).dynamicTypeSize(.large).transition(arrival) } else if let initial { Text(initial).font(.subheadline.bold()).transition(arrival) } else { waiting.dynamicTypeSize(.large).transition(arrival) }
            }
        }
        .foregroundStyle(signedIn == false && side == 28 ? T.cobalt : ink)
        .frame(width: side, height: side)
        .animation(still ? nil : Motion.change, value: initial).animation(still ? nil : Motion.change, value: signedIn)
        .task(id: initial == nil && signedIn != false) {
            tired = false
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            if !Task.isCancelled { tired = true }
        }
    }
    private var arrival: AnyTransition { still ? .identity : .unveil() }
    @ViewBuilder private var waiting: some View { if tired || !dock.online { KitIcon(.bean, size: 16) } else { GrainTurn(side: 16) } }
}

// MARK: Photo vers fiche

extension EnvironmentValues {
    @Entry var photoSpace: Namespace.ID?
    /// L'onglet où vit cet écran ; nil dans une feuille.
    @Entry var shellTab: AppTab?
}

/// La photo touchée dans la liste. À partir d'iOS 18, elle grandit jusqu'à la fiche et y revient (zoom du système, geste compris). Avant, ou
/// avec « Réduire les animations », la fiche arrive comme tout écran de la pile.
struct PhotoSource: ViewModifier {
    let id: CafeRoute?
    @Environment(\.photoSpace) private var space
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let space, let id { content.matchedTransitionSource(id: id, in: space) } else { content }
    }
}
struct PhotoZoom: ViewModifier {
    let id: CafeRoute
    @Environment(\.photoSpace) private var space
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let space, !still { content.environment(\.zoomedIn, true).navigationTransition(.zoom(sourceID: id, in: space)) } else { content }
    }
}
