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
    @Environment(\.scenePhase) private var phase

    #if DEBUG
    static func asked(_ key: String) -> CGFloat { UserDefaults.standard.object(forKey: key) == nil ? .infinity : UserDefaults.standard.double(forKey: key) }
    #endif

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if router.opened.contains(tab) {
                    let on = tab == router.nav.tab
                    TabStack(tab: tab, path: $router.nav[tab], rows: rows)
                        .opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on) // sans zIndex : il ôtait à VoiceOver les boutons de la barre du haut
                }
            }
        }
        .overlay(alignment: .bottom) { DockBar(router: router, dock: router.dock, tab: router.nav.tab, cafe: router.path.last?.cafe.flatMap(router.cafe)?.shortName) }
        .overlay { RevealLayer(model: router.passport, active: router.nav.tab == .passport && router.nav.page == nil && router.sheet == nil) }
        #if DEBUG
        .frame(maxWidth: Self.asked("WCWidth"), maxHeight: Self.asked("WCHeight")).frame(maxHeight: .infinity, alignment: .top) // un écran plus petit que celui du simulateur
        #endif
        .tint(T.cobalt)
        .modifier(CounterCover(model: router.shop, router: router))
        .sheet(item: $router.sheet, onDismiss: { router.uncovered(Covers.sheet) }) { sheet in
            Group {
                switch sheet {
                case .stamp(let cafe, let day, _): StampSheet(cafe: cafe, before: day)
                case .nearby(let near): NearbySheet(near: near)
                case .choose: CafePicker(store: router.store)
                case .filters: FilterSheet(store: router.store, filter: $router.filter)
                case .exchange(let id): ExchangeSheet(id: id, model: router.shop)
                case .login(let turn): LoginSheet(model: router.login, turn: turn)
                case .write(let what): WriteSheet(what: what, model: router.write)
                }
            }
            .id(sheet.what).transition(.opacity)
            .animation(Motion.change, value: sheet.what)
            .onChange(of: sheet.what) { _ in UIAccessibility.post(notification: .screenChanged, argument: nil) }
            .modifier(HeldNotice()).environmentObject(router)
            .onAppear { router.covers.opened(Covers.sheet) }
        }
        .environmentObject(router)
        #if DEBUG
        .overlay { if UserDefaults.standard.bool(forKey: "WCKit") { KitGallery() } }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in withAnimation(Self.pace(note)) { router.dock.keyboard(up: true, inSheet: router.sheet != nil || AppRouter.typingInSheet) } } // une feuille posée par un écran compte aussi
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in withAnimation(Self.pace(note)) { router.dock.keyboard(up: false, inSheet: false) } }
        .onAppear {
            guard !restored else { return }
            restored = true
            rows.restore = router.restore()
            router.watchNetwork()
            AppRouter.dropExport()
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
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            while LaunchIntro.shared.isUp { try? await Task.sleep(nanoseconds: 100_000_000) } // elle figeait la sortie de l'intro
            Perf.mark("web-create")
            router.web.loadViewIfNeeded()
            Perf.mark("web-created")
            await router.checkApple()
        }
    }
}

extension ShellView {
    /// Le clavier emporte l'action de l'écran ; la place de la barre part d'abord, en moitié moins de temps : elle ne monte pas trop haut pour redescendre.
    fileprivate static func pace(_ note: Notification) -> Animation { .linear(duration: (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? DesignTokens.tChange) / 2) }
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
                else { HomeView(store: router.store, filter: $router.filter, rows: rows, active: router.nav.tab == .home && path.isEmpty, toTop: router.toTop, anchor: path.isEmpty ? router.anchor : nil).modifier(DockRoom(dock: router.dock)) }
            }
            .modifier(RootBar(tab: tab))
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .cafe(let route): CafeView(route: route, member: router.member(route), store: router.store).id(route).modifier(DockRoom(dock: router.dock)).modifier(PhotoZoom(id: route)) // un autre café : un autre écran
                case .list(let list): ListScreen(list: list, store: router.store).modifier(DockRoom(dock: router.dock))
                case .passport(let screen): PassportDestination(screen: screen, active: router.nav.tab == tab && path.last == .passport(screen), model: router.passport).modifier(DockRoom(dock: router.dock))
                case .web(let page): UnknownPage(path: router.nav.address(page)).modifier(DockRoom(dock: router.dock))
                case .me(let screen): MeDestination(screen: screen, model: router.mine, store: router.store).modifier(DockRoom(dock: router.dock))
                case .shop(let screen): ShopDestination(screen: screen, active: router.nav.tab == tab && path.last == .shop(screen), model: router.shop).modifier(DockRoom(dock: router.dock))
                case .club(let screen): ClubDestination(screen: screen, active: router.nav.tab == tab && path.last == .club(screen), store: router.store).id(screen.page).modifier(DockRoom(dock: router.dock)) // un lien reçu remplace une page par une autre à la même place
                }
            }
        }
        .environment(\.photoSpace, photos).environment(\.shellTab, tab)
    }
}

/// La place de la barre, toujours la même, repliée ou non : rien ne bouge quand elle change, et rien ne finit dessous. Posée dans chaque écran natif :
/// autour de la pile, elle ne descend pas jusqu'aux écrans. Pendant une saisie la barre s'efface, et l'action de l'écran se pose sur le clavier.
/// Une page du site reçoit la sienne par `--shell-bottom`.
private struct DockRoom: ViewModifier {
    @ObservedObject var dock: Dock
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: dock.lifted ? 0 : DesignTokens.dockRoom).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// Le haut d'une racine : à gauche ce qui situe (ville, recherche, solde), à droite À visiter et Moi.
private struct RootBar: ViewModifier {
    let tab: AppTab
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject private var router: AppRouter

    func body(content: Content) -> some View {
        // La Carte passe sous la barre d'état : sa recherche, le signet et l'avatar flottent (CarteView).
        if tab == .map { content.navigationTitle(tab.title).toolbar(.hidden, for: .navigationBar) } else { bar(content) }
    }

    private func bar(_ content: Content) -> some View {
        content
            .navigationTitle(tab.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(T.crema, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } // le titre est déjà à gauche
                leading
                ToolbarItem(placement: .navigationBarTrailing) {
                    // Un seul élément : séparés, le système replie signet et avatar dans « … » dès que le solde grandit sur un petit écran.
                    HStack(spacing: Surface.plain ? T.s1 : 0) {
                        if tab == .passport || tab == .shop {
                            if let woffees = router.woffees { Balance(woffees: woffees, tab: tab, active: router.nav.tab == tab && (tab == .shop || router.sheet == nil), passport: router.passport) } else if router.maybeMember { BalanceRoom(dock: router.dock) }
                        }
                        RootActions()
                    }
                    .buttonStyle(PressStyle()).fixedSize()
                }
            }
    }

    /// Le titre, toujours à gauche et aligné sur le contenu, sur les quatre racines : il ne bouge ni d'un onglet à l'autre, ni à la connexion.
    @ToolbarContentBuilder private var leading: some ToolbarContent {
        // shortcut: une seule ville dans le guide ; ce titre devient un choix le jour où une deuxième ouvre.
        if #available(iOS 26.0, *) { ToolbarItem(placement: .navigationBarLeading) { heading }.sharedBackgroundVisibility(.hidden) } else { ToolbarItem(placement: .navigationBarLeading) { heading } }
    }
    /// Affichage agrandi d'un petit iPhone (320 points) : à sa taille, « Passeport » pousserait le solde, le signet et l'avatar dans « … ».
    private static let narrow: Bool = {
        #if DEBUG
        min(ShellView.asked("WCWidth"), UIScreen.main.bounds.width) < 340
        #else
        UIScreen.main.bounds.width < 340
        #endif
    }()
    private var heading: some View { Text((tab == .home ? router.store.cafes.first?.cityName ?? "Liège" : tab.title).poster).font(Self.narrow ? .barTitle : .section).foregroundStyle(T.cobalt).fixedSize().accessibilityAddTraits(.isHeader) }

}

/// Le solde. Il compte d'un montant à l'autre quand il change vraiment, sous les yeux : gagné ailleurs, il part de ce qu'on avait vu ici.
private struct Balance: View {
    let woffees: Int
    let tab: AppTab
    let active: Bool
    @ObservedObject var passport: PassportModel
    @State private var seen: Int?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still
    /// Rien par-dessus : ni feuille, ni sticker en train de se coller. Le solde change quand on le voit. À la Boutique, il suit l'échange dès la
    /// réponse, même derrière sa feuille : les deux disent le même nombre.
    private var clear: Bool { active && !passport.revealing && passport.reveal.queue.isEmpty }

    var body: some View {
        Button { if tab == .shop { router.open(.woffees) } else { router.choose(.shop) } } label: {
            HStack(spacing: T.s1) { Image("NavBean").resizable().frame(width: 18, height: 18); Text("\(seen ?? woffees)").font(.subheadline.bold().monospacedDigit()).contentTransition(still ? .opacity : .numericText()) }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s1).frame(minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
        }
        .accessibilityLabel(Releve.said(woffees)).accessibilityHint(tab == .shop ? "Ouvre ton portefeuille" : "Ouvre la Boutique")
        .onAppear { if clear { seen = woffees } }
        .onChange(of: [clear ? 1 : 0, woffees]) { now in if now[0] == 1 { withAnimation(Motion.morph) { seen = now[1] } } } // `now` : la fermeture garde les anciennes valeurs
    }
}

/// La place du solde, le temps que le site le dise : le signet et l'avatar ne se décalent pas. Sans réseau, il ne viendra pas.
private struct BalanceRoom: View {
    @ObservedObject var dock: Dock
    var body: some View {
        if dock.online {
            HStack(spacing: T.s1) { Image("NavBean").resizable().frame(width: 18, height: 18); Text("000").font(.subheadline.bold().monospacedDigit()).hidden() }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s1).frame(minHeight: T.tap).modifier(BarDisc()).accessibilityHidden(true)
        }
    }
}

/// À visiter et Moi, les mêmes sur les quatre racines.
struct RootActions: View {
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        HStack(spacing: Surface.plain ? T.s1 : 0) {
            Button { router.open(.toVisit) } label: { BarIcon("IconBookmark").frame(minWidth: T.tap) }
                .accessibilityLabel("À visiter")
            Button { router.open(.me) } label: { avatar.frame(minWidth: T.tap) }
                .accessibilityLabel("Moi")
        }
        .buttonStyle(PressStyle()).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxLarge) // la barre du système plafonne le texte ; la Carte, qui n'en a pas, coupait l'initiale
    }

    /// L'initiale du membre dès que le site la donne. Avant, son rond vide : la silhouette dit « invité » (Face).
    private var avatar: some View {
        let face = Face.of(signedIn: router.signedIn, initial: router.initial, last: router.lastMember)
        return ZStack {
            if face == .guest { // une silhouette : dessinée seule, la casquette se lisait comme une cloche
                Image(systemName: "person.crop.circle").resizable().scaledToFit().frame(width: 25, height: 25).foregroundStyle(T.cobalt)
            } else {
                Circle().fill(face == .unknown ? T.paperLo : T.cobalt).frame(width: 28, height: 28)
                if case .initial(let letter) = face { Text(letter).font(.subheadline.bold()).foregroundStyle(T.crema) }
            }
        }
        .animation(Motion.change, value: face)
        .frame(minWidth: Surface.plain ? T.tap : 32, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle())
    }
}

/// Un pictogramme du site dans la barre du haut : 44 pt, rond Crema avant iOS 26.
struct BarIcon: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View { Image(name).resizable().frame(width: 24, height: 24).foregroundStyle(T.cobalt).frame(minWidth: Surface.plain ? T.tap : 32, minHeight: T.tap).modifier(BarDisc()).contentShape(Rectangle()) } // le verre du système ajoute sa marge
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
        if #available(iOS 18.0, *), let space, !still { content.navigationTransition(.zoom(sourceID: id, in: space)) } else { content }
    }
}
