import SwiftUI

// « On y trouve » : ce que le café propose, en index de magazine. Le premier service prend la ligne, les autres se rangent sur deux colonnes.

struct FoundList: View {
    let items: [(tag: String?, label: String)]
    /// Ce que le site cite en plus, et qui ne se filtre pas.
    let found: [String]
    /// Celui de ces mots que le texte de la rédaction reprend.
    let cited: String?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("On y trouve", tilt: -2)
            if !items.isEmpty { list.accessibilityElement(children: .contain).accessibilityLabel("Services") }
            if !found.isEmpty { more }
        }
        .padding(.horizontal, T.s4)
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            ServiceRow(tag: items[0].tag, label: items[0].label, big: true)
            let rest = Array(items.dropFirst())
            if !rest.isEmpty {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                    ForEach(rest, id: \.label) { ServiceRow(tag: $0.tag, label: $0.label, big: false) }
                }
            }
        }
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
    let tag: String?, label: String, big: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if let tag, Envies.label(tag) != nil {
            NavigationLink(value: Screen.list(ListFilter(tag: tag))) { face(leads: true) }
                .buttonStyle(PressStyle()).accessibilityLabel(label).accessibilityHint("Affiche les cafés de cette envie")
        } else { face(leads: false).accessibilityElement(children: .combine) }
    }
    private func face(leads: Bool) -> some View {
        let huge = size.isAccessibilitySize // le premier service passe sous son dessin, et les flèches laissent la place aux mots
        let row = huge && big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: big ? T.s4 : T.s2))
        return row {
            KitIcon(Self.icon(tag), size: big ? 64 : 30).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityHidden(true)
            PosterText(text: label, font: .fiche(big ? 29 : 15, big ? .title : .subheadline)).multilineTextAlignment(.leading).minimumScaleFactor(0.7)
            if leads, !huge { KitIcon(.chevronRight, size: big ? 18 : 12).accessibilityHidden(true) }
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: big ? 72 : 46, alignment: .leading).contentShape(Rectangle())
    }
    private static func icon(_ tag: String?) -> KitIcon.Name {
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
