import SwiftUI

/// « Où es-tu ? » : le tampon demandé sans café à portée (position refusée, inconnue ou trop loin). On choisit, puis sa feuille s'ouvre ; la
/// visite n'est confirmée que par « Confirmer sur place ».
struct CafePicker: View {
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        let shown = ExploreFilter(query: query).apply(to: store.cafes, now: Clock.now()).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        VStack(alignment: .leading, spacing: T.s3) {
            HStack(alignment: .top, spacing: T.s3) { SectionTitle(text: "Où es-tu\u{00A0}?").frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading); CloseDisc { dismiss() } }.padding(.top, T.s5)
            SearchField(prompt: "Café, rue, quartier…", text: $query, focused: $searching)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if shown.isEmpty { StateMessage(title: "Aucun café ne correspond", text: store.cafes.isEmpty ? "La liste n’est pas encore chargée." : "Essaie un autre mot.") { EmptyView() }.padding(.top, T.s5) }
                    ForEach(shown, id: \.id) { cafe in
                        Button { router.stamp(cafe) } label: { NavRow(title: cafe.shortName, detail: [cafe.branch, cafe.quartier, cafe.twinStreet].compactMap { $0 }.joined(separator: " · "), busy: router.opening == cafe.id) }
                            .buttonStyle(PressStyle()).accessibilityHint("Ouvre le tampon de ce café")
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, T.s4)
        .background(T.crema.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(T.cobalt)
    }
}
