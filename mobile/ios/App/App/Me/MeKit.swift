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

/// Le cadre commun : titre dans la barre, contenu qui défile, grain, tirer pour relire. Les lectures suivent l'écran affiché.
struct MePage<Content: View>: View {
    let screen: MeScreen
    let title: String
    /// Ce qu'il faut lire pour cet écran.
    var parts: [MeScreen] = []
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        PageFrame(title: title, active: router.path.last == .me(screen), read: { await router.mine.follow(parts) }) { content }
    }
}

/// Le même cadre pour tout écran poussé qui lit le site (App/Club/, App/Reading/, App/Manage/, App/Shop/).
struct PageFrame<Content: View>: View {
    let title: String
    let active: Bool
    /// Une autre adresse à lire (un filtre) : la lecture repart.
    var key = ""
    let read: () async -> Void
    @ViewBuilder let content: Content

    var body: some View {
        PageScroll(active: active, key: key, read: read) { content }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title.poster).font(.barTitle).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(title).accessibilityAddTraits(.isHeader)
                }
            }
            .toolbarBackground(T.crema, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Ce qui défile et se relit tant que l'écran est affiché ; seul, il fait la racine d'un onglet, qui a sa propre barre.
struct PageScroll<Content: View>: View {
    let active: Bool
    var key = ""
    let read: () async -> Void
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: T.s5) { content }
                .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s5)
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
            if model.failed.contains(part) { OfflineBanner(text: "Le site ne répond pas. Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
            content(value)
        } else if model.failed.contains(part) {
            StateMessage(title: "Pas de réponse du site", text: "Rien n’est perdu. Vérifie ta connexion, puis réessaie.") {
                Button("Réessayer") { model.retry([part]) }.buttonStyle(ActStyle())
            }
            .padding(.vertical, T.s4)
        } else { Waiting(label: "Chargement").frame(height: 160) }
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
