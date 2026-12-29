import SwiftUI

/// Le panneau de la Carte : trois hauteurs, et une liste qui suffit à tout faire. On le tire par son en-tête, ou en tirant la liste vers le bas
/// quand elle est en haut. Une feuille Crema déchirée du bloc. À mi-hauteur, le café choisi y a sa page (`lead`), qui dépasse sur le plan.
struct MapPanel<Floating: View, Rows: View, Away: View, Lead: View>: View {
    @Binding var step: PanelStep
    let heights: [Double]
    /// Sans fond de carte, le panneau est l'écran : il ne se tire plus.
    var fixed = false
    /// La Carte est l'écran affiché : sinon la liste, encore lancée, replierait la barre d'une fiche.
    let active: Bool
    /// Le compte d'ici, imprimé en grand devant ses mots. nil : le titre se suffit (« Aucun café ici », un nom de café).
    let number: Int?
    /// Le titre entier, compte compris : c'est lui que VoiceOver dit.
    let title: String
    let detail: String?
    /// La page du café choisi remplace l'en-tête et la liste.
    let leading: Bool
    /// Sous le titre « Ailleurs », quand on lit cette partie de la liste.
    let awayDetail: String
    /// Change quand la liste doit repartir du haut.
    let top: AnyHashable
    @Binding var head: Double
    /// Sous la dernière ligne : la place de la barre, ou du clavier.
    let low: Double
    /// Posé juste au-dessus du panneau, il le suit : crédits et « Autour de moi ».
    @ViewBuilder let floating: Floating
    @ViewBuilder let rows: Rows
    /// Les cafés hors de la partie découverte.
    @ViewBuilder let away: Away
    /// La page du café choisi : elle remplit la hauteur du panneau, et dépasse de `MapPanelTop.over` au-dessus.
    @ViewBuilder let lead: (MapPanelTop) -> Lead
    @GestureState(reset: { _, t in t.animation = UIAccessibility.isReduceMotionEnabled ? nil : Motion.morph }) private var pull = 0.0
    @State private var pulled = false
    /// L'intertitre « Ailleurs » est passé sous l'en-tête : l'en-tête le reprend.
    @State private var beyond = false
    @Environment(\.accessibilityReduceMotion) private var still

    private var height: Double { min(max(heights[step.rawValue] - pull, heights[0]), heights[2]) }

    var body: some View {
        VStack(spacing: 0) {
            floating.padding(.bottom, leading ? MapPanelTop.shift : 6) // la déchirure monte de 10 pt : elle ne mord pas sur « Autour de moi »
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    header.fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                        .opacity(leading ? 0 : 1).animation(nil, value: leading) // il reste mesuré : les hauteurs du panneau en dépendent
                        .allowsHitTesting(!leading).accessibilityHidden(leading)
                    if leading { Spacer(minLength: 0) } else { list }
                }
                .frame(height: height, alignment: .top).clipped()
                if leading { page.transition(still ? .identity : .unveil(.bottom)) }
            }
            .frame(height: height, alignment: .bottom)
            .background { T.crema.torn(.top, depth: 9, seed: 41).padding(.top, -10).accessibilityHidden(true) }
        }
        .animation(still ? nil : Motion.morph, value: leading)
        .onChange(of: leading) { on in if on { beyond = false } }
    }

    private var page: some View {
        ZStack(alignment: .top) { lead(MapPanelTop(step: step, drag: drag, up: { move(to: step.up) }, down: { move(to: step.down) })) }
            .frame(height: height + MapPanelTop.over, alignment: .top).clipped()
            .gesture(drag)
    }
    private var drag: AnyGesture<DragGesture.Value> {
        let pan = DragGesture(coordinateSpace: .global)
            .updating($pull) { v, s, _ in s = v.translation.height }
            .onEnded { v in move(to: step.dropped(v.predictedEndTranslation.height, heights: heights)) }
        return AnyGesture(pan)
    }

    func move(to next: PanelStep) {
        if fixed { return }
        if next != step { Haptic.choice() }
        withAnimation(still ? nil : Motion.morph) { step = next }
    }

    private var header: some View {
        let elsewhere = beyond && step != .peek, title = elsewhere ? "Ailleurs" : title, detail = elsewhere ? awayDetail : detail
        return VStack(alignment: .leading, spacing: T.s2) {
            if !fixed { PanelHandle().frame(maxWidth: .infinity) }
            PanelTitle(number: elsewhere ? nil : number, title: title, detail: detail)
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // l'en-tête seul : au-delà, il ne laisserait pas une rangée sur un petit écran
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3)
        .frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading)
        .background(GeometryReader { g in Color.clear.onAppear { head = g.size.height }.onChange(of: g.size.height) { head = $0 } })
        .contentShape(Rectangle())
        .onTapGesture { move(to: step == .peek ? .half : step == .half ? .full : .half) }
        .gesture(drag)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        .accessibilityLabel([title, detail].compactMap { $0 }.joined(separator: ", ")).accessibilityValue(fixed ? "" : "Panneau \(step.spoken)")
        .accessibilityHint(fixed ? "" : "Balaie vers le haut ou le bas pour changer sa hauteur")
        .accessibilityAdjustableAction { move(to: $0 == .increment ? step.up : step.down) }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Color.clear.frame(height: 0).id("haut")
                    rows
                    // Un repère sans hauteur, épinglé tant qu'on lit « Ailleurs » : il reste mesurable même quand la liste paresseuse a oublié le reste.
                    Section { away } header: { GeometryReader { g in Color.clear.preference(key: Beyond.self, value: g.frame(in: .named("panneau")).minY < 1) }.frame(height: 0).accessibilityHidden(true) }
                }
                    .padding(.bottom, low + T.s4)
                    .background(GrainProbe())
                    .background(GeometryReader { g in Color.clear.preference(key: Offset.self, value: g.frame(in: .named("panneau")).minY) })
            }
            .coordinateSpace(name: "panneau")
            .modifier(GrainScroll(active: active && step == .full))
            .scrollDismissesKeyboard(.immediately)
            .onPreferenceChange(Offset.self) { y in
                // Tirée au-delà du haut : le panneau descend d'une hauteur, une fois par geste.
                if y > 56, !pulled { pulled = true; move(to: step.down) } else if y < 4 { pulled = false }
            }
            .onPreferenceChange(Beyond.self) { on in if on != beyond { withAnimation(Motion.change) { beyond = on } } }
            .onChange(of: top) { _ in proxy.scrollTo("haut", anchor: .top) }
        }
        .opacity(step == .peek && pull == 0 ? 0 : 1).accessibilityHidden(step == .peek)
    }

    private struct Beyond: PreferenceKey { static var defaultValue: Bool { false }; static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() } }
    private struct Offset: PreferenceKey { static var defaultValue: Double { 0 }; static func reduce(value: inout Double, nextValue: () -> Double) { value += nextValue() } }
}

/// Ce que la page du café choisi sait du panneau : sa hauteur dite, et de quoi la changer.
struct MapPanelTop {
    /// La page commence là, au-dessus du panneau : 24 pt de photo, puis la place du scotch et du coin levé.
    static let over: CGFloat = photo + 16, photo: CGFloat = 24
    /// Les crédits et « Autour de moi » montent d'autant : rien ne les couvre.
    static let shift: CGFloat = photo + 10
    let step: PanelStep
    /// Le geste de l'en-tête, pour ce qui se touche aussi dans la page.
    let drag: AnyGesture<DragGesture.Value>
    let up, down: () -> Void
}

/// « 16 », énorme, et « cafés ici » à côté : le nombre tient dans la hauteur des deux lignes, l'en-tête ne grandit pas. En très grand texte, une seule colonne.
private struct PanelTitle: View {
    let number: Int?, title: String, detail: String?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let big = type.isAccessibilitySize ? nil : number.map(String.init)
        HStack(spacing: T.s3) {
            // La carte a bougé, le compte change : il se réimprime derrière un bord net qui monte, une fois par cadrage.
            if let big { ZStack { PosterFit(big, cap: 64, lines: 1...1, slams: false).fixedSize().id(big).transition(.inkRise) }.animation(still ? nil : Motion.change, value: big) }
            VStack(alignment: .leading, spacing: 2) {
                PosterText(text: big.map { String(title.dropFirst($0.count + 1)) } ?? title, font: .lead)
                if let detail { Text(detail).font(.subheadline.weight(.semibold)) }
            }
        }
    }
}

/// La poignée : elle dit que la feuille se tire.
struct PanelHandle: View {
    var ink = T.cobalt
    var body: some View { Capsule().fill(ink).frame(width: 48, height: 5) }
}
