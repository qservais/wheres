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
        DeskPage(title: "Gestion", active: active, key: filter.api, read: { await desk.follow(filter.api) }) {
            QueueHead(queue: desk.absent ? nil : desk.heard.value)
        } content: {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { queue in
                let late = queue.contributions.filter(\.late), calm = queue.contributions.filter { !$0.late }
                QueueFilters(filters: queue.filters, filter: $filter)
                if !queue.reopen.isEmpty {
                    DeskGroup(title: "À rouvrir", note: "La fermeture est finie, la fiche dit encore «\u{00A0}Temporairement fermé\u{00A0}».") {
                        ForEach(queue.reopen, id: \.cafe) { r in
                            let detail = r.until.map { "Fermé jusqu’au \(Jour.full($0))" }
                            if let id = r.id { SiteRow(title: r.cafe, kit: .door, detail: detail, path: "/fr/profil/gestion/contributions/\(id)/") }
                            else { VStack(alignment: .leading, spacing: 2) { Text(r.cafe).font(.body.bold()); if let detail { Text(detail).font(.subheadline) } }.foregroundStyle(T.cobalt).padding(.vertical, T.s2) }
                        }
                    }
                }
                if queue.contributions.isEmpty {
                    StateMessage(title: filter.isEmpty ? "Rien en attente. Va boire un café." : "Rien avec ces filtres.", text: filter.isEmpty ? "Les nouvelles propositions s’afficheront ici." : "Enlève-les pour voir le reste.", pose: filter.isEmpty ? .coffeeBreak : .lookout) {
                        if !filter.isEmpty { Button("Enlever les filtres") { filter = QueueFilter() }.buttonStyle(ActStyle()) }
                    }
                    .padding(.horizontal, -T.s4)
                } else {
                    if !late.isEmpty { DeskGroup(title: "En retard") { ForEach(late) { QueueRow(item: $0) } } }
                    if !calm.isEmpty { DeskGroup(title: "À traiter") { ForEach(calm) { QueueRow(item: $0) } } }
                }
                SiteRow(title: "Historique", kit: .history, path: "/fr/profil/gestion/historique/")
            }
        }
        .onChange(of: asked) { filter = $0 }
    }
}

/// Ce qui attend, en un chiffre. Rien de compté tant que la file n'est pas lue.
private struct QueueHead: View {
    let queue: GestionQueue?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if let queue, queue.total > 0 {
            let count = words(queue), said = "\(queue.total) \(count)" // en très grand texte la tête n'a pas de chiffre : la phrase le dit
            ShortHead(title: "Gestion", detail: size.isAccessibilitySize ? said : count, side: 132) {
                PosterFit("\(queue.total)", tone: .praline, cap: 96, lines: 1...1).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, T.s4).padding(.trailing, 14) // la tête mord sur la marge, un chiffre n'y va pas
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Gestion, \(said)").accessibilityAddTraits(.isHeader)
        } else { ShortHead(title: "Gestion") }
    }
    /// Ce que compte le chiffre, sans le répéter.
    private func words(_ queue: GestionQueue) -> String {
        let late = queue.contributions.filter(\.late).count
        return (queue.total < 2 ? "proposition" : "propositions") + (late == 0 || queue.contributions.count < queue.total ? "" : queue.total < 2 ? " en retard" : ", dont \(late)\u{00A0}en retard")
    }
}

private struct QueueFilters: View {
    let filters: GestionQueue.Filters
    @Binding var filter: QueueFilter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { gathered } else { // une ligne : le quatrième filtre tombait seul dessous
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: T.s2) { menus }.padding(.horizontal, T.s4) }.padding(.horizontal, -T.s4)
        }
    }
    /// En très grand texte, quatre pastilles empilées repoussaient la première proposition : une seule les réunit, chaque sujet y est un sous-menu.
    private var gathered: some View {
        let n = [filter.status, filter.kind, filter.city, filter.cafe].compactMap { $0 }.count
        return Menu {
            part("Statut", filters.statut.map { ($0.id, $0.label) }, $filter.status)
            part("Type", filters.type.map { ($0.id, $0.label) }, $filter.kind)
            part("Ville", filters.ville.map { ($0, $0) }, $filter.city)
            part("Café", filters.cafe.map { ($0.id, $0.label) }, $filter.cafe)
        } label: { MenuChip(label: n == 0 ? "Filtres" : "Filtres (\(n))", on: n > 0) }
            .accessibilityLabel("Filtres").accessibilityValue(n == 0 ? "Aucun" : plural(n, "actif", "actifs"))
    }
    @ViewBuilder private func part(_ name: String, _ items: [(String, String)], _ on: Binding<String?>) -> some View {
        if !items.isEmpty {
            Menu(items.first { $0.0 == on.wrappedValue }.map { "\(name)\u{00A0}: \($0.1)" } ?? name) {
                Picker(name, selection: on) { Text("Tout").tag(String?.none); ForEach(items, id: \.0) { Text($0.1).tag(Optional($0.0)) } }
            }
        }
    }
    @ViewBuilder private var menus: some View {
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
    @Environment(\.dynamicTypeSize) private var size
    @EnvironmentObject private var router: AppRouter
    private var marks: [String] {
        [item.conflict ? "Avis contraires" : nil, item.reports > 1 ? plural(item.reports, "signalement", "signalements") : nil, item.photo ? "Avec photo" : nil].compactMap { $0 }
    }
    /// Un nouveau café redit son nom avant son adresse : il se lit déjà au-dessus.
    private var says: String { item.says.hasPrefix("\(item.name), ") ? String(item.says.dropFirst(item.name.count + 2)) : item.says }
    var body: some View {
        Button { router.go("/fr/profil/gestion/contributions/\(item.id)/") } label: {
            HStack(spacing: T.s2) {
                VStack(alignment: .leading, spacing: T.s1) {
                    PosterFit(item.name, cap: size.isAccessibilitySize ? 48 : 24, slams: false).accessibilityRemoveTraits(.isHeader)
                    Text("\(item.kindLabel)\u{00A0}: \(says)").font(.subheadline)
                    Text(([item.city, item.statusLabel, Moment.said(item.receivedAt, now: Date())].compactMap { $0 } + marks).joined(separator: " · ")).font(.footnote).foregroundStyle(T.muted)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                KitIcon(.chevronRight, size: 16)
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
        DeskPage(title: "Historique", active: active, read: { await desk.follow(api) }) { ShortHead(title: "Historique") } content: {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { history in
                if history.decisions.isEmpty { StateMessage(title: "Aucune décision", text: "Elles s’afficheront ici.", pose: .empty) { EmptyView() }.padding(.horizontal, -T.s4) }
                VStack(spacing: 0) {
                    ForEach(Array(history.decisions.enumerated()), id: \.offset) { _, d in // une proposition revient à chaque décision : pas d'identifiant propre
                        SiteRow(title: d.name, detail: "\(d.action) · \(d.kindLabel)\n\(d.by), \(Moment.said(d.at, now: Date()))", path: "/fr/profil/gestion/contributions/\(d.id)/")
                    }
                }
                if let next = history.next {
                    Button("Voir plus ancien") { more(next) }.buttonStyle(ActStyle(busy: loading)).disabled(loading).accessibilityLabel(loading ? "Chargement" : "Voir plus ancien")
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
