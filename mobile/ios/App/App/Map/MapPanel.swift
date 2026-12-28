import SwiftUI

/// Le panneau de la Carte : trois hauteurs, et une liste qui suffit à tout faire. On le tire par son en-tête, ou en tirant la liste vers le bas
/// quand elle est en haut. Un aplat à bords nets : le verre reste aux commandes.
struct MapPanel<Floating: View, Rows: View, Away: View>: View {
    @Binding var step: PanelStep
    let heights: [Double]
    /// Sans fond de carte, le panneau est l'écran : il ne se tire plus.
    var fixed = false
    /// La Carte est l'écran affiché : sinon la liste, encore lancée, replierait la barre d'une fiche.
    let active: Bool
    let title: String
    let detail: String?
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
    @GestureState(reset: { _, t in t.animation = UIAccessibility.isReduceMotionEnabled ? nil : Motion.morph }) private var pull = 0.0
    @State private var pulled = false
    /// L'intertitre « Ailleurs » est passé sous l'en-tête : l'en-tête le reprend.
    @State private var beyond = false
    @Environment(\.accessibilityReduceMotion) private var still

    private var height: Double { min(max(heights[step.rawValue] - pull, heights[0]), heights[2]) }

    var body: some View {
        VStack(spacing: 0) {
            floating
            VStack(spacing: 0) {
                header.fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                list
            }
            .frame(height: height, alignment: .top)
            .background(T.crema).clipped()
            .overlay(alignment: .top) { Rectangle().fill(T.cobalt).frame(height: T.stroke) }
        }
    }

    func move(to next: PanelStep) {
        if fixed { return }
        if next != step { Haptic.choice() }
        withAnimation(still ? nil : Motion.morph) { step = next }
    }

    private var header: some View {
        let elsewhere = beyond && step != .peek, title = elsewhere ? "Ailleurs" : title, detail = elsewhere ? awayDetail : detail
        return VStack(alignment: .leading, spacing: T.s2) {
            if !fixed { Capsule().fill(T.cobalt).frame(width: 48, height: 5).frame(maxWidth: .infinity) }
            VStack(alignment: .leading, spacing: 2) {
                PosterText(text: title, font: .section)
                if let detail { Text(detail).font(.subheadline.weight(.semibold)) }
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // l'en-tête seul : au-delà, il ne laisserait pas une rangée sur un petit écran
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3)
        .frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading)
        .background(GeometryReader { g in Color.clear.onAppear { head = g.size.height }.onChange(of: g.size.height) { head = $0 } })
        .contentShape(Rectangle())
        .onTapGesture { move(to: step == .peek ? .half : step == .half ? .full : .half) }
        .gesture(DragGesture(coordinateSpace: .global)
            .updating($pull) { v, s, _ in s = v.translation.height }
            .onEnded { v in move(to: step.dropped(v.predictedEndTranslation.height, heights: heights)) })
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
