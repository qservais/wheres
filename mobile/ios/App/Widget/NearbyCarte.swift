// Cibles : App, Widget
// « Un café près d'ici » : une carte de comptoir. Le nom en grand sur le Cobalt, la distance sur le papier déchiré, et le grain qui passe par-dessus la couture.
import SwiftUI
import WidgetKit

struct NearbyView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NearbyEntry
    var body: some View {
        let format = Format(family)
        Tirage { NearbyCarte(entry: entry, format: format, rendu: $0) }.fondDeWidget { Tirage { NearbyCarte.Fond(entry: entry, format: format, rendu: $0) } }
    }
}

/// La carte seule, sans rien du système : l'app la montre aussi (WidgetsGalerie.swift).
struct NearbyCarte: View {
    let entry: NearbyEntry
    let format: Format
    let rendu: Rendu
    @Environment(\.redactionReasons) private var masques

    /// La hauteur du papier, sous la couture.
    static func papier(_ entry: NearbyEntry, _ format: Format) -> CGFloat { entry.spot == nil ? (format == .moyen ? 58 : 46) : (format == .moyen ? 62 : 60) }

    struct Fond: View {
        let entry: NearbyEntry
        let format: Format
        let rendu: Rendu
        var body: some View {
            if format.verrou { Color.clear } else {
                Charte.cobalt.overlay(alignment: .bottom) {
                    FeuilleDechiree(couleur: rendu == .nuit ? Charte.espresso : Charte.crema, graine: 7).frame(height: NearbyCarte.papier(entry, format))
                }
            }
        }
    }

    var body: some View {
        Group {
            switch format {
            case .ligne: Text(entry.spot.map { "\($0.name), \($0.distance)" } ?? entry.message.text).privacySensitive()
            case .rond: MedaillonVerrou(silhouette: "Silhouette-guet", texte: entry.spot?.distance)
            case .bandeau: BandeauVerrou(silhouette: "Silhouette-guet", titre: entry.spot?.name ?? entry.message.text, ligne: entry.spot.map { "à \($0.distance)" })
            case .moyen: GeometryReader { moyen($0.size) }
            default: GeometryReader { petit($0.size) }
            }
        }
        .dynamicTypeSize(...Charte.texteMax)
        .accessibilityElement(children: .ignore).accessibilityLabel(format.verrou && masques.contains(.privacy) ? "Un café près d’ici" : entry.lu) // masqué à l'écran : VoiceOver ne le dit pas non plus
    }

    /// Le nom, sur le Cobalt. La distance, sur le papier.
    private var nom: Color { rendu.monochrome ? .primary : Charte.crema }

    private func petit(_ s: CGSize) -> some View {
        let m = Charte.marge, papier = s.height - Self.papier(entry, format), grain = s.width * (entry.spot == nil ? 0.56 : 0.48), place = s.width - grain - m - (entry.spot == nil ? 8 : 12) // ni le nombre ni le mot ne touchent le dessin
        return ZStack(alignment: .topLeading) {
            Personnage(pose: entry.message.pose, rendu: rendu).cadre(s.width - grain - 5, s.height - grain - 4, grain, grain, .bottom)
            TitreCale(text: entry.spot?.name ?? entry.message.text, plafond: 40).foregroundStyle(nom).widgetAccentable()
                .cadre(m, m + 1, s.width - 2 * m, s.height - grain - m - (entry.spot == nil ? 5 : 12))
            if let spot = entry.spot { distance(spot.distance, x: m, y: papier + 11, place: place, dessous: true) }
            else { Text(entry.court).font(.caption.weight(.semibold)).foregroundStyle(rendu.texte).lineLimit(2).minimumScaleFactor(0.7).cadre(m, papier + 9, place, 32, .leading) }
        }
    }

    private func moyen(_ s: CGSize) -> some View {
        let m = Charte.marge + 2, papier = s.height - Self.papier(entry, format), grain = min(s.height - 32, 126), place = s.width - m - grain - 18
        return ZStack(alignment: .topLeading) {
            Personnage(pose: entry.message.pose, rendu: rendu).cadre(s.width - grain - 12, s.height - grain - 5, grain, grain, .bottom)
            if let spot = entry.spot {
                Text(entry.message.text).font(Charte.feutre(15)).foregroundStyle(rendu.monochrome ? .primary : Charte.miel).lineLimit(1).minimumScaleFactor(0.7)
                    .rotationEffect(.degrees(-2), anchor: .bottomLeading).cadre(m, 12, place, 20, .leading)
                TitreCale(text: spot.name, plafond: 46, lignes: 2).foregroundStyle(nom).widgetAccentable().cadre(m, 39, place, papier - 47)
                distance(spot.distance, x: m, y: papier + 12, place: place, dessous: false)
                Text(entry.detail).font(.footnote).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.75).cadre(m, papier + 37, place, 19, .leading)
            } else {
                TitreCale(text: entry.message.text, plafond: 46).foregroundStyle(nom).widgetAccentable().cadre(m, m, place, papier - m - 9)
                Text(entry.detail).font(.footnote.weight(.semibold)).foregroundStyle(rendu.texte).lineLimit(2).minimumScaleFactor(0.75).cadre(m, papier + 9, place, 40, .leading)
            }
        }
    }

    /// « 120 » en grand, « m d'ici » à la main : dessous, ou à la suite.
    private func distance(_ texte: String, x: CGFloat, y: CGFloat, place: CGFloat, dessous: Bool) -> some View {
        let parts = texte.split(separator: "\u{00A0}"), nombre = String(parts.first ?? ""), unite = "\(parts.dropFirst().joined()) d’ici"
        let large = min(place, 90), taille = min(30, large / max(0.01, CoupeTitre.largeur(nombre))), fin = CoupeTitre.largeur(nombre) * taille
        return ZStack(alignment: .topLeading) {
            TitreCale(text: nombre, plafond: 30, lignes: 1).foregroundStyle(rendu.titre).cadre(x, y, large, 23)
            Text(unite).font(Charte.feutre(dessous ? 13 : 15)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.7)
                .cadre(dessous ? x : x + fin + 6, dessous ? y + 25 : y + 3, dessous ? place : place - fin - 6, 18, .leading)
        }
    }
}
