import SwiftUI

// Les commandes : pilules, 44 pt au moins, l'état se lit au remplissage et se dit à VoiceOver, jamais par la couleur seule.

/// `.act` et `.act act-main` : une pilule de 54 pt. Principale : Miel, filet et semelle ; elle s'enfonce, et une seule par vue. Secondaire : papier
/// clair et filet, à plat. `danger` : Tomate foncé, après un avertissement écrit. `on` : l'aplat dessous ; sur le Cobalt, le trait passe en Espresso ; sur le Miel, la
/// principale est en papier clair, sinon elle s'y fondrait.
/// `busy` : elle reste enfoncée et dit « Un instant ». L'appelant garde son `.disabled` : un style n'arrête pas VoiceOver.
struct ActStyle: ButtonStyle {
    var main = false
    var busy = false
    var on: Tone = .crema
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        ActFace(label: configuration.label, pressed: configuration.isPressed, main: main, busy: busy, danger: danger, face: on == .miel ? T.paperHi : T.miel, ink: on == .cobalt ? T.espresso : T.cobalt)
    }
}

private struct ActFace<Name: View>: View {
    let label: Name
    let pressed, main, busy, danger: Bool
    let face, ink: Color
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.inCapsule) private var seated

    private var off: Bool { !enabled && !busy }
    /// Dans la capsule d'actions, pas de semelle : son bord la couperait.
    private var soled: Bool { main && !danger && !seated && !off }
    private var down: Bool { pressed || busy }
    /// La semelle garde sa place, le dessus descend sur elle.
    private var sink: CGFloat { soled && down && !still ? T.sole - 1 : 0 }
    private var sole: CGFloat { down ? 1 : T.sole }
    private var height: CGFloat { seated ? DesignTokens.grain : T.actionH }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: height / 2, style: .circular) } // une pilule ; sur plusieurs lignes, les lettres gardent leur coin

    /// Inactif : le papier pas encore imprimé, opaque. Une transparence virait au kaki sur le Cobalt.
    private var fill: Color { off && (main || danger) ? T.paperLo : danger ? T.tomateText : main ? face : seated ? .clear : T.paperHi }
    private var words: Color { off ? T.muted : danger ? T.paperHi : T.cobalt }
    private var edge: Color { off ? T.muted : danger ? T.tomateText : ink }
    private var stroke: CGFloat { seated ? (main ? T.stroke : 0) : T.strokeBold }

    var body: some View {
        top.background { if soled { shape.fill(ink).offset(y: sole) } }
            .offset(y: sink)
            .padding(.bottom, main && !danger && !seated ? T.sole : 0) // la place reste quand il devient actif
            .contentShape(shape)
            .compositingGroup() // l'opacité d'une pièce : la semelle ne se voit pas à travers
            .opacity(pressed && still ? 0.8 : 1)
            .scaleEffect(pressed && !soled && !still ? 0.96 : 1)
            .animation(Motion.touch, value: down)
            .allowsHitTesting(!busy)
    }
    private var top: some View {
        ZStack {
            name.opacity(busy ? 0 : 1).accessibilityHidden(busy) // il garde la largeur
            if busy { HStack(spacing: T.s2) { GrainTurn(); Text("Un instant") } }
        }
        .animation(nil, value: busy) // les mots se remplacent net : seule la pièce bouge
        .font(.body.bold()).foregroundStyle(words).multilineTextAlignment(.center)
        .padding(.horizontal, seated ? T.s2 : 20).padding(.vertical, seated ? T.s1 : T.s2)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(shape.fill(fill))
        .overlay(shape.strokeBorder(edge, lineWidth: stroke))
    }
    @ViewBuilder private var name: some View { if size.isAccessibilitySize { label.labelStyle(.titleOnly) } else { label } } // très grand texte : la place va aux mots
}

/// Le grain qui tourne par crans, le temps d'une réponse. Avec « Réduire les animations », il est posé.
struct GrainTurn: View {
    var side: CGFloat = 20
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if still { KitIcon(.bean, size: side) } else {
            TimelineView(.periodic(from: start, by: Self.step)) { now in KitIcon(.bean, size: side).rotationEffect(.degrees(Self.angle(now.date.timeIntervalSince(start)))) }
        }
    }
    private static let step = 0.15
    /// Un huitième de tour par cran.
    private static func angle(_ seconds: Double) -> Double { (max(0, seconds) / step).rounded() * 45 }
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

// MARK: Les actions d'un écran de décision

/// L'action d'un écran de décision ou d'un formulaire, toujours visible : une capsule découpée, sans bandeau ni trait. Une seule principale ; une
/// seconde, au plus, avant elle. À poser sur le défilement, avant `PageBar`.
extension View {
    /// Dans un onglet, les actions prennent la place des onglets dans la barre (Dock.takesActions) ; dans une feuille, l'écran dessine sa capsule.
    /// Une feuille hérite de l'onglet d'où elle s'ouvre : elle pose `.environment(\.shellTab, nil)`, sinon ses actions partent dans la barre, dessous.
    func actionFooter(_ actions: [DockAction]) -> some View { modifier(DockFooter(actions: actions)) }
    /// Des boutons libres : la barre ne peut pas les reprendre, l'écran dessine toujours sa capsule. Leur style s'y accorde de lui-même.
    func actionFooter<A: View>(@ViewBuilder _ actions: () -> A) -> some View { modifier(ActionFooter(actions: actions)) }
}

private struct DockFooter: ViewModifier {
    let actions: [DockAction]
    @Environment(\.shellTab) private var tab
    @State private var id = UUID()
    @State private var latest = LatestActions()
    func body(content: Content) -> some View {
        let shown = latest.keep(actions), dock = AppRouter.shared.dock
        if let tab, Dock.takesActions {
            content.onAppear { latest.seen = true; dock.set(shown, for: tab, id: id) }
                .onChange(of: shown) { if latest.seen { dock.set($0, for: tab, id: id) } } // recouvert, l'écran vit encore : il ne reprend pas la barre
                .onDisappear { latest.seen = false; dock.clear(for: tab, id: id) }
        } else {
            content.modifier(ActionFooter { DockActions(actions: shown) })
        }
    }
}

/// La barre garde des actions d'une image passée de l'écran ; touchées, elles font ce que l'écran ferait maintenant. Une action qui n'y est plus ne fait rien.
private final class LatestActions {
    /// L'écran est affiché.
    var seen = false
    private var now: [DockAction] = []
    func keep(_ actions: [DockAction]) -> [DockAction] { now = actions; return actions.map { bound($0, in: nil) } }
    private func bound(_ action: DockAction, in menu: String?) -> DockAction {
        var copy = action
        copy.act = { [weak self] in self?.run(action.title, in: menu) }
        copy.choices = action.choices.map { bound($0, in: action.title) }
        return copy
    }
    private func run(_ title: String, in menu: String?) {
        let row = menu == nil ? now : now.first { $0.title == menu && $0.enabled && !$0.busy }?.choices ?? []
        if let action = row.first(where: { $0.title == title }), action.enabled, !action.busy { action.act() }
    }
}

struct ActionFooter<Actions: View>: ViewModifier {
    @ViewBuilder let actions: Actions
    @Environment(\.shellTab) private var tab
    @State private var id = UUID()
    @State private var shown = false
    /// La hauteur des actions, sans les marges. Zéro : ni marge, ni capsule, la page garde sa place et le doigt.
    @State private var tall: CGFloat?
    @State private var typing = false
    @State private var safe: CGFloat = 0
    private var empty: Bool { tall == 0 }
    private var dock: Dock { AppRouter.shared.dock }
    /// 8 au-dessus du clavier, 12 au-dessus de la barre ; dans une feuille, là où serait la barre.
    private var under: CGFloat { typing ? T.s2 : tab != nil ? T.s3 : DockMetrics(screen: 393, home: safe > 0).foot - safe }

    /// Ce qu'elle prend au-dessus de la barre : un message bref se pose plus haut.
    private var foot: CGFloat {
        guard shown, let tall, tall > 0 else { return 0 }
        return tall + DockMetrics.inset * 2 + T.s3
    }

    func body(content: Content) -> some View {
        content.onAppear { shown = true; safe = Dock.safeBottom }.onDisappear { shown = false; dock.foot(tab, id, 0) }
            .onChange(of: foot) { dock.foot(tab, id, $0) }
            .onReceive(dock.$typing) { typing = $0 }
            .safeAreaInset(edge: .bottom, spacing: 0) { posed }
    }
    private var posed: some View {
        row.padding(.horizontal, DockMetrics.side)
            .padding(.top, empty ? 0 : DesignTokens.dockAir).padding(.bottom, empty ? 0 : under)
            .frame(maxWidth: .infinity)
    }
    private var row: some View {
        ActionRow { actions }
            .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
            .padding(empty ? 0 : DockMetrics.inset)
            .frame(maxWidth: DesignTokens.dockMax)
            .background { if !empty { Color.clear.commandSurface(RoundedRectangle(cornerRadius: DockMetrics.height / 2, style: .circular)) } }
    }
}

/// Les actions posées dans la capsule, sans elle : la barre et une feuille dessinent la même rangée. Elle prend toute la largeur donnée.
struct DockActions: View {
    let actions: [DockAction]
    var body: some View { ActionRow { ForEach(actions) { DockActionButton(action: $0) } } }
}

private struct DockActionButton: View {
    let action: DockAction
    var body: some View {
        control.buttonStyle(ActStyle(main: action.main, busy: action.busy, danger: action.danger))
            .disabled(!action.enabled || action.busy)
            .accessibilityLabel(action.busy ? "Un instant" : action.spoken ?? action.title)
    }
    @ViewBuilder private var control: some View {
        if action.choices.isEmpty { Button(action.title, action: action.act) } else {
            Menu { ForEach(action.choices) { one in Button(one.title, role: one.danger ? .destructive : nil, action: one.act).disabled(!one.enabled) } } label: { Text(action.title) }.menuStyle(.button)
        }
    }
}

/// La rangée d'une capsule : deux cinquièmes pour la seconde action, le reste pour la principale (`.act-duo`). Un titre qui n'y tient pas prend la
/// place de l'autre, puis elles s'empilent.
private struct ActionRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.inCapsule) private var inside
    var body: some View {
        if inside { content } else { // DockActions dans la capsule d'un écran : une seule rangée
            ActionShares(stacked: size.isAccessibilitySize) { content }.environment(\.inCapsule, true)
                .dynamicTypeSize(...DynamicTypeSize.accessibility3) // au-delà, elle prendrait la place de ce qu'elle décide
        }
    }
}
extension EnvironmentValues { @Entry fileprivate var inCapsule = false }

private struct ActionShares: Layout {
    let stacked: Bool
    private static let gap: CGFloat = 6

    /// La largeur de chacune ; nil : l'une sous l'autre.
    private func widths(_ views: Subviews, in width: CGFloat) -> [CGFloat]? {
        let n = views.count, room = width - Self.gap * CGFloat(n - 1)
        if n < 2 { return [width] }
        if stacked { return nil }
        let needs: [CGFloat] = views.map { $0.sizeThatFits(.unspecified).width }
        guard n == 2 else { let each = room / CGFloat(n); return needs.allSatisfy { $0 <= each } ? needs.map { _ in each } : nil }
        guard needs[0] + needs[1] <= room else { return nil }
        let first = min(max(room * 0.4, needs[0]), room - needs[1])
        return [first, room - first]
    }
    private func frames(_ views: Subviews, in width: CGFloat) -> [CGRect] {
        guard !views.isEmpty else { return [] }
        let row = widths(views, in: width)
        let sizes: [CGSize] = views.indices.map { i in
            let w = row?[i] ?? width
            return CGSize(width: w, height: views[i].sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
        }
        let tall = sizes.map(\.height).max() ?? 0
        var x: CGFloat = 0, y: CGFloat = 0, all: [CGRect] = []
        for size in sizes {
            all.append(CGRect(x: x, y: y, width: size.width, height: row == nil ? size.height : tall))
            if row == nil { y += size.height + Self.gap } else { x += size.width + Self.gap }
        }
        return all
    }
    private func ideal(_ views: Subviews) -> CGFloat {
        let needs: [CGFloat] = views.map { $0.sizeThatFits(.unspecified).width }
        return needs.reduce(0, +) + Self.gap * CGFloat(max(0, needs.count - 1))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? ideal(subviews)
        return CGSize(width: subviews.isEmpty ? 0 : width, height: frames(subviews, in: width).map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, frames(subviews, in: b.width)) {
            view.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }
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
    @ScaledMetric(relativeTo: .subheadline) private var glyph: CGFloat = 18
    let toggle: () -> Void
    private var side: CGFloat { size.isAccessibilitySize ? min(glyph, 40) : 18 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: size.isAccessibilitySize ? T.s5 : T.tap) } // sur deux lignes, un bout rond mangerait les lettres
    var body: some View {
        Button { Haptic.choice(); toggle() } label: {
            HStack(spacing: 6) {
                if let icon { Image(icon).resizable().frame(width: side, height: side).accessibilityHidden(true) }
                else if on { KitIcon(.check, size: 16, relativeTo: .subheadline) }
                Text(label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
            }
            .foregroundStyle(on ? T.crema : T.cobalt)
            .padding(.horizontal, T.s4).padding(.vertical, T.s1)
            .frame(minHeight: T.tap)
            .background(shape.fill(on ? T.cobalt : T.paperHi))
            .overlay(shape.strokeBorder(T.cobalt, lineWidth: T.stroke)) // un filet pâle la disait éteinte
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `Seg` du site : les vues d'un même écran. Piste papier foncé, segment actif en pilule Cobalt, 44 pt. La pilule glisse d'une vue à l'autre et s'étire
/// en route, comme celle de la barre ; les mots passent en Crème sous elle.
struct Seg<ID: Hashable>: View {
    let label: String
    let items: [(id: ID, label: String)]
    let on: ID
    let pick: (ID) -> Void
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    // Très grand texte : une vue par ligne, à la taille demandée. L'écran ne l'épingle plus alors : trois lignes couvriraient la moitié de la page.
    private var tall: Bool { size.isAccessibilitySize }
    private var track: RoundedRectangle { RoundedRectangle(cornerRadius: tall ? T.s5 : T.tap) }
    private var place: Int? { items.firstIndex { $0.id == on } }

    var body: some View {
        Group { if tall { column } else { strip } }
            .background(track.fill(T.paperLo))
            .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
    private var strip: some View {
        HStack(spacing: 0) { ForEach(items, id: \.id) { button($0, T.cobalt) } }
            .overlay {
                if let place {
                    let pill = SlidingPill(place: Double(place), count: items.count)
                    ZStack { pill.fill(T.cobalt); HStack(spacing: 0) { ForEach(items, id: \.id) { name($0, T.crema) } }.mask { pill } }
                        .animation(still ? nil : Motion.morph, value: place)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
    private var column: some View {
        VStack(spacing: 0) { ForEach(items, id: \.id) { item in button(item, item.id == on ? T.crema : T.cobalt).background { if item.id == on { track.fill(T.cobalt) } } } }
    }
    private func button(_ item: (id: ID, label: String), _ ink: Color) -> some View {
        Button { Haptic.choice(); pick(item.id) } label: { name(item, ink).contentShape(track) }
            .buttonStyle(.plain).accessibilityAddTraits(item.id == on ? .isSelected : [])
    }
    private func name(_ item: (id: ID, label: String), _ ink: Color) -> some View {
        Text(item.label).font(.subheadline.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(tall ? 1 : 0.7).foregroundStyle(ink)
            .padding(.horizontal, T.s1).padding(.vertical, tall ? T.s1 : 0).frame(maxWidth: .infinity, minHeight: T.tap)
    }
}

private struct SlidingPill: Shape {
    var place: Double
    let count: Int
    var animatableData: Double { get { place } set { place = newValue } }
    func path(in r: CGRect) -> Path {
        let cell = r.width / CGFloat(max(1, count)), pull = DockMetrics.pull(place)
        let w = cell * (1 + pull), h = r.height * (1 - pull / 3), mid = r.minX + cell * CGFloat(place + 0.5)
        return Path(roundedRect: CGRect(x: mid - w / 2, y: r.midY - h / 2, width: w, height: h), cornerRadius: min(w, h) / 2, style: .circular)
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
    /// Un SF Symbol : les lignes pas encore passées aux pictos de la maison (`kit`).
    var icon: String?
    var kit: KitIcon.Name?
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
            if !size.isAccessibilitySize { sign } // il décore : en très grand texte, la place va aux mots
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.bold())
                if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(T.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let value { Text(value).font(.subheadline.monospacedDigit()) }
            if busy { GrainTurn().accessibilityElement().accessibilityLabel("Un instant") }
            else if leads, !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16) }
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
        .overlay(alignment: .bottom) { if line { Hairline() } }
    }
    @ViewBuilder private var sign: some View {
        if let kit { KitIcon(kit).frame(minWidth: DesignTokens.iconRow) }
        else if let icon { Image(systemName: icon).frame(width: DesignTokens.iconRow).accessibilityHidden(true) }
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
                    KitIcon(.chevronRight, size: 16).rotationEffect(.degrees(c.isExpanded ? 90 : 0))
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
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        HStack(spacing: T.s2) {
            KitIcon(.search).dynamicTypeSize(...DynamicTypeSize.accessibility1)
            // Très grand texte : un seul mot, à la taille demandée ; l'invite entière rapetissait. VoiceOver garde la phrase.
            TextField("", text: $text, prompt: Text(size.isAccessibilitySize ? "Chercher" : prompt).foregroundColor(T.muted)) // iOS 16 : foregroundStyle sur Text demande iOS 17
                .font(.body).foregroundStyle(T.cobalt).focused(focused)
                .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityLabel(prompt).accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: { KitIcon(.close, size: 16).dynamicTypeSize(...DynamicTypeSize.accessibility1).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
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

/// « Ouvert jusqu’à 18 h », « Fermé · Rouvre demain à 8 h 30 », « Horaires à confirmer », « Horaire enregistré ouvert jusqu’à 18 h » : le texte dit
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

    /// « Ouvert jusqu’à 18 h » se lit d'un trait. « Rouvre à 8 h », « Ferme dans 12 min » sont une autre phrase : un point les sépare.
    private func words(_ space: String) -> Text {
        let between = status.rest?.first?.isUppercase == true ? "\u{00A0}· " : space
        return Text(status.lead).bold() + Text(status.rest.map { between + $0 } ?? "")
    }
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
            Group { if stacked || status.saved { ViewThatFits(in: .horizontal) {
                words(" ").lineLimit(1)
                VStack(alignment: .leading, spacing: T.s1) { Text(status.lead).bold(); if let rest = status.rest { Text(rest) } }
            } } else { words("  ") } }
                .font(font).foregroundStyle(onCobalt ? T.crema : T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(status.spoken)
    }
}

/// L'étiquette d'un filtre qui déroule ses choix : pleine quand un choix est fait.
struct MenuChip: View {
    let label: String, on: Bool
    var body: some View {
        HStack(spacing: 6) { Text(label).lineLimit(1); KitIcon(.chevronDown, size: 16, relativeTo: .subheadline) }
            .font(.subheadline.weight(.semibold)).foregroundStyle(on ? T.crema : T.cobalt)
            .padding(.horizontal, T.s3).frame(minHeight: T.tap)
            .background(Capsule().fill(on ? T.cobalt : T.paperHi)).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: T.stroke)).contentShape(Capsule())
    }
}

/// Fermer une feuille courte ou une image : la même croix, en haut à droite. Un formulaire dit « Fermer » ou « Annuler » en haut à gauche.
struct CloseDisc: View {
    let action: () -> Void
    var body: some View { CloseCut(act: action) }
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
extension EnvironmentValues { @Entry var compactPage = false }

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

/// La coupe nette d'un papier posé sur la page : panneau de la Carte, page du tampon. Jamais au-dessus de la barre.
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
