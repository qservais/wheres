import SwiftUI

/// « Où es-tu ? » : le tampon demandé sans café à portée (position refusée, inconnue ou trop loin). On choisit, puis sa feuille s'ouvre ; la
/// visite n'est confirmée que par « Confirmer sur place ». L'affiche défile ; la recherche reste sous le doigt.
struct CafePicker: View {
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searching: Bool
    /// Le champ est arrivé à hauteur de la croix : il lui laisse sa place. Plus bas, il tient toute la largeur.
    @State private var level = false
    @Environment(\.accessibilityReduceMotion) private var still
    private static let space = "ou"

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                Affiche(tone: .miel, title: "Où es-tu\u{00A0}?", lines: 1...1, pose: .orient, place: .beside, top: 64, side: 108, cap: 48)
                Section { list } header: { search }
            }
        }
        .coordinateSpace(name: Self.space)
        .scrollDismissesKeyboard(.immediately)
        .overlay(alignment: .topTrailing) { CloseDisc { dismiss() }.padding(.top, T.s4).padding(.trailing, T.s4) }
        .background(T.crema.ignoresSafeArea())
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDetents([.large]).presentationDragIndicator(.hidden).squareSheet()
        .tint(T.cobalt)
    }

    /// Arrivé en haut, le champ y reste, à gauche de la croix.
    private var search: some View {
        SearchField(prompt: "Café, rue, quartier…", text: $query, focused: $searching)
            .padding(.leading, T.s4).padding(.trailing, level ? T.s4 + T.tap + T.s3 : T.s4).padding(.top, T.s4).padding(.bottom, T.s2)
            .animation(still ? nil : Motion.change, value: level)
            .background(T.crema)
            .background {
                GeometryReader { g in
                    let near = g.frame(in: .named(Self.space)).minY < T.tap + T.s2 // le bas de la croix, et 8 d'air
                    Color.clear.onAppear { level = near }.onChange(of: near) { level = $0 }
                }
                .accessibilityHidden(true)
            }
    }

    private var shown: [Cafe] {
        ExploreFilter(query: query).apply(to: store.cafes, now: Clock.now()).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }
    @ViewBuilder private var list: some View {
        let found = shown
        if router.accueil.many {
            Button { router.show(.cities) } label: { HStack(spacing: T.s2) { Text("Cafés de \(router.accueil.name)").font(.body.bold()); KitIcon(.chevronDown, size: 18) }.foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).accessibilityHint("Change de ville").padding(.horizontal, T.s4)
        }
        if store.cafes.isEmpty { unread.padding(.top, T.s5) }
        else if found.isEmpty { StateMessage(title: "Aucun café ne correspond", text: "Essaie un autre mot.", pose: .lookout) { EmptyView() }.padding(.top, T.s5) }
        ForEach(found, id: \.id) { cafe in
            Button { router.stamp(cafe) } label: { row(cafe) }
                .buttonStyle(PressStyle()).accessibilityHint("Ouvre le tampon de ce café").padding(.horizontal, T.s4)
        }
    }
    private func row(_ cafe: Cafe) -> some View {
        let place = [cafe.branch, cafe.quartier, cafe.twinStreet].compactMap { $0 }.joined(separator: " · ")
        return NavRow(title: cafe.shortName, detail: place, busy: router.opening == cafe.id)
    }
    /// Pas encore de liste : elle arrive, ou elle n'a pas pu venir.
    @ViewBuilder private var unread: some View {
        if store.phase == .failed { Unavailable(kept: "La liste n’est pas encore chargée.") { Task { await store.refresh() } } }
        else { Waiting(label: "Chargement des cafés", atOnce: true).frame(height: 180) }
    }
}
