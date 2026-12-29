import SwiftUI

// Deux bilans, deux objets : le mois est une feuille posée sur un aplat Cobalt, l'année une suite d'affiches. Les mots et les comptes viennent du site.

/// Un nombre en Bowlby. Le « 1 » y porte beaucoup de blanc à sa droite : « 11 » se lisait comme deux chiffres. L'air au-dessus et au-dessous se retire aussi.
private enum Digits {
    static func text(_ value: String, _ size: CGFloat) -> Text {
        var line = Text(verbatim: "")
        for digit in value {
            let tight: CGFloat = digit == "1" ? -0.13 * size : 0
            line = line + Text(verbatim: String(digit)).kerning(tight)
        }
        return line
    }
    static let above: CGFloat = 0.28, below: CGFloat = 0.38
    /// Le « 1 » part en retrait : il revient sur la marge.
    static func start(_ value: String, _ size: CGFloat) -> CGFloat { value.hasPrefix("1") ? -0.1 * size : 0 }
}

// MARK: Mon mois

/// « Mon mois » : les petites manies, telles que le site les compte et les dit.
struct MonthScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @State var month: String?
    @StateObject private var model = RecapModel<MonthRecap>()
    @Environment(\.dynamicTypeSize) private var size
    @EnvironmentObject private var router: AppRouter
    private struct Key: Equatable { let month: String?, round: Int, life: Int }

    /// Ce mois se raconte : la feuille mord sur l'aplat. Sinon (invité, attente, panne, manies coupées), l'aplat porte le nom de l'écran.
    /// Hors ligne, la ligne datée se pose entre l'aplat et la feuille : la feuille ne mord plus, elle la couvrirait.
    private var bite: CGFloat { model.heard.late ? 0 : MonthSheet.bite }
    private var told: MonthRecap? { model.heard.value.flatMap { $0.off ? nil : $0 } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head
                MemberGate(heard: model.heard, waiting: "Chargement de ton mois", retry: passport.retry) { m in
                    if m.off {
                        StateMessage(title: "Manies coupées", text: "Tu les as désactivées sur cet appareil.") { Button("Ouvrir les réglages") { router.go("/fr/profil/parametres/#manies") }.buttonStyle(ActStyle()) }
                    } else {
                        MonthSheet(recap: m).modifier(SheetLanding()).padding(.top, model.heard.late ? 56 : -bite).id(m.month) // un autre mois : une autre feuille se pose
                        if let text = m.shareText { Share(title: "Partager mon mois", text: text, apercu: "Mon mois en cafés", without: "\u{00A0}: ni café, ni quartier, ni horaire, ni ton nom").padding(.top, T.s2) } // serré : le bouton garde 12 points nets au-dessus du tampon de la barre
                    }
                }
                .padding(.horizontal, T.s4).padding(.top, told == nil ? T.s5 : model.heard.late ? T.s4 : 0)
            }
            .padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
            .background(T.crema) // la page couvre l'aplat du fond quand elle défile
        }
        .modifier(GrainScroll(active: active))
        .refreshable { await router.passport.refresh() }
        .background { VStack(spacing: 0) { T.cobalt.frame(height: 120); T.crema }.ignoresSafeArea() } // tirée vers le bas, la page reste Cobalt en haut
        .screenTop(title: "Mes petites manies", tone: .cobalt) {
            if let m = told {
                turn(.chevronLeft, "Mois précédent", m.previous)
                turn(.chevronRight, "Mois suivant", m.next)
            }
        }
        .task(id: Key(month: month, round: passport.round, life: passport.life)) { model.sync(router, "/api/me/month/" + (month.map { "?m=\($0)" } ?? ""), round: passport.round, life: passport.life, MonthRecap.init) }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if let m = told {
                Text("Mes petites manies").font(Annotation.font(20, relativeTo: .title3)).foregroundStyle(T.miel).dynamicTypeSize(...DynamicTypeSize.accessibility1) // une ligne : le mois et son nombre passent avant
                PosterFit(m.label, tone: .cobalt, cap: 64, lines: 1...2).topTitle().id(m.month)
                if m.current { Text("Jusqu’à aujourd’hui").font(.body.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.accessibility2) }
            } else {
                PosterFit("Mes petites manies", tone: .cobalt, cap: 64, lines: 1...2).topTitle()
            }
        }
        .foregroundStyle(T.crema).padding(.horizontal, T.s4).padding(.top, 64 + T.s2)
        .padding(.bottom, told == nil ? T.s6 : bite + T.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) }.clipShape(TornEdge(.bottom, depth: 10, seed: 7)) }
    }

    private func turn(_ icon: KitIcon.Name, _ label: String, _ to: String?) -> some View {
        Button { Haptic.choice(); month = to } label: { KitIcon(icon, size: 22).frame(width: T.tap, height: T.tap).opacity(to == nil ? 0.6 : 1) }
            .disabled(to == nil).accessibilityLabel(label)
    }
}

/// La feuille du mois : un très grand chiffre, les autres en une phrase, puis les manies.
private struct MonthSheet: View {
    /// Ce qu'elle prend sur l'aplat.
    static let bite: CGFloat = 96
    let recap: MonthRecap
    @Environment(\.dynamicTypeSize) private var size

    private var big: Bool { size.isAccessibilitySize }
    private var pose: GrainPose { recap.passages == 0 ? .empty : recap.lines.contains { $0.id == "boisson" } ? .latte : .cups }
    /// Ce que le site compte après les passages : « Dans 4 cafés différents, dont 2 nouveaux cafés. »
    private var others: String {
        let all = recap.figures.dropFirst().map { "\($0.value)\u{00A0}\($0.unit)" }
        guard let cafes = all.first else { return "" }
        return "Dans \(cafes)" + (all.count > 1 ? ", dont " + all.dropFirst().joined(separator: ", ") : "") + "."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            if recap.passages == 0 {
                Text("Aucun passage daté de ce mois dans ton passeport.").font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, big ? 0 : 136).padding(.bottom, big ? 0 : 52)
            }
            if let first = recap.figures.first { count(first) }
            if !recap.lines.isEmpty {
                InkDashes()
                VStack(alignment: .leading, spacing: T.s5) { ForEach(recap.lines) { l in habit(l, first: l.id == recap.lines.first?.id) } }
            }
        }
        .foregroundStyle(T.cobalt).padding(.vertical, 22).padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading)
        .background { T.paperHi.overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }.rotationEffect(.degrees(big ? 0 : -1)) } // le papier penche, pas les lignes qu'on lit
        .overlay(alignment: .topTrailing) { if !big { mascot } }
    }

    private var mascot: some View {
        ZStack {
            Circle().fill(T.miel).overlay { Circle().strokeBorder(T.cobalt, lineWidth: T.stroke) }.frame(width: 148, height: 148)
            GrainView(pose).frame(width: 156)
        }
        .rotationEffect(.degrees(6)).offset(x: -2, y: -44).accessibilityHidden(true)
    }

    private func count(_ f: MonthRecap.Figure) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            if big { // déjà une affiche : sa taille ne bouge plus, et ses chiffres restent serrés
                Digits.text(f.value, 96).font(.custom("BowlbyOne-Regular", fixedSize: 96)).lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.top, -96 * Digits.above).padding(.bottom, -96 * Digits.below).padding(.leading, Digits.start(f.value, 96)).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Le nombre final tient sa place, invisible ; le compte s'écrit dessus, avec les mêmes réglages : rien ne bouge autour de lui.
                Digits.text(f.value, 118).font(.custom("BowlbyOne-Regular", size: 118, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.4).hidden()
                    .overlay(alignment: .leading) { MonthCount(value: f.value).frame(width: 186, alignment: .leading) } // la largeur de la ligne, pas celle du nombre final : « 10 » ne rapetisse pas dans la place de « 11 »
                    .padding(.top, -T.s5).padding(.bottom, -40).padding(.leading, Digits.start(f.value, 118)).frame(maxWidth: 186, alignment: .leading)
            }
            Text(f.unit).font(.title3.weight(.heavy))
            if !others.isEmpty { Text(others).font(.subheadline) }
        }
        .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
    private func habit(_ l: MonthRecap.Line, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            Text(l.title).font(.subheadline).foregroundStyle(T.muted)
            if first, !big { Underlined { CarnetName(l.name, size: 32); GeometryReader { g in Scribble(.underline, width: g.size.width) } } }
            else { CarnetName(l.name, size: first ? 32 : 24) }
            if let note = l.note { Text(note).font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.top, 2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// Le grand nombre du mois se compte une fois, quand il se voit, comme ceux de l'année. Il part d'un nombre qui a autant de chiffres que lui
/// (de 0 pour 7, de 10 pour 12) : la ligne garde sa largeur, donc sa taille, du début à la fin. « Réduire les animations » : il est écrit.
private struct MonthCount: View {
    let value: String
    @State private var p = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Counting(p: still ? 1 : p, from: Self.start(value), to: Int(value), text: value)
            .onSight(0.5) { if $0, p == 0 { withAnimation(still ? nil : Ease.pose.over(0.45)) { p = 1 } } }
    }
    static func start(_ value: String) -> Int { value.count < 2 ? 0 : Int(pow(10, Double(value.count - 1))) }

    private struct Counting: View, Animatable {
        var p: Double
        let from: Int, to: Int?, text: String
        var animatableData: Double { get { p } set { p = newValue } }
        var body: some View {
            let shown = to.map { $0 > from ? String(from + Int((Double($0 - from) * p).rounded())) : text } ?? text
            Digits.text(shown, 118).font(.custom("BowlbyOne-Regular", size: 118, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.4)
        }
    }
}

/// La feuille du mois se pose, une fois : elle arrive de 16 points plus haut, de travers, passe un rien de l'autre côté et reste (le ticket, M15).
/// Rien ne se déplace autour d'elle, et elle se lit et se touche dès la première image. Revenue d'un autre écran, elle est déjà posée.
/// « Réduire les animations » : elle est posée d'emblée.
private struct SheetLanding: ViewModifier {
    @State private var p = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.modifier(Laid(p: still ? 1 : p)).onAppear { if p == 0 { withAnimation(still ? nil : Motion.scene(0.55)) { p = 1 } } }
    }
    private struct Laid: ViewModifier, Animatable {
        var p: Double
        var animatableData: Double { get { p } set { p = newValue } }
        private static let turn = Keys([(at: 0, value: -2.5, ease: .pose), (at: 0.6, value: 0.7, ease: .inOut), (at: 1, value: 0, ease: .pose)])
        func body(content: Content) -> some View {
            content.rotationEffect(.degrees(Self.turn(p)), anchor: .top).offset(y: -16 * (1 - Ease.pose(span(p, 0, 0.6))))
        }
    }
}

/// Un nom, puis son trait de feutre : le nom se compose d'abord, dans la largeur de la feuille, et le trait prend la sienne.
private struct Underlined: Layout {
    /// La hauteur du trait, en part de sa largeur (`Scribble`).
    private static let rise: CGFloat = 18 / 200
    private func room(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGSize { subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let name = room(proposal, subviews)
        return CGSize(width: name.width, height: name.height + T.s1 + name.width * Self.rise)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let name = room(proposal, subviews)
        subviews[0].place(at: b.origin, anchor: .topLeading, proposal: ProposedViewSize(width: proposal.width, height: nil))
        subviews[1].place(at: CGPoint(x: b.minX, y: b.minY + name.height + T.s1), anchor: .topLeading, proposal: ProposedViewSize(width: name.width, height: name.width * Self.rise))
    }
}

// MARK: Mon année

/// « Mon année en cafés » : une affiche par donnée, qu'on fait défiler une à une. La dernière garde les quartiers, les stickers et le partage.
struct YearScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @StateObject private var model = RecapModel<YearRecap>()
    @State private var open: Passport.Slot?
    /// L'affiche affichée.
    @State private var at: String?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.accessibilityReduceMotion) private var still
    private struct Key: Equatable { let round: Int, life: Int }
    /// Hors ligne : de quand date le bilan lui-même, pas le passeport.
    private var late: String? { model.heard.late ? PassportLate.text(model.heard.readAt) : nil }

    /// En très grand texte, ou lues par VoiceOver, les affiches se suivent simplement : rien n'est coupé à la hauteur de l'écran.
    private var plain: Bool { size.isAccessibilitySize || spoken }
    private var title: String { story.map { "Mon année \($0.year)" } ?? "Mon année en cafés" }
    private var story: YearRecap? { model.heard.value.flatMap { $0.pages.isEmpty ? nil : $0 } }

    var body: some View {
        let posters = story.map(YearPoster.all) ?? [], now = posters.firstIndex { $0.id == at } ?? 0
        Group {
            if let story, !plain { paged(story, posters) } else { flowing(posters) }
        }
        .background((posters.isEmpty ? T.crema : posters[now].tone.ground).ignoresSafeArea()) // tirée au-delà du bord, l'affiche garde son aplat
        .screenTop(title: title, tone: posters.isEmpty || plain ? .crema : posters[now].tone, plate: story == nil || plain ? .scrolled : .never) {
            if !posters.isEmpty, !plain {
                Text("\(now + 1) sur \(posters.count)").font(.subheadline.bold()).monospacedDigit().padding(.horizontal, T.s3).accessibilityLabel("Affiche \(now + 1) sur \(posters.count)")
            }
        }
        .stickerPage($open, router)
        .task(id: Key(round: passport.round, life: passport.life)) { model.sync(router, "/api/me/year/", round: passport.round, life: passport.life, YearRecap.init) }
    }

    // MARK: Affiche par affiche

    private func paged(_ y: YearRecap, _ posters: [YearPoster]) -> some View {
        GeometryReader { g in
            let room = YearRoom(width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom, top: g.safeAreaInsets.top + 64, bottom: g.safeAreaInsets.bottom)
            Group {
                if #available(iOS 17, *) { column(y, posters, room) } else { cards(y, posters, room) }
            }
            .ignoresSafeArea()
        }
    }
    @available(iOS 17, *) private func column(_ y: YearRecap, _ posters: [YearPoster], _ room: YearRoom) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) { ForEach(posters) { p in poster(p, y, posters, room).frame(minHeight: room.height, alignment: .top) } }.scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging).scrollPosition(id: $at).scrollIndicators(.hidden)
        .refreshable { await router.passport.refresh() }
    }
    /// iOS 16 : les mêmes affiches, côte à côte.
    private func cards(_ y: YearRecap, _ posters: [YearPoster], _ room: YearRoom) -> some View {
        TabView(selection: Binding(get: { at ?? posters.first?.id ?? "" }, set: { at = $0 })) {
            ForEach(posters) { p in
                Group {
                    if p.page == nil { ScrollView { poster(p, y, posters, room).frame(minHeight: room.height, alignment: .top) }.background(p.tone.ground) }
                    else { poster(p, y, posters, room) }
                }
                .tag(p.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }
    @ViewBuilder private func poster(_ p: YearPoster, _ y: YearRecap, _ posters: [YearPoster], _ room: YearRoom) -> some View {
        if let page = p.page {
            YearPage(page: page, tone: p.tone, room: room, year: p == posters.first ? y.year : nil, late: p == posters.first ? late : nil) {
                guard let i = posters.firstIndex(of: p), i + 1 < posters.count else { return }
                Haptic.choice()
                withAnimation(still ? nil : Motion.flat) { at = posters[i + 1].id }
            }
        } else {
            YearEnd(year: y, tone: p.tone) { open = $0 }.padding(.top, room.top).padding(.bottom, room.bottom + T.s6)
                .frame(minHeight: room.height, alignment: .top).background(p.tone.ground)
        }
    }

    // MARK: L'une sous l'autre

    /// Très grand texte et VoiceOver, et tout ce qui n'est pas encore une année : invité, attente, panne, année vide.
    private func flowing(_ posters: [YearPoster]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TapedTitle(title, size: .lead).topTitle().padding(.horizontal, T.s4).padding(.top, 64).padding(.bottom, T.s5)
                if let story {
                    if let late { OfflineBanner(text: late).padding(.horizontal, T.s4).padding(.bottom, T.s4) }
                    ForEach(posters) { p in
                        if let page = p.page { YearLines(page: page, tone: p.tone) }
                        else { YearEnd(year: story, tone: p.tone) { open = $0 }.padding(.vertical, T.s6).background(p.tone.ground) }
                    }
                } else {
                    MemberGate(heard: model.heard, waiting: "Chargement de ton année", retry: passport.retry) { y in
                        StateMessage(title: String(y.year), text: "\(String(y.year)) attend son premier café.", pose: .coffeeBreak) { EmptyView() }
                    }
                    .padding(.horizontal, T.s4)
                }
            }
            .padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .refreshable { await router.passport.refresh() }
        .background(T.crema.ignoresSafeArea())
    }
}

/// Une affiche de l'année et son aplat. `page` nil : la dernière.
private struct YearPoster: Identifiable, Equatable {
    let id: String, page: YearRecap.Page?, tone: Tone
    /// Un aplat par affiche, jamais deux fois le même de suite. La dernière porte des stickers : du papier.
    static func all(_ y: YearRecap) -> [YearPoster] {
        let tones: [Tone] = [.cobalt, .miel, .tomate, .crema]
        return y.pages.enumerated().map { i, p in YearPoster(id: p.id, page: p, tone: tones[i % tones.count]) } + [YearPoster(id: "fin", page: nil, tone: y.pages.count % tones.count == 0 ? .miel : .crema)]
    }
}
private struct YearRoom { let width, height, top, bottom: CGFloat }

private extension YearRecap.Page {
    /// La mascotte que le site donne à cet écran.
    var pose: GrainPose {
        switch id {
        case "cafes": .cups
        case "tampons": .checkIn
        case "quartiers": .orient
        case "stickers": .collection
        case "comptoir": .favorite
        case "mois": .milestone
        case "serie": .cycling
        case "boisson": .latte
        case "premier": .discover
        default: .celebrate
        }
    }
}
private extension Tone {
    /// L'encre d'un grand chiffre : Miel sur Cobalt, Espresso sur Miel et Tomate, Tomate sur le papier.
    var figure: Color { switch self { case .cobalt: T.miel; case .miel, .tomate, .praline: T.espresso; case .crema: T.tomateText } }
}

/// Une affiche : le titre, un chiffre qui prend la largeur, la mascotte, et ce que ça veut dire sur un papier.
private struct YearPage: View {
    let page: YearRecap.Page
    let tone: Tone
    let room: YearRoom
    /// La première dit de quelle année on parle. La mascotte cède la hauteur.
    let year: Int?
    /// La première dit que le site ne répond pas.
    let late: String?
    let next: () -> Void
    @State private var near = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: T.s2) {
                if let late { OfflineBanner(text: late) }
                if let year { Text(verbatim: "Mon année \(year)").font(Annotation.font(20, relativeTo: .title3)).foregroundStyle(tone.figure) }
                PosterFit(page.title, tone: tone, cap: 50, lines: 1...2, slams: false)
                if let value = page.value { YearCount(value: value, ink: tone.figure, size: points(value), when: near) }
                else if let name = page.name { PosterFit(name, tone: tone, cap: 84, lines: 1...3, ink: tone.figure).padding(.top, T.s2) }
            }
            mascot.layoutPriority(-1) // debout au-dessus du papier : ses pieds sont à quelques points du bas du dessin
            paper
            Button(action: next) {
                HStack(spacing: T.s2) { Text("Suite").font(.body.bold()); KitIcon(Self.onward, size: 18) }.frame(minWidth: 88, minHeight: T.tap).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).foregroundStyle(tone.ink).frame(maxWidth: .infinity).padding(.top, T.s3)
        }
        .padding(.horizontal, T.s4).padding(.top, room.top + T.s1).padding(.bottom, room.bottom + T.s2)
        .frame(width: room.width, height: room.height, alignment: .topLeading)
        .background { ZStack { tone.ground; Trame(.grain, tone: tone) } }.clipped()
        .onSight(0.6) { near = $0 }
    }
    /// Les affiches descendent ; sous iOS 16, elles passent de côté.
    private static var onward: KitIcon.Name { if #available(iOS 17, *) { .chevronDown } else { .chevronRight } }
    /// Un ou deux chiffres prennent toute la largeur ; trois ou quatre s'y tiennent. Sur un petit écran, la hauteur décide.
    private func points(_ value: String) -> CGFloat {
        let wide = (room.width - T.s4 * 2) / (CGFloat(max(1, value.count)) * 0.76)
        return min(248, wide, room.height * 0.27)
    }
    private var mascot: some View {
        ZStack {
            if tone == .cobalt || tone == .tomate { Circle().fill(tone == .cobalt ? T.miel : T.paperHi).padding(T.s2) } // au trait, le grain se perd sur ces aplats
            GrainView(page.pose)
        }
        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 250, maxHeight: 250).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .accessibilityHidden(true)
    }
    private var paper: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            CarnetName(page.unit, size: 21)
            if let note = page.note { Text(note).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: 300, alignment: .leading)
        .background { T.paperHi.clipShape(TornEdge(.horizontal, depth: 6, seed: TornEdge.seed(page.id))) }
        .rotationEffect(.degrees(-1.5)).accessibilityElement(children: .combine)
    }
}

/// Le chiffre qui se compte, une fois, quand son affiche arrive.
private struct YearCount: View {
    let value: String, ink: Color, size: CGFloat, when: Bool
    @State private var p = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Digits.text(value, size).font(.custom("BowlbyOne-Regular", fixedSize: size)).lineLimit(1).fixedSize().hidden()
            .overlay(alignment: .leading) { Rolling(p: still ? 1 : p, total: Int(value), text: value, size: size) }
            .foregroundStyle(ink).padding(.top, -size * Digits.above).padding(.bottom, -size * Digits.below).padding(.leading, Digits.start(value, size))
            .accessibilityElement(children: .ignore).accessibilityLabel(value)
            .onChange(of: when) { play($0) }.onAppear { play(when) }
    }
    private func play(_ on: Bool) { if on, p == 0 { withAnimation(.easeOut(duration: 0.45)) { p = 1 } } }

    private struct Rolling: View, Animatable {
        var p: Double
        let total: Int?, text: String, size: CGFloat
        var animatableData: Double { get { p } set { p = newValue } }
        var body: some View {
            Digits.text(total.map { String(Int((Double($0) * p).rounded())) } ?? text, size).font(.custom("BowlbyOne-Regular", fixedSize: size)).lineLimit(1).fixedSize()
        }
    }
}

/// La même donnée quand les affiches se suivent.
private struct YearLines: View {
    let page: YearRecap.Page, tone: Tone
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterText(text: page.title, font: .lead).foregroundStyle(tone.title)
            // Très grand texte : `PosterFit` s'arrête à 48, et le nombre devenait plus petit que ses mots.
            if size.isAccessibilitySize, let value = page.value {
                Digits.text(value, 96).font(.custom("BowlbyOne-Regular", fixedSize: 96)).foregroundStyle(tone.figure).lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.top, -96 * Digits.above).padding(.bottom, -96 * Digits.below).padding(.leading, Digits.start(value, 96))
            } else { PosterFit(page.value ?? page.name ?? "", tone: tone, cap: 84, lines: 1...3, ink: tone.figure, slams: false) }
            Text(page.unit).font(.body.bold())
            if let note = page.note { Text(note).font(.body) }
        }
        .foregroundStyle(tone.ink).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4).padding(.vertical, T.s6)
        .frame(maxWidth: .infinity, alignment: .leading).background(tone.ground).accessibilityElement(children: .combine)
    }
}

/// La dernière affiche : l'année, ses quartiers, ses stickers, et le partage.
private struct YearEnd: View {
    let year: YearRecap, tone: Tone
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            VStack(alignment: .leading, spacing: T.s1) {
                PosterFit(String(year.year), tone: tone, cap: 104, lines: 1...1, slams: false)
                Text(plural(year.passages, "passage", "passages")).font(.title3.weight(.heavy))
            }
            if !year.quartiers.isEmpty {
                VStack(alignment: .leading, spacing: T.s3) { TapedTitle("Tes quartiers", tone: tone); Flow { ForEach(year.quartiers, id: \.self) { AttrChip(label: $0, passive: true) } } }
            }
            if !year.stickers.isEmpty {
                VStack(alignment: .leading, spacing: T.s4) {
                    TapedTitle("Tes stickers", tone: tone, tilt: 1.5)
                    Rangs(columns: size.isAccessibilitySize ? 1 : 3, gap: T.s2, rowGap: T.s5) { ForEach(year.stickers) { s in StickerCell(slot: .held(s), side: 92) { open($0) } } }
                }
            }
            if let text = year.shareText { Share(title: "Partager mon année", text: text, apercu: "Mon année en cafés", tone: tone) }
        }
        .foregroundStyle(tone.ink).padding(.horizontal, T.s4).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Le partage du système, avec le texte du site et rien d'autre.
private struct Share: View {
    let title: String, text: String, apercu: String
    var without = ""
    var tone = Tone.crema
    static func item(_ text: String) -> String { "\(text)\n\(Site.base.absoluteString)" }
    var body: some View {
        VStack(spacing: T.s2) {
            Text(verbatim: "«\u{00A0}\(text.replacingOccurrences(of: "(\\d) ", with: "$1\u{00A0}", options: .regularExpression))\u{00A0}»").font(.body.weight(.semibold)).foregroundStyle(tone.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text("Seul ce texte part, avec l’adresse du site\(without).").font(.footnote).foregroundStyle(tone == .crema ? T.muted : tone.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Partager(texte: Self.item(text), .bilan(apercu)) { Label(title, kit: .share) }.buttonStyle(ActStyle(main: tone != .miel)).padding(.top, T.s1)
        }
        .frame(maxWidth: .infinity)
    }
}
