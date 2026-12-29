import CoreText
import Messages
import SwiftUI
import UIKit

// « Ma planche » dans Messages : l'aplat Cobalt et son titre, la déchirure, puis les stickers sur le papier. Même langage que BoardScreen dans l'app.
// L'extension ne voit pas le kit de l'app : elle n'en reprend ici que ce qu'elle montre.

/// Ce que le panneau montre.
@MainActor final class Planche: ObservableObject {
    /// `empty` : pas de sticker, ou pas de compte ; la collection ne dit pas lequel. `broken` : des stickers, et aucun dessin à montrer.
    enum Stage: Equatable { case waiting, empty, broken(offline: Bool), full }
    @Published var stage = Stage.waiting
    /// Les dessins de la planche. Les secrets n'y sont pas : ils ne sortent pas de l'app.
    @Published var count = 0
    @Published var missing = 0
    /// Le panneau est déplié en plein écran.
    @Published var big = false
    /// iOS n'a pas voulu ouvrir l'app.
    @Published var refused = false
    var retry: () -> Void = {}, openApp: () -> Void = {}
}

/// Valeurs de design/tokens.json.
private enum Teinte {
    static let crema = make(0xF5EDDA), cobalt = make(0x2044B8), miel = make(0xF5C232), espresso = make(0x1B1714), papier = make(0xFFFDF7)
    private static func make(_ hex: UInt32) -> Color { Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
    /// La feuille sous les stickers : du papier le jour, de l'encre la nuit.
    static func feuille(_ scheme: ColorScheme) -> Color { scheme == .dark ? espresso : crema }
}

private extension Font {
    /// Bowlby One (SIL OFL 1.1, public/fonts/LICENSES.md), rangée dans le catalogue de l'extension et inscrite au premier titre.
    static func bowlby(_ size: CGFloat, _ style: Font.TextStyle = .title) -> Font { .custom(house, size: size, relativeTo: style) }
    private static let house: String = {
        let name = "BowlbyOne-Regular"
        if UIFont(name: name, size: 12) == nil, let data = NSDataAsset(name: "BowlbyOne")?.data, let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider) {
            CTFontManagerRegisterGraphicsFont(font, nil)
        }
        return name
    }()
}

private let maison = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.38)

struct PlancheView: View {
    @ObservedObject var planche: Planche
    let browser: MSStickerBrowserView
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Teinte.feuille(scheme).ignoresSafeArea()
            sheet.accessibilityHidden(covered) // toujours là : un aplat monte dessus, puis redescend
            switch planche.stage {
            case .waiting, .full: EmptyView()
            case .empty:
                PlancheScene(title: "Ta planche\nt’attend", text: planche.refused ? "Ouvre Where’s Coffee? depuis ton écran d’accueil." : "Connecte-toi dans l’app et tamponne un café\u{00A0}: ton premier sticker se colle ici.",
                             pose: "GrainVide", night: false, big: planche.big, action: planche.refused ? nil : "Ouvrir l’app", act: planche.openApp).transition(rise).zIndex(1)
            case .broken(let offline):
                PlancheScene(title: offline ? "Pas de\nréseau" : "Le service\nne répond pas", text: "Tes stickers sont toujours à toi. " + (offline ? "Active le Wi-Fi ou les données mobiles, puis réessaie." : "Réessaie dans un moment."),
                             pose: "GrainPluie", night: true, big: planche.big, action: "Réessayer", act: planche.retry).transition(rise).zIndex(1)
            }
        }
        .animation(still ? nil : maison, value: planche.stage)
        .animation(still ? nil : maison, value: planche.big)
        .animation(still ? nil : maison, value: planche.missing)
    }
    private var covered: Bool { planche.stage != .waiting && planche.stage != .full }
    /// L'aplat monte, à bord net.
    private var rise: AnyTransition { still ? .identity : .move(edge: .bottom) }

    private var sheet: some View {
        VStack(spacing: 0) {
            PlancheHead(count: planche.count, big: planche.big).zIndex(1)
            if planche.missing > 0, !covered { MissingStrip(count: planche.missing, retry: planche.retry).transition(still ? .identity : .move(edge: .top)) } // sort de sous la couture
            ZStack {
                StickerGrid(browser: browser)
                if planche.stage == .waiting { EmptySlots().transition(.identity) } // les dessins prennent la place d'un coup, sans fondu
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .ignoresSafeArea(edges: .bottom) // la planche file sous l'arrondi du volet : sinon un sticker y est coupé net
        }
    }
}

/// La grille d'iOS, telle quelle. Chaque sticker y porte son nom pour VoiceOver (localizedDescription).
private struct StickerGrid: UIViewRepresentable {
    let browser: MSStickerBrowserView
    func makeUIView(context: Context) -> MSStickerBrowserView { browser }
    func updateUIView(_ view: MSStickerBrowserView, context: Context) {}
}

// MARK: L'aplat du titre

private struct PlancheHead: View {
    let count: Int, big: Bool
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        title
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // le titre laisse la place aux stickers
            .foregroundStyle(Teinte.crema)
            .padding(.leading, 16).padding(.trailing, grain == nil ? 16 : big ? 124 : 98).padding(.top, big ? 18 : 8).padding(.bottom, big ? 20 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topTrailing) { if let grain { grain } }
            .clipShape(Couture()) // la couture coupe le grain aux jambes
            .background {
                ZStack {
                    Couture().fill(Teinte.papier).offset(y: 2.5) // la fibre du papier déchiré
                    Couture().fill(Teinte.cobalt)
                }
                .ignoresSafeArea(edges: [.top, .horizontal])
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Ma planche").accessibilityValue(stickers).accessibilityAddTraits(.isHeader)
    }
    private var stickers: String { count == 0 ? "" : "\(count) sticker\(count > 1 ? "s" : "")" }

    @ViewBuilder private var title: some View {
        if big {
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: -16) { Text("MA"); Text("PLANCHE").minimumScaleFactor(0.5) }.font(.bowlby(42, .largeTitle)).lineLimit(1).padding(.vertical, -8)
                if count > 0 { HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(count)").font(.bowlby(20)).foregroundStyle(Teinte.miel)
                    Text(count > 1 ? "stickers" : "sticker").font(.subheadline.weight(.semibold))
                } }
            }
            .transition(.identity)
        } else {
            // « Ma planche · 9 » : sans le point, le nombre se lisait comme un numéro de page.
            (Text(count > 0 ? "MA PLANCHE\u{00A0}· " : "MA PLANCHE") + Text(count > 0 ? "\(count)" : "").foregroundColor(Teinte.miel)).font(.bowlby(24)).lineLimit(1).minimumScaleFactor(0.6).transition(.identity)
        }
    }
    /// Le grain montre son passeport. Volet replié, il est plus petit et monte d'un cran : la couture le coupe aux jambes, plus à la tête.
    /// Aux très grandes tailles, la place revient aux mots.
    private var grain: (some View)? {
        size.isAccessibilitySize ? nil : Image(decorative: "GrainPlanche").renderingMode(.template).resizable().frame(width: big ? 132 : 78, height: big ? 132 : 78)
            .foregroundStyle(Teinte.crema).padding(.top, big ? 22 : 0).padding(.trailing, big ? 0 : 10)
    }
}

/// Un aplat dont le bas est déchiré, toujours pareil : la déchirure du kit (TornEdge), en huit points.
private struct Couture: Shape {
    private static let bites: [(x: CGFloat, y: CGFloat)] = [(0, 5), (0.13, 0), (0.26, 6), (0.37, 1), (0.51, 7), (0.62, 2), (0.76, 5), (0.88, 0), (1, 4)]
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            for b in Self.bites { p.addLine(to: CGPoint(x: r.minX + r.width * b.x, y: r.maxY - 8 + b.y)) }
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.closeSubpath()
        }
    }
}

// MARK: Les états

/// La place des stickers qui arrivent, en pointillés. Rien ne scintille.
private struct EmptySlots: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { g in
            let across = max(3, Int(g.size.width / 160)), cell = g.size.width / CGFloat(across) // trois sur un iPhone debout, davantage couché ou sur iPad
            VStack(spacing: 0) {
                ForEach(0..<max(1, Int((g.size.height / max(cell, 1)).rounded(.up))), id: \.self) { _ in
                    HStack(spacing: 0) {
                        ForEach(0..<across, id: \.self) { _ in
                            Circle().strokeBorder(scheme == .dark ? Teinte.crema : Teinte.cobalt, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])).opacity(0.55).padding(cell * 0.14).frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement de ta planche")
    }
}

/// Des dessins manquent. On ne dit pas pourquoi : le réseau ou le service, le geste est le même.
private struct MissingStrip: View {
    let count: Int, retry: () -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { words.lineLimit(1); Spacer(minLength: 0); again }
            VStack(alignment: .leading, spacing: 0) { words.fixedSize(horizontal: false, vertical: true).padding(.top, 8); again }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(.horizontal, 16).background(Teinte.miel)
    }
    private var words: some View { Text(count > 1 ? "Il manque \(count) dessins." : "Il manque 1 dessin.").font(.footnote.weight(.semibold)).foregroundStyle(Teinte.espresso) }
    private var again: some View { Button(action: retry) { Text("Réessayer").font(.footnote.bold()).underline().foregroundStyle(Teinte.cobalt).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain) }
}

/// Un aplat, un grand titre, une pose, une phrase, une action.
private struct PlancheScene: View {
    let title: String, text: String, pose: String
    /// Sur Cobalt, tout s'encre en Crema.
    let night: Bool
    let big: Bool, action: String?, act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .title) private var grow = 100.0 // en centièmes : iOS arrondit la valeur au pixel

    var body: some View {
        GeometryReader { g in
            let tall = min(big ? 300 : 140, g.size.height * (big ? size > .xLarge ? 0.34 : 0.46 : 0.5), g.size.width * 0.8), drawn = !size.isAccessibilitySize
            ZStack(alignment: .bottomTrailing) {
                if drawn {
                    Image(decorative: pose).renderingMode(.template).resizable().frame(width: tall, height: tall).foregroundStyle(night ? Teinte.crema : Teinte.espresso)
                        .padding(.trailing, big ? 20 : 6).padding(.bottom, big ? 24 : 8)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        // L'interligne de Bowlby est large : les deux lignes se serrent, sans que l'accent de « RÉSEAU » touche le A du dessus.
                        VStack(alignment: .leading, spacing: -0.0032 * grow * (big ? 44 : 26)) {
                            ForEach(title.uppercased(with: Locale(identifier: "fr")).components(separatedBy: "\n"), id: \.self) { Text($0).lineLimit(1).minimumScaleFactor(0.4) }
                        }
                        .font(.bowlby(big ? 44 : 26)).foregroundStyle(night ? Teinte.crema : Teinte.cobalt)
                        .accessibilityElement(children: .ignore).accessibilityLabel(title.replacingOccurrences(of: "\n", with: " ")).accessibilityAddTraits(.isHeader)
                        Text(text).font(.subheadline).foregroundStyle(night ? Teinte.crema : Teinte.espresso).fixedSize(horizontal: false, vertical: true)
                            .padding(.trailing, drawn && !big ? tall - 20 : 0)
                        if let action { Button(action, action: act).buttonStyle(Semelle(face: night ? Teinte.miel : Teinte.papier, sole: night ? Teinte.espresso : Teinte.cobalt)).padding(.top, 2) }
                    }
                    .padding(16).padding(.top, big ? 8 : 0).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomTrailing)
        }
        .background((night ? Teinte.cobalt : Teinte.miel).ignoresSafeArea())
    }
}

/// Le bouton principal de la maison : Miel, ou papier quand l'aplat est déjà Miel, filet, et une semelle qui s'enfonce.
private struct Semelle: ButtonStyle {
    let face: Color, sole: Color
    func makeBody(configuration: Configuration) -> some View {
        let down: CGFloat = configuration.isPressed ? 3 : 0
        configuration.label.font(.body.bold()).foregroundStyle(Teinte.cobalt).padding(.horizontal, 20).padding(.vertical, 8).frame(minHeight: 44)
            .background { Capsule().fill(face) }.overlay { Capsule().strokeBorder(sole, lineWidth: 2) }
            .offset(y: down).background { Capsule().fill(sole).offset(y: 3) }.padding(.bottom, 3)
            .contentShape(Capsule()).animation(.easeIn(duration: 0.15), value: configuration.isPressed)
    }
}
