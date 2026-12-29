import SwiftUI

/// « Les prix » : la carte relevée, telle quelle, en page de menu. Les signatures et la saison d'abord, sur l'aplat de l'intercalaire ; une recherche
/// dès que la carte est longue ; puis chaque partie sur le papier.
struct FichePrix: View {
    let cafe: Cafe
    let detail: CafeDetail?
    /// Le détail ne répond pas : on ne sait pas s'il y a une carte.
    let failed: Bool
    /// Les boissons déjà notées ici par le membre.
    let drinks: Set<String>
    @Binding var query: String
    let jump: (String) -> Void
    let retry: () -> Void
    @FocusState private var searching: Bool

    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let menu = detail?.cafe.menu, carte = Carte(menu, drinks: drinks)
        if detail == nil {
            if failed {
                SceneState(tone: .miel, title: "Les prix n’ont pas pu être chargés", text: "Vérifie ta connexion, puis réessaie.", pose: .rain, top: T.s5) { Button("Réessayer", action: retry).buttonStyle(ActStyle()) }
            } else { TabWait(label: "Chargement des prix", ground: T.miel) }
        } else if carte.parts.isEmpty { none } else { menuPage(carte, menu) }
    }

    private func menuPage(_ carte: Carte, _ menu: CafeDetail.Menu?) -> some View {
        let parts = carte.search(query), lead = query.isEmpty ? parts.first : nil
        let rest = lead == nil ? parts : Array(parts.dropFirst())
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: T.s4) { // l'aplat Miel : la recherche, les parties, et la première d'entre elles
                if carte.count > 12 { SearchField(prompt: "Chercher un produit", text: $query, focused: $searching) }
                if query.isEmpty, parts.count > 3 { index(parts) }
                if let lead { feature(lead).background(alignment: .top) { anchor(lead) } }
            }
            .padding(.horizontal, T.s4).padding(.vertical, T.s4).frame(maxWidth: .infinity, alignment: .leading)
            .background(T.miel)
            Checker(side: 8)
            VStack(alignment: .leading, spacing: T.s5) {
                if parts.isEmpty {
                    StateMessage(title: "Pas sur la carte", text: "Essaie un autre mot.", pose: .lookout) { Button("Effacer la recherche") { query = "" }.buttonStyle(ActStyle()) }.padding(.horizontal, -T.s4)
                }
                ForEach(rest, id: \.id) { part in section(part).background(alignment: .top) { anchor(part) } }
                notes(menu)
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5)
        }
    }
    private func anchor(_ part: Carte.Part) -> some View { Color.clear.frame(height: 1).id("carte-\(part.id)") }

    /// Aller droit à une partie de la carte. Des raccourcis, pas des filtres : rien n'est coché.
    private func index(_ parts: [Carte.Part]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: T.s3) {
                ForEach(parts, id: \.id) { part in
                    if part.id != parts.first?.id { KitIcon(.bean, size: 15).foregroundStyle(T.cobalt).accessibilityHidden(true) }
                    Button { Haptic.choice(); jump("carte-\(part.id)") } label: {
                        Text(part.name).font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityHint("Descend à cette partie de la carte")
                }
            }
            .padding(.horizontal, T.s4)
        }
        .padding(.horizontal, -T.s4).padding(.vertical, -T.s2)
    }

    /// La partie mise en avant : des filets francs, le nom et le prix en affiche.
    private func feature(_ part: Carte.Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !part.name.isEmpty { TapedTitle(part.name, tone: .miel, tilt: -2).padding(.bottom, T.s4) }
            if let more = part.detail { Text(more).font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s3) }
            ForEach(Array(part.items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 2) {
                    SideBySide(alignment: .firstTextBaseline, stacked: 0) {
                        PosterText(text: item.name, font: .fiche(21, .title3)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        if let price = item.price { Text(price).font(.fiche(21, .title3)) }
                    }
                    if let note = item.note { Text(note).font(.subheadline) }
                    if item.taken { Text("Déjà pris ici").font(Annotation.font(15)).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -1), anchor: .leading) }
                }
                .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(T.cobalt).frame(height: 1.5) }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func section(_ part: Carte.Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !part.name.isEmpty { TapedTitle(part.name, tilt: part.id % 2 == 0 ? 1.5 : -2).padding(.bottom, T.s3) }
            if let more = part.detail { Text(more).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s2) }
            ForEach(Array(part.items.enumerated()), id: \.offset) { _, item in
                line(item).padding(.vertical, 11).overlay(alignment: .top) { Dashes() }
            }
        }
    }

    private func line(_ item: Carte.Item) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let price = item.price { FicheLine(left: item.name, right: price, mark: true) } else { Text(item.name).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            if let note = item.note { Text(note).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            if item.taken { Text("Déjà pris ici").font(Annotation.font(15)).foregroundStyle(T.tomateText).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -1), anchor: .leading) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func notes(_ menu: CafeDetail.Menu?) -> some View {
        let said = [menu?.priced == true ? nil : "On ne connaît pas encore les prix.", menu?.delivery == true ? "Prix en livraison." : nil, detail?.cafe.priceNote].compactMap { $0 }.filter { !$0.isEmpty }
        let words = Text(said.joined(separator: " ")).fixedSize(horizontal: false, vertical: true)
        if menu?.priced != true {
            VStack(alignment: .leading, spacing: T.s4) {
                HStack(alignment: .center, spacing: T.s4) {
                    words.font(.body).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
                    if !size.isAccessibilitySize { GrainView(.waiting).frame(width: 148) }
                }
                page
            }
            .padding(.top, T.s4)
        } else if !said.isEmpty { words.font(.footnote).foregroundStyle(T.muted) }
    }

    /// Pas de carte relevée : on le dit, et on montre où elle se trouve si le café a une page.
    private var none: some View {
        SceneState(tone: .miel, title: "Carte pas encore relevée", text: ["On n’affiche que des prix vérifiés.", detail?.cafe.priceNote].compactMap { $0 }.joined(separator: " "), pose: .waiting, top: T.s5) { page }
    }
    /// Où les prix se trouvent peut-être : le site du café, sinon son Instagram.
    @ViewBuilder private var page: some View {
        let links = detail?.cafe.links
        if let url = OutRow.web(links?.website) { Link("Voir le site du café", destination: url).buttonStyle(ActStyle()) }
        else if let url = OutRow.web(links?.instagram) { Link("Voir son Instagram", destination: url).buttonStyle(ActStyle()) }
    }
}

/// L'attente d'un onglet : l'aplat de son intercalaire est déjà là, l'onglet et sa page ne font qu'une feuille.
struct TabWait: View {
    let label: String, ground: Color
    var body: some View {
        Waiting(label: label).frame(maxWidth: .infinity).frame(height: 200).background { ground.torn(.bottom, seed: TornEdge.seed(label)) }
    }
}
