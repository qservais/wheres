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
        case .blocked: BlockedView(model: model)
        case .reminders: RemindersView(reminders: model.reminders)
        case .erase: EraseView()
        }
    }
}

/// Le cadre commun : titre, contenu qui défile, grain, tirer pour relire. Les lectures suivent l'écran affiché.
struct MePage<Content: View>: View {
    let screen: MeScreen
    let title: String
    /// Ce qu'il faut lire pour cet écran.
    var parts: [MeScreen] = []
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        PageFrame(title: title, active: router.path.last == .me(screen), read: { await router.mine.follow(parts) }, compact: screen != .toVisit) { content } // À visiter est une collection
    }
}

/// Le même cadre pour tout écran poussé qui lit le site (App/Club/, App/Reading/, App/Manage/, App/Shop/).
struct PageFrame<Content: View>: View {
    let title: String
    let active: Bool
    /// Une autre adresse à lire (un filtre) : la lecture repart.
    var key = ""
    let read: () async -> Void
    /// Faux : le contenu pose lui-même son PageTitle (un nom lu sur le site). Tant qu'il n'est pas là, la barre dit où l'on est.
    var titled = true
    /// Utilitaire, réglage, détail, formulaire : le titre est dans la barre (PageBar).
    var compact = false
    @ViewBuilder let content: Content

    var body: some View {
        PageScroll(active: active, key: key, read: read, title: titled ? title : nil) { content }.modifier(PageBar(title: title, compact: compact))
    }
}

/// Ce qui défile et se relit tant que l'écran est affiché ; seul, il fait la racine d'un onglet, qui a sa propre barre.
struct PageScroll<Content: View>: View {
    let active: Bool
    var key = ""
    let read: () async -> Void
    var title: String?
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) { if let title { PageTitle(text: title) }; LazyVStack(alignment: .leading, spacing: T.s5) { content } }
                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s5)
                .background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .scrollDismissesKeyboard(.interactively)
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads, key] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .background(T.crema.ignoresSafeArea())
    }
}

/// Ce qui vient du compte : invité, attente, panne, ou le contenu. Une panne ne fait jamais disparaître ce qu'on montrait.
struct MeData<Value, Content: View>: View {
    let part: MeScreen
    let value: Value?
    /// Ce que la connexion apporte ici.
    let guest: String
    @ObservedObject var model: MeModel
    @ViewBuilder let content: (Value) -> Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        if router.signedIn == false {
            StateMessage(title: "Ton passeport t’attend", text: guest) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: part) }.buttonStyle(ActStyle(main: true))
            }
            .padding(.vertical, T.s4)
        } else if let value {
            if model.failed.contains(part) { OfflineBanner(text: "Le service ne répond pas. Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
            content(value)
        } else if model.failed.contains(part) {
            Unavailable(kept: "Rien n’est perdu.") { model.retry([part]) }
            .padding(.vertical, T.s4)
        } else { MeShape(who: part == .me) }
    }
}

/// La page avant sa première réponse : ses lignes, et le membre en tête de Moi.
private struct MeShape: View {
    let who: Bool
    var body: some View {
        PageShape(label: "Chargement") {
            if who {
                HStack(spacing: T.s3) {
                    Circle().fill(T.paperLo).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: T.s1) { Text("Mon prénom").font(.title2.bold()); Text("Ma page").font(.subheadline) }
                }
            }
            VStack(spacing: 0) { ForEach(0..<5, id: \.self) { _ in NavRow(title: "Une ligne", detail: "Ce qu’elle dit en plus", leads: false) } }
        }
    }
}

/// Qui l'on regarde : son initiale, son nom, ce qu'on en sait. Le même en-tête pour moi et pour un membre.
struct WhoHead<Below: View>: View {
    let initial: String
    let name: String
    @ViewBuilder let below: Below
    var body: some View {
        SideBySide(alignment: .center) {
            Text(initial).font(.section).foregroundStyle(T.crema).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 56, height: 56).background(Circle().fill(T.cobalt)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.title2.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                below
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Un titre et ses lignes.
struct MeGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { SectionTitle(text: title).padding(.bottom, T.s1) }
            if let note { Text(note).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s1) }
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
    var detail: String?
    var value: String?
    let to: To
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Button { switch to { case .screen(let s): router.open(s); case .site(let path): router.visit(path) } } label: { NavRow(title: title, icon: icon, detail: detail, value: value) }
            .buttonStyle(PressStyle())
    }
}

/// Un petit geste dans une ligne : pastille ronde de 44 pt.
struct SmallAct: ButtonStyle {
    var main = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.bold()).foregroundStyle(T.cobalt)
            .padding(.horizontal, T.s4).frame(minHeight: T.tap)
            .background(Capsule().fill(main ? T.miel : T.paperHi))
            .overlay(Capsule().strokeBorder(T.hairline, lineWidth: main ? 0 : T.stroke))
            .contentShape(Capsule())
            .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !still ? 0.96 : 1)
            .animation(Motion.touch, value: configuration.isPressed)
    }
}
