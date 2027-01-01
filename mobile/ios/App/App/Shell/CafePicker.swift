import CoreLocation
import SwiftUI

/// « Où es-tu ? » : le tampon demandé sans café à portée (position refusée, inconnue ou trop loin). On choisit, puis sa feuille s'ouvre ; la
/// visite n'est confirmée que par « Confirmer sur place ». Position permise : du plus proche au plus loin. L'affiche défile ; la recherche reste sous le doigt.
struct CafePicker: View {
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searching: Bool
    /// Le champ est arrivé à hauteur de la croix : il lui laisse sa place. Plus bas, il tient toute la largeur.
    @State private var level = false
    /// Lue une fois, à l'ouverture : la liste ne se range pas sous le doigt. Oubliée avec la feuille.
    @State private var here: CLLocation?
    @State private var allowed = AppRouter.locationAllowed
    @State private var locating = false
    /// La position se lit à l'ouverture : la liste l'attend, trois secondes au plus. Ensuite elle est par nom et n'en bouge plus.
    @State private var waiting = false
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var open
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
        .onAppear {
            guard allowed else { return }
            if let known = store.here, abs(known.timestamp.timeIntervalSinceNow) < 120 { take(known) } else { waiting = true }
        }
        .task { if waiting { await first() } }
        .onChange(of: scene) { now in // de retour des Réglages
            guard now == .active, allowed != AppRouter.locationAllowed else { return }
            allowed = AppRouter.locationAllowed
            if allowed { Task { await locate() } } else { here = nil }
        }
    }
    /// Trop vague (« Position exacte » coupée) : elle ne dirait pas quel café est le plus proche.
    private func take(_ place: CLLocation) { if Stamp.usable(accuracy: place.horizontalAccuracy), place.horizontalAccuracy <= Stamp.maxAccuracy { here = place } }
    private func first() async {
        let late = Task { try? await Task.sleep(nanoseconds: 3_000_000_000); if !Task.isCancelled { waiting = false } }
        let place = await router.readPosition()
        late.cancel()
        if waiting, let place { take(place) }
        waiting = false
    }
    private func locate(ask: Bool = false) async {
        locating = true
        if let place = await router.readPosition(ask: ask) { take(place) }
        locating = false; allowed = AppRouter.locationAllowed
    }
    /// Jamais demandée : le téléphone pose sa question. Refusée : ses réglages.
    private func allow() {
        if CLLocationManager().authorizationStatus == .notDetermined { Task { await locate(ask: true) } }
        else if let url = URL(string: UIApplication.openSettingsURLString) { open(url) }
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

    private var shown: [(cafe: Cafe, meters: Double?)] {
        Stamp.ranked(ExploreFilter(query: query).apply(to: store.cafes, now: Clock.now()), meters: here.map { here in { $0.meters(from: here) } })
    }
    @ViewBuilder private var list: some View {
        let found = shown
        if router.accueil.many {
            Button { router.show(.cities) } label: { HStack(spacing: T.s2) { Text("Cafés de \(router.accueil.name)").font(.body.bold()); KitIcon(.chevronDown, size: 18) }.foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).accessibilityHint("Change de ville").padding(.horizontal, T.s4)
        }
        if store.cafes.isEmpty { unread.padding(.top, T.s5) }
        else if found.isEmpty { StateMessage(title: "Aucun café ne correspond", text: "Essaie un autre mot.", pose: .lookout) { EmptyView() }.padding(.top, T.s5) }
        if !allowed, !store.cafes.isEmpty, query.isEmpty {
            Button(action: allow) { NavRow(title: "Voir les plus proches", kit: .locate, detail: "Active ta position. On ne la garde pas.", busy: locating) }
                .buttonStyle(PressStyle()).padding(.horizontal, T.s4)
        }
        if waiting, query.isEmpty, !store.cafes.isEmpty { Waiting(label: "Recherche des cafés proches", atOnce: true).frame(height: 180) }
        else { ForEach(found, id: \.cafe.id) { one in
            Button { router.stamp(one.cafe) } label: { row(one.cafe, one.meters) }
                .buttonStyle(PressStyle()).accessibilityHint("Ouvre le tampon de ce café").nearest(query.isEmpty && one.meters != nil && one.cafe.id == found.first?.cafe.id)
        } }
    }
    private func row(_ cafe: Cafe, _ meters: Double?) -> some View {
        let place = [cafe.branch, cafe.quartier, cafe.twinStreet].compactMap { $0 }.joined(separator: " · ")
        return NavRow(title: cafe.shortName, detail: place, value: meters.map { Cafes.label(meters: $0) }, busy: router.opening == cafe.id)
    }
    /// Pas encore de liste : elle arrive, ou elle n'a pas pu venir.
    @ViewBuilder private var unread: some View {
        if store.phase == .failed { Unavailable(kept: "La liste n’est pas encore chargée.") { Task { await store.refresh() } } }
        else { Waiting(label: "Chargement des cafés", atOnce: true).frame(height: 180) }
    }
}

extension View {
    /// Une ligne de « Où es-tu ? ». La plus proche passe sur une bande Miel, bord à bord, et le dit.
    func nearest(_ on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if on { Text("Le plus proche").font(.footnote.bold()).foregroundStyle(T.cobalt).padding(.top, T.s2) }
            self
        }
        .padding(.horizontal, T.s4).background { if on { T.miel } }
    }
}
