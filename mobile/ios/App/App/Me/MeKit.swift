import SwiftUI

/// L'écran natif demandé.
struct MeDestination: View {
    let screen: MeScreen
    let model: MeModel
    let store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        switch screen {
        case .me: MeHome(model: model)
        case .friends: FriendsView(model: model)
        case .contributions: ContributionsView(model: model)
        case .woffees: WalletView(model: model, shop: router.shop)
        case .settings: SettingsView(model: model)
        case .toVisit: ToVisitView(model: model, store: store)
        case .help: HelpView()
        case .identity: IdentityView(model: model)
        case .crowns: CrownsView(model: model)
        case .blocked: BlockedView(model: model)
        case .reminders: RemindersView(reminders: model.reminders)
        case .erase: EraseView()
        }
    }
}

/// Un écran calme du compte : tête de papier, titre qui la remplit, contenu dans les marges. Les lectures suivent l'écran affiché.
/// `pose` : le grain debout sur le bord de la tête. Les écrans qui ont leur propre composition prennent `MeStage`.
struct MePage<Content: View>: View {
    let screen: MeScreen
    let title: String
    /// Le titre de la tête, sa coupe écrite. nil : `title`, coupé seul.
    var cut: String?
    /// Ce qu'il faut lire pour cet écran.
    var parts: [MeScreen] = []
    var pose: GrainPose?
    /// Un dessin de la maison à la place du grain.
    var art: AmeArt?
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        MePaper(title: title, active: router.path.last == .me(screen), low: true, read: { await router.mine.follow(parts) }) {
            PaperHead(title: cut ?? title, pose: pose, art: art).topTitle()
        } content: { MeColumn { content } }
    }
}

/// Le même cadre pour tout écran poussé qui lit le site (App/Club/, App/Reading/, App/Manage/, App/Shop/).
struct PageFrame<Content: View>: View {
    let title: String
    let active: Bool
    /// Une autre adresse à lire (un filtre) : la lecture repart.
    var key = ""
    let read: () async -> Void
    /// Faux : le contenu pose lui-même son PageTitle (un nom lu sur le site), sous la barre du système : une lecture s'ouvre aussi dans une feuille.
    var titled = true
    /// Utilitaire, réglage, détail, formulaire : une tête plus basse.
    var compact = false
    @ViewBuilder let content: Content

    var body: some View {
        if titled {
            MePaper(title: title, active: active, key: key, low: true, read: read) {
                PaperHead(title: title, cap: compact ? 36 : 46).topTitle()
            } content: { MeColumn { content } }
                .environment(\.compactPage, true) // le titre est dans la tête : un PageTitle posé plus bas s'efface
        } else {
            PageScroll(active: active, key: key, read: read) { content }.modifier(PageBar(title: title, compact: compact))
        }
    }
}

/// Le corps d'une page calme : ses marges et son rythme.
struct MeColumn<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        LazyVStack(alignment: .leading, spacing: T.s5) { content }.padding(.horizontal, T.s4).padding(.top, T.s4).padding(.bottom, T.s5)
    }
}

// MARK: La page

/// Une page bord à bord : sa tête monte sous l'heure et passe devant la suite. Elle se relit tant qu'elle est affichée, se tire pour relire, et parle au grain.
struct MePaper<Head: View, Content: View>: View {
    let title: String
    let active: Bool
    var key = ""
    /// L'aplat de la tête. Elle garde 64 libres pour les commandes.
    var tone = Tone.crema
    /// La tête est en papier foncé : ce n'est pas un aplat de la palette, son papier passe donc par-dessus celui de l'heure.
    var low = false
    /// Le fond sous la page : le Cobalt d'une scène va jusqu'en bas.
    var floor = T.crema
    let read: () async -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { head.zIndex(1); content }
                .frame(maxWidth: .infinity, alignment: .leading).firstScreenPage().background(GrainProbe())
        }
        .firstScreen() // une ligne que le tampon couperait commence sous le premier écran (`wholeAboveDock`, sur MeLink, MeGroup et les interrupteurs)
        .modifier(GrainScroll(active: active))
        .scrollDismissesKeyboard(.interactively)
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads, key] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .background(floor.ignoresSafeArea())
        .screenTop(title: title, tone: tone)
        .modifier(LowPaper(on: low))
    }
}

/// Le papier foncé d'une tête calme, jusque sous l'heure ; il se retire quand la tête a défilé.
private struct LowPaper: ViewModifier {
    let on: Bool
    @State private var past = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.coordinateSpace(name: LowPast.space).onPreferenceChange(LowPast.self) { if let now = $0, now != past { past = now } }
            .overlay(alignment: .top) { if on { strip } }
    }
    private var strip: some View {
        ZStack { T.paperLo.modifier(Unveil(p: past ? 0 : 1, from: .top)).animation(still ? nil : Motion.change, value: past) }
            .ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct LowPast: PreferenceKey {
    static let space = "papier"
    static var defaultValue: Bool? { nil }
    static func reduce(value: inout Bool?, nextValue: () -> Bool?) { if let next = nextValue() { value = next } }
}

/// La tête d'un écran calme : papier foncé, bord déchiré, le titre dans la largeur, et le grain debout sur le bord s'il a quelque chose à dire.
struct PaperHead: View {
    let title: String
    var pose: GrainPose?
    var art: AmeArt?
    var cap: CGFloat = 46
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .bottom, spacing: T.s2) {
            PosterFit(title, cap: type.isAccessibilitySize ? 48 : cap, lines: 1...2).padding(.bottom, T.s5)
            Spacer(minLength: 0)
            if let pose, !type.isAccessibilitySize { GrainView(pose).frame(width: 112).padding(.top, -T.s4).padding(.trailing, -T.s2) }
            if let art, !type.isAccessibilitySize { art.image.resizable().scaledToFit().frame(width: 124).padding(.top, -T.s4).padding(.bottom, T.s2).accessibilityHidden(true) }
        }
        .padding(.top, type.isAccessibilitySize ? 80 : 72).padding(.horizontal, T.s4).padding(.bottom, 10).frame(maxWidth: .infinity, alignment: .leading)
        .background { T.paperLo.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(title))).ignoresSafeArea(edges: .top) }
        .background { GeometryReader { g in Color.clear.preference(key: LowPast.self, value: g.frame(in: .named(LowPast.space)).maxY < 0) } }
    }
}

/// Le grain derrière son panneau, dans un disque Miel : le seul endroit où il dit bonjour, ou au revoir. Le dessin laisse le panneau vide ; les mots sont à nous.
/// `side` : 152 au moins, les mots font alors 13 pt.
struct SignGrain: View {
    let text: String
    let side: CGFloat
    @State private var seen = false
    var body: some View {
        let art = side * 0.86
        GrainPlayer(.wave, playing: seen).frame(width: art, height: art)
            .overlay {
                Text(text.poster).font(.custom("BowlbyOne-Regular", fixedSize: art * 0.1)).foregroundStyle(T.espresso)
                    .lineLimit(1).minimumScaleFactor(0.5).frame(width: art * 0.72).offset(y: art * 0.18) // le milieu du panneau, relevé sur le dessin
            }
            .frame(width: side, height: side).background(T.miel, in: Circle())
            .onSight(0.6) { if $0 { seen = true } }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Un écran du membre

/// Un écran qui a sa propre composition : l'invité et la panne prennent la page entière, le contenu arrive dans la vraie tête, déjà en couleur.
/// `content` reçoit nil tant que rien n'est venu : aux vraies places, des pointillés.
struct MeStage<Value, Guest: View, Head: View, Content: View>: View {
    let screen: MeScreen
    let title: String
    let value: Value?
    let tone: Tone
    /// L'aplat de la scène de l'invité.
    var guestTone = Tone.praline
    @ObservedObject var model: MeModel
    @ViewBuilder let guest: Guest
    @ViewBuilder let head: (Value?) -> Head
    @ViewBuilder let content: (Value?) -> Content
    @EnvironmentObject private var router: AppRouter
    @State private var online = true

    private enum Stand { case guest, trouble(Trouble), page }
    private var now: Stand {
        if router.signedIn == false { return .guest }
        if value == nil, model.failed.contains(screen) { return .trouble(online ? .silent : .offline) }
        return .page
    }
    private var ground: Tone { switch now { case .guest: guestTone; case .trouble(let why): why.tone; case .page: tone } }
    private var floor: Color { if case .page = now { return T.crema } else { return ground.floor } }

    var body: some View {
        MePaper(title: title, active: router.path.last == .me(screen), tone: ground, floor: floor, read: { await router.mine.follow([screen]) }) {
            switch now {
            case .guest: guest
            case .trouble: Unavailable(kept: "Rien n’est perdu.", full: true) { model.retry([screen]) }
            case .page: head(value)
            }
        } content: {
            if case .page = now {
                if value != nil { MeStale(part: screen, model: model) }
                content(value)
            }
        }
        .onReceive(router.dock.$online) { online = $0 }
    }
}

/// La dernière lecture a échoué, et ce qu'on montrait reste là : on le dit, on n'efface rien.
struct MeStale: View {
    let part: MeScreen
    @ObservedObject var model: MeModel
    var body: some View {
        if model.failed.contains(part) { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
    }
}

/// Ce qui défile et se relit tant que l'écran est affiché ; seul, il fait la racine d'un onglet, qui a sa propre barre.
struct PageScroll<Content: View>: View {
    let active: Bool
    var key = ""
    /// Faux pour une page d'un seul tenant : une pile paresseuse n'y gagne rien, et réestimer sa hauteur peut la redessiner sans fin (la Boutique se figeait).
    var lazy = true
    let read: () async -> Void
    var title: String?
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    @ViewBuilder private var pile: some View { if lazy { LazyVStack(alignment: .leading, spacing: T.s5) { content } } else { VStack(alignment: .leading, spacing: T.s5) { content } } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) { if let title { PageTitle(text: title) }; pile }
                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s5)
                .firstScreenPage().background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .scrollDismissesKeyboard(.interactively)
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads, key] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .firstScreen() // pour les pièces qui se posent entières au-dessus de la barre (`wholeAboveDock`)
        .background(T.crema.ignoresSafeArea())
    }
}

/// Ce qui vient du compte : invité, attente, panne, ou le contenu. Une panne ne fait jamais disparaître ce qu'on montrait.
struct MeData<Value, Content: View>: View {
    let part: MeScreen
    let value: Value?
    /// Ce que la connexion apporte ici.
    let guest: String
    /// nil : la tête de l’écran a déjà son grain, un par vue.
    var pose: GrainPose? = .explore
    @ObservedObject var model: MeModel
    @ViewBuilder let content: (Value) -> Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        if router.signedIn == false {
            StateMessage(title: "Ton passeport t’attend", text: guest, pose: pose) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: part) }.buttonStyle(ActStyle(main: true))
            }
            .padding(.horizontal, -T.s4).padding(.vertical, T.s4) // la scène a déjà ses marges
        } else if let value {
            MeStale(part: part, model: model)
            content(value)
        } else if model.failed.contains(part) {
            Unavailable(kept: "Rien n’est perdu.") { model.retry([part]) }
            .padding(.horizontal, -T.s4).padding(.vertical, T.s4)
        } else { MeShape() }
    }
}

/// Des lignes qu'on attend, à leur vraie hauteur : rien ne saute ensuite.
struct MeShape: View {
    var rows = 5
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { n in
                VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: n.isMultiple(of: 2) ? 170 : 130, height: 16); EmptyLine(width: n.isMultiple(of: 2) ? 230 : 260, height: 12) }
                    .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement")
    }
}

/// L'intertitre d'une page calme : le mot à l'encre sur le papier, un filet fin dessous, d'un bord à l'autre de la colonne. Il range sans appeler :
/// ce sont les lignes qu'on touche. C'est le seul intertitre de l'app, textes et « Mes bons » compris ; `InkTab`, l'aplat Cobalt, ne sert plus à un écran.
struct InkHead: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        PosterText(text: text, font: .bar).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).foregroundStyle(T.cobalt)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(T.cobalt).frame(height: 1).accessibilityHidden(true) } // la police garde déjà son blanc sous la ligne de base
            .accessibilityAddTraits(.isHeader)
    }
}

/// Un intertitre à l'encre et ses lignes. Aucun effet : on vient ici pour faire, pas pour regarder.
struct MeGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if title != nil || note != nil {
                VStack(alignment: .leading, spacing: 0) {
                    if let title { InkHead(title).padding(.bottom, note == nil ? T.s1 : T.s2) }
                    if let note { Text(note).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s1) }
                }
                .wholeAboveDock(next: T.rowH + T.s6) // jamais un intertitre seul au-dessus de la barre : la place d'une ligne et de sa phrase
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Une ligne vers un écran natif ou une page du site.
struct MeLink: View {
    enum To { case screen(MeScreen), site(String) }
    let title: String
    var icon: String?
    var kit: KitIcon.Name?
    var detail: String?
    var value: String?
    let to: To
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Button { switch to { case .screen(let s): router.open(s); case .site(let path): router.visit(path) } } label: { NavRow(title: title, icon: icon, kit: kit, detail: detail, value: value) }
            .buttonStyle(PressStyle()).wholeAboveDock()
    }
}

/// Un petit geste dans une ligne : pilule de 44 pt. `on` : l'aplat dessous ; sur le Miel, la principale passe en Cobalt.
struct SmallAct: ButtonStyle {
    var main = false
    var on = Tone.crema
    func makeBody(configuration: Configuration) -> some View { SmallFace(label: configuration.label, pressed: configuration.isPressed, main: main, on: on) }
}
private struct SmallFace<Name: View>: View {
    let label: Name
    let pressed, main: Bool
    let on: Tone
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: T.tap / 2, style: .circular) } // une pilule ; sur deux lignes, les lettres gardent leur coin
    private var inked: Bool { main && on == .miel }
    /// Inactif : le papier pas encore imprimé, opaque.
    private var fill: Color { !enabled ? T.paperLo : inked ? T.cobalt : main ? T.miel : T.paperHi }
    private var words: Color { !enabled ? T.muted : inked ? T.crema : T.cobalt }
    var body: some View {
        label.font(.subheadline.bold()).foregroundStyle(words).multilineTextAlignment(.center)
            .padding(.horizontal, T.s4).padding(.vertical, T.s1).frame(minHeight: T.tap)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(enabled ? T.cobalt : T.muted, lineWidth: T.strokeBold))
            .contentShape(shape)
            .opacity(pressed && still ? 0.8 : 1).scaleEffect(pressed && !still ? 0.96 : 1)
            .animation(Motion.touch, value: pressed)
    }
}

/// Un geste rond, découpé dans le papier, posé près d'une photo. `on` : plein, l'état est tenu.
struct RoundAct: ButtonStyle {
    var on = false
    func makeBody(configuration: Configuration) -> some View { RoundFace(label: configuration.label, pressed: configuration.isPressed, on: on) }
}
private struct RoundFace<Sign: View>: View {
    let label: Sign
    let pressed, on: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        label.dynamicTypeSize(...DynamicTypeSize.xLarge).foregroundStyle(on ? T.crema : T.cobalt).frame(width: T.tap, height: T.tap)
            .cutSurface(Circle(), fill: on ? (enabled ? T.cobalt : T.muted) : T.crema).contentShape(Circle())
            .opacity(pressed && still ? 0.8 : 1).scaleEffect(pressed && !still ? 0.96 : 1)
            .animation(Motion.touch, value: pressed)
    }
}
