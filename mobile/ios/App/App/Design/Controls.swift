import SwiftUI

// Les commandes : pilules, 44 pt au moins, l'état se lit au remplissage et se dit à VoiceOver, jamais par la couleur seule.

/// `.act` et `.act act-main` : une pilule de 54 pt, contour Cobalt ou aplat Miel. Une seule action principale par écran.
struct ActStyle: ButtonStyle {
    var main = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        Group { if size.isAccessibilitySize { configuration.label.labelStyle(.titleOnly) } else { configuration.label } } // très grand texte : la place va aux mots
            .font(.body.bold())
            .foregroundStyle(T.cobalt)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, T.s2)
            .frame(maxWidth: .infinity, minHeight: T.actionH)
            .background(Capsule().fill(main ? T.miel : T.paperHi))
            .overlay(Capsule().strokeBorder(T.cobalt, lineWidth: main ? 0 : T.stroke))
            .contentShape(Capsule())
            .opacity(!enabled ? 0.5 : configuration.isPressed && still ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !still ? 0.96 : 1)
            .animation(Motion.touch, value: configuration.isPressed)
    }
}

/// Une carte ou une ligne qui mène quelque part : elle se resserre sous le doigt, comme `.act`, et s'assombrit à peine.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !still ? 0.98 : 1)
            .animation(Motion.touch, value: configuration.isPressed)
    }
}

/// Pastille de filtre : ronde, 44 pt, rien de coché au départ.
struct FilterChip: View {
    let label: String
    let on: Bool
    /// Un pictogramme quand la pastille n'est pas cochée (« Filtres »).
    var icon: String?
    @Environment(\.dynamicTypeSize) private var size
    let toggle: () -> Void
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: size.isAccessibilitySize ? T.s5 : T.tap) } // sur deux lignes, un bout rond mangerait les lettres
    var body: some View {
        Button { Haptic.choice(); toggle() } label: {
            HStack(spacing: 6) {
                if let icon { Image(icon).resizable().frame(width: 18, height: 18).accessibilityHidden(true) }
                else if on { Image(systemName: "checkmark").font(.footnote.bold()).accessibilityHidden(true) }
                Text(label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
            }
            .foregroundStyle(on ? T.crema : T.cobalt)
            .padding(.horizontal, T.s4).padding(.vertical, T.s1)
            .frame(minHeight: T.tap)
            .background(shape.fill(on ? T.cobalt : T.paperHi))
            .overlay(shape.strokeBorder(on ? T.cobalt : T.hairline, lineWidth: T.stroke))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `Seg` du site : les vues d'un même écran. Piste papier foncé, segment actif en pilule Cobalt, 44 pt.
struct Seg<ID: Hashable>: View {
    let label: String
    let items: [(id: ID, label: String)]
    let on: ID
    let pick: (ID) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Très grand texte : une vue par ligne, à la taille demandée. L'écran ne l'épingle plus alors : trois lignes couvriraient la moitié de la page.
        let tall = size.isAccessibilitySize, track = RoundedRectangle(cornerRadius: tall ? T.s5 : T.tap)
        (tall ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))) {
            ForEach(items, id: \.id) { item in
                Button { Haptic.choice(); pick(item.id) } label: {
                    Text(item.label).font(.subheadline.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(tall ? 1 : 0.7)
                        .foregroundStyle(item.id == on ? T.crema : T.cobalt)
                        .padding(.horizontal, T.s1).padding(.vertical, tall ? T.s1 : 0).frame(maxWidth: .infinity, minHeight: T.tap)
                        .background { if item.id == on { track.fill(T.cobalt) } }
                        .contentShape(track)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.id == on ? .isSelected : [])
            }
        }
        .background(track.fill(T.paperLo))
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

/// `AttrChip` : pastille à contour fin quand elle mène quelque part.
struct AttrChip: View {
    let label: String
    /// Rien à toucher : ni papier clair, ni contour.
    var passive = false
    var body: some View {
        Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt)
            .padding(.horizontal, passive ? T.s3 : 14).padding(.vertical, passive ? T.s1 : T.s2)
            .background(Capsule().fill(passive ? T.paperLo : T.paperHi)).overlay(Capsule().strokeBorder(passive ? .clear : T.hairline, lineWidth: T.stroke))
    }
}

/// `ActionRow` du site : le contenu d'une ligne qui mène quelque part. À poser dans un Button, un NavigationLink ou un Link.
struct NavRow: View {
    let title: String
    var icon: String?
    var detail: String?
    var value: String?
    /// L'action est partie : l'attente se voit à la place du chevron.
    var busy = false
    /// Faux : la ligne informe, elle ne mène nulle part.
    var leads = true
    /// Faux : la suite, dessous, est au même sujet ; c'est elle qui pose le filet.
    var line = true
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Très grand texte : tout l'un sous l'autre, sur la largeur entière, pour qu'aucun nom ne se coupe au milieu d'un mot.
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: T.s3))
        layout {
            if let icon { Image(systemName: icon).frame(width: size.isAccessibilitySize ? nil : DesignTokens.iconRow).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.bold())
                if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(T.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let value { Text(value).font(.subheadline.monospacedDigit()) }
            if busy { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") }
            else if leads, !size.isAccessibilitySize { Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true) }
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
        .overlay(alignment: .bottom) { if line { Hairline() } }
    }
}

/// Une partie repliée : sa ligne entière l'ouvre. La flèche du système reste noire quoi qu'on lui dise.
struct Unfold: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration c: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(still ? nil : Motion.change) { c.isExpanded.toggle() } } label: {
                HStack(spacing: T.s2) {
                    c.label.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.footnote.bold()).rotationEffect(.degrees(c.isExpanded ? 90 : 0)).accessibilityHidden(true)
                }
                .foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityValue(c.isExpanded ? "Déplié" : "Replié")
            if c.isExpanded { c.content }
        }
    }
}

/// Champ de recherche : une pilule de papier, la loupe du site, un effacement de 44 pt.
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var body: some View {
        HStack(spacing: T.s2) {
            Image("IconSearch").resizable().frame(width: 20, height: 20).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundColor(T.muted)) // iOS 16 : foregroundStyle sur Text demande iOS 17
                .font(.body).foregroundStyle(T.cobalt).focused(focused)
                .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityLabel(prompt).accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.body).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Effacer la recherche").padding(.trailing, -T.s3)
            }
        }
        .foregroundStyle(T.cobalt)
        .padding(.horizontal, T.s4).frame(minHeight: DesignTokens.fieldH)
        .background(Capsule().fill(T.paperHi))
        .overlay(Capsule().strokeBorder(T.cobalt, lineWidth: focused.wrappedValue ? 2 : T.stroke))
        .contentShape(Capsule())
        .onTapGesture { focused.wrappedValue = true }
    }
}

/// « Ouvert jusqu’à 18 h », « Fermé Rouvre demain à 8 h 30 », « Horaires à confirmer » : le texte dit l'état, le point l'accompagne
/// (plein Cobalt : ouvert ; plein Tomate : fermé ; anneau gris : à confirmer. Sur le Cobalt : plein Miel ou anneau).
struct OpenLine: View {
    let status: OpenStatus
    var font: Font = .subheadline
    /// Dans une carte étroite : l'heure passe sous l'état quand elle ne tient pas à côté.
    var stacked = false
    /// Posée sur le bandeau Cobalt.
    var onCobalt = false
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8

    private func words(_ between: String) -> Text { Text(status.lead).bold() + Text(status.rest.map { between + $0 } ?? "") }
    private var closed: Bool { [.closed, .tempClosed, .closedForGood].contains(status.state) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: T.s2) {
            Group {
                if onCobalt { if status.isOpen { Circle().fill(T.miel) } else { Circle().strokeBorder(T.crema, lineWidth: T.stroke) } }
                else if status.state == .unsure { Circle().strokeBorder(T.muted, lineWidth: T.stroke) }
                else { Circle().fill(closed ? T.tomate : T.cobalt) }
            }
            .frame(width: dot, height: dot).alignmentGuide(.firstTextBaseline) { $0[.bottom] - dot / 8 }
            Group { if stacked { ViewThatFits(in: .horizontal) { words(" ").lineLimit(1); words("\n") } } else { words("  ") } }
                .font(font).foregroundStyle(onCobalt ? T.crema : T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(status.spoken)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        PosterText(text: text, font: .section).foregroundStyle(T.cobalt)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// Un titre en Bowlby. En très grand texte, il prend la plus grande taille où aucun mot ne se coupe.
struct PosterText: View {
    let text: String
    let font: Font
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size > .xLarge {
            ViewThatFits(in: .horizontal) { at(size); at(.accessibility4); at(.accessibility2); at(.accessibility1); at(.xLarge) }
        } else { Text(text.poster).font(font) }
    }
    /// Le mot le plus long donne la largeur ; le titre entier, lui, passe à la ligne.
    private func at(_ limit: DynamicTypeSize) -> some View {
        let words = text.poster.split(separator: " ").map(String.init)
        return ZStack(alignment: .leading) {
            ForEach(words, id: \.self) { Text($0).lineLimit(1).fixedSize().frame(height: 0).hidden() }.accessibilityHidden(true)
            Text(text.poster).frame(idealWidth: 0, alignment: .leading)
        }
        .font(font).dynamicTypeSize(...limit)
    }
}

/// Un nom ou une phrase qui mène à un écran : le chevron le dit, jamais un soulignement.
struct MoreText: View {
    let text: String
    var font = Font.body.bold()
    var body: some View {
        (Text(text) + Text("\u{00A0}") + Text(Image(systemName: "chevron.right")).font(.caption.bold())).font(font).foregroundStyle(T.cobalt).multilineTextAlignment(.leading)
            .frame(minHeight: T.tap).contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// Un petit ticket : papier clair, contour fin, une encoche ronde de chaque côté.
struct TicketShape: InsettableShape {
    var inset: CGFloat = 0
    /// La hauteur des encoches depuis le bas, au pointillé d'un talon ; nil : à mi-hauteur.
    var stub: CGFloat?
    func inset(by amount: CGFloat) -> TicketShape { TicketShape(inset: inset + amount, stub: stub) }
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), c = T.s3, n = T.s2 - inset, y = stub.map { rect.maxY - $0 } ?? r.midY
        return Path { p in
            p.move(to: CGPoint(x: r.minX + c, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.midY), radius: c)
            p.addArc(center: CGPoint(x: r.maxX, y: y), radius: n, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.midX, y: r.maxY), radius: c)
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.midY), radius: c)
            p.addArc(center: CGPoint(x: r.minX, y: y), radius: n, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: true)
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.midX, y: r.minY), radius: c)
            p.closeSubpath()
        }
    }
}

// Une règle pour tout écran poussé : il ouvre sur son titre en grand, dans la page ; la barre le reprend quand il a défilé, comme sur la fiche.
// Les quatre racines, elles, gardent leur titre à gauche dans la barre.
struct PageTitle: View {
    let text: String
    var body: some View {
        PosterText(text: text, font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            .background(GeometryReader { g in Color.clear.preference(key: PagePast.self, value: g.frame(in: .named(PageBar.space)).maxY < 0) })
    }
}
/// nil : pas de grand titre dans la page (elle se charge, ou il est déjà loin) : la barre porte le sien.
private struct PagePast: PreferenceKey { static var defaultValue: Bool? { nil }; static func reduce(value: inout Bool?, nextValue: () -> Bool?) { if let next = nextValue() { value = value == true || next } } }
/// À poser sur le défilement qui porte un PageTitle.
struct PageBar: ViewModifier {
    static let space = "page"
    let title: String
    @State private var past: Bool? = false
    func body(content: Content) -> some View {
        content.coordinateSpace(name: Self.space).onPreferenceChange(PagePast.self) { past = $0 }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title.poster).font(.barTitle).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.7).opacity(past == false ? 0 : 1).animation(Motion.change, value: past).accessibilityHidden(true)
                }
            }
            .toolbarBackground(T.crema, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
    }
}

struct Hairline: View { var body: some View { Rectangle().fill(T.hairline).frame(height: 1) } }

/// Pastilles qui passent à la ligne.
struct Flow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, in: proposal.width ?? .infinity).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, in: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
    private func place(_ subviews: Subviews, in width: CGFloat) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0, points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; row = max(row, size.height); widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + row), points)
    }
}
