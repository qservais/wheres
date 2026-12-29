import ActivityKit
import SwiftUI
import WidgetKit

// Le ticket de parcours du Coffee Tour : à gauche le prochain café et une case par étape, à droite un talon où le grain marche.
// Une étape faite est une case tamponnée. Rien ne bouge entre deux étapes. Le même ticket sert sur l’écran verrouillé et dans la Dynamic Island.
// La frise des étapes n'est que sur l'écran verrouillé, où elle a sa largeur : l'îlot garde la fraction et le prochain café.

@available(iOS 16.2, *)
struct TourActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TourAttributes.self) { context in
            TourLockScreen(label: context.attributes.label, state: context.state, moment: moment(context))
                .widgetURL(url(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("Coffee Tour").textCase(.uppercase).font(Charte.titre(13)).foregroundStyle(Charte.crema)
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.leading, TourSize.islandInset).frame(height: 34)
                        .dynamicTypeSize(...TourSize.ticket)
                        .accessibilityHidden(true) // dit en toutes lettres dessous
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Count(state: context.state, size: 22).foregroundStyle(Charte.miel).padding(.trailing, TourSize.islandInset).frame(height: 34)
                        .dynamicTypeSize(...TourSize.ticket)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Link(destination: url(context)) { TourIsland(label: context.attributes.label, state: context.state, moment: moment(context)) }
                }
            } compactLeading: {
                FillingBean(state: context.state).frame(width: 23, height: 23).accessibilityHidden(true)
            } compactTrailing: {
                Count(state: context.state, size: 15).foregroundStyle(Charte.miel).dynamicTypeSize(...TourSize.ticket)
                    .accessibilityLabel("Coffee Tour, \(context.state.count)")
            } minimal: {
                FillingBean(state: context.state).frame(width: 23, height: 23)
                    .accessibilityElement().accessibilityLabel("Coffee Tour, \(context.state.count)")
            }
            .keylineTint(Charte.miel)
            .widgetURL(url(context))
        }
    }

    private func moment(_ context: ActivityViewContext<TourAttributes>) -> TourMoment { TourMoment(context.state, stale: context.isStale) }
    /// La fiche du prochain café, sinon la page du tour.
    private func url(_ context: ActivityViewContext<TourAttributes>) -> URL { moment(context).stop?.url ?? context.attributes.url }
}

private enum TourSize {
    /// iOS coupe une activité à 160 pt de haut : au-delà de cette taille de texte, le ticket laisse son dessin et ne garde que ses mots.
    static let ticket = DynamicTypeSize.xLarge
    static let words = DynamicTypeSize.accessibility2
    static let stub: CGFloat = 104, islandStub: CGFloat = 82
    /// iOS arrondit le bas de l’îlot : sans ce retrait, il mord les coins du ticket.
    static let islandInset: CGFloat = 12
}

// MARK: Les encres du ticket

/// De jour, papier Crema sur un fond Cobalt. De nuit, papier Cobalt sur Espresso. Terminé, le ticket devient Miel : c'est gagné.
/// Écran en veille : le trait seul sur du noir, sans aplat à éclairer.
private struct TourInk {
    var mat, paper, title, text, stamp, bean, slot, stub, stubInk: Color
    var line: Color?

    static func lock(_ moment: TourMoment, scheme: ColorScheme, dim: Bool) -> TourInk {
        if dim {
            let ink = Charte.crema.opacity(0.85), miel = Charte.miel.opacity(0.85)
            return TourInk(mat: .black, paper: .black, title: ink, text: ink, stamp: miel, bean: .black, slot: ink.opacity(0.75), stub: .black,
                           stubInk: moment == .paused ? ink : miel, line: Charte.crema.opacity(0.45))
        }
        let night = scheme == .dark
        var ink = TourInk(mat: night ? Charte.espresso : Charte.cobalt, paper: night ? Charte.cobalt : Charte.crema,
                          title: night ? Charte.crema : Charte.cobalt, text: night ? Charte.crema : Charte.espresso,
                          stamp: night ? Charte.miel : Charte.cobalt, bean: night ? Charte.cobalt : Charte.crema, slot: night ? Charte.crema : Charte.cobalt,
                          stub: Charte.miel, stubInk: Charte.espresso)
        switch moment {
        case .next: break
        case .paused: ink.stub = night ? Charte.crema : stale
        case .finished:
            ink.paper = Charte.miel; ink.title = Charte.cobalt; ink.text = Charte.espresso; ink.stamp = Charte.cobalt; ink.bean = Charte.miel; ink.slot = Charte.cobalt
            ink.stub = Charte.crema
        }
        return ink
    }

    /// Dans la Dynamic Island, tout se pose sur le noir de l'iPhone.
    static func island(_ moment: TourMoment) -> TourInk {
        TourInk(mat: .black, paper: moment == .paused ? stale : Charte.miel, title: Charte.espresso, text: Charte.espresso, stamp: Charte.miel, bean: .black,
                slot: Charte.crema, stub: moment == .paused ? stale : moment == .finished ? Charte.crema : Charte.miel, stubInk: Charte.espresso)
    }

    private static let stale = Color(red: 0xE4 / 255, green: 0xDC / 255, blue: 0xCA / 255) // papier de service, src/styles/tokens.css
}

private extension TourMoment {
    /// Dessins de public/brand/mascots, le trait seul : 02-explore, 11-waiting, 22-celebrate.
    var pose: String {
        switch self {
        case .next: return "TourMarche"
        case .paused: return "TourPause"
        case .finished: return "TourArrivee"
        }
    }
}

// MARK: Écran verrouillé

@available(iOS 16.2, *)
private struct TourLockScreen: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isLuminanceReduced) private var dim
    let label: String
    let state: TourState
    let moment: TourMoment

    var body: some View {
        let ink = TourInk.lock(moment, scheme: scheme, dim: dim)
        Group { if textSize > TourSize.ticket { words(ink) } else { ticket(ink) } }
            .padding(9)
            .frame(maxWidth: .infinity)
            .background(ink.mat)
            .activityBackgroundTint(ink.mat)
            .activitySystemActionForegroundColor(Charte.crema)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Coffee Tour, \(label), \(state.count). \(moment.spoken)")
    }

    private func ticket(_ ink: TourInk) -> some View {
        TicketPaper(ink: ink, stub: TourSize.stub) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("Coffee Tour").textCase(.uppercase).font(Charte.titre(14)).foregroundStyle(ink.title).fixedSize()
                    Text(label).font(.footnote.weight(.semibold)).foregroundStyle(ink.text).lineLimit(1)
                }
                .padding(.bottom, -1) // Bowlby One réserve 1,57 fois sa taille par ligne
                // À l'arrivée, le titre, le compte et les cases disent déjà tout : pas de phrase en plus, le titre prend sa place.
                if moment != .finished { Text(moment.caption).font(.footnote.weight(.semibold)).foregroundStyle(ink.text).lineLimit(1) }
                TicketTitle(moment: moment, max: 50).foregroundStyle(ink.title).padding(.top, 3).padding(.bottom, 14) // un nom sur deux lignes ne touche pas les cases
                Track(state: state, next: moment.stop != nil, ink: ink, side: 24)
            }
            .padding(EdgeInsets(top: 6, leading: 14, bottom: 10, trailing: 12))
        } stub: {
            VStack(spacing: -2) {
                Count(state: state, size: 23).padding(.top, 3)
                pose.padding(.horizontal, moment.stop == nil ? 6 : 0).padding(.bottom, 6) // à l'arrêt et à l'arrivée, le dessin remplit le talon : ses traits ne touchent pas la perforation
            }
        }
        .frame(height: 138)
    }

    /// Très grand texte : le même papier, sans talon, puis sans cases, pour que le café et la progression restent lisibles.
    private func words(_ ink: TourInk) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(moment == .finished ? label : moment.caption).font(.footnote.weight(.semibold)).foregroundStyle(ink.text)
                Spacer(minLength: 8)
                Count(state: state, size: 15).foregroundStyle(ink.title).layoutPriority(1)
            }
            TicketTitle(moment: moment, max: 50).foregroundStyle(ink.title).padding(.vertical, 6)
            if !textSize.isAccessibilitySize { Track(state: state, next: moment.stop != nil, ink: ink, side: 22) }
        }
        .minimumScaleFactor(0.6)
        .dynamicTypeSize(...TourSize.words)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 138)
        .background(ink.paper)
        .overlay { if let line = ink.line { Rectangle().strokeBorder(line, lineWidth: 1.5) } }
    }

    private var pose: some View { Image(decorative: moment.pose).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity) }
}

// MARK: Dynamic Island étendue

private struct TourIsland: View {
    let label: String
    let state: TourState
    let moment: TourMoment

    var body: some View {
        let ink = TourInk.island(moment)
        // Pas de frise ici : cinq petits repères entre le compte et le billet se lisaient mal. La fraction est en haut, le billet a toute la hauteur.
        TicketPaper(ink: ink, stub: TourSize.islandStub) {
            VStack(alignment: .leading, spacing: 0) {
                Text(moment == .finished ? label : moment.caption).font(.footnote.weight(.semibold)).foregroundStyle(ink.text).lineLimit(1)
                TicketTitle(moment: moment, max: 40).foregroundStyle(ink.title).padding(.top, 1)
            }
            .padding(EdgeInsets(top: 7, leading: 12, bottom: 9, trailing: 14))
        } stub: {
            Image(decorative: moment.pose).resizable().scaledToFit().padding(.vertical, 4).frame(maxWidth: .infinity)
        }
        .frame(height: 68)
        .padding(.horizontal, TourSize.islandInset).padding(.top, 2).padding(.bottom, 7)
        .dynamicTypeSize(...TourSize.ticket)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Coffee Tour, \(label), \(state.count). \(moment.spoken)")
    }
}

// MARK: Les pièces du ticket

/// Le papier : un corps, un talon, deux encoches et des pointillés entre les deux. Le talon passe devant, et son dessin reste dans sa largeur.
private struct TicketPaper<Main: View, Stub: View>: View {
    let ink: TourInk
    let stub: CGFloat
    @ViewBuilder let main: Main
    @ViewBuilder let talon: Stub

    init(ink: TourInk, stub: CGFloat, @ViewBuilder main: () -> Main, @ViewBuilder stub talon: () -> Stub) {
        self.ink = ink; self.stub = stub; self.main = main(); self.talon = talon()
    }

    var body: some View {
        HStack(spacing: 0) {
            main.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(ink.paper)
            talon.foregroundStyle(ink.stubInk).frame(width: stub).frame(maxHeight: .infinity)
                .background(alignment: .leading) {
                    Tear().stroke(ink.line ?? ink.stubInk.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3.5])).frame(width: 1).padding(.vertical, 10)
                }
                .background(ink.stub)
        }
        .clipShape(TicketShape(stub: stub))
        .overlay { if let line = ink.line { TicketShape(stub: stub).stroke(line, lineWidth: 1.5) } }
    }
}

private struct Tear: Shape {
    func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
}

private struct TicketShape: Shape {
    let stub: CGFloat
    func path(in r: CGRect) -> Path {
        let x = r.maxX - stub, notch: CGFloat = 7
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: x - notch, y: r.minY))
            p.addArc(center: CGPoint(x: x, y: r.minY), radius: notch, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: x + notch, y: r.maxY))
            p.addArc(center: CGPoint(x: x, y: r.maxY), radius: notch, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        }
    }
}

/// Le mot énorme : il remplit la place que le ticket lui laisse, sur une ou deux lignes, selon ce qui s'écrit le plus grand. Une étape passée, le nouveau café pousse l'ancien.
private struct TicketTitle: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let moment: TourMoment
    let max: CGFloat

    var body: some View {
        TitreCale(text: moment.title, plafond: max, lignes: 2, alignment: .leading)
            .id(moment.title)
            .transition(still ? .opacity : .push(from: .trailing))
    }
}

/// « 2/5 » : les chiffres tournent d'une étape à l'autre, par la transition du système.
private struct Count: View {
    let state: TourState
    let size: CGFloat
    var body: some View {
        Text("\(state.done)/\(state.total)").font(Charte.titre(size)).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
    }
}

/// Une case par café. Tamponnée : un cachet plein, posé à la main, jamais deux fois droit pareil. La prochaine : cerclée, avec son grain. Les autres : en pointillés.
private struct Track: View {
    let state: TourState
    let next: Bool
    let ink: TourInk
    let side: CGFloat
    private static let tilts: [Double] = [-8, 14, -20, 6, -14, 18, -4, 10]

    var body: some View {
        // Au-delà de neuf cafés, deux rangs de demi-hauteur : la piste garde sa place.
        let rows = state.total > 9 ? 2 : 1, perRow = max(1, (state.total + rows - 1) / rows), height = rows == 1 ? side : side / 2 - 1
        VStack(alignment: .leading, spacing: 2) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: rows == 1 ? 4 : 3) {
                    ForEach(row * perRow..<max(row * perRow, min(state.total, (row + 1) * perRow)), id: \.self) { slot($0, height / 26).frame(maxWidth: height, maxHeight: height) }
                }
            }
        }
        .frame(height: side, alignment: .leading)
    }

    @ViewBuilder private func slot(_ i: Int, _ k: CGFloat) -> some View {
        ZStack {
            if i < state.done {
                stamp(k).rotationEffect(.degrees(Self.tilts[i % Self.tilts.count])).transition(.scale(scale: 1.5).combined(with: .opacity))
            } else if i == state.done, next {
                Circle().strokeBorder(ink.slot, lineWidth: max(1, 2 * k))
                    .overlay { Bean().stroke(ink.slot, style: StrokeStyle(lineWidth: max(0.8, 1.6 * k), lineCap: .round)).scaleEffect(0.68) }
            } else {
                Circle().strokeBorder(ink.slot, style: StrokeStyle(lineWidth: max(1, 1.5 * k), lineCap: .round, dash: [2.6 * k, 3.4 * k]))
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
    private func stamp(_ k: CGFloat) -> some View {
        Circle().fill(ink.stamp)
            .overlay { Bean(part: .body).fill(ink.bean).scaleEffect(0.8) }
            .overlay { Bean(part: .crease).stroke(ink.stamp, style: StrokeStyle(lineWidth: max(1, 1.8 * k), lineCap: .round)).scaleEffect(0.8) }
    }
}

/// Compacte et minimale : le grain se remplit de Miel, café après café. Vide au départ, plein à l'arrivée.
private struct FillingBean: View {
    let state: TourState
    var body: some View {
        let part = state.total > 0 ? min(1, max(0, CGFloat(state.done) / CGFloat(state.total))) : 0
        ZStack {
            Bean().stroke(Charte.miel, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            Bean(part: .body).fill(Charte.miel).mask(Level(part: part))
            Bean(part: .crease).stroke(.black, style: StrokeStyle(lineWidth: 1.9, lineCap: .round)).mask(Level(part: part))
        }
    }
}

/// Le niveau dans le grain, dont le dessin occupe de 2,4 à 21,6 sur 24.
private struct Level: Shape {
    let part: CGFloat
    func path(in r: CGRect) -> Path {
        let height = r.height * 0.8 * part
        return Path(CGRect(x: r.minX, y: r.minY + r.height * 0.9 - height, width: r.width, height: height))
    }
}

/// Le grain de public/brand/icons/bean.svg, point par point : un tracé, pour séparer le corps du sillon.
private struct Bean: Shape {
    enum Part { case body, crease, whole }
    var part = Part.whole

    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / 24, dx = r.midX - 12 * k, dy = r.midY - 12 * k
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: dx + x * k, y: dy + y * k) }
        return Path { p in
            if part != .crease {
                p.move(to: at(17.9, 3.4))
                p.addCurve(to: at(17.8, 16.1), control1: at(21.4, 6.1), control2: at(21.2, 11.5))
                p.addCurve(to: at(6.1, 20.2), control1: at(14.4, 20.7), control2: at(9.5, 22.8))
                p.addCurve(to: at(6.2, 7.5), control1: at(2.7, 17.6), control2: at(2.8, 12.1))
                p.addCurve(to: at(17.9, 3.4), control1: at(9.6, 2.9), control2: at(14.5, 0.8))
                p.closeSubpath()
            }
            if part != .body {
                p.move(to: at(16.3, 4.2))
                p.addCurve(to: at(7.7, 20.1), control1: at(10.5, 8), control2: at(13.4, 14.7))
            }
        }
    }
}

#if DEBUG
@available(iOS 17.0, *)
#Preview("Coffee Tour", as: .content, using: TourAttributes(label: "Outremeuse", url: Site.base)) {
    TourActivity()
} contentStates: {
    TourState(done: 0, total: 5, next: .init(name: "Constantin Café #2", url: Site.base))
    TourState(done: 2, total: 5, next: .init(name: "Grain", url: Site.base))
    TourState(done: 3, total: 5, next: nil)
    TourState(done: 5, total: 5, next: nil)
}
#endif
