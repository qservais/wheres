// Cibles : App, Widget
#if DEBUG
import SwiftUI
import WidgetKit

/// Les widgets hors de l'écran d'accueil, pour la recette et ses captures. Chaque groupe tient sur un écran : une capture ne défile pas.
/// Le teinté et le verrouillé sont des tirages imposés, sur un fond de démonstration : la couleur exacte vient d'iOS, à vérifier sur l'écran d'accueil.
struct WidgetsGalerie: View {
    enum Groupe: String, CaseIterable { case proximite, proximiteEtats, collection, collectionGrand, collectionEtats, verrou }
    let groupe: Groupe
    var rendu = Rendu.jour

    static let petit = CGSize(width: 158, height: 158), moyen = CGSize(width: 338, height: 158), grand = CGSize(width: 338, height: 354)

    private static func cafe(_ nom: String, _ adresse: String, _ metres: Double, _ message: NearbyEntry.Message) -> NearbyEntry {
        NearbyEntry(spot: .init(name: nom, address: adresse, meters: metres, url: URL(string: "https://wheres.coffee/fr/carte/")!), message: message)
    }
    private static let caferiere = cafe("La Caféière", "Rue Souverain-Pont 38", 120, .pasLoin), grain = cafe("Grain", "Rue Saint-Rémy 14", 350, .bonjour), darius = cafe("Darius Café", "Rue Darchis 1", 1240, .plusQuUn("Outremeuse"))
    private static var planche: StickersEntry { var e = StickersEntry.modele; e.exemple = false; e.total = 21; return e }
    private static var seul: StickersEntry { var e = planche; e.total = 1; e.colles = Array(e.colles.dropFirst().prefix(1)); return e }
    private static var absents: StickersEntry { StickersEntry(total: 21, next: planche.next) }

    var body: some View {
        VStack(spacing: 14) {
            switch groupe {
            case .proximite:
                HStack(spacing: 14) { carte(Self.caferiere, .petit); carte(Self.darius, .petit) }
                carte(Self.caferiere, .moyen); carte(Self.darius, .moyen); carte(Self.grain, .moyen)
            case .proximiteEtats:
                HStack(spacing: 14) { carte(NearbyEntry(message: .demain), .petit); carte(NearbyEntry(message: .bonjour), .petit) }
                HStack(spacing: 14) { carte(NearbyEntry(manque: .reseau), .petit); carte(NearbyEntry(manque: .position), .petit) }
                carte(NearbyEntry(message: .demain), .moyen); carte(NearbyEntry(manque: .reseau), .moyen)
            case .collection:
                HStack(spacing: 14) { colles(Self.planche, .petit); colles(Self.seul, .petit) }
                colles(Self.planche, .moyen); colles(Self.seul, .moyen); colles(.modele, .moyen)
            case .collectionGrand:
                colles(Self.planche, .grand)
                HStack(spacing: 14) { colles(.modele, .petit); colles(StickersEntry(), .petit) }
            case .collectionEtats:
                HStack(spacing: 14) { colles(StickersEntry(), .petit); colles(Self.absents, .petit) }
                colles(StickersEntry(), .moyen); colles(Self.absents, .moyen)
                colles(StickersEntry(), .grand)
            case .verrou:
                ForEach([Self.caferiere, Self.darius, NearbyEntry(message: .bonjour)], id: \.message.text) { e in
                    HStack(spacing: 14) { verrou(NearbyCarte(entry: e, format: .rond, rendu: .verrou), 72); verrou(NearbyCarte(entry: e, format: .bandeau, rendu: .verrou), 160) }
                }
                ForEach([Self.planche, StickersEntry(total: 9), StickersEntry()], id: \.total) { e in // un objectif, aucun objectif, pas de planche
                    HStack(spacing: 14) { verrou(MiniPlanche(entry: e, format: .rond, rendu: .verrou), 72); verrou(MiniPlanche(entry: e, format: .bandeau, rendu: .verrou), 160) }
                }
            }
        }
        .padding(16)
    }

    private func carte(_ e: NearbyEntry, _ f: Format) -> some View { cadre(f, NearbyCarte(entry: e, format: f, rendu: rendu), NearbyCarte.Fond(entry: e, format: f, rendu: rendu)) }
    private func colles(_ e: StickersEntry, _ f: Format) -> some View { cadre(f, MiniPlanche(entry: e, format: f, rendu: rendu), MiniPlanche.Fond(entry: e, format: f, rendu: rendu)) }
    private func cadre(_ f: Format, _ objet: some View, _ fond: some View) -> some View {
        let t = f == .moyen ? Self.moyen : f == .grand ? Self.grand : Self.petit
        return objet.frame(width: t.width, height: t.height)
            .background { if rendu.aplats { fond } else { rendu == .veille ? Color.black : Color(red: 0.24, green: 0.2, blue: 0.28) } }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .environment(\.colorScheme, rendu == .jour ? .light : .dark)
    }
    private func verrou(_ objet: some View, _ large: CGFloat) -> some View {
        objet.frame(width: large, height: 72).padding(6).background(Color(red: 0.16, green: 0.26, blue: 0.32)).environment(\.colorScheme, .dark).foregroundStyle(.white)
    }
}
#endif
