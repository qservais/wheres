import SwiftUI

// L'Accueil : la couverture illustrée de la ville, puis ce qu'on y trouve. Une page de magazine, pas une liste : les cafés, la recherche et les filtres
// sont un geste plus loin (Screen.catalogue). Il n'attend ni la liste ni le Passeport pour s'imprimer. Un membre y voit d'abord une adresse où il
// n'est pas encore passé : son compte tient en une ligne, le reste est au Passeport.

/// Ce que la page imprime, tiré de la liste une seule fois par rendu. Aucune règle neuve : celles de l'accueil du site (src/domain/cafes.ts).
struct HomeEdition {
    let city: String
    let total: Int
    let picks: [Cafe]
    let names: [String]
    let envies: [(envie: Envies.Home, count: Int)]
    let quartiers: [Quartier]
    /// Tout est fermé : qui ouvre en premier.
    let closed: String?
    /// Des filtres ou une recherche attendent dans le catalogue : combien de cafés ils montrent.
    let waiting: Int?

    struct Quartier: Identifiable { let name: String, count: Int, open: Int; var id: String { name } }

    init(_ cafes: [Cafe], filter: ExploreFilter, saved: Bool, now: Date) {
        city = cafes.first?.cityName ?? "Liège"
        total = cafes.count
        picks = FeedShape.picks(cafes)
        names = cafes.map(\.shortName)
        envies = Envies.home(in: cafes)
        let homes = Dictionary(grouping: cafes) { $0.quartier ?? "" }
        quartiers = ExploreFilter.quartiers(in: cafes).map { name in
            let here = homes[name] ?? []
            return Quartier(name: name, count: here.count, open: here.filter { $0.status(at: now).isOpen }.count)
        }
        closed = saved ? nil : Feed.closedNote(cafes, now: now)
        waiting = filter.isEmpty || cafes.isEmpty ? nil : filter.apply(to: cafes, now: now).count
    }

    /// Le bouton principal : la ville, ou ce qu'on avait commencé.
    func door(_ usual: String) -> String {
        guard let waiting else { return usual }
        return waiting == 0 ? "Reprendre ma recherche" : "Reprendre\u{00A0}: \(Self.cafes(waiting))"
    }
    var all: String { total < 2 ? "Voir tous les cafés" : "Voir les \(total) cafés" }
    static func cafes(_ n: Int) -> String { n == 1 ? "1 café" : "\(n) cafés" }
}

/// Où mène l'Accueil.
@MainActor enum HomeDoor {
    static func catalogue() { Perf.mark("tap catalogue"); AppRouter.shared.nav.push(.catalogue) }
    static func list(_ list: ListFilter) { AppRouter.shared.nav.push(.list(list)) }
    static func cafe(_ route: CafeRoute) { AppRouter.shared.nav.push(.cafe(route)) }
    /// La recherche : le catalogue, clavier prêt. Il lit l'ancre à son arrivée ; posée après l'écran, elle ne passe pas par l'Accueil.
    static func search() {
        AppRouter.shared.nav.push(.catalogue)
        AppRouter.shared.anchor = "recherche"
    }
}

/// La scène d'ouverture ne se joue qu'une fois par lancement.
@MainActor private enum HomeOpening { static var walked = false }

struct HomePage: View {
    @ObservedObject var store: ExploreStore
    let filter: ExploreFilter
    let member: Bool
    /// L'intro est partie : le titre peut claquer.
    @State private var lit = !LaunchIntro.shared.isUp
    @State private var walks = false
    @Environment(\.accessibilityReduceMotion) private var still

    /// Les ancres des sections, pour le pilote.
    enum Part: String, CaseIterable { case selection, envies, quartiers, comment, fin }

    var body: some View {
        TimelineView(.everyMinute) { tick in // un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure
            let now = Clock.now(tick.date)
            let edition = HomeEdition(store.cafes, filter: filter, saved: store.staleSince != nil, now: now)
            VStack(alignment: .leading, spacing: 0) {
                cover(edition, now).id(HomeView.topID).zIndex(1)
                VStack(alignment: .leading, spacing: 0) { // cinq sections de hauteurs très inégales : paresseuse, la pile se trompait de longueur et le bas de page restait vide
                    HomePicks(store: store, edition: edition, member: member, now: now).id(Part.selection)
                    if member { MemberLast(passport: AppRouter.shared.passport, store: store, now: now) }
                    // Le bandeau du site, après la sélection pour tous : sous le plan de l'invité, il tombait juste derrière la barre à 393 et 402 pt,
                    // une bande Miel de bord à bord de part et d'autre de la capsule.
                    Ticker(items: edition.names, tone: .miel).padding(.top, T.s6)
                    if !edition.envies.isEmpty { HomeEnvies(envies: edition.envies).padding(.top, T.s6).id(Part.envies) }
                    if !edition.quartiers.isEmpty { HomeQuartiers(quartiers: edition.quartiers, saved: store.staleSince != nil).id(Part.quartiers) }
                    if !member { HomeSteps().id(Part.comment) }
                    HomeEnd().id(Part.fin)
                }
            }
            .background(GrainProbe())
        }
        .task { await open() }
    }

    @ViewBuilder private func cover(_ edition: HomeEdition, _ now: Date) -> some View {
        let note = store.refreshing ? nil : store.staleSince.map(ExploreView.stale)
        if member {
            // Une ligne datée sous la recherche, pas quatre : la une reste au premier écran. « Tire vers le bas » se lit au catalogue.
            MemberHero(passport: AppRouter.shared.passport, edition: edition, note: store.refreshing ? nil : store.staleSince.map(ExploreView.dated), lit: lit)
        } else {
            GuestHero(edition: edition, note: note, lit: lit, walks: walks)
        }
    }

    private func open() async {
        while LaunchIntro.shared.isUp { do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return } }
        lit = true
        guard !still, !HomeOpening.walked, !member else { return }
        do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return } // après le titre et son trait
        HomeOpening.walked = true
        walks = true
    }
}

/// La liste vient du téléphone, ou le passeport manque : un papier net, le grain qui patiente, et la phrase entière.
struct HomeNote: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        HStack(alignment: .center, spacing: T.s3) {
            if !type.isAccessibilitySize { GrainView(.waiting).frame(width: 58) }
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
        .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .background(T.paperHi).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
    }
}
