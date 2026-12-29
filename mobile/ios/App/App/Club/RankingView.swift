import SwiftUI

/// Le classement : tous les temps, ce mois-ci, ou une ville. La première place fait l'affiche, puis les autres. La mienne reste au-dessus de la barre
/// tant que ma ligne n'est pas à l'écran.
struct RankingView: View {
    let active: Bool
    /// Ce que l'adresse demande ; un lien peut le changer sous le même écran.
    private let asked: RankingFilter
    @State private var filter: RankingFilter
    @StateObject private var desk = Desk<Ranking>(open: true)
    /// Les villes de la dernière réponse : les onglets ne clignotent pas d'une vue à l'autre.
    @State private var cities: [Ranking.City] = []
    /// Ma ligne est à l'écran ; nil : elle ne s'est pas encore montrée.
    @State private var mineSeen: Bool?
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still

    init(filter: RankingFilter, active: Bool) { self.active = active; asked = filter; _filter = State(initialValue: filter) }

    private var ranking: Ranking? { if !desk.absent, case .ready(let now) = desk.heard.shown { return now } else { return nil } }
    private var waiting: Bool { if !desk.absent, case .waiting = desk.heard.shown { return true } else { return false } }
    private var big: Bool { size.isAccessibilitySize }

    var body: some View {
        MePaper(title: "Classement", active: active, key: filter.api, tone: .miel, read: { await desk.follow(filter.api) }) {
            head
        } content: { MeColumn { list } }
            .safeAreaInset(edge: .bottom, spacing: 0) { band }
            .onChange(of: asked) { filter = $0 }
            .onChange(of: filter) { _ in mineSeen = nil }
            .onChange(of: desk.heard.value) { now in if let now { cities = now.cities } }
    }

    // MARK: L'affiche

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: T.s3) {
                PosterFit("Classement", tone: .miel, cap: 66, lines: 1...1).topTitle()
                chips.padding(.top, T.s1).padding(.bottom, T.s2)
                if let first = ranking?.rows.first { Leader(row: first, sight: first.me ? see : nil) } else if waiting { LeaderShape() }
            }
            .padding(.top, 74).padding(.horizontal, T.s4).padding(.bottom, T.s4).frame(maxWidth: .infinity, alignment: .leading)
            .background { T.miel.ignoresSafeArea(edges: .top) }
            Checker()
        }
    }
    /// En très grand texte, l'une sous l'autre : une seule tenait à l'écran, la suivante était coupée.
    @ViewBuilder private var chips: some View {
        if big { Flow(spacing: T.s2) { choices } } else {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: T.s2) { choices }.padding(.horizontal, T.s4) }.padding(.horizontal, -T.s4)
        }
    }
    @ViewBuilder private var choices: some View {
        chip("Global", RankingFilter())
        chip("Ce mois-ci", RankingFilter(month: true))
        ForEach(cities, id: \.slug) { chip($0.name, RankingFilter(city: $0.slug)) }
    }
    private func chip(_ label: String, _ wanted: RankingFilter) -> some View { FilterChip(label: label, on: filter == wanted) { filter = wanted } }

    // MARK: La suite

    @ViewBuilder private var list: some View {
        if waiting { MeShape() } else {
            DeskGate(desk: desk, absent: ("Classement introuvable", "Réessaie un peu plus tard.")) { ranking in
                if let me = ranking.me, !banded(me) { RankingMine(me: me) }
                if ranking.rows.isEmpty {
                    StateMessage(title: "Le classement attend ses premiers explorateurs.", text: "Confirme une visite sur place et choisis d’y apparaître\u{00A0}: la première place peut être la tienne.", pose: .trophy) { EmptyView() }.padding(.horizontal, -T.s4)
                } else { places(ranking) }
                Text("Au nombre de cafés différents confirmés sur place, puis aux woffees.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    /// Deux places encore en grand, un trait plein, puis des lignes. Le numéro est celui du site : des ex aequo le partagent.
    private func places(_ ranking: Ranking) -> some View {
        let podium = ranking.rows.dropFirst().prefix(2), rest = ranking.rows.dropFirst(3)
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(podium.enumerated()), id: \.element.handle) { n, row in
                Place(row: row) { Podium(row: row, second: n == 0) }.modifier(Mine(on: row.me, see: see))
            }
            if let me = ranking.me, banded(me), podium.contains(where: \.me), let next = me.next { Chase(said: next.said) }
            if !rest.isEmpty {
                Rectangle().fill(T.cobalt).frame(height: 2).padding(.top, T.s2).accessibilityHidden(true)
                ForEach(rest, id: \.handle) { row in
                    Place(row: row) { RankLine(rank: row.rank, name: row.handle, cafes: row.cafes, me: row.me, detail: row.detail) }.modifier(Mine(on: row.me, see: see))
                }
            }
        }
    }

    // MARK: Toi

    /// Une ligne retirée parce qu'un autre classement arrive n'est pas une ligne partie de l'écran : la bande ne passe pas en éclair.
    private func see(_ now: Bool) { if now || !waiting { mineSeen = now } }
    /// Ma place tient dans la bande : je suis classé et je participe. En très grand texte elle prendrait l'écran : elle reste dans la page.
    private func banded(_ me: Ranking.Mine) -> Bool { me.rank != nil && me.rankingOptIn && !big }
    /// Trois premières places : ma ligne est déjà là, la bande attend de la voir partir.
    private func shows(_ me: Ranking.Mine) -> Bool { banded(me) && mineSeen != true && !(mineSeen == nil && (me.rank ?? 0) <= 3) }
    private var band: some View {
        let me = ranking?.me.flatMap { shows($0) ? $0 : nil }
        return ZStack { if let me { ToiBand(me: me).transition(still ? .identity : .move(edge: .bottom)) } }
            .frame(maxWidth: .infinity).animation(still ? nil : Motion.change, value: me == nil)
    }
}

private extension Ranking.Row {
    var gains: String { plural(woffees, "woffee", "woffees") }
    /// Sous « Toi », mon pseudo : c'est lui que les autres lisent.
    var detail: String { me ? "\(handle) · \(gains)" : gains }
    var said: String { RankLine.said(rank, me ? "toi" : handle, cafes, detail) }
}

/// Une place : sa page de membre s'il en a une publique.
private struct Place<Face: View>: View {
    let row: Ranking.Row
    @ViewBuilder let face: Face
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        if let url = row.url { Button { router.go(url) } label: { face }.buttonStyle(PressStyle()).accessibilityHint("Ouvre sa page") } else { face }
    }
}

/// Dit si ma ligne est à l'écran. Posé sur elle seule : les autres ne coûtent rien au défilement.
private struct Mine: ViewModifier {
    let on: Bool
    let see: (Bool) -> Void
    func body(content: Content) -> some View { if on { content.onSight(0.5, see) } else { content } }
}

/// La première place : un « 1 » de la hauteur de l'affiche, le nom contre lui, et le grain qui brandit la coupe.
private struct Leader: View {
    let row: Ranking.Row
    var sight: ((Bool) -> Void)?
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    private var name: String { row.me ? "Toi" : row.handle }
    /// La coupe a sa colonne, libre de lettres, plus étroite sur un petit iPhone ; un pseudo sans tiret la prend.
    private var cup: CGFloat { big || HandlePoster.longest(name, 7) > 11 ? 0 : min(116, UIScreen.main.bounds.width * 0.29) }

    var body: some View {
        Place(row: row) { face }.background { if let sight { Color.clear.onSight(0.5, sight) } }
    }
    private var face: some View {
        SideBySide(alignment: .top, gap: T.s3, stacked: T.s4) {
            Digit(n: row.rank, size: big ? 120 : 178, ink: T.espresso).unveil() // il monte, une fois
            VStack(alignment: .leading, spacing: T.s2) {
                HandlePoster(handle: name, tone: .miel, cap: big ? 48 : 27, ink: T.espresso, most: 7)
                (Text("\(row.cafes)").font(.bowlby(24)) + Text(row.cafes == 1 ? " café" : " cafés").font(.subheadline.weight(.semibold)))
                Text(row.detail).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.top, big ? 0 : 6).padding(.trailing, cup)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(T.espresso)
        .overlay(alignment: .bottomTrailing) { if cup > 0 { GrainView(.trophy).frame(width: cup + 12).padding(.trailing, -T.s2) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(row.said)
    }
}

/// Un rang en affiche, dessiné et non composé : il ne grandit pas avec le texte, il est déjà géant. VoiceOver le lit avec la ligne.
private struct Digit: View {
    let n: Int
    let size: CGFloat
    var ink = T.cobalt
    var body: some View {
        PosterFit("\(n)", cap: size, lines: 1...1, ink: ink, slams: false).fixedSize().dynamicTypeSize(.large).accessibilityHidden(true)
    }
}

/// L'affiche avant la réponse : la place du chiffre et du nom, en pointillés.
private struct LeaderShape: View {
    var body: some View {
        HStack(alignment: .top, spacing: T.s3) {
            EmptySlot(.rect, tone: .miel).frame(width: 78, height: 132)
            VStack(alignment: .leading, spacing: T.s3) {
                EmptyLine(width: 130, height: 24, tone: .miel)
                EmptyLine(width: 90, height: 18, tone: .miel)
                EmptyLine(width: 110, height: 12, tone: .miel)
            }
            .padding(.top, 6)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement")
    }
}

/// Les deux places suivantes : le chiffre descend de taille avec le rang.
private struct Podium: View {
    let row: Ranking.Row
    let second: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        SideBySide(alignment: .top, gap: T.s3, stacked: T.s1) {
            Digit(n: row.rank, size: second ? 58 : 48).unveil().frame(minWidth: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: T.s1) {
                HandlePoster(handle: row.me ? "Toi" : row.handle, cap: size.isAccessibilitySize ? 40 : second ? 24 : 22)
                Text(row.detail).font(.subheadline).foregroundStyle(row.me ? T.cobalt : T.muted)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.top, size.isAccessibilitySize ? 0 : T.s2).frame(maxWidth: .infinity, alignment: .leading)
            (Text("\(row.cafes)").font(.bowlby(24)) + Text(row.cafes == 1 ? " café" : " cafés").font(.subheadline)).fixedSize()
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).contentShape(Rectangle())
        .background { if row.me { T.miel.padding(.horizontal, -T.s4) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(row.said)
    }
}

/// Ma ligne est sur le podium : ce qui me sépare de la place d'avant, en affiche, sous elle. La bande du bas le dirait quand elle part de l'écran.
private struct Chase: View {
    let said: String
    var body: some View {
        PosterFit(said, tone: .cobalt, cap: 34, lines: 2...4, slams: false).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, T.s4).padding(.top, T.s4).padding(.bottom, T.s5 + 10)
            .background { T.cobalt.clipShape(TornEdge(.bottom, depth: 10, seed: 21)) }
            .padding(.horizontal, -T.s4)
    }
}

/// Ma place, déchirée dans le Cobalt, au-dessus de la barre et jusque sous elle. Le rang est entouré au feutre.
private struct ToiBand: View {
    let me: Ranking.Mine
    /// Le trait de feutre a la place de ne toucher ni les chiffres, ni le bord de l'écran.
    private var ring: CGFloat { (me.rank ?? 0) > 99 ? 140 : 108 }
    var body: some View {
        HStack(alignment: .center, spacing: T.s4) {
            Text("\(me.rank ?? 0)").font(.custom("BowlbyOne-Regular", fixedSize: (me.rank ?? 0) > 999 ? 28 : 42)).lineLimit(1).fixedSize()
                .padding(.vertical, -T.s3)
                .overlay { Scribble(.circle, width: ring, tone: .cobalt) }
                .frame(minWidth: ring)
            VStack(alignment: .leading, spacing: 2) {
                Text("Toi".poster).font(.bowlby(20))
                Text(me.tally).font(.subheadline.bold())
                if let next = me.next { Text(next.said).font(.subheadline) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(T.crema).padding(.horizontal, T.s4).padding(.top, 22).padding(.bottom, T.s3).frame(maxWidth: .infinity)
        .background { T.cobalt.clipShape(TornEdge(.top, depth: 10, seed: 12)).ignoresSafeArea(edges: .bottom) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Ton rang\u{00A0}: \(me.rank ?? 0)", me.tally, me.next?.said].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isHeader)
    }
}

private extension Ranking.Mine { var tally: String { "\(plural(cafes, "café", "cafés")), \(plural(woffees, "woffee", "woffees"))" } }

/// Ma place dans la page : pas encore classé, sans participation, ou en très grand texte.
private struct RankingMine: View {
    let me: Ranking.Mine
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterText(text: me.rank.map { "Ton rang\u{00A0}: \($0)" } ?? "Pas encore classé", font: .lead).accessibilityAddTraits(.isHeader)
            Text(me.tally).font(.body.bold())
            if let next = me.next { Text(next.said).font(.body) }
            if !me.rankingOptIn {
                Text("Tu ne participes pas au classement\u{00A0}: \(me.rank == nil ? "personne ne t’y voit" : "ce rang est bien le tien, mais les autres ne le voient pas").").font(.subheadline).foregroundStyle(T.muted)
                SiteRow(title: "Participer au classement", kit: .visibilityRanking, detail: "Dans tes réglages", path: "/fr/profil/parametres/")
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}
