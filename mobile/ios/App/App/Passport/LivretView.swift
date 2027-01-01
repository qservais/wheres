import SwiftUI
import UIKit

// Le livret du Passeport : ses intercalaires, ses pages qui se tournent au doigt, et sa première ouverture. En très grand texte, il se déplie.

struct LivretView: View {
    let passport: Passport
    @ObservedObject var model: PassportModel
    let active: Bool
    /// La largeur du livret, donnée par l'écran. Mesurée ici puis gardée, elle restait parfois à une valeur d'avant la pose, et le livret doublait de hauteur.
    let wide: CGFloat
    let open: (Passport.Slot) -> Void
    @EnvironmentObject private var router: AppRouter
    /// Les tampons d'avant viennent du journal, lu tranche après tranche.
    @StateObject private var journal = JournalModel(filter: JournalFilter())
    /// La page ouverte ; nil : le livret est fermé, sur sa couverture.
    @State private var page: Feuille?
    @State private var opened: Bool
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 470
    @Environment(\.dynamicTypeSize) private var size

    init(passport: Passport, model: PassportModel, active: Bool, wide: CGFloat, open: @escaping (Passport.Slot) -> Void) {
        self.passport = passport; self.model = model; self.active = active; self.wide = wide; self.open = open
        let known = LivretMemory.opened || UIAccessibility.isReduceMotionEnabled // sans mouvement, il est ouvert d'emblée
        _opened = State(initialValue: known)
        if known { LivretMemory.opened = true }
        _page = State(initialValue: known ? Livret(passport, tampons: 1).feuilles.first : nil)
    }

    private struct Key: Equatable { let round: Int, life: Int }
    /// Les tampons, un mois par page. La page du prochain vient du Passeport ; dès que le journal dit la même chose, il donne aussi les mois d'avant.
    /// `complete` : tout est lu, le nombre de pages d'un mois ne grandira plus.
    private var stamps: Stamps {
        guard let log = journal.heard.value, log.visits.prefix(passport.recent.count).map(\.id) == passport.recent.map(\.id) else { return (Livret.parMois(passport.recent), false) }
        return (Livret.parMois(log.visits), log.next == nil)
    }
    private typealias Stamps = (pages: [[Passport.Visit]], complete: Bool)

    var body: some View {
        let stamps = stamps, livret = Livret(passport, tampons: stamps.pages.count)
        Group { if size.isAccessibilitySize { unfolded(livret, stamps) } else { book(livret, stamps) } }
            .task(id: Key(round: model.round, life: model.life)) { if !passport.recent.isEmpty { journal.sync(router, round: model.round, life: model.life) } }
            .task(id: active) { await firstTime(livret) }
            .onChange(of: page) { ahead($0, of: stamps.pages.count) }
            .onChange(of: livret) { page = $0.keep(page) }
            #if DEBUG
            .onChange(of: router.anchor) { a in if active, let a, let there = pilot(a, livret) { page = there; router.anchor = nil } }
            #endif
    }

    private func book(_ livret: Livret, _ stamps: Stamps) -> some View {
        VStack(spacing: 0) {
            Intercalaires(livret: livret, city: passport.active, page: $page)
            BookView(pages: livret.feuilles, selection: $page, ratio: wide / high, name: { title($0, stamps) }) {
                LivretCover(passport: passport, stickers: Array(model.stickers.prefix(3)), side: min(108, (room + 24) / 3))
            } page: { leaf($0, stamps, livret, room: room) }
            .environment(\.leafTotal, journal.heard.value?.next == nil)
        }
    }
    /// Toutes les pages au même format.
    private var high: CGFloat { Self.high(wide, tall) }
    /// 470 de haut : le livret, son journal et sa planche tiennent au-dessus de la barre. Plus haut sur un grand écran ou en grand texte.
    /// Petit écran (375 × 667) : 52 de moins, pour que le pied de la page reste au-dessus du tampon de la barre, et que « Journal » et « Planche »,
    /// dessous, se lisent entiers au-dessus de la capsule.
    static func high(_ wide: CGFloat, _ tall: CGFloat) -> CGFloat { ShellView.short ? max(400, min(tall, 640) - 52) : max(min(tall, 640), wide / 0.8) }
    /// Ce que le plat et les marges d'une page laissent à son contenu.
    private var room: CGFloat { max(200, wide - 69) }

    /// Le dépliant : les pages l'une sous l'autre, droites, sur toute la largeur. Des tampons, les derniers seulement ; le journal a les autres.
    private func unfolded(_ livret: Livret, _ stamps: Stamps) -> some View {
        VStack(spacing: T.s4) {
            ForEach(livret.feuilles.filter { $0.onglet != .tampons || $0 == .tampons(0) }) { f in
                leaf(f, stamps, livret, room: max(200, wide - 40)).id(Self.anchor(f))
            }
        }
    }
    private static func anchor(_ f: Feuille) -> String {
        switch f {
        case .ville: "ville"
        case .quartiers(_, let i): i == 0 ? "quartiers" : "quartiers:\(i)"
        case .tampons: "tampons"
        case .semaine: "semaine"
        case .villes(let i): i == 0 ? "villes" : "villes:\(i)"
        }
    }

    @ViewBuilder private func leaf(_ f: Feuille, _ stamps: Stamps, _ livret: Livret, room: CGFloat) -> some View {
        switch f {
        case .ville: VillePage(passport: passport, turn: { turn(to: $0, in: livret) }, open: open)
        case .quartiers(let slug, let i): QuartiersPage(city: passport.active?.name ?? "", slots: passport.districts(of: slug), at: i, room: room, high: high - 12, open: open)
        case .tampons(let i): TamponsPage(visits: stamps.pages.indices.contains(i) ? stamps.pages[i] : [], first: i == 0, room: room, high: high - 12, foot: repere(stamps, i))
        case .semaine: SemainePage(streak: passport.streak, quest: passport.quest)
        case .villes(let i): VillesPage(cities: Livret.slice(passport.cities, i, Livret.villesParPage), count: passport.cities.count, room: room, high: high - 12, foot: villes(i))
        }
    }
    /// « Décembre · 1/3 » : le mois de la page, et sa place parmi les pages de ce mois.
    private func repere(_ stamps: Stamps, _ i: Int) -> String {
        Livret.repere(stamps.pages, i, year: Cafe.calendar.component(.year, from: Clock.now()), complete: stamps.complete).label(empty: "Mes tampons")
    }
    private func villes(_ i: Int) -> String {
        let pages = Livret.pages(passport.cities.count, Livret.villesParPage)
        return pages > 1 ? "Mes villes · \(i + 1)/\(pages)" : "Mes villes"
    }
    /// Ce que VoiceOver dit de la page, après son numéro.
    private func title(_ f: Feuille, _ stamps: Stamps) -> String {
        switch f {
        case .ville: return passport.active?.name ?? "Ton passeport est vierge"
        case .quartiers: return "Quartiers de \(passport.active?.name ?? "")"
        case .tampons(let i):
            guard stamps.pages.indices.contains(i), !stamps.pages[i].isEmpty else { return "Mes tampons" }
            return "Mes tampons, " + repere(stamps, i).replacingOccurrences(of: " · ", with: ", page ").replacingOccurrences(of: "/", with: " sur ")
        case .semaine: return "Cette semaine"
        case .villes: return "Mes villes"
        }
    }
    /// Une ligne de la page de la ville mène à une autre page : le livret tourne jusqu'à elle. Déplié, en très grand texte, l'écran défile jusqu'à elle.
    private func turn(to f: Feuille, in livret: Livret) {
        guard let there = livret.feuilles.contains(f) ? f : livret.first(of: f.onglet) else { return }
        guard size.isAccessibilitySize else { page = there; return }
        router.anchor = Self.anchor(there)
        DispatchQueue.main.async { router.anchor = nil } // la même ligne, touchée deux fois, défile deux fois
    }

    /// La première fois après la connexion : le passeport arrive fermé, puis sa couverture se tourne. Un doigt plus rapide l'emporte.
    private func firstTime(_ livret: Livret) async {
        guard active, !opened else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "WCFerme") { return } // une capture de la couverture
        #endif
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard !Task.isCancelled else { return }
        opened = true; LivretMemory.opened = true
        if page == nil { page = livret.feuilles.first }
    }
    /// Les pages d'avant se lisent avant qu'on y arrive.
    private func ahead(_ f: Feuille?, of count: Int) {
        guard case .tampons(let i) = f, i >= count - 2, journal.heard.value?.next != nil else { return }
        journal.more(router)
    }

    #if DEBUG
    /// Le pilote : « semaine », « quartiers », « page:avant » (plus ancienne), « page:apres » (plus récente).
    private func pilot(_ a: String, _ livret: Livret) -> Feuille? {
        guard !size.isAccessibilitySize else { return nil }
        let at: Int? = if case .tampons(let i) = page { i } else { nil }
        switch a {
        case "ville": return livret.first(of: .ville)
        case "quartiers": return livret.feuilles.first { if case .quartiers = $0 { true } else { false } }
        case "tampons": return .tampons(0)
        case "semaine": return livret.first(of: .semaine)
        case "villes": return livret.first(of: .villes)
        case "page:avant": return livret.keep(.tampons(at.map { $0 + 1 } ?? 0))
        case "page:apres": return .tampons(max(0, (at ?? 0) - 1))
        default: return nil
        }
    }
    #endif
}

/// Le livret s'est-il déjà ouvert devant ce membre, sur cet iPhone ? Oublié quand il s'en va.
enum LivretMemory {
    private static let key = "livretOuvert"
    static var opened: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { if newValue != opened { UserDefaults.standard.set(newValue, forKey: key) } }
    }
}

/// La couverture du membre, la même sur le livret et sur le document : le titre, le timbre de sa ville collé dans le coin, et au bas un papier déchiré avec ses
/// derniers cachets, ses stickers posés sur le bord. Rien n'y est inventé : sans tampon ni sticker, le mot de la maison garde la place.
struct LivretCover: View {
    let passport: Passport?
    let stickers: [Passport.Sticker]
    let side: CGFloat
    /// Le titulaire, sur le document : « @lea », puis « Membre depuis octobre 2026 ».
    var who: [String] = []
    /// La place gardée au collage : le document est seul sur son écran, le livret a des pages dessous.
    var room: CGFloat = 104
    private var visits: [Passport.Visit] { Array((passport?.recent ?? []).prefix(4)) }

    var body: some View {
        BookCover {
            VStack(alignment: .leading, spacing: T.s3) {
                HStack(alignment: .top, spacing: T.s2) {
                    VStack(alignment: .leading, spacing: 2) { Text("Where’s Coffee?"); Text("Passeport café") }.font(.subheadline.bold()).frame(maxWidth: .infinity, alignment: .leading)
                    if let stamp = passport?.active?.stamp { Timbre(path: stamp).frame(width: 116).rotationEffect(.degrees(5)).padding(.trailing, -T.s1) }
                }
                PosterFit("Mon passeport", tone: .cobalt, cap: 58, lines: 2...2, slams: false).multilineTextAlignment(.leading)
                if !who.isEmpty { VStack(alignment: .leading, spacing: 2) { ForEach(Array(who.enumerated()), id: \.offset) { Text($1).font($0 == 0 ? .title3.bold() : .subheadline).lineLimit(1).minimumScaleFactor(0.5) } } } // un pseudo ne se coupe pas
                if visits.isEmpty {
                    Spacer(minLength: T.s2)
                    Image(decorative: "WQuestion").resizable().scaledToFit().frame(maxWidth: 176, minHeight: 72, idealHeight: 88, maxHeight: 132).frame(maxWidth: .infinity) // il cède sa place
                    Spacer(minLength: T.s2)
                    row(side).frame(maxWidth: .infinity, minHeight: stickers.isEmpty ? 0 : side)
                } else { GeometryReader { g in collage(g.size).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom) }.frame(minHeight: room) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, T.s2)
        }
    }
    /// Ils se chevauchent, collés à la main.
    private func row(_ side: CGFloat) -> some View { HStack(spacing: -T.s3) { ForEach(stickers) { CoverSticker(sticker: $0, side: side) } } }

    /// Le papier va d'un bord du cadre à l'autre ; les stickers le tiennent. Il prend la place qui reste et n'allonge jamais le livret : deux rangées de
    /// cachets, une seule, ou les stickers seuls.
    @ViewBuilder private func collage(_ free: CGSize) -> some View {
        let wide = (free.width + T.s3 * 2 - T.s4 * 2 - T.s3) / 2, tall = wide * CachetView.ratio
        let all = (visits.count + 1) / 2
        let fits = { (side: CGFloat) in min(all, max(0, Int((free.height - (stickers.isEmpty ? T.s5 : side + T.s3) - T.s4 + T.s3) / (tall + T.s3)))) }
        let side = fits(side) >= 1 ? side : 72, lines = fits(side)
        if lines == 0 { row(min(self.side, free.height)) } else {
            VStack(spacing: 0) {
                if !stickers.isEmpty { row(side).padding(.bottom, -side * 0.4).zIndex(1) }
                LazyVGrid(columns: [GridItem(.fixed(wide), spacing: T.s3), GridItem(.fixed(wide))], spacing: T.s3) {
                    ForEach(visits.prefix(lines * 2)) { v in CachetView(id: v.id, day: v.day, side: wide, pale: v.status != .confirmed) }
                }
                .padding(.top, stickers.isEmpty ? T.s5 : side * 0.4 + T.s3).padding(.bottom, T.s4).frame(maxWidth: .infinity)
                .background { T.crema.torn([.top, .bottom], seed: TornEdge.seed("couverture")) }
                .rotationEffect(.degrees(-1.2)).padding(.horizontal, -T.s3)
            }
        }
    }
}

/// Un sticker de la couverture : rien tant que son dessin n'est pas prêt, puis il se colle. Déjà lu, il est posé d'emblée.
private struct CoverSticker: View {
    let sticker: Passport.Sticker
    let side: CGFloat
    @State private var known: Bool
    @State private var ready = false
    init(sticker: Passport.Sticker, side: CGFloat) {
        self.sticker = sticker; self.side = side
        _known = State(initialValue: StickerPress.known(sticker.art, side: StickerGauge(sticker.art, side).side) != nil)
    }
    var body: some View {
        let gauge = StickerGauge(sticker.art, side)
        ZStack {
            if ready { StickDown(id: sticker.id, art: sticker.art, side: side, quiet: true).transition(.identity) }
            else if known { StickerView(art: sticker.art, id: sticker.id, side: side).transition(.identity) }
        }
        .frame(width: gauge.size.width, height: gauge.size.height)
        .task(id: StickerPress.key(sticker.art, gauge.side, .sticker)) {
            guard !known, !ready else { return }
            // Une lecture ratée rend le jeton de la maison : la couverture s'en passe, et redemande deux fois.
            for pause in [0, 2, 6] as [UInt64] {
                try? await Task.sleep(nanoseconds: pause * 1_000_000_000)
                _ = await StickerPress.cut(sticker.art, side: gauge.side)
                guard !Task.isCancelled else { return }
                if StickerPress.isPrivate(sticker.art) || StickerPress.known(sticker.art, side: gauge.side) != nil { ready = true; return }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Les intercalaires

/// Quatre onglets au plus, coupés dans le papier de leurs pages. Celui de la page ouverte dépasse et prend sa couleur.
private struct Intercalaires: View {
    let livret: Livret
    let city: Passport.City?
    @Binding var page: Feuille?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        // Le nom de la ville d'abord, puis « Ville » s'il est trop long ; en grand texte, la rangée se fait glisser.
        ViewThatFits(in: .horizontal) {
            row(name, pad: 14); row(name, pad: 9); row(name, pad: 5); row("Ville", pad: 9); row("Ville", pad: 5)
            ScrollView(.horizontal, showsIndicators: false) { row(name, pad: 9) }
        }
        .padding(.leading, 18).padding(.trailing, 6).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel("Pages du passeport")
    }
    private var name: String { city?.name ?? "Ville" }

    private func row(_ name: String, pad: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: T.s1) {
            ForEach(livret.onglets, id: \.self) { o in
                let on = page?.onglet == o
                Button { if let first = livret.first(of: o), !on || page != first { page = first } } label: { tab(o, title(o, name), on: on, pad: pad) }
                    .buttonStyle(TabPress()).accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityLabel(o == .ville ? city?.name ?? "Ville" : title(o, name))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
    private func title(_ o: Onglet, _ name: String) -> String {
        switch o {
        case .ville: name
        case .tampons: "Tampons"
        case .semaine: "Semaine"
        case .villes: "Mes villes"
        }
    }

    private func tab(_ o: Onglet, _ title: String, on: Bool, pad: CGFloat) -> some View {
        let paper = on ? tone(o) : T.paperLo
        return Text(title).font(.footnote.bold()).lineLimit(1).foregroundStyle(on && paper == T.cobalt ? T.crema : T.cobalt)
            .padding(.horizontal, pad).padding(.vertical, 9).frame(minWidth: 40, minHeight: on ? 42 : 36)
            .background { TabCut().fill(paper) }
            .overlay { TabCut().stroke(T.cobalt, lineWidth: 1) }
            .animation(still ? nil : Motion.change, value: on)
            .frame(minHeight: T.tap, alignment: .bottom).contentShape(Rectangle())
    }
    /// La couleur du haut de la page, pour que l'onglet en fasse partie.
    private func tone(_ o: Onglet) -> Color {
        switch o {
        case .ville:
            if case .quartiers = page { return T.crema }
            return city?.complete == true ? T.miel : T.cobalt
        case .tampons: return T.paperHi
        case .semaine: return T.miel
        case .villes: return T.crema
        }
    }
    private struct TabPress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.offset(y: configuration.isPressed ? 2 : 0).animation(Motion.touch, value: configuration.isPressed) }
    }
}

/// Deux coins arrondis en haut, le bas ouvert sur le livret.
private struct TabCut: Shape {
    func path(in r: CGRect) -> Path {
        let c: CGFloat = 6
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
            p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
    }
}

// MARK: L'attente

/// Le livret avant la première réponse : ouvert, vide, à sa place. Il ne lit aucune donnée, donc rien d'un autre membre, et ne montre aucun chiffre.
struct LivretShape: View {
    let wide: CGFloat
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 470
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: T.s1) {
                blank(T.cobalt, 62, 42); blank(T.paperLo, 80, 36); blank(T.paperLo, 80, 36)
                Spacer(minLength: 0)
            }
            .padding(.leading, 18).frame(height: T.tap, alignment: .bottom)
            VStack(spacing: 0) { head; foot }
                .frame(maxWidth: .infinity).frame(height: LivretView.high(wide, tall) - 12).background(T.paperHi)
                .padding(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 11))
                .background { ZStack { T.espresso.opacity(0.2).offset(y: 5); T.cobalt } }
        }
        .allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel("Chargement de ton passeport")
    }
    private func blank(_ paper: Color, _ w: CGFloat, _ h: CGFloat) -> some View { TabCut().fill(paper).overlay { TabCut().stroke(T.cobalt, lineWidth: 1) }.frame(width: w, height: h) }
    private var head: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            EmptyLine(width: 110, tone: .cobalt)
            EmptyLine(width: 190, height: 54, tone: .cobalt)
            EmptyLine(width: 130, height: 18, tone: .cobalt)
            EmptyLine(width: 400, height: 40, tone: .cobalt)
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).frame(maxWidth: .infinity, alignment: .leading).frame(height: VillePage.head)
        .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
    }
    private var foot: some View {
        HStack(spacing: T.s4) {
            EmptySlot(.round).frame(width: 100, height: 100)
            VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: 160); EmptyLine(width: 130); EmptyLine(width: 90) }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s5).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
