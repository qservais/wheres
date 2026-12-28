import SwiftUI

/// La Gestion : ce qui attend une décision, le plus ancien d'abord. Le site refuse l'écran à qui n'y a pas droit.
struct QueueView: View {
    let active: Bool
    /// Ce que l'adresse demande ; un lien peut le changer sous le même écran.
    private let asked: QueueFilter
    @State private var filter: QueueFilter
    @StateObject private var desk = Desk<GestionQueue>()
    init(filter: QueueFilter, active: Bool) { self.active = active; asked = filter; _filter = State(initialValue: filter) }

    var body: some View {
        PageFrame(title: "Gestion", active: active, key: filter.api, read: { await desk.follow(filter.api) }, compact: true) {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { queue in
                let late = queue.contributions.filter(\.late), calm = queue.contributions.filter { !$0.late }
                if queue.total > 0 { SectionTitle(text: plural(queue.total, "proposition", "propositions") + (late.isEmpty || queue.contributions.count < queue.total ? "" : ", \(late.count) en retard")) }
                QueueFilters(filters: queue.filters, filter: $filter)
                if !queue.reopen.isEmpty {
                    MeGroup(title: "À rouvrir", note: "La fermeture est finie, la fiche dit encore « Temporairement fermé ».") {
                        ForEach(queue.reopen, id: \.cafe) { r in
                            let detail = r.until.map { "Fermé jusqu’au \(Jour.full($0))" }
                            if let id = r.id { SiteRow(title: r.cafe, detail: detail, path: "/fr/profil/gestion/contributions/\(id)/") }
                            else { VStack(alignment: .leading, spacing: 2) { Text(r.cafe).font(.body.bold()); if let detail { Text(detail).font(.subheadline) } }.foregroundStyle(T.cobalt).padding(.vertical, T.s2) }
                        }
                    }
                }
                if queue.contributions.isEmpty {
                    StateMessage(title: filter.isEmpty ? "Rien en attente. Va boire un café." : "Rien avec ces filtres.", text: filter.isEmpty ? "Les nouvelles propositions s’afficheront ici." : "Enlève-les pour voir le reste.", drawing: "Vide") {
                        if !filter.isEmpty { Button("Enlever les filtres") { filter = QueueFilter() }.buttonStyle(ActStyle()) }
                    }
                } else {
                    VStack(spacing: 0) { ForEach(late + calm) { QueueRow(item: $0) } } // en retard d'abord : chaque ligne le dit
                }
                SiteRow(title: "Historique", icon: "clock.arrow.circlepath", path: "/fr/profil/gestion/historique/")
            }
        }
        .onChange(of: asked) { filter = $0 }
    }
}

private struct QueueFilters: View {
    let filters: GestionQueue.Filters
    @Binding var filter: QueueFilter
    @Environment(\.dynamicTypeSize) private var size
    /// Une rangée qui défile, comme les filtres d'Accueil : aucune pastille ne tombe seule. Très grand texte : elles passent à la ligne.
    var body: some View {
        if size.isAccessibilitySize { Flow(spacing: T.s2) { chips } } else {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: T.s2) { chips }.padding(.horizontal, T.s4) }.padding(.horizontal, -T.s4)
        }
    }
    @ViewBuilder private var chips: some View {
        menu("Statut", filters.statut.map { ($0.id, $0.label) }, $filter.status)
        menu("Type", filters.type.map { ($0.id, $0.label) }, $filter.kind)
        menu("Ville", filters.ville.map { ($0, $0) }, $filter.city)
        menu("Café", filters.cafe.map { ($0.id, $0.label) }, $filter.cafe)
    }
    @ViewBuilder private func menu(_ name: String, _ items: [(String, String)], _ on: Binding<String?>) -> some View {
        if !items.isEmpty {
            Menu {
                Picker(name, selection: on) { Text("Tout").tag(String?.none); ForEach(items, id: \.0) { Text($0.1).tag(Optional($0.0)) } }
            } label: {
                MenuChip(label: items.first { $0.0 == on.wrappedValue }?.1 ?? name, on: on.wrappedValue != nil)
            }
            .accessibilityLabel(name).accessibilityValue(items.first { $0.0 == on.wrappedValue }?.1 ?? "Tout")
        }
    }
}

private struct QueueRow: View {
    let item: GestionQueue.Item
    @EnvironmentObject private var router: AppRouter
    private var marks: [String] {
        [item.conflict ? "Avis contraires" : nil, item.reports > 1 ? plural(item.reports, "signalement", "signalements") : nil, item.photo ? "Avec photo" : nil].compactMap { $0 }
    }
    var body: some View {
        Button { router.go("/fr/profil/gestion/contributions/\(item.id)/") } label: {
            HStack(spacing: T.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    if item.late { Label("En retard", systemImage: "exclamationmark.circle.fill").font(.subheadline.bold()).foregroundStyle(Color(hex: DesignTokens.tomateText)) }
                    Text([item.name, item.city].compactMap { $0 }.joined(separator: ", ")).font(.body.bold())
                    Text("\(item.kindLabel) : \(item.says)").font(.subheadline)
                    Text(([item.statusLabel, Moment.said(item.receivedAt, now: Date())] + marks).joined(separator: " · ")).font(.footnote).foregroundStyle(T.muted)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(T.cobalt).padding(.vertical, T.s3).contentShape(Rectangle()).overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
    }
}

/// Ce qui a été décidé, par qui, quand.
struct DecisionsView: View {
    let active: Bool
    @StateObject private var desk = Desk<GestionHistory>()
    @EnvironmentObject private var router: AppRouter
    @State private var loading = false
    private let api = "/api/gestion/historique/"
    var body: some View {
        PageFrame(title: "Historique", active: active, read: { await desk.follow(api) }, compact: true) {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { history in
                if history.decisions.isEmpty { StateMessage(title: "Aucune décision", text: "Elles s’afficheront ici.", drawing: "Vide") { EmptyView() } }
                VStack(spacing: 0) {
                    ForEach(Array(history.decisions.enumerated()), id: \.offset) { _, d in // une proposition revient à chaque décision : pas d'identifiant propre
                        SiteRow(title: d.name, detail: "\(d.action) · \(d.kindLabel)\n\(d.by), \(Moment.said(d.at, now: Date()))", path: "/fr/profil/gestion/contributions/\(d.id)/")
                    }
                }
                if let next = history.next {
                    Button { more(next) } label: { if loading { ProgressView().tint(T.cobalt).accessibilityLabel("Chargement") } else { Text("Voir plus ancien") } }.buttonStyle(ActStyle()).disabled(loading)
                }
            }
        }
    }
    private func more(_ next: Int) {
        loading = true
        Task {
            defer { loading = false }
            let answer = await router.relay("\(api)?avant=\(next)", tries: 5)
            if let answer, Lu(status: answer.status) != .heard { return router.reread() } // session finie ou droit retiré : la relecture le montre
            guard let answer, answer.status == 200, let page: GestionHistory = decoded(answer.body) else { return router.say("Le service ne répond pas. Réessaie.") }
            desk.grow { if $0.next == next { $0.decisions += page.decisions; $0.next = page.next } } // la liste a pu être relue entre-temps
        }
    }
}
