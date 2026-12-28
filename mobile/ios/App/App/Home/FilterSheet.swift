import SwiftUI

/// Tous les filtres : un quartier, des envies. Chaque pastille agit tout de suite ; le bouton dit ce qu'on va voir.
struct FilterSheet: View {
    @ObservedObject var store: ExploreStore
    @Binding var filter: ExploreFilter
    @EnvironmentObject private var router: AppRouter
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
                group("Moment", ["ouvert", "demain"], label: label, on: filter.tags.contains, toggle: flip)
                if router.signedIn == true || filter.tags.contains(Envies.unvisited) { group("Ton passeport", [Envies.unvisited], label: label, on: filter.tags.contains, toggle: flip) }
                if VisitsNeeded.stops(filter, store) { VisitsNeeded(visits: store.visits, filter: $filter) }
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

    private func label(_ tag: String) -> String { Envies.label(tag) ?? tag }
    private func flip(_ tag: String) { if filter.tags.remove(tag) == nil { filter.tags.insert(tag) } }

    private func group(_ title: String, _ items: [String], label: @escaping (String) -> String, on: @escaping (String) -> Bool, toggle: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text(title).font(.headline).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
            Flow { ForEach(items, id: \.self) { item in FilterChip(label: label(item), on: on(item)) { toggle(item) } } }
        }
        .accessibilityElement(children: .contain)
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
                StateMessage(title: "Tes visites n’ont pas pu être lues", text: "On ne sait pas encore quels cafés il te reste. Vérifie ta connexion, puis réessaie.") {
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
