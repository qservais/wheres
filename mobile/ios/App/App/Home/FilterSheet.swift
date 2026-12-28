import SwiftUI

/// Tous les filtres : un quartier, des envies. Chaque pastille agit tout de suite ; le bouton dit ce qu'on va voir.
struct FilterSheet: View {
    @ObservedObject var store: ExploreStore
    @Binding var filter: ExploreFilter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let count = filter.apply(to: store.cafes, now: Clock.now()).count
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(text: "Filtres")
                    Spacer()
                    if !filter.isEmpty { Button("Tout effacer") { Haptic.choice(); filter = ExploreFilter() }.buttonStyle(SmallAct()) }
                }
                FilterChip(label: "Ouverts maintenant", on: filter.openNow) { filter.openNow.toggle() }
                group("Quartier", ExploreFilter.quartiers(in: store.cafes), label: { $0 }, on: { filter.quartier == $0 }) { filter.quartier = filter.quartier == $0 ? nil : $0 }
                group("Envies", Envies.available(in: store.cafes), label: { Envies.label($0) ?? $0 }, on: { filter.tags.contains($0) }) { if filter.tags.remove($0) == nil { filter.tags.insert($0) } }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
        }
        .safeAreaInset(edge: .bottom) {
            Button(count == 0 ? "Aucun café" : count == 1 ? "Voir le café" : "Voir les \(count) cafés") { dismiss() }
                .buttonStyle(ActStyle(main: true)).disabled(count == 0)
                .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.crema)
                .overlay(alignment: .top) { LinearGradient(colors: [T.crema.opacity(0), T.crema], startPoint: .top, endPoint: .bottom).frame(height: T.s6).offset(y: -T.s6).allowsHitTesting(false) } // la suite se devine dessous
        }
        .background(T.crema.ignoresSafeArea())
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.fraction(0.72), .large])
        .presentationDragIndicator(.visible)
        .tint(T.cobalt)
    }

    private func group(_ title: String, _ items: [String], label: @escaping (String) -> String, on: @escaping (String) -> Bool, toggle: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text(title).font(.headline).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
            Flow { ForEach(items, id: \.self) { item in FilterChip(label: label(item), on: on(item)) { toggle(item) } } }
        }
        .accessibilityElement(children: .contain)
    }
}
