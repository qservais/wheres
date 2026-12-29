import SwiftUI

// La page des tampons : un mois par page, six places au plus, ses cachets, et sur la plus récente la place du prochain.

struct TamponsPage: View {
    /// Les passages d'un même mois : une page ne mélange jamais deux mois (`Livret.parMois`).
    let visits: [Passport.Visit]
    /// La page la plus récente : le prochain tampon y a sa place.
    let first: Bool
    /// La largeur du contenu de la page, et la hauteur de la page entière.
    let room: CGFloat, high: CGFloat
    /// Le pied : le mois, et la page parmi celles de ce mois (« Décembre · 1/3 »).
    var foot = "Mes tampons"
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let big = size.isAccessibilitySize, shown = big ? Array(visits.suffix(2)) : visits
        // Seule la page en cours a des places à remplir. Un mois passé ne montre que ses cachets : un ou deux, en grand, au milieu de la page.
        let blank = big || !first ? 0 : max(0, Folio.places - visits.count - 1), columns = big || lone ? 1 : 2
        Feuillet(foot: foot) {
            VStack(alignment: .leading, spacing: T.s2) {
                FeuilleTitle(text: "Mes tampons", note: months)
                if !first, !big { Spacer(minLength: 0) }
                Rangs(columns: columns, gap: T.s2, rowGap: big ? T.s4 : lone ? T.s3 : T.s1) {
                    ForEach(shown) { v in TamponCell(visit: v, side: side) { router.go(v.place.path) } }
                    if first { NextTampon(virgin: visits.isEmpty, side: side) { router.stampHere() } }
                    ForEach(0..<blank, id: \.self) { _ in TamponSpot(side: side, name: " ") { EmptySlot(.rect).frame(width: side * 0.86, height: side * 0.5).opacity(0.5) }.accessibilityHidden(true) }
                }
                if !first, !big { Spacer(minLength: 0); Spacer(minLength: 0) } // un peu au-dessus du milieu, comme on tamponne
            }
            .frame(maxHeight: big ? nil : .infinity, alignment: .top)
        }
        .frame(height: big ? nil : high) // la page ne grandit jamais : le livret garde sa hauteur quand on la tourne
    }
    /// Un mois passé à un ou deux tampons : une colonne, en plus grand.
    private var lone: Bool { !first && visits.count <= 2 }
    private var months: String? { Livret.mois(visits, year: Cafe.calendar.component(.year, from: Clock.now())) }
    /// Les cachets prennent toute la hauteur que laissent le titre et les noms, sans quitter leur colonne.
    private var side: CGFloat {
        if size.isAccessibilitySize { return min(200, room * 0.9) }
        let cells = first ? Folio.places : visits.count, per = lone ? 1 : 2, rows = CGFloat(max(1, (cells + per - 1) / per))
        let fit = lone ? min(208, room * 0.74) : (room - T.s2) / 2 / 1.06
        let noted = stride(from: 0, to: visits.count, by: per).filter { i in visits[i..<min(i + per, visits.count)].contains { $0.status != .confirmed } }.count
        // Le titre compte avec sa note au feutre, plus haute que lui (38, ou 56 sur deux lignes) ; un statut ajoute une ligne et son écart à sa rangée.
        let title: CGFloat = FeuilleTitle.short(months) ? 38 : 56, words = rows * 18 + CGFloat(noted) * 20
        let row = (high - T.tap - T.s4 - title - T.s2 - (lone ? T.s3 : T.s1) * (rows - 1) - words) / rows
        return max(90, min(lone ? 208 : 168, fit, (row - 6) / 0.69)) // 0,69 : la boîte d'un cachet de travers, voir `tall` ; 6 : ses deux points d'encre, l'arrondi et l'écart du nom
    }
}

/// Une place. Le cachet garde toute sa hauteur, coins compris quand il est de travers : le nom dessous ne le touche jamais.
private struct TamponSpot<Mark: View>: View {
    let side: CGFloat
    let name: String
    var note: String?
    @ViewBuilder let mark: Mark
    /// La boîte d'une matrice tournée de 6°, le plus grand angle qu'un cachet prenne, et un point d'encre de chaque côté.
    private var tall: CGFloat { (side * (CachetView.ratio * cos(.pi / 30) + sin(.pi / 30))).rounded(.up) + 2 }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(spacing: 2) {
            mark.frame(width: side, height: tall)
            Text(name).font(.footnote.bold()).lineLimit(size.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.85).multilineTextAlignment(.center)
            if let note { Text(note).font(.footnote) }
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .top)
    }
}

private struct TamponCell: View {
    let visit: Passport.Visit
    let side: CGFloat
    let open: () -> Void
    var body: some View {
        let sure = visit.status == .confirmed
        Button(action: open) {
            TamponSpot(side: side, name: visit.place.shortName, note: sure ? nil : visit.status.label) { CachetView(id: visit.id, day: visit.day, side: side, pale: !sure) }
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .ignore)
        .accessibilityLabel("\(visit.place.shortName), \(Jour.full(visit.day)), \(visit.status.label)").accessibilityHint("Ouvre le café").accessibilityAddTraits(.isButton)
    }
}

/// La place libre : un contour à remplir, et le tampon de la barre.
private struct NextTampon: View {
    let virgin: Bool
    let side: CGFloat
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button(action: act) {
            TamponSpot(side: side, name: virgin ? "Ton premier tampon" : "Le prochain") {
                EmptySlot(.rect).frame(width: side * 0.92, height: side * 0.54)
                    .overlay { Image(decorative: "NavStamp").resizable().frame(width: 34, height: 34).foregroundStyle(T.cobalt) }
                    .rotationEffect(.degrees(size.isAccessibilitySize ? 0 : 3))
            }
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .ignore)
        .accessibilityLabel(virgin ? "Prendre ton premier tampon" : "Prendre ton prochain tampon").accessibilityAddTraits(.isButton)
    }
}
