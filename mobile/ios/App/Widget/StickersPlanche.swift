// Cibles : App, Widget
// « Mes stickers » : un coin de la planche. Un héros, ses voisins, leur papier découpé ; le nombre et l'objectif passent après.
import SwiftUI
import WidgetKit

struct StickersEntry: TimelineEntry {
    var date = Date()
    var total = 0
    var next: StickerBook.Next?
    /// Du plus récent au plus ancien, chaque dessin avec son nom : un dessin manquant emporte le sien, il ne le laisse pas au suivant.
    var colles: [Colle] = []
    /// La galerie d'ajout et l'attente : des stickers publics, annoncés comme un exemple.
    var exemple = false

    struct Colle { let nom: String, image: Image }

    var legende: String { total > 1 ? "stickers collés" : "sticker collé" }
    /// L'objectif, guillemets et nombre soudés à leur mot.
    var objectif: String? { next?.line.replacingOccurrences(of: "« ", with: "«\u{00A0}").replacingOccurrences(of: " »", with: "\u{00A0}»") }
    /// Verrouillé, un seul message : le sticker visé en titre, ce qu'il reste dessous. Sans objectif, le total et son unité. Le total seul reste au médaillon.
    var verrou: (titre: String, ligne: String?) {
        guard total > 0 else { return ("Ta planche t’attend", nil) }
        guard let next else { return (String(total), legende) }
        // Unité inconnue (collection écrite avant `cafe`) : on ne la devine pas.
        return (next.name, next.cafe != true ? "Encore \(next.left)" : next.left > 1 ? "Encore \(next.left)\u{00A0}cafés" : "Encore \(next.left)\u{00A0}café") // « 2 cafés restants » ne tient pas dans le rectangle de l'écran verrouillé
    }
    var lu: String {
        if exemple { return "Exemple de planche de stickers" }
        if total == 0 { return "Ta planche t’attend. Ouvre ton passeport." }
        return ["\(total) \(legende)", colles.isEmpty ? nil : colles.map(\.nom).joined(separator: ", "), next?.line].compactMap { $0 }.joined(separator: ". ")
    }

    static var modele: StickersEntry {
        StickersEntry(total: 6, next: .init(name: "Centre", left: 2, cafe: true), colles: [("Outremeuse", "outremeuse"), ("Weekend café", "weekend"), ("Premier tampon", "tampon"), ("Pépites", "pepites"), ("Flat White", "flatwhite"), ("Café d’abord", "cafedabord")]
            .map { Colle(nom: $0.0, image: Charte.dessin("Exemple-\($0.1)")) }, exemple: true)
    }
}

struct StickersView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StickersEntry
    var body: some View {
        let format = Format(family)
        Tirage { MiniPlanche(entry: entry, format: format, rendu: $0) }.fondDeWidget { Tirage { MiniPlanche.Fond(entry: entry, format: format, rendu: $0) } }
    }
}

/// La planche seule, sans rien du système : l'app la montre aussi (WidgetsGalerie.swift).
struct MiniPlanche: View {
    let entry: StickersEntry
    let format: Format
    let rendu: Rendu
    @Environment(\.redactionReasons) private var masques

    /// Où se colle un sticker : son centre et son côté, en parts de la largeur ou de la hauteur, et son angle. Le premier est le héros, posé par-dessus.
    struct Place { let x, y, cote: CGFloat, angle: Double }
    nonisolated static func places(_ format: Format) -> [Place] {
        switch format { // côté : part de la hauteur au moyen, de la largeur ailleurs
        case .petit: [Place(x: 0.53, y: 0.375, cote: 0.78, angle: -6), Place(x: 0.785, y: 0.79, cote: 0.42, angle: 9)] // le second s'écarte : il couvrait le ruban du héros
        case .moyen: [Place(x: 0.225, y: 0.49, cote: 0.90, angle: -6), Place(x: 0.535, y: 0.27, cote: 0.54, angle: 8), Place(x: 0.535, y: 0.75, cote: 0.52, angle: -7)]
        case .grand: [Place(x: 0.33, y: 0.265, cote: 0.56, angle: -7), Place(x: 0.80, y: 0.17, cote: 0.36, angle: 8), Place(x: 0.82, y: 0.66, cote: 0.33, angle: -6),
                      Place(x: 0.50, y: 0.625, cote: 0.31, angle: 7), Place(x: 0.175, y: 0.64, cote: 0.28, angle: -9), Place(x: 0.80, y: 0.415, cote: 0.32, angle: 5)]
        default: []
        }
    }
    static let pied: CGFloat = 104
    /// Au grand format, quand les dessins manquent : les places vides, en points, autour du texte et du grain, sans les toucher. Deux sous la phrase,
    /// à gauche du grain ; deux en haut à droite si le nombre leur laisse la place ; deux au pied si la feuille est assez haute. `sous` : le bas de
    /// la phrase ; `titre` : où finit le nombre.
    nonisolated static func attendus(_ s: CGSize, sous: CGFloat, titre: CGFloat, marge: CGFloat) -> [Place] {
        let cote: CGFloat = 80, haut = sous + 8 + 30, pied = s.height - marge - 28, droite = titre + 12 < s.width * 0.63 - 32
        var places = [Place(x: s.width * 0.15, y: haut, cote: cote, angle: -8), Place(x: s.width * 0.36, y: haut + 5, cote: cote, angle: 6)]
        if droite { places.append(Place(x: s.width * 0.63, y: marge + 30, cote: cote, angle: 7)) }
        if pied - haut >= 64 { places += [Place(x: s.width * 0.15, y: pied, cote: cote, angle: 5), Place(x: s.width * 0.36, y: pied - 3, cote: cote, angle: -6)] }
        if droite { places.append(Place(x: s.width * 0.86, y: marge + 34, cote: cote, angle: -5)) }
        return places
    }

    struct Fond: View {
        let entry: StickersEntry
        let format: Format
        let rendu: Rendu
        var body: some View {
            if format.verrou { Color.clear } else {
                (rendu == .nuit ? Charte.espresso : Charte.praline).overlay(alignment: .bottom) {
                    if format == .grand, !entry.colles.isEmpty { FeuilleDechiree(couleur: Charte.cobalt, graine: 11).frame(height: MiniPlanche.pied) }
                }
            }
        }
    }

    private var encre: Color { rendu.encre(Charte.cobalt, nuit: Charte.praline) }

    var body: some View {
        Group {
            switch format {
            case .rond: MedaillonVerrou(silhouette: "Silhouette-collection", texte: entry.total == 0 ? nil : String(entry.total))
            case .bandeau, .ligne: BandeauVerrou(silhouette: "Silhouette-collection", titre: entry.verrou.titre, ligne: entry.verrou.ligne)
            default: GeometryReader { g in if entry.colles.isEmpty { attente(g.size) } else { planche(g.size) } }
            }
        }
        .dynamicTypeSize(...Charte.texteMax)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lu)
    }
    /// Verrouillé : ce qui est écrit, pas plus. Le nombre au médaillon, l'objectif, qui est public, au bandeau ; jamais les stickers obtenus. Masqué par iOS, plus rien.
    private var lu: String {
        guard format.verrou else { return entry.lu }
        if masques.contains(.privacy) { return "Mes stickers" }
        guard entry.total > 0 else { return entry.lu }
        let compte = "\(entry.total) \(entry.legende)"
        return format == .rond ? compte : entry.next?.line ?? compte
    }

    // MARK: La planche

    private func planche(_ s: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(Self.places(format).enumerated()).reversed(), id: \.offset) { i, place in
                let pris = entry.colles.indices.contains(i), serre = format == .grand && !pris
                let cote = place.cote * (format == .moyen ? s.height : s.width) * (serre ? 0.72 : 1)
                // Au grand, un emplacement vide reste au-dessus du papier déchiré : un sticker peut le chevaucher, un pointillé non.
                let y = serre ? min(place.y * s.height, s.height - Self.pied - cote * 0.42 - 4) : place.y * s.height
                Group { if pris { colle(entry.colles[i].image) } else { emplacement(cote) } }
                    .frame(width: cote, height: cote).rotationEffect(.degrees(place.angle)).offset(x: place.x * s.width - cote / 2, y: y - cote / 2)
            }
            compte(s)
            if entry.exemple, !rendu.monochrome { ruban } // en une encre, le ruban se perdrait sur le dessin : le mot remplace la légende
        }
        .frame(width: s.width, height: s.height, alignment: .topLeading)
    }

    @ViewBuilder private func compte(_ s: CGSize) -> some View {
        let m = Charte.marge, nombre = String(entry.total), legende = entry.exemple && rendu.monochrome ? "Exemple" : entry.legende
        switch format {
        case .petit:
            if entry.exemple && rendu.monochrome {
                TitreCale(text: legende, plafond: 35, lignes: 1, alignment: .bottomLeading).foregroundStyle(encre).widgetAccentable().cadre(m, s.height - m - 26, s.width * 0.42, 26)
            } else { // un nombre ne reste jamais seul : son unité dessous, dans le coin
                TitreCale(text: nombre, plafond: 28, lignes: 1, alignment: .bottomLeading).foregroundStyle(encre).widgetAccentable().cadre(m, s.height - m - 38, s.width * 0.42, 21)
                Text(entry.total > 1 ? "stickers" : "sticker").font(.footnote.weight(.bold)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.85).cadre(m, s.height - m - 15, s.width * 0.42, 16, .leading)
            }
        case .moyen:
            let x = s.width * 0.675, w = s.width - x - m
            TitreCale(text: nombre, plafond: 62, lignes: 1).foregroundStyle(encre).widgetAccentable().cadre(x, 18, w, 46)
            Text(legende).font(.footnote.weight(.bold)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.75).cadre(x, 68, w, 20, .leading)
            if let objectif = entry.objectif { Text(objectif).font(.footnote).foregroundStyle(rendu.texte).lineLimit(3).minimumScaleFactor(0.75).cadre(x, 90, w, s.height - 90 - m, .bottomLeading) }
        default:
            let y = s.height - Self.pied, x = 18 + min(118, CoupeTitre.largeur(nombre) * 78) + 14
            TitreCale(text: nombre, plafond: 78, lignes: 1, alignment: .leading).foregroundStyle(rendu.monochrome ? .primary : Charte.miel).widgetAccentable().cadre(18, y + 24, 118, 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(legende).font(.footnote.weight(.bold))
                if let objectif = entry.objectif { Text(objectif).font(.footnote).lineLimit(2).minimumScaleFactor(0.75) }
            }
            .foregroundStyle(rendu.monochrome ? .primary : Charte.crema).cadre(x, y + 22, s.width - x - 14, 62, .leading)
        }
    }

    /// Le dessin tel quel. Teinté : il garde ses couleurs, sinon iOS le remplit d'un aplat.
    private func colle(_ image: Image) -> some View {
        Group {
            if #available(iOS 18.0, macOS 15.0, *) { image.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit() } else { image.resizable().scaledToFit() }
        }
        .shadow(color: rendu.aplats ? Charte.espresso.opacity(0.22) : .clear, radius: 0, x: 0, y: 1.5)
    }

    /// La place du prochain : un contour en pointillés, jamais une silhouette. Un sticker secret n'y laisse aucun indice.
    private func emplacement(_ cote: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cote * 0.18, style: .continuous).stroke(rendu.texte.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .frame(width: cote * 0.8, height: cote * 0.68)
    }

    private var ruban: some View {
        Text("Exemple").font(.footnote.weight(.bold)).foregroundStyle(Charte.espresso)
            .padding(.leading, 22).padding(.trailing, 16).padding(.vertical, 3)
            .background(Color(red: 0xFA / 255, green: 0xDE / 255, blue: 0x9A / 255)) // le scotch de la maison
            .fixedSize().rotationEffect(.degrees(-24)).offset(x: -14, y: 13)
    }

    // MARK: Rien à coller

    /// Pas de collection sur ce téléphone, ou des dessins pas encore arrivés : on le dit, sans rien montrer d'autre.
    /// Un nombre ne reste jamais seul : « 21 », « stickers collés », puis seulement le réseau.
    private func attente(_ s: CGSize) -> some View {
        let vide = entry.total == 0, m = format == .grand ? 18 : Charte.marge
        let place = format == .moyen ? s.width - s.height * 0.84 - m - 18 : s.width - 2 * m
        let haut: CGFloat = format == .grand ? (vide ? 150 : 92) : format == .moyen ? 78 : vide ? 52 : 46
        let titre = vide ? "Ta planche t’attend" : String(entry.total), plafond: CGFloat = format == .grand ? 104 : 72
        let coupe = CoupeTitre(titre, dans: CGSize(width: place, height: haut), plafond: plafond, lignes: 3), pied = m + 1 + coupe.hauteur // la suite part de l'encre du titre, pas de son cadre
        let unite: CGFloat = vide ? 0 : 20, y = pied + (vide ? 10 : format == .grand ? 8 : 6) + unite
        // Au petit, sans dessins, la phrase descend en colonne à gauche du grain. Vide, elle passe au-dessus : sur les plus petits écrans, c'est lui qui cède
        // (son encre commence à 7 % du haut de l'image).
        let colonne = format == .petit && !vide
        let grain = format == .moyen ? s.height * 0.84 : format == .grand ? s.width * 0.5 : colonne ? s.width * 0.42 : min(s.width * 0.42, (s.height - 5 - y - 17) / 0.927)
        let mot = vide ? "Ouvre ton passeport" : format == .petit ? "Tes dessins arrivent" : "Tes dessins arrivent avec le réseau."
        return ZStack(alignment: .topLeading) {
            if format == .grand, vide { emplacement(104).rotationEffect(.degrees(-8)).cadre(m, s.height * 0.70, 104, 104, .center) }
            // Des stickers collés, pas encore leurs dessins : autant d'emplacements que de stickers, six au plus. Un seul laissait la feuille vide.
            else if format == .grand {
                let places = Self.attendus(s, sous: y + 36, titre: m + coupe.taille * CoupeTitre.largeur(titre), marge: m)
                ForEach(0..<min(entry.total, places.count), id: \.self) { i in
                    emplacement(places[i].cote).rotationEffect(.degrees(places[i].angle)).cadre(places[i].x - places[i].cote / 2, places[i].y - places[i].cote / 2, places[i].cote, places[i].cote, .center)
                }
            }
            Personnage(pose: "Collection", rendu: rendu).cadre(s.width - grain - (format == .petit ? 4 : 10), s.height - grain - 5, grain, grain, .bottom)
            TitreCale(text: titre, plafond: plafond, lignes: 3).foregroundStyle(encre).widgetAccentable().cadre(m, m + 1, place, haut)
            if !vide { Text(entry.legende).font(.footnote.weight(.bold)).foregroundStyle(rendu.texte).lineLimit(1).minimumScaleFactor(0.75).cadre(m, y - unite, place, unite, .leading) }
            Text(mot).font(.footnote.weight(.semibold)).foregroundStyle(rendu.texte)
                .lineLimit(format == .petit && vide ? 1 : 2).minimumScaleFactor(0.75)
                .cadre(m, y, colonne ? s.width - m - grain - 6 : place, format == .petit && vide ? 18 : 36, colonne ? .topLeading : .leading)
        }
    }
}
