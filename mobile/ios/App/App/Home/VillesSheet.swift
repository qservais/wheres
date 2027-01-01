import SwiftUI

/// « Mes villes » : les villes du guide, avec leur pays. Une ville choisie vaut pour l'Accueil, Explorer et la Carte.
struct VillesSheet: View {
    @ObservedObject var model: AccueilModel
    @Environment(\.dismiss) private var dismiss
    /// L'heure de là-bas, si ce n'est pas celle d'ici.
    private func away(_ ville: Ville) -> String? { let now = Clock.now(); return Cafe.calendar(in: ville.timezone).timeZone.secondsFromGMT(for: now) == TimeZone.current.secondsFromGMT(for: now) ? nil : ville.hour(now) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Affiche(tone: .miel, title: "Mes villes", lines: 1...1, pose: .explore, place: .beside, top: 64, side: 108, cap: 48)
                if model.lost { Text("Ta ville n’est plus dans le guide. Choisis-en une autre.").font(.body.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4).padding(.top, T.s5) }
                ForEach(model.cities) { ville in
                    let on = ville.slug == model.city && !model.lost
                    Button { dismiss(); model.choose(ville.slug) } label: {
                        HStack(spacing: T.s3) {
                            VStack(alignment: .leading, spacing: 3) {
                                UnePoster(ville.name, cap: 26, lines: 1...2)
                                Text([ville.countryName, HomeEdition.cafes(ville.cafeCount), away(ville)].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            KitIcon(on ? .check : .chevronRight, size: 24)
                        }
                        .foregroundStyle(T.cobalt).padding(.vertical, T.s4).contentShape(Rectangle()).overlay(alignment: .bottom) { Hairline() }
                    }
                    .buttonStyle(PressStyle()).padding(.horizontal, T.s4)
                    .accessibilityElement(children: .ignore).accessibilityLabel([ville.name, ville.countryName, HomeEdition.cafes(ville.cafeCount), away(ville)].compactMap { $0 }.joined(separator: ", ")).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityInputLabels([ville.name])
                }
            }
            .padding(.bottom, T.s6)
        }
        .overlay(alignment: .topTrailing) { CloseDisc { dismiss() }.padding(.top, T.s4).padding(.trailing, T.s4) }
        .background(T.crema.ignoresSafeArea())
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDetents([.large]).presentationDragIndicator(.hidden).squareSheet()
        .tint(T.cobalt)
    }
}
