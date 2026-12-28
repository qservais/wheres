import SwiftUI

/// À visiter : où aller maintenant parmi ce que j'ai gardé. Ouverts d'abord, la distance si la position est déjà permise. Retirer s'annule sur place.
struct ToVisitView: View {
    @ObservedObject var model: MeModel
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @State private var openOnly = false
    /// L'ordre se fixe à l'ouverture : une ligne ne bouge pas sous le doigt parce que l'heure tourne.
    @State private var sortedAt = Clock.now()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        MePage(screen: .toVisit, title: "À visiter", parts: [.toVisit]) {
            if router.signedIn == false { guest } else {
                MeData(part: .toVisit, value: model.favoris, guest: "", model: model) { mine in
                    if mine.toVisit.isEmpty { empty(mine) } else { TimelineView(.everyMinute) { tick in list(mine, now: Clock.now(tick.date)) } }
                }
            }
        }
        .task { await store.refreshIfOld() }
        .onAppear { sortedAt = Clock.now() }
    }

    private var guest: some View {
        StateMessage(title: "Garde tes prochaines adresses", text: "Touche le signet d’un café : il t’attend ici, avec ses horaires. Il te faut un compte, sans mot de passe à retenir.", drawing: "Vide") {
            VStack(spacing: T.s3) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: .toVisit) }.buttonStyle(ActStyle(main: true))
                explore
            }
        }
        .padding(.vertical, T.s4)
    }
    private var explore: some View { Button("Explorer les cafés") { router.backToExplore() }.buttonStyle(ActStyle()) }

    private func empty(_ mine: Favoris) -> some View {
        StateMessage(title: mine.visited.isEmpty ? "Aucune adresse enregistrée" : "Tout est visité. Chapeau.", text: "Touche le signet d’un café pour le garder ici.", drawing: "Vide") { explore }.padding(.vertical, T.s4)
    }

    private func list(_ mine: Favoris, now: Date) -> some View {
        let all = mine.rows(store.cafes, now: sortedAt, meters: store.meters(to:)), left = all.filter { !model.removed.contains($0.id) }
        let gone = all.filter(\.closed)
        let open = left.filter { $0.cafe?.status(at: now).isOpen == true }.count
        let shown = openOnly ? all.filter { $0.cafe?.status(at: now).isOpen == true } : all.filter { !$0.closed }
        return VStack(alignment: .leading, spacing: T.s3) {
            PosterText(text: Favoris.title(left.filter { !$0.closed }.count), font: .section).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let since = store.staleSince, !store.refreshing { OfflineBanner(text: ExploreView.stale(since)) }
            FilterChip(label: open == 0 || store.staleSince != nil ? "Ouverts maintenant" : "Ouverts maintenant · \(open)", on: openOnly) { set { openOnly.toggle() } }
                .accessibilityLabel(open == 1 ? "Ouverts maintenant, 1 café" : "Ouverts maintenant, \(open) cafés")
            if shown.isEmpty, openOnly {
                Text("Aucun n’est ouvert en ce moment.").font(.body).foregroundStyle(T.cobalt).padding(.vertical, T.s4)
            }
            if !shown.isEmpty { rows(shown, now) }
            if !gone.isEmpty { // on n'y ira plus : à part, avec une seule chose à faire
                SectionTitle(text: "Fermés pour de bon").padding(.top, T.s4)
                rows(gone, now)
            }
        }
    }
    private func rows(_ rows: [Favoris.Row], _ now: Date) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(rows) { row in
                ToVisitRow(row: row, now: now, distance: row.cafe.flatMap(store.distance), removed: model.removed.contains(row.id), busy: model.busy.contains(row.id)) { wanted in Task { await model.keep(row.item, wanted: wanted) } }
            }
        }
        .padding(.horizontal, -T.s4).overlay(alignment: .top) { Hairline().padding(.horizontal, -T.s4) }
    }
    private func set(_ change: () -> Void) { still ? change() : withAnimation(Motion.change, change) }
}

private struct ToVisitRow: View {
    let row: Favoris.Row
    let now: Date
    let distance: String?
    let removed: Bool
    let busy: Bool
    let keep: (Bool) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var undo: Bool

    var body: some View {
        Group {
            if removed {
                HStack(spacing: T.s3) {
                    Text("\(row.item.name) : retiré").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Annuler") { keep(true) }.buttonStyle(SmallAct()).disabled(busy).accessibilityLabel("Annuler, garder \(row.item.name)").accessibilityFocused($undo)
                }
                .padding(.horizontal, T.s4).padding(.vertical, T.s3)
            } else {
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
                layout {
                    main
                    if row.closed {
                        Button("Retirer") { keep(false) }.buttonStyle(SmallAct()).disabled(busy).accessibilityLabel("Retirer \(row.item.name) de « À visiter »").padding(.horizontal, T.s4).padding(.vertical, T.s2)
                    } else {
                    let acts = size.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: T.s2)) : AnyLayout(VStackLayout(spacing: 0))
                    acts {
                        Button { keep(false) } label: { Image("IconBookmarkFilled").resizable().frame(width: 24, height: 24).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                            .disabled(busy).accessibilityLabel("Retirer \(row.item.name) de « À visiter »")
                        if let cafe = row.cafe {
                            Button { router.showOnMap(cafe) } label: { Image("NavMap").resizable().frame(width: 24, height: 24).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                                .accessibilityLabel("Voir \(row.item.name) sur la carte")
                        }
                    }
                    .buttonStyle(PressStyle()).padding(.horizontal, size.isAccessibilitySize ? T.s2 : T.s1)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { Hairline() }
        .onChange(of: removed) { now in if now { Task { undo = true } } } // au retrait seulement : une ligne qui revient à l'écran ne reprend pas VoiceOver
    }

    @ViewBuilder private var main: some View {
        if let cafe = row.cafe, !row.closed {
            NavigationLink(value: Screen.cafe(cafe.route)) { CafeRow(cafe: cafe, status: cafe.status(at: now), distance: distance, zoom: true, chevron: false) }.buttonStyle(PressStyle())
        } else { // hors de la liste du guide : ce que le site en sait encore
            VStack(alignment: .leading, spacing: 4) {
                Text(row.item.name).font(.headline).foregroundStyle(T.cobalt)
                Text(row.item.address).font(.subheadline).foregroundStyle(T.muted)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
        }
    }
}
