import SwiftUI

/// Un sticker gagné prend tout l'écran : l'aplat est monté, il descend, son coin se lève, il se plaque, et le mot tombe au contact. Une seule scène
/// pour toute la file, la même depuis le Passeport et depuis le tampon. Un secret n'arrive ici qu'une fois gagné : il a son aplat à lui.
/// Un toucher finit la scène en cours ; « Continuer » seul passe à la suite.
struct StickerReveal: View {
    let stickers: [Passport.Sticker]
    /// Au moment où chacun touche le papier : lui seul compte comme vu.
    let onStuck: (Passport.Sticker) -> Void
    /// nil : la planche n'existe pas dans cette version de l'app.
    var onBoard: (() -> Void)?
    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var stuck: Set<String> = []
    /// Ceux dont le vrai dessin s'est collé, pas le jeton qui le remplace.
    @State private var drawn: Set<String> = []
    @State private var rushed = false

    private var big: Bool { size.isAccessibilitySize }
    private var landed: Bool { stickers.allSatisfy { stuck.contains($0.id) } } // deux fois le même ne bloque pas la sortie
    private var one: Passport.Sticker? { stickers.count == 1 ? stickers.first : nil }
    private var secret: Bool { one?.family == "secret" }
    private var paper: Color { secret ? T.espresso : T.praline }
    private var ink: Color { secret ? T.crema : T.espresso }
    private var title: Color { secret ? T.miel : T.cobalt }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                GeometryReader { seen in
                    ScrollView {
                        Group { if let one { single(one, g.size) } else { several(g.size) } }
                            .padding(.horizontal, T.s5).padding(.top, big ? T.s5 : max(T.s4, g.size.height * 0.05)).padding(.bottom, T.s4)
                            .frame(maxWidth: .infinity, minHeight: big ? nil : seen.size.height, alignment: .topLeading) // le grain se tient sur le bouton
                    }
                }
                Button("Continuer", action: onContinue).buttonStyle(ActStyle(main: true, on: .praline))
                    .accessibilityHint(one == nil ? "Referme les stickers" : "Referme le sticker")
                    .modifier(Shown(on: landed)).padding(.horizontal, T.s5).padding(.top, T.s2).padding(.bottom, T.s3)
            }
        }
        .background { ground.ignoresSafeArea() }
        .preference(key: RevealUp.self, value: true)
        .contentShape(Rectangle()).simultaneousGesture(TapGesture().onEnded { if !landed, !rushed { rushed = true; Haptic.action() } }) // une vibration pour ce toucher : ceux qu'il pose se taisent
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { if landed { onContinue() } else { rushed = true } }
        .onAppear { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    private var ground: some View {
        paper.overlay { if secret { Rectangle().strokeBorder(T.miel, lineWidth: 6) } }
    }

    // MARK: Un seul

    private func single(_ s: Passport.Sticker, _ room: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            down(s, big ? 180 : huge(s, room), 0, delay: 0).frame(maxWidth: .infinity).padding(.horizontal, -T.s2).padding(.bottom, T.s4)
            VStack(alignment: .leading, spacing: T.s2) {
                hand("Collé\u{00A0}!").accessibilityHidden(true)
                if secret { Text("Tu as découvert un sticker secret\u{00A0}!").font(.body.bold()).foregroundStyle(T.miel).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true) }
                PosterFit(s.name, tone: .praline, cap: 45, lines: 1...3, ink: title, slams: false).accessibilityHidden(true)
                if !s.text.isEmpty { Text(s.text).font(.body).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true) } // sous le nom qu'il explique
            }
            .modifier(Shown(on: landed))
            .overlay { Color.clear.accessibilityElement().accessibilityLabel(told(s)).accessibilityAddTraits(.isHeader) }
            // Les deux gestes suivent ce qu'ils concernent : plus de vide entre la phrase et eux. Le grain garde sa place, debout sur le bouton ;
            // ils s'écrivent à sa gauche, jamais dessous.
            VStack(alignment: .leading, spacing: 0) { board; share(s, room) }
                .padding(.top, T.s2).padding(.trailing, big ? 0 : grainSide(room)).frame(maxWidth: .infinity, alignment: .leading).modifier(Shown(on: landed))
            Spacer(minLength: T.s3)
        }
        .overlay(alignment: .bottomTrailing) { mascot(grainSide(room)) }
        .foregroundStyle(ink)
    }
    private func grainSide(_ room: CGSize) -> CGFloat { Self.short(room) ? 84 : 140 }
    /// Un petit écran : le dessin et la mascotte cèdent, pour que « Voir ma planche » reste au-dessus du bouton.
    private static func short(_ room: CGSize) -> Bool { room.height < 700 }
    /// La chose énorme de l'écran : presque toute la largeur, sans jamais en sortir, quelle que soit sa silhouette.
    private func huge(_ s: Passport.Sticker, _ room: CGSize) -> CGFloat {
        let want = min(350, room.height * (Self.short(room) ? 0.34 : 0.44)), wide = StickerGauge(s.art, want).size.width
        return want * min(1, max(180, room.width - 40) / max(1, wide))
    }
    private func told(_ s: Passport.Sticker) -> String {
        (secret ? "Tu as découvert un sticker secret\u{00A0}! " : "") + "Nouveau sticker\u{00A0}: \(s.name). \(s.text)"
    }

    // MARK: Plusieurs

    private func several(_ room: CGSize) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            hand("Collés\u{00A0}!").accessibilityHidden(true)
            PosterFit("\(stickers.count) stickers", tone: .praline, cap: 52, lines: 1...2, ink: title, slams: false)
            if big { column.padding(.top, T.s3) } else if stickers.count > 3 { sheet } else { group(room) }
            if !big { Spacer(minLength: 0) }
            HStack(alignment: .bottom, spacing: T.s2) {
                VStack(alignment: .leading, spacing: 0) {
                    // En très grand texte, chacun a déjà son nom.
                    if !big, stickers.count < 4 { Text(reason ?? stickers.map(\.name).joined(separator: ", ")).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).accessibilityHidden(reason == nil) }
                    board
                }
                .frame(maxWidth: .infinity, alignment: .leading).modifier(Shown(on: landed))
                mascot(Self.short(room) ? 84 : 120)
            }
            .padding(.top, T.s3)
        }
        .foregroundStyle(ink)
    }
    /// Pourquoi le premier, le plus grand, est gagné : les noms se lisent sur les dessins. nil : un dessin n'est pas venu, on les écrit.
    private var reason: String? {
        guard let text = stickers.first?.text, !text.isEmpty, stickers.allSatisfy({ drawn.contains($0.id) }) else { return nil }
        return text
    }
    /// Deux ou trois : une composition, un grand et ses voisins. Les places sont celles de la maquette, en part du cadre.
    private func group(_ room: CGSize) -> some View {
        let wide = max(240, room.width - 36), tall = min(wide * 1.12, max(280, room.height * 0.46)), k = min(wide / 357, tall / 400)
        let three: [(x: CGFloat, y: CGFloat, side: CGFloat)] = [(0.32, 0.27, 252), (0.80, 0.44, 164), (0.38, 0.79, 216)]
        let two: [(x: CGFloat, y: CGFloat, side: CGFloat)] = [(0.34, 0.29, 252), (0.70, 0.77, 216)]
        let spots = stickers.count == 2 ? two : three
        return ZStack {
            ForEach(Array(zip(stickers, spots).enumerated()), id: \.element.0.id) { n, one in
                down(one.0, one.1.side * k, n, delay: Double(n) * StickDown.gap).position(x: wide * one.1.x, y: tall * one.1.y)
            }
        }
        .frame(width: wide, height: tall).padding(.horizontal, -6)
    }
    private var sheet: some View {
        StickerSheetLayout(rowGap: T.s3, gap: T.s1) {
            ForEach(Array(stickers.enumerated()), id: \.element.id) { n, s in
                down(s, StickerSheetLayout.side(s.id, base: 128), n, delay: pace(n)).sheetSeed(s.id)
            }
        }
        .padding(.horizontal, -T.s2)
    }
    /// Très grand texte : l'un sous l'autre, chacun avec son nom.
    private var column: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            ForEach(Array(stickers.enumerated()), id: \.element.id) { n, s in
                VStack(alignment: .leading, spacing: T.s1) { down(s, 180, n, delay: pace(n)); Text(s.name).font(.body.bold()).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true) }
            }
        }
    }
    /// Une grande file ne fait pas attendre plus longtemps qu'une petite.
    private func pace(_ n: Int) -> Double { Double(n) * min(StickDown.gap, 0.96 / Double(max(1, stickers.count))) }

    // MARK: Les pièces

    /// L'aplat monte d'abord (`Motion.flat`, 0,31 s) : parti avec lui, le sticker tombait derrière son bord, et l'on ne voyait que le coin se lever.
    private static let lead = 0.26
    /// Une vibration au contact, jamais une rafale : les trois premiers d'une petite file, espacés de 0,24 s. Une grande feuille, une scène
    /// sans mouvement (tous posés ensemble) ou passée d'un toucher : le premier seul, ou le toucher lui-même.
    private func rings(_ n: Int) -> Bool { !rushed && (n == 0 || !still && n < 3 && stickers.count < 4) }

    private func down(_ s: Passport.Sticker, _ side: CGFloat, _ n: Int, delay: Double) -> some View {
        StickDown(id: s.id, art: s.art, side: side, delay: Self.lead + delay, done: rushed, label: "Sticker \(s.name)", quiet: !rings(n)) {
            PlancheFresh.note(s.id) // sur la planche, il se collera une fois à la place de son dessin pâle
            onStuck(s)
            if s.art != nil, StickerPress.known(s.art, side: StickerGauge(s.art, side).side) != nil { drawn.insert(s.id) }
            withAnimation(still ? Motion.touch : Motion.unveil) { _ = stuck.insert(s.id) }
        }
    }
    private func hand(_ text: String) -> some View {
        Text(text).font(Annotation.font(34, relativeTo: .title)).foregroundStyle(title).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2).rotationEffect(.degrees(big ? 0 : -6), anchor: .leading).padding(.leading, T.s1).modifier(Shown(on: landed))
    }
    @ViewBuilder private var board: some View {
        if let onBoard {
            Button(action: onBoard) { Label("Voir ma planche", kit: .grid).font(.body.bold()).frame(minHeight: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()) // une action secondaire du kit : picto et mot
        }
    }
    /// Un lien de plus sous « Voir ma planche », quand il y a la place : sur un petit écran, le partage reste au détail du sticker. Un seul sticker,
    /// et jamais un secret.
    @ViewBuilder private func share(_ s: Passport.Sticker, _ room: CGSize) -> some View {
        if !secret, big || !Self.short(room) { StickerShareLink(id: s.id) }
    }
    /// Sa place est tenue dès l'ouverture : rien ne bouge quand elle fait la fête, après le vrai contact.
    @ViewBuilder private func mascot(_ side: CGFloat) -> some View {
        if !big { GrainPlayer(.celebrate, playing: landed, urgent: true, ink: secret ? T.crema : nil).frame(width: side, height: side).modifier(Shown(on: landed)).padding(.trailing, -T.s3).accessibilityHidden(true) }
    }

    /// Découvert au contact, derrière un bord net ; avant, sa place seule, et rien à toucher ni à lire.
    private struct Shown: ViewModifier {
        let on: Bool
        @Environment(\.accessibilityReduceMotion) private var still
        func body(content: Content) -> some View {
            content.modifier(Unveil(p: on ? 1 : 0, from: .bottom, bleed: T.s3)).animation(still ? nil : Motion.unveil, value: on)
                .allowsHitTesting(on).accessibilityHidden(!on)
        }
    }
}

/// « Partager ce sticker », là où il vient d'arriver : la révélation, et la feuille d'un échange. Un lien, pas un bouton de plus ; il ouvre la feuille
/// de partage du détail (StickerPartage), écrit comme une action secondaire, picto et mot. Il se vérifie lui-même : rien tant que la planche ne montre pas ce sticker, et jamais rien pour un secret,
/// même obtenu. Son encre est celle de l'écran qui le pose.
struct StickerShareLink: View {
    let id: String
    /// Après un échange, le Passeport date : il se relit, sans rien demander ni révéler, pour dire si le sticker est sur la planche.
    var rereads = false
    @EnvironmentObject private var router: AppRouter
    var body: some View { StickerShareLinkRow(id: id, passport: router.passport, rereads: rereads).id(id) }
}

private struct StickerShareLinkRow: View {
    let id: String
    @ObservedObject var passport: PassportModel
    let rereads: Bool
    @State private var busy = false
    @State private var trouble: String?
    @State private var job: Task<Void, Never>?

    private var mine: StickerObtenu? { passport.obtained.first { $0.id == id && !$0.isSecret } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let mine {
                Button { share(mine) } label: {
                    Label("Partager ce sticker", kit: .share).font(.body.bold()).multilineTextAlignment(.leading).frame(minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).disabled(busy).accessibilityHint("Envoie l’image, fond transparent").transition(.unveil(.top))
                if let trouble { Text(trouble).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).transition(.unveil(.top)) }
            }
        }
        .animation(Motion.change, value: mine?.id).animation(Motion.change, value: trouble)
        .task { if rereads { passport.glance() } }
        .onDisappear { job?.cancel() } // écran fermé : la feuille d'iOS ne s'ouvre pas après coup
        .onReceive(passport.$life.dropFirst()) { _ in StickerSending.close() }
    }

    /// Le dessin d'abord, puis la feuille. Un autre membre entre-temps : plus rien ne part. Les mots d'une panne sont ceux du détail.
    @MainActor private func share(_ mine: StickerObtenu) {
        guard !busy else { return }
        let life = passport.life
        busy = true; trouble = nil
        Haptic.action()
        job = Task {
            let png = await StickerImage.png(mine, from: passport)
            guard life == passport.life, !Task.isCancelled else { busy = false; return }
            trouble = if let png { StickerSending.open(mine, png: png) ? nil : "Le partage ne s’est pas ouvert. Réessaie." } else { "Le dessin n’a pas pu être chargé. Vérifie ta connexion, puis réessaie." }
            busy = false
            if let trouble { UIAccessibility.post(notification: .announcement, argument: trouble) }
        }
    }
}

/// Un sticker se révèle : l'écran dessous retire ce qu'il pose sous l'heure.
struct RevealUp: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Un aplat plein écran, ou une bande de travers : le même bord net que `.unveil`, qui compte aussi ce qui dépasse du cadre. Sans cela, la zone de
/// l'indicateur d'accueil resterait nue pendant la montée, puis se remplirait d'un coup.
extension AnyTransition {
    static func flood(_ from: Edge, bleed: CGFloat = 120) -> AnyTransition { .modifier(active: Flood(p: 0, from: from, bleed: bleed), identity: Flood(p: 1, from: from, bleed: bleed)) }
}
private struct Flood: ViewModifier {
    let p: Double
    let from: Edge, bleed: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View { content.modifier(Unveil(p: still ? 1 : p, from: from, bleed: bleed)).opacity(still ? p : 1) }
}
