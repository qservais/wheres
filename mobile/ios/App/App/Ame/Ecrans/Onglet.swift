import SwiftUI

/// Le nom d'un groupe dans un écran calme (réglages, liste) : un intercalaire d'encre, collé au bord gauche. Aucun effet.
/// `margin` : la marge de la page, dont il sort pour toucher le bord ; ses lettres restent à l'aplomb des lignes. Zéro dans une page sans marge.
struct InkTab: View {
    let text: String
    let margin: CGFloat

    init(_ text: String, margin: CGFloat = T.s4) { self.text = text; self.margin = margin }

    var body: some View {
        PosterText(text: text, font: .bar)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).foregroundStyle(T.crema)
            .padding(.leading, T.s4).padding(.trailing, 14).padding(.vertical, 3) // la police porte déjà 6 pt au-dessus de ses capitales
            .background(T.cobalt)
            .padding(.leading, -margin)
            .accessibilityAddTraits(.isHeader)
    }
}
