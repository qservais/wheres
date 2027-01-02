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
            case .bandeau: BandeauVerrou(silhouette: "Silhouette-guet", titre: entry.spot?.name ?? entry.message.text, ligne: entry.mention ?? entry.spot.map { "\(Cafes.at(meters: $0.meters))" }) // la distance reste au rond et sur la ligne
            case .moyen: GeometryReader { moyen($0.size) }
            default: GeometryReader { petit($0.size) }
            }
        }
        .dynamicTypeSize(...Charte.texteMax)
        .accessibilityElement(children: .ignore).accessibilityLabel(format.verrou && masques.contains(.privacy) ? "Un café près d’ici" : entry.lu) // masqué à l'écran : VoiceOver ne le dit pas non plus
    }

    /// Le nom, sur le Cobalt. La distance, sur le papier. Pas de `widgetAccentable` : en teinté, il rendrait le nom plus terne que la distance.
    private var nom: Color { rendu.monochrome ? .primary : Charte.crema }

    private func petit(_ s: CGSize) -> some View {
        let m = Charte.marge, papier = s.height - Self.papier(entry, format), grain = s.width * (entry.spot == nil ? 0.50 : 0.44), place = s.width - grain - m - (entry.spot == nil ? 6 : 8) // ni la distance ni le mot ne touchent le dessin, qui cède la place à l'unité
        let haut: CGFloat = entry.mention == nil ? 0 : 19 // la mention prend sa ligne au nom, pas à la distance
        return ZStack(alignment: .topLeading) {
            Personnage(pose: entry.message.pose, rendu: rendu).cadre(s.width - grain - 5, s.height - grain - 4, grain, grain, .bottom)
            TitreCale(text: entry.spot?.name ?? entry.message.text, plafond: 40).foregroundStyle(nom)
                .cadre(m, m + 1 + haut, s.width - 2 * m, s.height - grain - m - haut - (entry.spot == nil ? 5 : 12))
            if let mention = entry.mention { note(mention, 14).cadre(m, m - 4, s.width - 2 * m, 19, .leading) }
            if let spot = entry.spot { distance(spot.distance, x: m, y: papier + 9, place: place, dessous: true) }
            else { Text(entry.court).font(.footnote.weight(.semibold)).foregroundStyle(rendu.texte).lineLimit(2).minimumScaleFactor(0.8).cadre(m, papier + 9, place, 34, .leading) }
        }
    }

    private func moyen(_ s: CGSize) -> some View {
        let m = Charte.marge + 2, papier = s.height - Self.papier(entry, format), grain = min(s.height - 32, 126), place = s.width - m - grain - 18
        return ZStack(alignment: .topLeading) {
            Personnage(pose: entry.message.pose, rendu: rendu).cadre(s.width - grain - 12, s.height - grain - 5, grain, grain, .bottom)
            if let spot = entry.spot {
                note(entry.message.text, 15).cadre(m, 12, place, 20, .leading)
                TitreCale(text: spot.name, plafond: 46, lignes: 2).foregroundStyle(nom).cadre(m, 39, place, papier - 47)
                distance(spot.distance, x: m, y: papier + 12, place: place, dessous: false)
                Text(entry.detail).font(.footnote.weight(rendu.monochrome ? .semibold : .regular)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.85).cadre(m, papier + 37, place, 19, .leading)
            } else {
                TitreCale(text: entry.message.text, plafond: 46).foregroundStyle(nom).cadre(m, m, place, papier - m - 9)
                Text(entry.detail).font(.footnote.weight(.semibold)).foregroundStyle(rendu.texte).lineLimit(2).minimumScaleFactor(0.75).cadre(m, papier + 9, place, 40, .leading)
            }
        }
    }

    /// Le message du moment, à la main, au-dessus du nom.
    private func note(_ texte: String, _ taille: CGFloat) -> some View {
        Text(texte).font(main(taille)).foregroundStyle(rendu.monochrome ? .primary : Charte.miel).lineLimit(1).minimumScaleFactor(0.7).rotationEffect(.degrees(rendu.monochrome ? 0 : -2), anchor: .bottomLeading)
    }
    /// Le feutre, sur le papier. Teinté ou transparent, il n'y a plus de papier : sur un fond d'écran clair, son trait fin ne se lisait plus. Le même
    /// mot passe en caractères pleins, à plat.
    private func main(_ taille: CGFloat) -> Font { rendu.monochrome ? .footnote.weight(.bold) : Charte.feutre(taille) }

    /// « 310 m » d'un seul bloc, en Bowlby : le nombre et son unité sur la même ligne de base, l'unité plus petite. « d'ici » à la main : dessous, ou à la suite.
    private func distance(_ texte: String, x: CGFloat, y: CGFloat, place: CGFloat, dessous: Bool) -> some View {
        let parts = texte.split(separator: "\u{00A0}"), nombre = String(parts.first ?? ""), unite = parts.dropFirst().joined()
        let petite: CGFloat = dessous ? 13 : 15, jour: CGFloat = unite.isEmpty ? 0 : 4, queue = CoupeTitre.largeur(unite.uppercased()) * petite
        // Le nombre prend ce que l'unité lui laisse : « 9,9 km » tient encore à côté du dessin.
        let taille = max(petite, min(dessous ? 26 : 30, (min(place, 150) - jour - queue) / max(0.01, CoupeTitre.largeur(nombre)))), fin = CoupeTitre.largeur(nombre) * taille
        let suite = x + fin + jour + queue + 6
        return ZStack(alignment: .topLeading) {
            TitreCale(text: nombre, plafond: taille, lignes: 1, alignment: .bottomLeading).cadre(x, y, fin + 1, 23)
            TitreCale(text: unite, plafond: petite, lignes: 1, alignment: .bottomLeading).cadre(x + fin + jour, y, queue + 1, 23)
            // Dessous, au petit format : le même corps qu'à la suite. À 13, sur sa ligne, le feutre se lisait comme une tache.
            Text("d’ici").font(main(15)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.85)
                .cadre(dessous ? x : suite, dessous ? y + 25 : y + 4, dessous ? place : max(0, x + place - suite), 20, .leading)
        }
        .foregroundStyle(rendu.titre)
    }
}
