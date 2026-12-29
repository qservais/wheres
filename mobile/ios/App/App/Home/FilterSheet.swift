import SwiftUI

/// Tous les filtres, sur une feuille Cobalt déchirée : le moment, ton passeport, un quartier, des envies. Chaque ligne agit tout de suite et dit ce qu'elle
/// donnerait ; le bouton dit ce qu'on va voir.
struct FilterSheet: View {
    @ObservedObject var store: ExploreStore
    @Binding var filter: ExploreFilter
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var stickers = QuartierArts.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let count = filter.apply(to: store.cafes, now: Clock.now()).count, unsure = VisitsNeeded.stops(filter, store) // sans les visites, zéro ne veut pas dire aucun
        VStack(spacing: 0) {
            head
            ScrollView {
                VStack(alignment: .leading, spacing: T.s5) {
                    group("Moment") { row(Opens.chip(0, saved: saved), on: filter.openNow, with(open: true)) { filter.openNow.toggle() }; tags(["ouvert", "demain"]) }
                    if router.signedIn == true || filter.tags.contains(Envies.unvisited) { group("Ton passeport") { tags([Envies.unvisited]) } }
                    if unsure { VisitsNeeded(visits: store.visits, filter: $filter).padding(.horizontal, T.s3).background(T.crema) }
                    quartiers
                    let envies = Envies.available(in: store.cafes)
                    if !envies.isEmpty { group("Envies") { tags(envies) } }
                }
                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Chaque critère coché refait le compte : ses chiffres roulent dans le bouton, qui garde sa place et sa couleur.
            Button { dismiss() } label: {
                Text(unsure ? "Voir les cafés" : count == 0 ? "Aucun café" : count == 1 ? "Voir le café" : "Voir les \(count) cafés")
                    .contentTransition(.numericText()).animation(still ? nil : Motion.change, value: count)
            }
                .buttonStyle(ActStyle(main: true, on: .cobalt)).disabled(unsure || count == 0)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2) // au-delà, le bouton prendrait la place des filtres
                .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s2).background(T.cobalt.ignoresSafeArea())
        }
        .modifier(TornSheet())
        .presentationDetents([.large]) // à mi-hauteur, iOS 26 la détache des bords, et son bouton coupait les stickers des quartiers
        .overlay(alignment: .top) { PanelHandle(ink: T.crema).padding(.top, 22).allowsHitTesting(false).accessibilityHidden(true) } // la poignée grise du système tombait sur la déchirure
        .presentationDragIndicator(.hidden)
        .accessibilityAction(.escape) { dismiss() }
        .tint(T.crema)
        .task { await QuartierArts.shared.load() }
        .task(id: router.signedIn) { await readVisits() }
    }

    /// Pour que « Pas encore visités » dise aussi son compte. Une panne se tait : la ligne reste sans nombre. Cochée, la coquille lit déjà les visites (VisitsKeeper).
    private func readVisits() async {
        guard router.signedIn == true, !filter.tags.contains(Envies.unvisited) else { return }
        let life = router.passport.life, round = router.passport.round
        let answer = await router.relay("/api/me/journal/")
        guard life == router.passport.life, round == router.passport.round, !Task.isCancelled else { return }
        var visits = store.visits
        visits.hearVisits(answer, signedIn: true)
        if visits.value != nil { store.learn(visits) }
    }

    private var saved: Bool { store.staleSince != nil }
    private var head: some View {
        SideBySide(alignment: .center, stacked: T.s1) {
            Text("Filtres".poster).font(.custom("BowlbyOne-Regular", size: 34, relativeTo: .title)).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityLabel("Filtres").accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !filter.isEmpty {
                Button { Haptic.choice(); filter = ExploreFilter() } label: { Text("Tout effacer").font(.subheadline.bold()).underline().frame(minHeight: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle())
                    .transition(still ? .identity : .unveil(.trailing)) // il vient avec le premier critère et repart avec le dernier, d'un bord net
            }
        }
        .foregroundStyle(T.crema).padding(.horizontal, T.s4).padding(.top, T.s6).frame(minHeight: 80)
        .animation(still ? nil : Motion.change, value: filter.isEmpty)
    }

    // MARK: Les lignes

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(T.crema).accessibilityAddTraits(.isHeader)
            rows()
        }
        .accessibilityElement(children: .contain)
    }
    private func tags(_ all: [String]) -> some View {
        ForEach(all, id: \.self) { tag in
            row(Envies.label(tag) ?? tag, on: filter.tags.contains(tag), with(tag: tag)) { if filter.tags.remove(tag) == nil { filter.tags.insert(tag) } }
        }
    }
    private func row(_ label: String, on: Bool, _ count: Int?, toggle: @escaping () -> Void) -> some View {
        CheckLine(label: label, on: on, count: count) { Haptic.choice(); toggle() }
    }

    /// Ce que la liste donnerait avec ce critère en plus. Sur une liste enregistrée, ou sans les visites qu'il faut, on ne compte pas.
    private func with(open: Bool = false, tag: String? = nil, quartier: String? = nil) -> Int? {
        var f = filter
        if open { f.openNow = true }
        if let tag { f.tags.insert(tag) }
        if let quartier { f.quartier = quartier }
        guard !saved, !store.cafes.isEmpty, store.visits.value != nil || !f.tags.contains(Envies.unvisited) else { return nil }
        return f.apply(to: store.cafes, now: Clock.now()).count
    }

    // MARK: Les quartiers

    /// Leurs stickers, dans une rangée qui glisse. Sans dessin connu, ou en très grand texte : une ligne comme les autres.
    @ViewBuilder private var quartiers: some View {
        let all = ExploreFilter.quartiers(in: store.cafes), drawn = size.isAccessibilitySize ? [] : all.filter { stickers.art[$0] != nil }
        if !all.isEmpty {
            group("Quartier") {
                if !drawn.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: T.s2) { ForEach(drawn, id: \.self) { sticker($0) } }.padding(.horizontal, T.s4).padding(.vertical, T.s2)
                    }
                    .padding(.horizontal, -T.s4)
                }
                ForEach(all.filter { !drawn.contains($0) }, id: \.self) { name in row(name, on: filter.quartier == name, with(quartier: name)) { pick(name) } }
            }
        }
    }
    private func pick(_ name: String) { filter.quartier = filter.quartier == name ? nil : name }
    private func sticker(_ name: String) -> some View {
        let on = filter.quartier == name, count = with(quartier: name)
        return Button { Haptic.choice(); pick(name) } label: {
            VStack(spacing: T.s2) {
                StickerView(art: stickers.art[name], id: name, side: 78).frame(width: 104, height: 92)
                    .overlay { if on { Scribble(.circle, width: 104, tone: .crema, delay: 0) } }
                HStack(alignment: .firstTextBaseline, spacing: T.s1) {
                    if on { KitIcon(.check, size: 14, relativeTo: .footnote).foregroundStyle(T.miel) }
                    Text(name).font(.footnote.weight(on ? .bold : .semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(T.crema)
                if let count { // le même compte que les lignes, qui roule comme le leur
                    Text("\(count)").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(T.crema).padding(.top, -T.s1)
                        .contentTransition(.numericText()).animation(still ? nil : Motion.change, value: count)
                }
            }
            .frame(width: 112).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(count.map(HomeEdition.cafes) ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// Un critère : la case, son nom en affiche, ce qu'il donnerait.
private struct CheckLine: View {
    let label: String
    let on: Bool
    let count: Int?
    let toggle: () -> Void
    @ScaledMetric(relativeTo: .title3) private var side: CGFloat = 26
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: T.s3) {
                box
                if size.isAccessibilitySize { // aucun mot coupé : le compte passe dessous, le nom a toute la ligne
                    VStack(alignment: .leading, spacing: T.s1) {
                        PosterFit(label, tone: .cobalt, slams: false)
                        if let count { Text(HomeEdition.cafes(count)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).modifier(Recount(count: count)) }
                    }
                    .padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                } else { line }
            }
            .foregroundStyle(T.crema).padding(.vertical, T.s2).frame(minHeight: 55).contentShape(Rectangle())
            .overlay(alignment: .bottom) { T.crema.opacity(0.35).frame(height: 1) }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(count.map(HomeEdition.cafes) ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityInputLabels([label])
    }
    @ViewBuilder private var line: some View {
        Text(label.poster).font(.custom("BowlbyOne-Regular", size: 20, relativeTo: .title3)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        if let count { Text("\(count)").font(.body.weight(.semibold).monospacedDigit()).modifier(Recount(count: count)) }
    }
    /// Un critère coché ailleurs change ce que celui-ci donnerait : ses chiffres roulent, au lieu de sauter. Animations réduites : le nouveau compte, posé.
    private struct Recount: ViewModifier {
        let count: Int
        @Environment(\.accessibilityReduceMotion) private var still
        func body(content: Content) -> some View { content.contentTransition(.numericText()).animation(still ? nil : Motion.change, value: count) }
    }
    private var box: some View {
        Rectangle().fill(on ? T.miel : .clear).overlay { Rectangle().strokeBorder(on ? T.miel : T.crema, lineWidth: T.stroke) }
            .overlay { if on { KitIcon(.check, size: 18, relativeTo: .title3).foregroundStyle(T.cobalt).transition(still ? .identity : .unveil(.leading)) } } // la coche se trace
            .frame(width: min(side, 44), height: min(side, 44))
            .animation(still ? nil : Motion.change, value: on)
    }
}

/// La feuille du système, sans ses coins ronds : du Cobalt au bord déchiré, sur du papier Crema (transparent, le système y montrait une bande blanche). Avant iOS 16.4, le même aplat, dans la feuille d'origine.
private struct TornSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.background { T.cobalt.torn(.top, depth: 12, seed: TornEdge.seed("Filtres")).ignoresSafeArea(edges: .bottom) }.presentationBackground(T.crema).presentationCornerRadius(0)
        } else {
            content.background(T.cobalt.ignoresSafeArea())
        }
    }
}

/// « Pas encore visités » sans les visites du membre : on dit pourquoi rien ne s'affiche, jamais une liste où tout paraît nouveau.
struct VisitsNeeded: View {
    let visits: Heard<Set<String>>
    @Binding var filter: ExploreFilter

    static func stops(_ filter: ExploreFilter, _ store: ExploreStore) -> Bool { filter.tags.contains(Envies.unvisited) && store.visits.value == nil && !store.cafes.isEmpty }

    var body: some View {
        Group {
            switch visits.shown {
            case .guest:
                StateMessage(title: "Connecte-toi d’abord", text: "Ton passeport sait quels cafés tu as déjà visités.") {
                    Button("Me connecter") { Haptic.action(); AppRouter.shared.openLogin(.sheet(next: nil), follow: false) }.buttonStyle(ActStyle(main: true))
                    without
                }
            case .failed:
                StateMessage(title: "Tes visites n’ont pas pu être lues", text: "On ne sait pas encore quels cafés il te reste. \(Trouble.now.text)", pose: Trouble.now.pose) {
                    Button("Réessayer") { Task { await AppRouter.shared.readVisits() } }.buttonStyle(ActStyle(main: true))
                    without
                }
            case .waiting, .ready: Waiting(label: "Lecture de tes visites").frame(height: 160)
            }
        }
        .padding(.vertical, T.s4)
    }

    private var without: some View { Button("Voir tous les cafés") { Haptic.choice(); filter.tags.remove(Envies.unvisited) }.buttonStyle(ActStyle()) }
}
