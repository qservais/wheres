import SwiftUI

/// L'écran natif demandé, sous la Boutique ou sur une fiche.
struct ShopDestination: View {
    let screen: ShopScreen
    let active: Bool
    let model: ShopModel
    var body: some View {
        switch screen {
        case .bons: BonsView(model: model, active: active)
        case .bon(let id): BonView(id: id, model: model, active: active)
        }
    }
}

/// Le cadre d'un écran poussé : titre dans la barre, contenu qui défile, grain, tirer pour relire.
struct ShopPage<Content: View>: View {
    let title: String
    let active: Bool
    let read: () async -> Void
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        ShopScroll(active: active, read: read) { content }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title.poster).font(.barTitle).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(title).accessibilityAddTraits(.isHeader)
                }
            }
            .toolbarBackground(T.crema, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Ce qui défile et se relit tant que l'écran est affiché.
struct ShopScroll<Content: View>: View {
    let active: Bool
    let read: () async -> Void
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s6) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s5)
                .background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .background(T.crema.ignoresSafeArea())
    }
}

/// Un prix : le grain et le nombre. Sur Miel, on peut l'échanger tout de suite ; l'état se lit aussi à côté.
struct Price: View {
    let woffees: Int
    var ready = false
    var body: some View {
        HStack(spacing: T.s1) { Image("NavBean").resizable().frame(width: 14, height: 14); Text("\(woffees)").font(.footnote.bold().monospacedDigit()) }
            .foregroundStyle(T.cobalt).padding(.horizontal, 10).padding(.vertical, T.s1)
            .background(Capsule().fill(ready ? T.miel : .clear)).overlay(Capsule().strokeBorder(T.hairline, lineWidth: ready ? 0 : T.stroke))
            .fixedSize()
    }
}

/// Un ticket : papier à bords nets, deux encoches là où il se détache.
struct TicketShape: Shape {
    /// La hauteur des encoches, depuis le bas.
    var stub: CGFloat
    var notch: CGFloat = 8
    func path(in r: CGRect) -> Path {
        let y = r.maxY - stub
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: y - notch)); p.addArc(center: CGPoint(x: r.maxX, y: y), radius: notch, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: y + notch)); p.addArc(center: CGPoint(x: r.minX, y: y), radius: notch, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: true)
            p.closeSubpath()
        }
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
        .background(TicketShape(stub: stubH).fill(T.paperHi)).overlay(TicketShape(stub: stubH).stroke(T.hairline, lineWidth: T.stroke))
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)) } } }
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
