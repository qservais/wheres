import SwiftUI

/// « Les prix » : la carte relevée, telle quelle. Les signatures et la saison d'abord, une recherche dès que la carte est longue.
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

    var body: some View {
        let menu = detail?.cafe.menu, carte = Carte(menu, drinks: drinks)
        if detail == nil {
            if failed {
                StateMessage(title: "Les prix n’ont pas pu être chargés", text: "Vérifie ta connexion, puis réessaie.") { Button("Réessayer", action: retry).buttonStyle(ActStyle()) }.padding(.top, T.s3)
            } else { Waiting(label: "Chargement des prix").frame(height: 160) }
        } else if carte.parts.isEmpty { none } else {
            VStack(alignment: .leading, spacing: T.s5) {
                if carte.count > 12 {
                    SearchField(prompt: "Chercher sur la carte", text: $query, focused: $searching)
                }
                let parts = carte.search(query)
                if query.isEmpty, parts.count > 3 { index(parts) }
                if parts.isEmpty {
                    StateMessage(title: "Pas sur la carte", text: "Essaie un autre mot.") { Button("Effacer la recherche") { query = "" }.buttonStyle(ActStyle()) }
                }
                ForEach(parts, id: \.id) { part in section(part, first: part.id == parts.first?.id).background(alignment: .top) { Color.clear.frame(height: 1).id("carte-\(part.id)") } }
                notes(menu)
            }
        }
    }

    /// Aller droit à une partie de la carte. Des raccourcis, pas des filtres : rien n'est coché.
    private func index(_ parts: [Carte.Part]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: T.s2) {
                ForEach(parts, id: \.id) { part in
                    Button { Haptic.choice(); jump("carte-\(part.id)") } label: { AttrChip(label: part.name).frame(minHeight: T.tap) }
                        .buttonStyle(PressStyle()).accessibilityHint("Descend à cette partie de la carte")
                }
            }
            .padding(.horizontal, T.s4)
        }
        .padding(.horizontal, -T.s4).padding(.vertical, -T.s2)
    }

    private func section(_ part: Carte.Part, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if !first { Hairline().padding(.bottom, T.s2) }
            if !part.name.isEmpty { SectionTitle(text: part.name) }
            if let more = part.detail { Text(more).font(.footnote).foregroundStyle(T.muted).padding(.top, -T.s2) }
            ForEach(Array(part.items.enumerated()), id: \.offset) { _, item in line(item) }
        }
    }

    private func line(_ item: Carte.Item) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let price = item.price { FicheLine(left: item.name, right: price) } else { Text(item.name).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            if let note = item.note { Text(note).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            if item.taken { Label("Déjà pris ici", systemImage: "checkmark.seal.fill").font(.footnote.bold()).foregroundStyle(T.cobalt) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func notes(_ menu: CafeDetail.Menu?) -> some View {
        let said = [menu?.priced == true ? nil : "On ne connaît pas encore les prix.", menu?.delivery == true ? "Prix en livraison." : nil, detail?.cafe.priceNote].compactMap { $0 }.filter { !$0.isEmpty }
        if !said.isEmpty { Text(said.joined(separator: " ")).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
    }

    /// Pas de carte relevée : on le dit, et on montre où elle se trouve si le café a une page.
    private var none: some View {
        let links = detail?.cafe.links, url = OutRow.web(links?.website) ?? OutRow.web(links?.instagram)
        return StateMessage(title: "Carte pas encore relevée", text: ["On n’affiche que des prix vérifiés.", detail?.cafe.priceNote].compactMap { $0 }.joined(separator: " ")) {
            if let url { Link(OutRow.web(links?.website) != nil ? "Voir le site du café" : "Voir son Instagram", destination: url).buttonStyle(ActStyle()) }
        }
        .padding(.top, T.s3)
    }
}
