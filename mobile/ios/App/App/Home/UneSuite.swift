import SwiftUI

// Sous la une : le passeport, la sélection, les quartiers, puis tout le guide. Une rubrique sans contenu disparaît.

/// Un seul rappel : un bon qui finit, un objectif tout près, ou le premier tampon. Le sticker visé se montre en couleurs, et la phrase dit qu'il reste à gagner.
struct PassportPanel: View {
    @ObservedObject var model: AccueilModel
    @ObservedObject var store: ExploreStore
    let member: Bool
    @ObservedObject private var dock = AppRouter.shared.dock
    @Environment(\.dynamicTypeSize) private var type
    /// Le grain du rappel est sous les yeux. Celui du premier tampon ne bouge pas : pas d'encre avant une visite.
    @State private var seen = false

    private struct Said { let kicker: String, title: String, text: String, link: String; var sticker: String?; var pose: GrainPose?; var grain: GrainMove?; var tone = Tone.praline; var stamp = false; let act: @MainActor () -> Void }
    private var said: Said {
        let router = AppRouter.shared, open: @MainActor () -> Void = { router.choose(.passport) }
        let reminder = model.mine(on: Clock.now())?.reminder
        switch reminder {
        case .bon(let id, let title, let cafe, let last):
            return Said(kicker: "Ton bon", title: "Jusqu’au \(Heure.day(last, now: Clock.now()))", text: "\(title), chez \(cafe).", link: "Voir le bon", grain: .sip) { router.nav.push(.shop(.bon(id))) }
        case .goal(let id, let name, let left, let sticker, let cafe):
            let missing = cafe.flatMap { id in store.cafes.first { $0.id == id } }
            return Said(kicker: "Ton passeport", title: left == 1 ? "Encore\nun café !" : "Encore\n\(left) cafés", text: id.hasPrefix("quartier:") ? "Pour finir \(QuartierNom.colle(QuartierNom.avecArticle(name)))." : "Pour gagner le sticker « \(name.replacingOccurrences(of: " · ", with: "\u{00A0}· ")) ».", link: missing == nil ? "Ouvrir mon passeport" : "Voir le café manquant", sticker: sticker) { if let missing { HomeDoor.cafe(missing.route) } else { open() } }
        case .first, nil:
            if member, reminder == nil {
                let p = model.mine?.progress.flatMap { $0.visited > 0 ? $0 : nil }
                return Said(kicker: "Ton passeport", title: p.map { "\($0.visited) sur \($0.total)" } ?? "Tes tampons,\ntes stickers", text: p.map { "\($0.visited == 1 ? "Café visité" : "Cafés visités") à \(model.name)." } ?? "Tout ce que tu as gagné.", link: "Ouvrir mon passeport", pose: .collection, act: open)
            }
            return Said(kicker: member ? model.mine?.firstName.map { "Bienvenue, \($0)" } ?? "Bienvenue" : "Le passeport", title: "Ton premier\ntampon", text: "Au comptoir, tamponne ta visite\u{00A0}: ton passeport garde la trace\u{00A0}du\u{00A0}café.", link: member ? "Ouvrir mon passeport" : "Découvrir le passeport", grain: .stamp, tone: .miel, stamp: true, act: open)
        }
    }
    var body: some View {
        let s = said
        if s.stamp { first(s) } else { whole(s) }
    }
    /// Le premier tampon : le geste ici même, et le passeport à côté.
    private func first(_ s: Said) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            words(s) { EmptyView() }.accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: T.s1) {
                Button { AppRouter.shared.stampHere() } label: { HStack(spacing: T.s2) { NavPicto(.stamp, size: 24); Text("Tamponner sur place") }.frame(maxWidth: .infinity) }
                    .buttonStyle(UneAct(fill: T.cobalt, ink: T.crema))
                    .accessibilityHint(dock.online ? "Choisis d’abord le café" : StampTrouble.cut).accessibilityValue(dock.online ? "" : Trouble.offline.title) // les mots du tampon de la barre
                UneLink(title: s.link) { s.act() }.frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, T.s4).padding(.vertical, T.s5).frame(maxWidth: .infinity, alignment: .leading).background(s.tone.ground)
    }
    private func words<Link: View>(_ s: Said, @ViewBuilder link: () -> Link) -> some View {
        // En petit, le Cobalt sur Praline n'a que 4,23:1 : son encre plus sombre. Les titres le gardent.
        let ink = s.tone == .praline ? T.encrePraline : T.cobalt
        return HStack(alignment: .center, spacing: T.s2) {
            VStack(alignment: .leading, spacing: type.isAccessibilitySize ? T.s4 : T.s2) {
                Surtitre(text: s.kicker, ink: ink)
                UnePoster(s.title, cap: 29, tone: s.tone, roof: false)
                Text(s.text).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                link()
            }
            .foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                if let art = s.sticker { StickerView(art: art, id: art, side: 136) } else if let grain = s.grain { Group { if grain == .stamp { GrainDrawing(move: .stamp, ms: 0, paper: true) } else { GrainPlayer(grain, playing: seen, paper: true) } }.frame(width: 132, height: 132).onSight(0.6) { if $0 { seen = true } } } else if let pose = s.pose { GrainCut(pose, side: 132) }
            }
        }
    }
    private func whole(_ s: Said) -> some View {
        Button { s.act() } label: {
            words(s) { HStack(spacing: T.s3) { Text(s.link).font(.body.weight(.bold)).multilineTextAlignment(.leading); KitIcon(.arrowRight, size: 22) }.grainAside().padding(.top, T.s2) }
                .padding(.leading, T.s4).padding(.trailing, T.s3).padding(.vertical, T.s5).frame(maxWidth: .infinity, alignment: .leading).background(s.tone.ground)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel([s.kicker, s.title.replacingOccurrences(of: "\n", with: " "), s.text].joined(separator: ". ").replacingOccurrences(of: "!.", with: "!")).accessibilityHint(s.link).accessibilityAddTraits(.isButton).accessibilityInputLabels([s.link])
    }
}

/// La sélection : son titre, deux adresses en photo, et la liste entière quand elle a sa page.
struct SelectionBlock: View {
    let selection: Accueil.Selection
    let cafes: [Cafe]
    let now: Date
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            HStack(spacing: T.s4) { Surtitre(text: "La sélection").fixedSize(); if !type.isAccessibilitySize { Rectangle().fill(T.cobalt).frame(height: T.stroke) } }
            UneTitle(spoken: selection.title, lines: (type.isAccessibilitySize ? [selection.title] : Self.cut(selection.title)).map { .init(text: $0, cap: 34) }, underline: true) { GrainView(selection.grain).frame(width: 104, height: 104) }.zIndex(1)
            if let intro = selection.intro, !intro.isEmpty { Text(intro).font(.body).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true) }
            let pair = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s5)) : AnyLayout(Pair())
            pair { ForEach(Array(cafes.prefix(2).enumerated()), id: \.element.id) { n, cafe in piece(cafe, tall: n == 1) } }
            .padding(.horizontal, -4)
            if let url = selection.url.flatMap(Site.media) { UneLink(title: "Voir les \(selection.count) adresses") { AppRouter.shared.visit(url) } }
        }
        .padding(.horizontal, T.s4)
    }
    private func piece(_ cafe: Cafe, tall: Bool) -> some View {
        CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
            VStack(alignment: .leading, spacing: T.s2) {
                UnePhoto(cafe: cafe, ratio: type.isAccessibilitySize ? 1.2 : tall ? 0.86 : 1.18, tilt: tall ? 2 : -1.6, width: 640).overlay(alignment: .top) { Scotch(width: 58, tilt: tall ? 6 : -6).offset(y: -8) }.alignmentGuide(.photoEnd) { $0[.bottom] }
                HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                    Text(cafe.shortName).font(.headline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    KitIcon(.arrowUpRight, size: 20)
                }
                .padding(.top, T.s2).padding(.horizontal, 4).grainAside()
                Text(cafe.street).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
    }
    /// Deux lignes de longueurs voisines.
    static func cut(_ title: String) -> [String] {
        let words = title.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [title] }
        let k = (1..<words.count).min { a, b in gap(words, a) < gap(words, b) }!
        return [words[..<k].joined(separator: " "), words[k...].joined(separator: " ")]
    }
    private static func gap(_ w: [String], _ k: Int) -> Int { abs(w[..<k].joined(separator: " ").count - w[k...].joined(separator: " ").count) }
}

/// Deux tirages côte à côte, le premier un peu plus large ; leurs photos finissent à la même hauteur, leurs noms commencent ensemble.
private struct Pair: Layout {
    private let gap: CGFloat = T.s3, share: CGFloat = 0.55
    private func widths(_ whole: CGFloat) -> [CGFloat] { [(whole - gap) * share, (whole - gap) * (1 - share)] }
    /// Où finit la photo de chacun : ce que dit son repère.
    private func measure(_ whole: CGFloat, _ views: Subviews) -> [(size: CGSize, photo: CGFloat)] {
        zip(views, widths(whole)).map { v, w in let d = v.dimensions(in: ProposedViewSize(width: w, height: nil)); return (CGSize(width: w, height: d.height), d[.photoEnd]) }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let whole = proposal.width ?? 360, all = measure(whole, subviews), top = all.map(\.photo).max() ?? 0
        return CGSize(width: whole, height: all.map { top - $0.photo + $0.size.height }.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let all = measure(bounds.width, subviews), top = all.map(\.photo).max() ?? 0
        var x = bounds.minX
        for (v, m) in zip(subviews, all) {
            v.place(at: CGPoint(x: x, y: bounds.minY + top - m.photo), proposal: ProposedViewSize(width: m.size.width, height: nil))
            x += m.size.width + gap
        }
    }
}
private extension VerticalAlignment {
    enum PhotoEnd: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.bottom] } }
    static let photoEnd = VerticalAlignment(PhotoEnd.self)
}

extension Cafe {
    /// La rue, sans numéro ni code postal.
    var street: String {
        let first = address.split(separator: ",").first.map(String.init) ?? address
        return first.replacingOccurrences(of: #"\s+\d.*$"#, with: "", options: .regularExpression)
    }
}

/// Le quartier de la semaine.
struct QuartierBlock: View {
    let quartier: Accueil.Quartier
    let cafe: Cafe
    let now: Date
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        SideBySide(alignment: .center, gap: T.s4, stacked: T.s4) {
            VStack(alignment: .leading, spacing: T.s3) {
                UnePoster("Côté \(QuartierNom.court(quartier.name))", cap: 28, same: true)
                Text(HomeEdition.cafes(quartier.cafeCount) + (quartier.tourMeters > 0 ? ", \(Cafes.label(meters: Double(quartier.tourMeters))) à pied pour en faire le tour." : ".")).font(.body).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true)
                SideBySide(alignment: .center, gap: T.s2) {
                    if let art = quartier.sticker { StickerView(art: art, id: art, side: 72) }
                    UneLink(title: "Voir \(cafe.shortName)") { HomeDoor.cafe(cafe.route) } // nommé, même sur deux lignes : au-dessus, on parle de tout un quartier
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
                UnePhoto(cafe: cafe, ratio: type.isAccessibilitySize ? 1.2 : 0.76, tilt: 1.8, width: 640).overlay(alignment: .top) { Scotch(width: 54, tilt: 5).offset(y: -7) }
            }
            .frame(width: type.isAccessibilitySize ? nil : ShellView.short ? 116 : 126)
        }
        .padding(.horizontal, T.s4)
    }
}

/// Tout le guide, un café au hasard, et le retour en haut.
struct GuideEnd: View {
    @ObservedObject var model: AccueilModel
    @ObservedObject var store: ExploreStore
    let up: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            UneMain(title: "Tous les cafés de \(model.name)") { HomeDoor.catalogue() }
            if !store.cafes.isEmpty { RandomCafe(store: store).frame(maxWidth: .infinity) }
            UneLink(title: "Aucun établissement ne paie pour figurer dans le guide.", spread: true) { AppRouter.shared.nav.push(site: "/fr/methode/") }.accessibilityHint("Ouvre notre méthode")
            Pointille()
            Button(action: up) { HStack { Surtitre(text: "Remonter à la une"); Spacer(); KitIcon(.arrowRight, size: 20).rotationEffect(.degrees(-90)) }.foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()).grainAside()
        }
        .padding(.horizontal, T.s4)
    }
}

/// « Un café au hasard » : un où le membre n'est pas encore passé, d'abord.
struct RandomCafe: View {
    @ObservedObject var store: ExploreStore
    /// Ce que la liste montre, quand elle est filtrée.
    var among: [Cafe]?
    var body: some View {
        Button { if let cafe = Accueil.random(among ?? store.cafes) { Haptic.choice(); HomeDoor.cafe(cafe.route) } } label: {
            HStack(spacing: T.s3) { KitIcon(.dice, size: 24); Text("Un café au hasard").font(.body.weight(.bold)) }.foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

extension Accueil.Selection {
    /// « 05-coffee-break » : la pose du site qui raconte le thème. Inconnue ici, les tasses.
    var grain: GrainPose { pose.flatMap { GrainPose(rawValue: String($0.drop { $0.isNumber || $0 == "-" })) } ?? .cups }
}
