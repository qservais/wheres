import SwiftUI

// Les commandes : pilules, 44 pt au moins, l'état se lit au remplissage et se dit à VoiceOver, jamais par la couleur seule.

/// `.act` et `.act act-main` : une pilule de 54 pt, contour Cobalt ou aplat Miel. Une seule action principale par écran.
struct ActStyle: ButtonStyle {
    var main = false
    @Environment(\.level) private var level
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        Group { if size.isAccessibilitySize { configuration.label.labelStyle(.titleOnly) } else { configuration.label } } // très grand texte : la place va aux mots
            .font(.body.bold())
            .foregroundStyle(T.cobalt)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, T.s2)
            .frame(maxWidth: .infinity, minHeight: T.actionH, maxHeight: level ? .infinity : nil)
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

/// L'action d'un écran de décision ou d'un formulaire : toujours visible, sur du papier opaque, au-dessus de la barre et du clavier. Une seule
/// principale ; une seconde, au plus, à côté (dessous en très grand texte). À poser sur le défilement, avant `PageBar`.
struct ActionFooter<Actions: View>: ViewModifier {
    @ViewBuilder let actions: Actions
    @Environment(\.shellTab) private var tab
    @State private var id = UUID()
    @State private var shown = false
    /// La hauteur des actions, sans les marges. Zéro : ni marge, ni papier, ni coupe, la page garde sa place et le doigt.
    @State private var tall: CGFloat?
    private var empty: Bool { tall == 0 }
    func body(content: Content) -> some View {
        content.onAppear { shown = true }.onDisappear { shown = false; AppRouter.shared.dock.foot(tab, id, 0) }
        .onChange(of: shown ? tall ?? 0 : 0) { AppRouter.shared.dock.foot(tab, id, $0 > 0 ? $0 + T.s3 * 2 : 0) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SideBySide(alignment: .center, gap: T.s2, stacked: T.s2) { actions }
                .environment(\.level, true).fixedSize(horizontal: false, vertical: true) // deux actions : la hauteur de la plus haute, même quand un seul libellé prend deux lignes
                .dynamicTypeSize(...DynamicTypeSize.accessibility3) // au-delà, elle prendrait la place de ce qu'elle décide
                .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
                .padding(.horizontal, T.s4).padding(.vertical, empty ? 0 : T.s3).frame(maxWidth: .infinity)
                .background { if !empty { T.crema.contentShape(Rectangle()).ignoresSafeArea(edges: .bottom) } } // le papier descend sous la barre, et arrête le doigt jusqu'en bas
                .overlay(alignment: .top) { if !empty { PaperEdge() } }
        }
    }
}
extension View {
    func actionFooter<A: View>(@ViewBuilder _ actions: () -> A) -> some View { modifier(ActionFooter(actions: actions)) }
}

/// Ce qui tient côte à côte, et passe l'un sous l'autre dès les tailles de texte d'accessibilité : la structure change, jamais la taille demandée.
struct SideBySide<Content: View>: View {
    var alignment = VerticalAlignment.top
    var gap: CGFloat = T.s3
    /// L'écart une fois empilé.
    var stacked: CGFloat = T.s2
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        (size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: stacked)) : AnyLayout(HStackLayout(alignment: alignment, spacing: gap))) { content }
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
            if let icon, !size.isAccessibilitySize { Image(systemName: icon).frame(width: DesignTokens.iconRow).accessibilityHidden(true) } // il décore : en très grand texte, la place va aux mots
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

/// « Ouvert jusqu’à 18 h », « Fermé Rouvre demain à 8 h 30 », « Horaires à confirmer », « Horaire enregistré ouvert jusqu’à 18 h » : le texte dit
/// l'état, le signe l'accompagne par sa forme d'abord : disque plein, ouvert ; à moitié plein, ferme bientôt ; barré, fermé ; anneau, à confirmer ;
/// horloge, enregistré hors ligne. Cobalt et Tomate sur le papier, Miel et Crema sur le Cobalt.
struct OpenLine: View {
    let status: OpenStatus
    var font: Font = .subheadline
    /// Dans une carte étroite : l'heure passe sous l'état quand elle ne tient pas à côté.
    var stacked = false
    /// Posée sur le bandeau Cobalt.
    var onCobalt = false
    @ScaledMetric(relativeTo: .subheadline) private var sign: CGFloat = 11

    private func words(_ between: String) -> Text { Text(status.lead).bold() + Text(status.rest.map { between + $0 } ?? "") }
    private var mark: (name: String, color: Color) {
        if status.saved { return ("clock", onCobalt ? T.crema : T.cobalt) }
        switch status.state {
        case .open: return ("circle.fill", onCobalt ? T.miel : T.cobalt)
        case .soon: return ("circle.lefthalf.filled", onCobalt ? T.miel : T.cobalt)
        case .unsure: return ("circle", onCobalt ? T.crema : T.muted)
        case .closed, .tempClosed, .closedForGood: return ("minus.circle.fill", onCobalt ? T.crema : T.tomate)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: T.s2) {
            Image(systemName: mark.name).resizable().scaledToFit().fontWeight(.bold).foregroundStyle(mark.color)
                .frame(width: sign, height: sign).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Group { if stacked || status.saved { ViewThatFits(in: .horizontal) { words(" ").lineLimit(1); words("\n") } } else { words("  ") } }
                .font(font).foregroundStyle(onCobalt ? T.crema : T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(status.spoken)
    }
}

/// L'étiquette d'un filtre qui déroule ses choix : pleine quand un choix est fait.
struct MenuChip: View {
    let label: String, on: Bool
    var body: some View {
        HStack(spacing: 6) { Text(label).lineLimit(1); Image(systemName: "chevron.down").font(.footnote.bold()).accessibilityHidden(true) }
            .font(.subheadline.weight(.semibold)).foregroundStyle(on ? T.crema : T.cobalt)
            .padding(.horizontal, T.s4).frame(minHeight: T.tap)
            .background(Capsule().fill(on ? T.cobalt : T.paperHi)).overlay(Capsule().strokeBorder(on ? T.cobalt : T.hairline, lineWidth: T.stroke)).contentShape(Capsule())
    }
}

/// Fermer une feuille courte ou une image : la même croix, en haut à droite. Un formulaire dit « Fermer » ou « Annuler » en haut à gauche.
struct CloseDisc: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.body.bold()).dynamicTypeSize(.large).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap)
                .background(Circle().fill(T.paperHi)).overlay(Circle().strokeBorder(T.hairline, lineWidth: T.stroke)).contentShape(Circle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Fermer")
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
    @Environment(\.multilineTextAlignment) private var align
    var body: some View {
        if size > .xLarge {
            // Une affiche part déjà grande : au-delà d'accessibility2 elle prendrait la place de ce qu'elle annonce.
            ViewThatFits(in: .horizontal) { at(min(size, .accessibility2)); at(.accessibility1); at(.xLarge) }
        } else { Text(text.poster).font(font) }
    }
    /// Le mot le plus long donne la largeur ; le titre entier, lui, passe à la ligne.
    private func at(_ limit: DynamicTypeSize) -> some View {
        let words = text.poster.split(separator: " ").map(String.init)
        return PosterLines(align: align) { ForEach(words.indices, id: \.self) { Text(words[$0]).lineLimit(1) } }
            .font(font).dynamicTypeSize(...limit)
            .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isStaticText)
    }
}

/// Une affiche en très grand texte : ses mots passent à la ligne, et ses lignes se serrent. SwiftUI ne sait pas descendre sous l'interligne de la police.
private struct PosterLines: Layout {
    let align: TextAlignment
    /// La part de la hauteur de ligne d'une ligne à la suivante : les capitales accentuées gardent leur place.
    private static let step: CGFloat = 0.76, space: CGFloat = 0.2

    private func lines(_ words: Subviews, in width: CGFloat) -> (rows: [(words: [Int], width: CGFloat)], h: CGFloat) {
        let sizes = words.map { $0.sizeThatFits(.unspecified) }, h = sizes.map(\.height).max() ?? 0
        var rows: [(words: [Int], width: CGFloat)] = []
        for i in sizes.indices {
            if let last = rows.last, last.width + h * Self.space + sizes[i].width <= width { rows[rows.count - 1] = (last.words + [i], last.width + h * Self.space + sizes[i].width) }
            else { rows.append(([i], sizes[i].width)) }
        }
        return (rows, h)
    }
    /// Sans largeur imposée : celle du mot le plus long, ce que ViewThatFits compare.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (rows, h) = lines(subviews, in: proposal.width ?? 0)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: h * (1 + Self.step * CGFloat(max(0, rows.count - 1))))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (rows, h) = lines(subviews, in: b.width + 0.5)
        for (n, row) in rows.enumerated() {
            var x = b.minX + (align == .center ? (b.width - row.width) / 2 : align == .trailing ? b.width - row.width : 0)
            for i in row.words { subviews[i].place(at: CGPoint(x: x, y: b.minY + h * Self.step * CGFloat(n)), proposal: .unspecified); x += subviews[i].sizeThatFits(.unspecified).width + h * Self.space }
        }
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

// Un écran poussé porte un seul titre. En grand dans la page pour une collection ou une lecture ; la barre le reprend quand il a défilé, comme sur
// la fiche. Dans la barre tout de suite pour un utilitaire, un réglage, un détail ou un formulaire (`PageBar(compact: true)`) : le contenu commence
// en haut, et un PageTitle posé dans la page s'efface de lui-même. Les quatre racines gardent leur titre à gauche dans la barre.
struct PageTitle: View {
    let text: String
    @Environment(\.compactPage) private var compact
    var body: some View { if !compact { large } }
    private var large: some View {
        PosterText(text: text, font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            .background(GeometryReader { g in Color.clear.preference(key: PagePast.self, value: g.frame(in: .named(PageBar.space)).maxY < 0) })
    }
}
/// nil : pas de grand titre dans la page (elle se charge, ou il est déjà loin) : la barre porte le sien.
private struct PagePast: PreferenceKey { static var defaultValue: Bool? { nil }; static func reduce(value: inout Bool?, nextValue: () -> Bool?) { if let next = nextValue() { value = value == true || next } } }
extension EnvironmentValues {
    @Entry var compactPage = false
    /// Dans un pied d'écran : les boutons ont tous la même hauteur.
    @Entry var level = false
}

/// À poser sur le défilement de tout écran poussé.
struct PageBar: ViewModifier {
    static let space = "page"
    let title: String
    var compact = false
    @State private var past: Bool? = false
    func body(content: Content) -> some View {
        content.environment(\.compactPage, compact).coordinateSpace(name: Self.space).onPreferenceChange(PagePast.self) { past = $0 }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title.poster).font(.barTitle).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.7).opacity(past == false && !compact ? 0 : 1).animation(Motion.change, value: past)
                        .accessibilityHidden(!compact).accessibilityLabel(title).accessibilityAddTraits(.isHeader)
                        .accessibilityShowsLargeContentViewer { Text(title) } // la barre du système ne grandit pas avec le texte
                }
            }
            .toolbarBackground(T.crema, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
    }
}

/// La coupe nette d'un papier posé sur la page : panneau de la Carte, tranche de la barre, action d'un écran.
struct PaperEdge: View { var body: some View { Rectangle().fill(T.cobalt).frame(height: T.stroke) } }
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
