import SwiftUI

/// L'écran natif demandé, sous la Boutique ou sur une fiche.
struct ShopDestination: View {
    let screen: ShopScreen
    let active: Bool
    let model: ShopModel
    var body: some View {
        switch screen {
        case .bons: BonsView(model: model, active: active)
        case .bon(let id): BonView(id: id, model: model, active: active).id(id) // un autre bon : un autre écran
        }
    }
}

/// Un prix : le grain et le nombre. Sur Miel, on peut l'échanger tout de suite ; l'état se lit aussi à côté.
struct Price: View {
    let woffees: Int
    var ready = false
    /// Posé sur le Cobalt de la vitrine : hors de portée, le prix s'écrit sans pastille, et ce qui manque tient à côté.
    var onCobalt = false
    private var bare: Bool { onCobalt && !ready }
    var body: some View {
        HStack(spacing: T.s1) { Image("NavBean").resizable().frame(width: 14, height: 14); Text("\(woffees)").font(.footnote.bold().monospacedDigit()) }
            .foregroundStyle(bare ? T.crema : T.cobalt).padding(.horizontal, bare ? 2 : 10).padding(.vertical, T.s1)
            .background(Capsule().fill(ready ? T.miel : .clear)).overlay(Capsule().strokeBorder(T.hairline, lineWidth: ready || onCobalt ? 0 : T.stroke))
            .fixedSize()
    }
}

/// Un sticker qu'on touche se soulève, comme un coin qu'on décolle.
struct PeelStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        let up = configuration.isPressed && !still
        configuration.label.environment(\.peeled, up).opacity(configuration.isPressed && still ? 0.8 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
}
private struct PeeledKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var peeled: Bool { get { self[PeeledKey.self] } set { self[PeeledKey.self] = newValue } } }
/// Le vinyle posé : une ombre courte et nette, plus longue quand il se soulève.
struct Vinyl: ViewModifier {
    @Environment(\.peeled) private var up
    func body(content: Content) -> some View {
        content.shadow(color: T.espresso.opacity(up ? 0.3 : 0.38), radius: up ? 8 : 1.5, x: 0, y: up ? 9 : 2)
            .scaleEffect(up ? 1.05 : 1).rotation3DEffect(.degrees(up ? 14 : 0), axis: (x: 1, y: -0.5, z: 0), perspective: 0.6)
    }
}

/// Un ticket en deux parties, le talon sous le pointillé.
struct TicketCard<Top: View, Stub: View>: View {
    @ViewBuilder let top: Top
    @ViewBuilder let stub: Stub
    @State private var stubH: CGFloat = 0
    var body: some View {
        VStack(spacing: 0) {
            top.padding(T.s4).frame(maxWidth: .infinity)
            stub.padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { Line().stroke(T.cobalt.opacity(0.35), style: StrokeStyle(lineWidth: T.stroke, dash: [5, 5])).frame(height: 1).padding(.horizontal, T.s4) }
                .background { GeometryReader { g in Color.clear.onAppear { stubH = g.size.height }.onChange(of: g.size.height) { stubH = $0 } } }
        }
        .background(TicketShape(stub: stubH).fill(T.paperHi)).overlay(TicketShape(stub: stubH).strokeBorder(T.hairline, lineWidth: T.stroke))
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)) } } }
}

/// Un bon en une ligne de papier, à la Boutique et sur la fiche : le ticket ouvre son détail, « Présenter » le tend au comptoir.
struct SmallTicket: View {
    let title: String, detail: String
    /// nil : plusieurs bons ici, on choisit d'abord.
    let bon: String?
    /// L'action principale de l'écran.
    var main = false
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        (size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))) {
            Button { Haptic.choice(); open() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.bold())
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(T.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel([title, detail.replacingOccurrences(of: "\n", with: ", ")].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint(bon == nil ? "Affiche tes bons" : "Affiche le bon et ses conditions")
            if let bon { PresentButton(bon: bon, title: title, main: main) } else { Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true) }
        }
        .foregroundStyle(T.cobalt).padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s2)
        .background(TicketShape().fill(T.paperHi)).overlay(TicketShape().strokeBorder(T.hairline, lineWidth: T.stroke))
    }
}

/// « Présenter » : l'écran du comptoir, par-dessus tout.
struct PresentButton: View {
    let bon: String, title: String
    var main = false
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Button("Présenter") { Haptic.action(); router.shop.counter = .init(id: bon) }.buttonStyle(SmallAct(main: main)).fixedSize()
            .accessibilityLabel("Présenter, \(title)").accessibilityHint("Affiche le code en grand, pour le comptoir")
    }
}

/// L'écran du comptoir, porté par la coquille : le ticket qui l'a ouvert peut changer ou disparaître dessous. Un lien ou une feuille le ferme : ce qui est demandé ne reste pas caché.
struct CounterCover: ViewModifier {
    @ObservedObject var model: ShopModel
    let router: AppRouter
    func body(content: Content) -> some View {
        content.fullScreenCover(item: $model.counter, onDismiss: { router.uncovered(.full) }) { CounterView(id: $0.id, model: model, forgets: $0.forgets).environmentObject(router).onAppear { router.covered(.full) }
            #if DEBUG
            .frame(maxWidth: ShellView.asked("WCWidth"), maxHeight: ShellView.asked("WCHeight")).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) // le même petit écran que la coque
            #endif
        }
    }
}

/// Un sticker obtenu à l'instant : il se colle dès qu'il est dessiné (le geste du Passeport, StickerDrop).
struct StickOn: View {
    let id: String
    let art: String?
    var side: CGFloat = 176
    @State private var stuck = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        StickerDrop(id: id, art: art, side: side, stuck: stuck)
            .task {
                if let url = Site.media(art) { _ = await firstAnswer(within: 1.5) { await RemoteImage.load(url, side: side) } } // il se colle dessiné
                withAnimation(still ? Motion.change : Motion.press) { stuck = true }
                if !still { try? await Task.sleep(nanoseconds: UInt64(DesignTokens.tTouch * 1_000_000_000)) }
                if !Task.isCancelled { Haptic.action() }
            }
    }
}
