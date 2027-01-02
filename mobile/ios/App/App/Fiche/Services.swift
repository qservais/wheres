import SwiftUI

// « On y trouve » : ce que le café propose, en index calme : tous les services au même rang, sur deux colonnes. L'esprit magazine vient du titre.

struct FoundList: View {
    let items: [(tag: String?, label: String)]
    /// Ce que le site cite en plus, et qui ne se filtre pas.
    let found: [String]
    /// Celui de ces mots que le texte de la rédaction reprend.
    let cited: String?
    /// Le sticker du café partenaire, à droite de l'intertitre : il a sa place, il ne couvre aucun mot.
    var sticker: URL? = nil
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            HStack(alignment: .bottom, spacing: T.s2) {
                TapedTitle("On y trouve", tilt: -2)
                if let sticker, !size.isAccessibilitySize {
                    Spacer(minLength: 0)
                    PartnerSticker(url: sticker).frame(width: 96, height: 96).rotationEffect(.degrees(5)).padding(.trailing, T.s2).padding(.top, -28).accessibilityHidden(true) // il monte dans le blanc au-dessus
                }
            }
            if !items.isEmpty { list.accessibilityElement(children: .contain).accessibilityLabel("Services") }
            if !found.isEmpty { more }
        }
        .padding(.horizontal, T.s4)
    }
    private var list: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 0) { ForEach(items, id: \.label) { ServiceRow(tag: $0.tag, label: $0.label) } }
    }
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: T.s3, alignment: .leading), count: size > .xLarge ? 1 : 2) }
    private var more: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text((items.isEmpty ? "" : "Et aussi ") + found.joined(separator: ", ") + ".").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            if cited != nil { Annotation("cité par la rédaction", arrow: .bent, toward: .leading).padding(.leading, size.isAccessibilitySize ? 0 : T.s6) }
        }
    }
}

/// Un service. Une envie que l'app sait filtrer mène à ses cafés ; une autre se lit, sans chevron.
struct ServiceRow: View {
    let tag: String?, label: String
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if let tag, Envies.label(tag) != nil {
            NavigationLink(value: Screen.list(ListFilter(tag: tag))) { face(leads: true) }
                .buttonStyle(PressStyle()).accessibilityLabel(label).accessibilityHint("Affiche les cafés de cette envie")
        } else { face(leads: false).accessibilityElement(children: .combine) }
    }
    private func face(leads: Bool) -> some View {
        HStack(spacing: T.s2) {
            KitIcon(Self.icon(tag), size: 24).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityHidden(true)
            PosterText(text: label, font: .fiche(14, .subheadline)).multilineTextAlignment(.leading).minimumScaleFactor(0.7)
            if leads, !size.isAccessibilitySize { KitIcon(.chevronRight, size: 12).accessibilityHidden(true) } // très grand texte : la place va aux mots
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
    }
    static func icon(_ tag: String?) -> KitIcon.Name {
        switch tag {
        case "specialty": .bean
        case "torrefaction": .roaster
        case "matcha": .matcha
        case "brunch": .brunch
        case "patisserie": .pastry
        case "terrasse": .terrace
        case "teletravail": .wifi
        case "filtre": .filterCoffee
        case "chiens": .dog
        default: .coffee
        }
    }
}
