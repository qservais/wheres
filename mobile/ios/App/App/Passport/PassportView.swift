import SwiftUI

/// La racine du Passeport : un livret qu'on feuillette, posé sur la table avec son journal et sa planche ; plus bas, ce que garde la pochette.
struct PassportView: View {
    @ObservedObject var model: PassportModel
    let active: Bool
    let toTop: Int
    @EnvironmentObject private var router: AppRouter
    @State private var open: Passport.Slot?
    @State private var online = true
    @Environment(\.dockCrest) private var crest
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        // La largeur vient d'ici, à chaque passe : gardée dans un état, elle pouvait rester à celle d'une mise en page de passage.
        // La hauteur aussi : celle de l'écran jusqu'à son bord bas, barre comprise, pour que la pochette commence dessous.
        GeometryReader { g in pages(max(280, g.size.width - T.s3 * 2), tall: g.size.height + max(g.safeAreaInsets.bottom, crest)) }
            .background(floor.ignoresSafeArea())
            .stickerPage($open, router)
            .onAppear { model.shown() }
            .onReceive(router.dock.$online) { online = $0 }
            .onChange(of: model.life) { _ in LivretMemory.opened = false } // le prochain membre ouvrira le sien
    }
    /// L'aplat d'une panne descend jusqu'en bas.
    private var floor: Color { if case .failed = model.heard.shown { trouble.tone.floor } else { T.crema } }

    private var trouble: Trouble { online ? .silent : .offline }
    /// Rien à lire : la scène entière. Le bouton dit déjà de réessayer, la phrase rassure ; sans réseau, elle dit aussi quoi faire.
    private var failed: some View {
        SceneState(tone: trouble.tone, title: trouble.poster, text: PassportLate.kept + (online ? "" : " " + trouble.text), pose: trouble.pose) { RetryButton(main: true, act: model.retry) }
            .environment(\.actTone, online ? .crema : .cobalt)
    }

    private func pages(_ wide: CGFloat, tall: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch model.heard.shown {
                    case .waiting: LivretShape(wide: wide)
                    // Bord à bord. Son aplat commence sous le nom de l'écran.
                    case .failed: failed.padding(.horizontal, -T.s3).padding(.top, -T.s2 - 40)
                    default: MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", offline: !online, retry: model.retry) { page($0, wide, tall) }.environment(\.guestInset, T.s1) // l'invité s'aligne sur le nom de l'écran
                    }
                }
                .padding(.horizontal, T.s3).padding(.top, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainProbe()).id("haut")
            }
            .modifier(GrainScroll(active: active))
            .refreshable { await model.refresh() }
            .onChange(of: toTop) { _ in if active { withAnimation(Motion.change) { proxy.scrollTo("haut", anchor: .top) } } }
            .onChange(of: router.anchor) { a in if active, let a { proxy.scrollTo(a, anchor: .top) } } // pilote de debug ; le livret prend les noms de ses pages
        }
    }

    /// Le premier écran s'arrête au livret, à son journal et à sa planche : dessous, du Crema jusqu'au bord. Le prochain sticker, le damier et la
    /// pochette commencent sous l'écran. Derrière la capsule, au repos, ni bande ni morceau de dessin.
    private func page(_ p: Passport, _ wide: CGFloat, _ tall: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            VStack(alignment: .leading, spacing: ShellView.short ? T.s2 : T.s4) { // petit écran : les deux portes montrent leur nom entier au-dessus de la barre
                LivretView(passport: p, model: model, active: active, wide: wide) { open = $0 }
                    // Avec la ligne datée au-dessus (hors ligne, lecture ancienne), le journal et la planche tombaient à moitié sous la barre, le damier
                    // dessous : le livret garde alors le premier écran pour lui, et ses deux portes commencent sous l'écran, entières.
                    .frame(minHeight: (model.heard.late || !online) && !size.isAccessibilitySize ? max(0, tall - T.s2) : nil, alignment: .top)
                    .id(model.life).zIndex(1) // la page qui tourne passe devant ce qui est posé dessous
                PassportObjets(passport: p, stickers: model.stickers, store: router.store, wide: wide).padding(.top, -T.s1).id("planche") // le bas des stickers reste au-dessus de la barre
            }
            .frame(minHeight: size.isAccessibilitySize ? nil : max(0, tall - T.s2 - T.s4), alignment: .top).zIndex(1) // très grand texte : les pages se suivent, rien ne passe derrière la barre
            if !VillePage.shows(p), let next = p.next ?? Self.start(p) { // passeport vierge ou ville finie : le livret ne le montre pas
                NextSticker(goal: next.goal, text: next.text, side: 88) { open = $0 }.padding(.horizontal, T.s1)
            }
            Pochette(few: p.cafes < 5).padding(.horizontal, -T.s3).padding(.top, T.s2).id("suite")
        }
    }
    /// Sans prochain sticker : un objectif qui se gagne au café, avant ceux des Éclaireurs (corriger une fiche n'est pas un premier pas).
    private static func start(_ p: Passport) -> (goal: Passport.Goal, text: String)? {
        (p.goals.first { $0.family != "eclaireurs" } ?? p.goals.first).map { ($0, $0.text) }
    }
}

/// Ce que la page de l'invité ajoute à la marge de ses textes : la racine n'a que 12 pour le livret, son titre est à 16.
private struct GuestInsetKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues { fileprivate var guestInset: CGFloat { get { self[GuestInsetKey.self] } set { self[GuestInsetKey.self] = newValue } } }

/// L'invité : un passeport d'exemple, fermé, dit comme tel, sans un chiffre. Un cachet et un visa en dépassent ; dessous, l'invitation à ouvrir le sien.
struct GuestPassport: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.guestInset) private var inset
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 392

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            book.accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
                .accessibilityLabel("Ton passeport café. Passeport d’exemple\u{00A0}: un livret fermé, d’où dépassent un cachet et le visa de Liège, avec le sticker First Sip.")
            // Très grand texte : l'action passe avant la phrase, qui la poussait hors de l'écran.
            Group {
                if size.isAccessibilitySize { create; pitch } else { pitch; create }
                // Sous le bouton, ce qu'il fait pour chacun : un membre s'y connecte, un nouveau y crée le sien.
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connexion ou création").font(.footnote.bold()).foregroundStyle(T.cobalt)
                    Text("Gratuit, sans mot de passe à retenir.").font(.footnote).foregroundStyle(T.muted)
                }
                .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
            }
            .padding(.horizontal, inset)
        }
        .foregroundStyle(T.cobalt)
        .onAppear { LivretMemory.opened = false } // le membre qui se connectera d'ici verra son livret s'ouvrir
    }

    private var pitch: some View { Text("Un tampon par café visité, des stickers à collectionner quartier par quartier.").font(.body).fixedSize(horizontal: false, vertical: true) }
    private var create: some View { Button("Ouvrir mon passeport") { router.passportSignIn() }.buttonStyle(ActStyle(main: true)).accessibilityHint("Connexion ou création d’un compte") }

    private var book: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            ZStack(alignment: .top) {
                if !size.isAccessibilitySize { slipped }
                cover.padding(.top, size.isAccessibilitySize ? 0 : 52)
            }
            if size.isAccessibilitySize { label(0) } // sous la couverture : posée dessus, elle cacherait le titre
        }
        .padding(.bottom, T.s4)
    }
    /// Glissés entre les pages : seul leur haut se voit.
    private var slipped: some View {
        HStack(alignment: .top) {
            CachetView(id: "exemple8", day: nil, side: 134, core: .bean).padding(.top, 6)
            Spacer(minLength: T.s2)
            StickerArt(path: "/brand/city-stamps/png/liege.png", side: 148).rotationEffect(.degrees(6)).padding(.top, -22)
        }
        .padding(.horizontal, T.s5)
    }
    private var cover: some View {
        BookCover {
            VStack(alignment: .leading, spacing: T.s3) {
                Text("Where’s Coffee?").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility2).fixedSize(horizontal: false, vertical: true)
                PosterFit("Ton\npasseport\ncafé", tone: .cobalt, cap: 46, lines: 3...3) // un seul titre : ses trois lignes ont le même jour
                if !size.isAccessibilitySize { // un décor : en très grand texte, il repoussait l'action
                    Spacer(minLength: ShellView.short ? 0 : T.s2)
                    Image(decorative: "WQuestion").resizable().scaledToFit().frame(maxWidth: 200, maxHeight: ShellView.short ? 60 : 150)
                        .padding(.vertical, ShellView.short ? -T.s3 : 0).frame(maxWidth: .infinity) // petit écran : le blanc du dessin tient lieu d'écart
                }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, T.s2)
            .overlay(alignment: .topTrailing) { if !size.isAccessibilitySize { Image(decorative: "Sticker-01-first-sip").resizable().scaledToFit().frame(width: 92, height: 92).rotationEffect(.degrees(9)).offset(y: -T.s3) } } // à droite du mot court
        }
        .frame(height: size.isAccessibilitySize ? nil : ShellView.short ? tall * 0.74 : min(tall, 560)) // petit écran : le bouton reste au-dessus de la barre
        .background { T.espresso.opacity(0.2).offset(y: 5) }
        .overlay(alignment: .bottomTrailing) { if !size.isAccessibilitySize { label(-3).offset(x: -T.s2, y: 18) } }
    }
    private func label(_ tilt: Double) -> some View { TapedTitle("Passeport d’exemple", tilt: tilt, size: .points(16)) }
}

/// Un écran du Passeport, posé sur n'importe quelle pile.
struct PassportDestination: View {
    let screen: PassportScreen
    let active: Bool
    @ObservedObject var model: PassportModel
    @EnvironmentObject private var router: AppRouter
    var body: some View { content.id(screen) } // le même écran, demandé avec un autre filtre, repart de celui-ci
    @ViewBuilder private var content: some View {
        switch screen {
        case .journal(let filter): JournalScreen(filter: filter, active: active, passport: model)
        case .board(let view): BoardScreen(view: view, active: active, model: model)
        case .month(let month): MonthScreen(active: active, passport: model, month: month)
        case .year: YearScreen(active: active, passport: model)
        case .document: DocumentScreen(active: active, passport: model)
        case .fill(let city): FillScreen(city: city ?? API.city, active: active, passport: model, model: router.write)
        case .city(let slug): CityScreen(slug: slug, active: active, model: model)
        }
    }
}
