import SwiftUI

/// Le panneau de la Carte : trois hauteurs, et une liste qui suffit à tout faire. On le tire par son en-tête, ou en tirant la liste vers le bas
/// quand elle est en haut. Un aplat à bords nets : le verre reste aux commandes.
struct MapPanel<Floating: View, Rows: View>: View {
    @Binding var step: PanelStep
    let heights: [Double]
    /// La Carte est l'écran affiché : sinon la liste, encore lancée, replierait la barre d'une fiche.
    let active: Bool
    let title: String
    let detail: String?
    /// Change quand la liste doit repartir du haut.
    let top: AnyHashable
    @Binding var head: Double
    /// Sous la dernière ligne : la place de la barre, ou du clavier.
    let low: Double
    /// Posé juste au-dessus du panneau, il le suit : crédits et « Autour de moi ».
    @ViewBuilder let floating: Floating
    @ViewBuilder let rows: Rows
    @GestureState(resetTransaction: Transaction(animation: Motion.morph)) private var pull = 0.0
    @State private var pulled = false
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
        if next != step { Haptic.choice() }
        withAnimation(still ? nil : Motion.morph) { step = next }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Capsule().fill(T.cobalt).frame(width: 40, height: 4).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.poster).font(.section)
                if let detail { Text(detail).font(.subheadline.weight(.semibold)) }
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // au-delà, il prendrait toute la hauteur de la liste
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3)
        .frame(maxWidth: .infinity, minHeight: T.rowH, alignment: .leading)
        .background(GeometryReader { g in Color.clear.onAppear { head = g.size.height }.onChange(of: g.size.height) { head = $0 } })
        .contentShape(Rectangle())
        .onTapGesture { move(to: step == .peek ? .half : step == .half ? .full : .half) }
        .gesture(DragGesture(coordinateSpace: .global)
            .updating($pull) { v, s, _ in s = v.translation.height }
            .onEnded { v in move(to: step.dropped(v.predictedEndTranslation.height, heights: heights)) })
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        .accessibilityLabel([title, detail].compactMap { $0 }.joined(separator: ", ")).accessibilityValue("Panneau \(step.spoken)")
        .accessibilityHint("Balaie vers le haut ou le bas pour changer sa hauteur")
        .accessibilityAdjustableAction { move(to: $0 == .increment ? step.up : step.down) }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) { Color.clear.frame(height: 0).id("haut"); rows }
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
            .onChange(of: top) { _ in proxy.scrollTo("haut", anchor: .top) }
        }
        .opacity(step == .peek && pull == 0 ? 0 : 1).accessibilityHidden(step == .peek)
    }

    private struct Offset: PreferenceKey { static var defaultValue: Double { 0 }; static func reduce(value: inout Double, nextValue: () -> Double) { value += nextValue() } }
}

/// Une ligne : photo, nom, quartier, ouvert ou non. Le café choisi porte une barre Tomate et le dit à VoiceOver.
struct MapRow: View {
    let cafe: Cafe
    let now: Date
    let distance: String?
    var chosen = false
    var visited = false
    /// Sans fond de carte, la rue situe mieux que le quartier.
    var street = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        NavigationLink(value: Screen.cafe(cafe.route)) {
            HStack(spacing: T.s3) {
                if !size.isAccessibilitySize { RemoteImage(url: Site.media(cafe.photo?.thumb)).frame(width: 72, height: 72).clipped().modifier(PhotoSource(id: cafe.route)) }
                VStack(alignment: .leading, spacing: T.s1) {
                    Text(cafe.shortName.poster).font(.bar).foregroundStyle(T.cobalt)
                    Text([street ? cafe.address : cafe.quartier ?? cafe.address, distance, visited ? "déjà visité" : nil].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(T.muted)
                    OpenLine(status: cafe.status(at: now))
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true) }
            }
            .padding(.horizontal, T.s4).padding(.vertical, T.s2)
            .background(chosen ? T.paperHi : T.crema)
            .overlay(alignment: .leading) { if chosen { Rectangle().fill(T.tomate).frame(width: 5) } }
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}
