import SwiftUI

/// Le classement : tous les temps, ce mois-ci, ou une ville. Ma place d'abord, puis les autres.
struct RankingView: View {
    let active: Bool
    /// Ce que l'adresse demande ; un lien peut le changer sous le même écran.
    private let asked: RankingFilter
    @State private var filter: RankingFilter
    @StateObject private var desk = Desk<Ranking>(open: true)
    /// Les villes de la dernière réponse : les onglets ne clignotent pas d'une vue à l'autre.
    @State private var cities: [Ranking.City] = []

    init(filter: RankingFilter, active: Bool) { self.active = active; asked = filter; _filter = State(initialValue: filter) }

    var body: some View {
        PageFrame(title: "Classement", active: active, key: filter.api, read: { await desk.follow(filter.api) }) {
            Text("Seuls les cafés confirmés sur place comptent.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: T.s2) {
                    chip("Global", RankingFilter())
                    chip("Ce mois-ci", RankingFilter(month: true))
                    ForEach(cities, id: \.slug) { chip($0.name, RankingFilter(city: $0.slug)) }
                }
                .padding(.horizontal, T.s4)
            }
            .padding(.horizontal, -T.s4)
            DeskGate(desk: desk, absent: ("Classement introuvable", "Réessaie un peu plus tard.")) { ranking in
                if let me = ranking.me { RankingMine(me: me) }
                if ranking.rows.isEmpty {
                    StateMessage(title: "Le classement attend ses premiers explorateurs.", text: "Confirme une visite sur place et choisis d’y apparaître : la première place peut être la tienne.", drawing: "Vide") { EmptyView() }
                } else {
                    VStack(spacing: 0) { ForEach(ranking.rows, id: \.handle) { RankingRow(row: $0) } }
                    Text("On classe au nombre de cafés différents, puis aux woffees, les points de la maison.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: asked) { filter = $0 }
        .onChange(of: desk.heard.value) { now in if let now { cities = now.cities } }
    }
    private func chip(_ label: String, _ wanted: RankingFilter) -> some View { FilterChip(label: label, on: filter == wanted) { filter = wanted } }
}

private struct RankingMine: View {
    let me: Ranking.Mine
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterText(text: me.rank.map { "Ton rang : \($0)" } ?? "Pas encore classé", font: .lead).accessibilityAddTraits(.isHeader)
            Text("\(plural(me.cafes, "café", "cafés")), \(plural(me.woffees, "woffee", "woffees"))").font(.body.bold())
            if let next = me.next { Text(next.said).font(.body) }
            if !me.rankingOptIn {
                Text("Tu ne participes pas au classement : \(me.rank == nil ? "personne ne t’y voit" : "ce rang est bien le tien, mais les autres ne le voient pas").").font(.subheadline).foregroundStyle(T.muted)
                SiteRow(title: "Participer au classement", icon: "trophy", detail: "Dans tes réglages", path: "/fr/profil/parametres/")
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RankingRow: View {
    let row: Ranking.Row
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if let url = row.url { Button { router.go(url) } label: { line }.buttonStyle(PressStyle()).accessibilityHint("Ouvre sa page") } else { line }
    }
    private var line: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: T.s3))
        return layout {
            Text("\(row.rank)").font(row.rank <= 3 ? .lead : .body.bold().monospacedDigit()).frame(minWidth: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.me ? "\(row.handle) (toi)" : row.handle).font(row.me ? .body.bold() : .body)
                Text(plural(row.woffees, "woffee", "woffees")).font(.subheadline).foregroundStyle(T.muted)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(plural(row.cafes, "café", "cafés")).font(.subheadline.bold().monospacedDigit())
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle()).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rang \(row.rank), \(row.me ? "toi" : row.handle), \(plural(row.cafes, "café", "cafés")), \(plural(row.woffees, "woffee", "woffees"))")
    }
}
