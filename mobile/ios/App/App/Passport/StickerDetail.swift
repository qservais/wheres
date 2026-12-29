import SwiftUI

// Un sticker en grand, sorti de la planche. Collé : en couleurs, sur le dos de la feuille, et on le décolle du doigt. À gagner : son dessin public en une
// encre, et ce qu'il reste à faire. Les règles sont celles que le site publie. Seul un sticker obtenu a les gestes de partage.

struct StickerDetail: View {
    let slot: Passport.Slot
    /// En plein écran (`stickerPage`) : l'aplat monte jusque sous l'heure.
    var whole = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { g in
            ScrollView {
                Group {
                    switch slot {
                    case .held(let s): StickerHeld(sticker: s, room: g.size)
                    case .toWin(let goal): StickerToWin(goal: goal, room: g.size)
                    }
                }
                .frame(minHeight: g.size.height)
            }
            .modifier(CalmBounce())
        }
        .overlay(alignment: .top) { if whole { if slot.isHeld { StatusPaper(tone: .cobalt) } else { T.paperLo.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false).accessibilityHidden(true) } } } // l'aplat monte jusqu'en haut
        .overlay(alignment: .topTrailing) { CloseCut { dismiss() }.padding(T.s4) }
        .pullsDown()
        .background { StickerGround(won: slot.isHeld).ignoresSafeArea() }
        .presentationDetents([.large]).presentationDragIndicator(.hidden).modifier(SquareSheet())
        .environment(\.shellTab, nil).tint(T.cobalt).covering()
    }
}

extension View {
    /// Un sticker sorti de la planche, en plein écran.
    @MainActor func stickerPage(_ slot: Binding<Passport.Slot?>, _ router: AppRouter) -> some View {
        fullScreenCover(item: slot) { StickerDetail(slot: $0, whole: true).environmentObject(router).onDisappear { ClockCover.shared.up = false } }
            .onChange(of: slot.wrappedValue != nil) { ClockCover.shared.up = $0 } // dès l'ouverture, et dès qu'il redescend
    }
}

/// Sous la page, quand elle rebondit : Cobalt en haut et papier en bas, ou le papier seul.
private struct StickerGround: View {
    let won: Bool
    var body: some View { VStack(spacing: 0) { if won { T.cobalt } else { T.paperLo }; T.crema } }
}

/// Une feuille de papier : ses coins restent vifs.
private struct SquareSheet: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 16.4, *) { content.presentationCornerRadius(0) } else { content } }
}
/// Une page qui tient à l'écran ne bouge pas : le doigt est au sticker.
private struct CalmBounce: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 16.4, *) { content.scrollBounceBehavior(.basedOnSize) } else { content } }
}

// MARK: Collé

private struct StickerHeld: View {
    let sticker: Passport.Sticker, room: CGSize
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    private var side: CGFloat { big ? 180 : min(312, room.width * 0.76, room.height * 0.38) }

    var body: some View {
        VStack(spacing: 0) {
            PeelableSticker(art: sticker.art, id: sticker.id, side: side, free: !big)
                .padding(.top, 60).padding(.bottom, 44).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { ZStack { T.cobalt; BoardBack() } }
            words.zIndex(1) // l'étiquette passe la couture
        }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if let obtained = sticker.obtained {
                Text(obtained).font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility2).foregroundStyle(T.cobalt).padding(.horizontal, 10).padding(.vertical, 7).background(T.miel)
                    .rotationEffect(.degrees(big ? 0 : -2)).padding(.top, big ? T.s4 : -18)
            }
            PosterFit(sticker.name, cap: 44, lines: 1...2).frame(maxWidth: .infinity, alignment: .leading).padding(.top, sticker.obtained == nil ? T.s5 : 0)
            if !sticker.text.isEmpty { Text(sticker.text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            StickerShareActions(sticker: sticker).padding(.top, T.s1)
        }
        .padding(.horizontal, T.s5).padding(.bottom, T.s4).frame(maxWidth: .infinity, alignment: .leading).background(T.crema)
    }
}

/// Le dos de la planche : des grains semés en quinconce, à peine plus clairs que le Cobalt.
private struct BoardBack: View {
    var body: some View {
        Canvas { ctx, size in
            var bean = ctx.resolve(Image("NavBean").renderingMode(.template))
            bean.shading = .color(T.crema)
            ctx.opacity = 0.16 // sur tout le tracé : l'opacité de l'encre était ignorée, et le semis sortait presque blanc derrière le sticker
            let wide: CGFloat = 48, tall: CGFloat = 44, rows = Int(size.height / tall) + 1, columns = Int(size.width / wide) + 1
            for row in 0...rows {
                let shift = row.isMultiple(of: 2) ? 0 : wide / 2
                for column in 0...columns {
                    let spot = CGPoint(x: CGFloat(column) * wide - shift - 4, y: CGFloat(row) * tall)
                    ctx.draw(bean, in: CGRect(origin: spot, size: CGSize(width: 20, height: 20)))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Le sticker sous le doigt : il s'incline vers lui, et tiré vers le haut à gauche, il se décolle. Lâché, il se recolle, d'où il en est.
private struct PeelableSticker: View {
    let art: String?, id: String, side: CGFloat
    /// Faux : la page défile, le doigt est à elle.
    let free: Bool
    @GestureState(resetTransaction: Transaction(animation: Motion.morph)) private var pull = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let peel = min(1, max(0, -(pull.width + pull.height) / (side * 1.1)))
        LiftedSticker(art: art, id: id, side: side, rest: 0.12, peel: peel)
            .rotation3DEffect(.degrees(lean(pull.width)), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(-lean(pull.height)), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 8).updating($pull) { now, pull, move in
                move.animation = .interactiveSpring() // repris pendant qu'il se recolle, il rejoint le doigt sans sauter
                pull = now.translation
            }, including: free && !still ? .all : .none)
            .onChange(of: peel > 0.6) { off in off ? Haptic.choice() : Haptic.action() } // il lâche, puis il reprend
    }
    /// Huit degrés au plus.
    private func lean(_ d: CGFloat) -> Double { Double(max(-1, min(1, d / side))) * 8 }
}

/// Un sticker collé dont le coin bas droit rebique. À l'arrivée il se pose, une fois. Un décor : son nom se lit à côté.
struct LiftedSticker: View {
    let art: String?, id: String, side: CGFloat
    /// Le coin au repos, assez petit pour ne cacher aucune lettre, puis ce que le doigt y ajoute, de 0 à 1.
    var rest = 0.18, peel = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var cut: DieCut?
    @State private var posed = false

    var body: some View {
        let gauge = StickerGauge(art, side), flat = posed || still
        let fold = flat ? rest + (1 - rest) * peel : 0.95, lift = flat ? 0.12 + 0.7 * peel : 1
        ZStack {
            if let cut {
                Image(uiImage: cut.image).resizable().frame(width: gauge.side * cut.span, height: gauge.side * cut.span)
                    .modifier(PeelModifier(lift: lift, fold: fold, cut: cut)).scaleEffect(flat ? 1 : 1.12).offset(gauge.offset)
            }
        }
        .frame(width: gauge.size.width, height: gauge.size.height)
        .rotationEffect(.degrees(StickerGauge.tilt(id)))
        .accessibilityHidden(true)
        .task(id: StickerPress.key(art, gauge.side, .sticker)) { await land(gauge.side) }
    }
    private func land(_ real: CGFloat) async {
        guard let made = await StickerPress.cut(art, side: real, urgent: true), !Task.isCancelled else { return }
        cut = made
        guard !posed else { return }
        try? await Task.sleep(nanoseconds: 30_000_000) // en l'air d'abord : sans une image à lui, il naîtrait déjà posé
        withAnimation(still ? nil : Motion.land) { posed = true }
    }
}

// MARK: À gagner

private struct StickerToWin: View {
    let goal: Passport.Goal, room: CGSize
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    private var side: CGFloat { size.isAccessibilitySize ? 180 : min(350, room.width * 0.84, room.height * 0.43) }

    /// La même page que le sticker obtenu, en une encre : le dessin sur un aplat de papier, qui passe la couture ; dessous, le nom, ce qu'il reste
    /// à faire et le bouton, ensemble. La place en trop va à l'aplat, jamais entre le compte et l'action.
    var body: some View {
        let over: CGFloat = size.isAccessibilitySize ? 0 : 22
        VStack(spacing: 0) {
            StickerSlot(art: goal.art, id: goal.id, side: side, urgent: true).offset(y: over)
                .padding(.top, 60).padding(.bottom, T.s4).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { ZStack { T.paperLo; Trame(.grain, tone: .crema) } }
                .zIndex(1)
            VStack(alignment: .leading, spacing: T.s3) {
                PosterFit(goal.name, cap: 48, lines: 1...2).frame(maxWidth: .infinity, alignment: .leading)
                if !goal.text.isEmpty { Text(goal.text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                GoalSteps(goal: goal, wide: room.width - 2 * T.s5).padding(.top, T.s2)
                if let step = goal.step, let href = goal.href { Button(step) { dismiss(); router.go(href) }.buttonStyle(ActStyle(main: true)).padding(.top, T.s3) }
            }
            .padding(.horizontal, T.s5).padding(.top, over + T.s4).padding(.bottom, T.s4).frame(maxWidth: .infinity, alignment: .leading).background(T.crema)
        }
    }
}

/// Un grain par étape jusqu'à dix ; au-delà, l'encre monte dans sa piste. Le compte s'écrit à côté.
private struct GoalSteps: View {
    let goal: Passport.Goal, wide: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .title2) private var digits: CGFloat = 24

    var body: some View {
        let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(alignment: .center, spacing: T.s4))
        row {
            if 1...10 ~= goal.target {
                beans
                if !size.isAccessibilitySize { Spacer(minLength: 0) }
            } else { InkBar(share: goal.share) } // elle prend toute la place : un espace à côté la couperait en deux
            Text(tight: "\(goal.current)/\(goal.target)", size: digits).font(.custom("BowlbyOne-Regular", size: 24, relativeTo: .title2)).foregroundStyle(T.cobalt).fixedSize()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(goal.spoken)
    }
    /// `BeanCount` compose des rangées de treize sur 361 points : ici une seule, agrandie, coupée après la dernière étape.
    private var beans: some View {
        let step: CGFloat = 361 / 13, count = CGFloat(goal.target), k = min(1.2, (wide - 96) / (count * step))
        return BeanCount(done: goal.current, of: goal.target, tone: .crema).frame(width: 361 * k).frame(width: count * step * k, alignment: .leading)
    }
}
