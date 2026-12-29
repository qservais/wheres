import SwiftUI

/// « Ma planche » : un album imprimé d'avance en une encre. Chaque sticker gagné se colle en couleurs à la place de son dessin, famille par famille.
/// Le dernier passe la couture, en tête.
struct BoardScreen: View {
    let active: Bool
    @ObservedObject var model: PassportModel
    @State private var view: BoardView
    @State private var open: Passport.Slot?
    @State private var online = true
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var still

    init(view: BoardView, active: Bool, model: PassportModel) { self.active = active; self.model = model; _view = State(initialValue: view) }

    private var album: PlancheAlbum? {
        guard case .ready(let p) = model.heard.shown else { return nil }
        return PlancheAlbum(p, stickers: model.stickers)
    }

    var body: some View {
        let album = album, blank = album?.blank == true
        GeometryReader { room in
            ScrollViewReader { roll in
                ScrollView { page(album, wide: room.size.width).background(GrainProbe()) }
                    .modifier(GrainScroll(active: active))
                    .refreshable { await router.passport.refresh() }
                    #if DEBUG
                    .onChange(of: router.anchor) { pilot($0, album, roll) }
                    .onChange(of: album == nil) { _ in pilot(router.anchor, album, roll) } // demandé avant la fin de la lecture
                    #endif
            }
        }
        .background { (blank ? T.miel : T.cobalt).ignoresSafeArea() }
        .screenTop(title: "Ma planche", tone: blank ? .miel : .cobalt) { if album != nil, !blank { BoardFilter(view: view, pick: show) } }
        .stickerPage($open, router)
        .onReceive(router.dock.$online) { online = $0 }
        .onAppear { model.load() } // ouverte par un lien, hors de l'onglet Passeport
    }

    private func page(_ album: PlancheAlbum?, wide: CGFloat) -> some View {
        let leaf = min(430, max(0, wide - 2 * T.s2 - 2 * T.s3)) // ce que la feuille laisse aux stickers
        return VStack(spacing: 0) {
            BoardHead(wide: wide, count: model.stickers.count, newest: album?.newest, nearest: album?.nearest, view: album?.blank == false ? view : .all,
                      blank: album?.blank == true, late: model.heard.late || !online && album != nil) { open = $0 }.zIndex(1)
            if let album { BoardSheet(album: album, view: album.blank ? .all : view, leaf: leaf) { open = $0 } } else { waiting(leaf) }
        }
        .padding(.bottom, T.s6)
    }
    /// Pas encore de planche : ce qui l'explique se lit sur la feuille.
    private func waiting(_ leaf: CGFloat) -> some View {
        VStack(spacing: 0) {
            if model.heard.shown == .waiting { EmptyBoard(leaf: leaf) }
            MemberGate(heard: model.heard, waiting: "Chargement de ta planche", retry: model.retry) { _ in EmptyView() }
        }
        .padding(.horizontal, T.s3).padding(.vertical, T.s5).frame(maxWidth: .infinity, minHeight: 420, alignment: .top).background(T.crema).padding(.horizontal, T.s2)
    }

    private func show(_ next: BoardView) { withAnimation(still ? nil : Motion.unveil) { view = next } }

    #if DEBUG
    /// Le script des captures : « sticker:outremeuse » ouvre un sticker de la planche ; le reste est une famille, ou « mystere ».
    private func pilot(_ anchor: String?, _ album: PlancheAlbum?, _ roll: ScrollViewProxy) {
        guard active, let anchor, let album else { return }
        if anchor.hasPrefix("sticker:") {
            let id = String(anchor.dropFirst(8)), slots = album.families.flatMap(\.slots)
            guard let slot = slots.first(where: { $0.id == id }) else { return }
            open = slot
        } else { roll.scrollTo(anchor, anchor: .top) }
        router.anchor = nil
    }
    #endif
}

// MARK: Choisir

/// Tout, Obtenus, À gagner. Ce qui est montré se lit dans la capsule.
private struct BoardFilter: View {
    let view: BoardView, pick: (BoardView) -> Void
    private static let choices: [(BoardView, String)] = [(.all, "Tout"), (.held, "Obtenus"), (.toWin, "À gagner")]
    private var name: String { Self.choices.first { $0.0 == view }?.1 ?? "Tout" }

    var body: some View {
        Menu {
            ForEach(Self.choices, id: \.0) { choice, name in
                Toggle(name, isOn: Binding(get: { choice == view }, set: { _ in Haptic.choice(); pick(choice) }))
            }
        } label: {
            HStack(spacing: T.s1) { Text(name).font(.subheadline.bold()); KitIcon(.chevronDown, size: 18) }
                .padding(.leading, T.s3).padding(.trailing, T.s2).frame(minHeight: T.tap).contentShape(Capsule()) // serré : à 320, la plaque du titre tient à côté
        }
        .accessibilityLabel("Stickers montrés").accessibilityValue(name)
    }
}

// MARK: L'en-tête

/// Le titre et le compte sur Cobalt ; sur Miel, avec la mascotte, tant que rien n'est collé.
/// L'en-tête dit la même chose que le filtre : « Tout » et « Obtenus » montrent ce qui est collé et le dernier sticker ; « À gagner », l'objectif
/// public le plus avancé, son compte et son dessin en une encre. Un secret n'y passe jamais : `nearest` ne lit que les objectifs de la feuille.
private struct BoardHead: View {
    let wide: CGFloat, count: Int, newest: Passport.Sticker?, nearest: Passport.Goal?, view: BoardView, blank: Bool, late: Bool
    let pick: (Passport.Slot) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    private var ahead: Bool { view == .toWin }
    /// Plus grand que tous ceux de la feuille : c'est lui qu'on voit en premier. Le dessin à gagner cède un peu de place à sa fraction.
    private var hero: CGFloat { ahead ? min(180, wide * 0.46) : min(204, wide * 0.52) }
    /// Un bord net descend : ce qui était là sort par le bas pendant que la suite entre par le haut, sur la même ligne.
    private var wipe: AnyTransition { .asymmetric(insertion: .unveil(.top), removal: .unveil(.bottom)) }
    /// Un dessin tout en long ou tout en large se réduit : il ne touche ni le titre, ni le compte.
    private func side(_ art: String?) -> CGFloat {
        let box = StickerGauge(art, hero).size
        return hero * min(1, wide * 0.56 / max(1, box.width), hero * 0.96 / max(1, box.height))
    }
    /// « Planche » va d'une marge à l'autre ; « Ma » garde la même taille.
    private var cap: CGFloat { min(82, max(48, (wide - 2 * T.s4) * 0.198)) }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            PosterFit("Ma\nplanche", tone: blank ? .miel : .cobalt, cap: cap, lines: 2...2).topTitle()
            if late { OfflineBanner(text: PassportLate.text(router.passport.heard.readAt)) }
            if blank { start } else { tally }
        }
        .padding(.horizontal, T.s4).padding(.top, 64 + T.s2).padding(.bottom, blank ? T.s5 : T.s6).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) { if blank, !big { GrainView(.collection).frame(maxWidth: 200).padding(.leading, 190).offset(y: 24) } }
    }

    /// Le grand nombre et ses mots, puis le dessin qui passe la couture. Chacun change à sa façon avec le filtre.
    private var tally: some View {
        ZStack(alignment: .topLeading) {
            if ahead { if let nearest { next(nearest).transition(wipe) } } else if newest != nil { total.transition(wipe) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.trailing, big ? 0 : hero + T.s1).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) { if !big { lead.offset(x: 2, y: T.s6 + 46) } }
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            BoardCount(word: String(count), wide: wide)
            Text(count == 1 ? "sticker collé" : "stickers collés").font(.headline.bold()).foregroundStyle(T.crema)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(plural(count, "sticker collé", "stickers collés"))
    }

    /// « À gagner » : le compte de l'objectif le plus avancé, son nom, et la porte vers sa page.
    private func next(_ goal: Passport.Goal) -> some View {
        let kicker = goal.current > 0 ? "Le plus avancé" : "Pour commencer"
        return Button { Haptic.choice(); pick(.toWin(goal)) } label: {
            VStack(alignment: .leading, spacing: T.s2) {
                BoardCount(word: goal.fraction, wide: wide)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name).font(.headline.bold()).lineLimit(2)
                    Text(kicker).font(.subheadline)
                }
                .foregroundStyle(T.crema).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(kicker)\u{00A0}: \(goal.name), \(goal.spoken)").accessibilityHint("Ouvre ce sticker")
    }

    /// Ce qui passe la couture. Collé : le dernier sticker, un décor, il est déjà dans la feuille ; il se pose à son arrivée et repart derrière un bord net.
    /// À gagner : le dessin imprimé d'avance, qui monte de la feuille et s'ouvre au doigt. VoiceOver a déjà la ligne d'à côté.
    @ViewBuilder private var lead: some View {
        if ahead {
            if let nearest {
                Button { Haptic.choice(); pick(.toWin(nearest)) } label: { StickerSlot(art: nearest.art, id: nearest.id, side: side(nearest.art), urgent: true) }
                    .buttonStyle(PeelStyle()).accessibilityHidden(true).id(nearest.id).transition(.unveil(.bottom))
            }
        } else if let newest {
            LiftedSticker(art: newest.art, id: newest.id, side: side(newest.art)).id(newest.id).allowsHitTesting(false)
                .transition(.asymmetric(insertion: .identity, removal: .unveil(.top)))
        }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            Text("Le premier arrive avec ta première visite.").font(.title3.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: big ? .infinity : 172, alignment: .leading)
            Button("Explorer les cafés") { router.choose(.home) }.buttonStyle(ActStyle(on: .miel)).fixedSize(horizontal: !big, vertical: false)
        }
    }
}

/// Le compte, calé sur la marge et serré. Dans Bowlby, le 1 a la chasse des autres chiffres : « 13 » s'écrirait « 1 3 ». L'interligne de la police part aussi.
/// `word` : un nombre (« 13 ») ou une fraction (« 4/6 »), qui rapetisse pour tenir à côté du dessin.
private struct BoardCount: View {
    let word: String, wide: CGFloat
    @ScaledMetric(relativeTo: .largeTitle) private var scaled: CGFloat = 90
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let fit: CGFloat = word.count < 3 ? 1 : word.count == 3 ? 0.7 : word.count == 4 ? 0.58 : word.count == 5 ? 0.48 : 0.4
        let em: CGFloat = min(scaled, size.isAccessibilitySize ? 126 : min(96, wide * 0.235)) * fit
        let lead: CGFloat = word.hasPrefix("1") ? -0.1 : word.hasPrefix("4") ? 0 : -0.03 // l'encre touche la marge, comme le titre ; le 4 n'a pas de blanc à gauche
        set(word.map(String.init), em).font(.custom("BowlbyOne-Regular", fixedSize: em)).foregroundStyle(T.miel).lineLimit(1).fixedSize()
            .padding(.leading, lead * em).padding(.top, -0.32 * em).padding(.bottom, -0.42 * em)
    }
    private func set(_ digits: [String], _ em: CGFloat) -> Text {
        var line = Text(verbatim: "")
        for (n, d) in digits.enumerated() {
            let next = n + 1 < digits.count ? digits[n + 1] : nil
            var gap: CGFloat = 0
            if next != nil, d == "1" { gap -= 0.17 }
            if next == "1" { gap -= 0.06 }
            line = line + Text(verbatim: d).kerning(gap * em)
        }
        return line
    }
}

// MARK: La feuille

private struct BoardSheet: View {
    let album: PlancheAlbum, view: BoardView, leaf: CGFloat, pick: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    private var ground: Color { album.blank ? T.miel : T.cobalt }
    /// Le sticker de tête descend sous la couture : la première famille lui laisse la place.
    private var top: CGFloat { album.blank || size.isAccessibilitySize ? T.s6 : 44 }

    var body: some View {
        Group {
            // Un sticker par ligne : les familles deviennent si hautes que la pile paresseuse se trompait de hauteur, et le bas s'ouvrait sur une page vide.
            if size.isAccessibilitySize { VStack(spacing: 0) { leaves } } else { LazyVStack(spacing: 0) { leaves } }
        }
        .padding(.top, top).padding(.bottom, T.s6)
        .id(view).transition(.asymmetric(insertion: .unveil(.top), removal: .identity)) // la nouvelle feuille se déroule sur l'ancienne
        .frame(maxWidth: .infinity).background(T.crema).padding(.horizontal, T.s2)
    }
    @ViewBuilder private var leaves: some View {
        let families = album.shown(view)
        ForEach(Array(families.enumerated()), id: \.element.id) { n, family in
            VStack(spacing: 0) {
                if n > 0 { Perforation(ground: ground) }
                BoardFamily(family: family, left: n.isMultiple(of: 2), leaf: leaf, pick: pick)
            }
            .id(family.id)
        }
        BoardEnd(ground: ground, open: album.open, view: view, cut: !families.isEmpty && view != .held).id("mystere")
    }
}

/// Une famille : son étiquette, son compte en face, et ses stickers posés comme on les colle.
private struct BoardFamily: View {
    let family: PlancheAlbum.Family, left: Bool, leaf: CGFloat, pick: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .headline) private var digits: CGFloat = 17
    private var big: Bool { size.isAccessibilitySize }

    var body: some View {
        VStack(spacing: T.s5) {
            if big {
                VStack(alignment: .leading, spacing: T.s2) { TapedTitle(family.title, tilt: 0); tally }.frame(maxWidth: .infinity, alignment: .leading) // côte à côte, un mot se couperait
                rows
            } else {
                HStack(spacing: T.s3) {
                    if !left { tally; Spacer(minLength: 0) }
                    TapedTitle(family.title, tilt: left ? -2.5 : 2)
                    if left { Spacer(minLength: 0); tally }
                }
                loose
            }
        }
        .padding(.horizontal, T.s3)
    }

    @ViewBuilder private var tally: some View {
        if let t = family.tally {
            Text(tight: "\(t.held)/\(t.all)", size: digits).font(.custom("BowlbyOne-Regular", size: 17, relativeTo: .headline)).foregroundStyle(T.cobalt).fixedSize()
                .accessibilityLabel("\(t.held) sur \(t.all)")
        }
    }
    /// Des rangées de deux et de trois, un grand à côté d'un moyen : la composition vient du rang, donc un gain ne déplace rien.
    private var loose: some View {
        VStack(spacing: T.s4) {
            ForEach(PlancheAlbum.rows(family.slots.count, flip: !left)) { row in
                StickerSheetLayout(rowGap: T.s4) {
                    ForEach(row.places) { p in piece(family.slots[p.id], leaf * p.share) }
                }
            }
        }
    }
    private func piece(_ slot: Passport.Slot, _ side: CGFloat) -> some View {
        BoardPiece(slot: slot, side: side, pick: pick).id(slot.id).sheetSeed(slot.id)
    }
    private var rows: some View {
        VStack(alignment: .leading, spacing: size >= .accessibility3 ? T.s5 : T.s4) { ForEach(family.slots) { BoardRow(slot: $0, pick: pick) } }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// La feuille avant sa première lecture : deux rangées de places en pointillés, aux tailles qu'elles auront.
private struct EmptyBoard: View {
    let leaf: CGFloat
    var body: some View {
        VStack(spacing: T.s4) {
            ForEach(PlancheAlbum.rows(5, flip: false)) { row in
                StickerSheetLayout(rowGap: T.s4) {
                    ForEach(row.places) { p in EmptySlot(.round).frame(width: leaf * p.share, height: leaf * p.share).sheetSeed("attente-\(p.id)") }
                }
            }
        }
        .padding(.top, T.s5).accessibilityHidden(true)
    }
}

/// Un sticker collé, qui se soulève sous le doigt, ou sa place imprimée avec ce qui en est fait.
/// Celui qui vient d'être gagné (`PlancheFresh`) se colle une fois sur son dessin pâle, quand sa place se voit : sans vibration, le gain a déjà eu
/// la sienne. Il se touche pendant ce temps comme les autres. « Réduire les animations » : il est collé, à plat.
private struct BoardPiece: View {
    let slot: Passport.Slot, side: CGFloat, pick: (Passport.Slot) -> Void
    @State private var fresh: Bool
    @State private var seen = false
    @State private var stuck = false

    init(slot: Passport.Slot, side: CGFloat, pick: @escaping (Passport.Slot) -> Void) {
        self.slot = slot; self.side = side; self.pick = pick
        _fresh = State(initialValue: slot.isHeld && PlancheFresh.has(slot.id))
    }

    var body: some View {
        Button { Haptic.choice(); pick(slot) } label: {
            if fresh, case .held(let s) = slot {
                // 0,35 s : l'écran finit d'arriver, puis il tombe. Un secret n'a pas de dessin pâle à couvrir.
                StickDown(id: s.id, art: s.art, side: side, play: seen, delay: 0.35, awaiting: !StickerPress.isPrivate(s.art), quiet: true) { PlancheFresh.clear(s.id); stuck = true }
                    .contentShape(Rectangle()).onSight(0.6) { if $0 { seen = true } }
            } else { BoardArt(slot: slot, side: side, counted: true) }
        }
        .buttonStyle(PeelStyle()).accessibilityLabel(slot.onBoard)
        .task(id: stuck) { await rest() }
    }
    /// Une fois plaqué, il redevient un sticker comme les autres, qui se soulève sous le doigt. Seulement si son dessin est gardé : sinon
    /// l'échange laisserait un blanc, et il reste tel qu'il s'est collé.
    private func rest() async {
        guard stuck, case .held(let s) = slot, StickerPress.known(s.art, side: StickerGauge(s.art, side).side) != nil else { return }
        try? await Task.sleep(nanoseconds: UInt64((StickDown.length - StickDown.contact + 0.1) * 1_000_000_000))
        if !Task.isCancelled { fresh = false }
    }
}

private struct BoardArt: View {
    let slot: Passport.Slot, side: CGFloat
    var tilted = true, counted = false
    var body: some View {
        switch slot {
        case .held(let s): StickerView(art: s.art, id: s.id, side: side, tilted: tilted)
        case .toWin(let g):
            VStack(spacing: T.s1) {
                StickerSlot(art: g.art, id: g.id, side: side)
                if counted { Text(tight: "\(g.current)/\(g.target)", size: 13).font(.custom("BowlbyOne-Regular", size: 13, relativeTo: .footnote)).foregroundStyle(T.cobalt).fixedSize() }
            }
            .contentShape(Rectangle())
        }
    }
}

/// Très grand texte : un par ligne, droit, son nom écrit à côté.
private struct BoardRow: View {
    let slot: Passport.Slot, pick: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    private var state: String { switch slot { case .held: "Obtenu"; case .toWin(let g): "\(g.current) sur \(g.target)" } }

    var body: some View {
        Button { Haptic.choice(); pick(slot) } label: {
            // Aux trois plus grandes tailles, le nom prend toute la largeur : à côté du dessin, « Outremeuse » se couperait.
            // Seul sur sa ligne, le dessin grandit : c'est lui qu'on collectionne, pas son nom.
            let alone = size >= .accessibility3
            let line = alone ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s4))
            line {
                BoardArt(slot: slot, side: alone ? 176 : 104, tilted: false).frame(width: alone ? nil : 124)
                VStack(alignment: .leading, spacing: T.s1) {
                    Text(slot.name).font(.headline).dynamicTypeSize(...DynamicTypeSize.accessibility4)
                    Text(state).font(.subheadline)
                }
                .foregroundStyle(T.cobalt).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PeelStyle()).accessibilityLabel(slot.onBoard)
    }
}

/// Entre deux familles, la feuille se détache : un pointillé, et une encoche à chaque bord.
private struct Perforation: View {
    let ground: Color
    var body: some View {
        Canvas { ctx, size in
            let y = size.height / 2, r: CGFloat = 8
            for x in [0, size.width] { ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(ground)) }
            let line = Path { p in p.move(to: CGPoint(x: T.s4, y: y)); p.addLine(to: CGPoint(x: size.width - T.s4, y: y)) }
            ctx.stroke(line, with: .color(T.cobalt.opacity(0.4)), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        .frame(height: 16).padding(.top, 22).padding(.bottom, 26).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Le bas de la feuille. Le jeton Mystère est toujours le même : ni compte, ni indice, ni réponse au doigt.
private struct BoardEnd: View {
    let ground: Color, open: Bool, view: BoardView, cut: Bool
    private var idle: Bool { view != .held && !open }
    var body: some View {
        VStack(spacing: 0) {
            if cut { Perforation(ground: ground) } // « Obtenus » n'a rien dessous : la feuille s'arrête à sa dernière famille
            VStack(spacing: T.s4) {
                if idle { Text("Aucun objectif en cours.").font(.body.weight(.semibold)) }
                else if view != .held { Text("Chaque café compte une fois.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) } // revenir deux fois au même n'avance pas un objectif
                if view == .all { Image("Mystere").resizable().scaledToFit().frame(width: 92, height: 92).padding(.top, T.s2).accessibilityElement().accessibilityLabel("Mystère").accessibilityAddTraits(.isImage) }
            }
            .foregroundStyle(T.cobalt).multilineTextAlignment(.center).padding(.horizontal, T.s4)
        }
    }
}
