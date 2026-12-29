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

// MARK: La page

/// Un écran poussé de la Boutique : bord à bord, son aplat sous l'heure, le retour nommé. Le contenu porte lui-même son grand titre (`topTitle`).
struct ShopPage<Content: View>: View {
    let title: String
    var tone = Tone.miel
    /// Rien n'a pu être lu : la scène entière, à la couleur de la cause.
    var lost = false
    /// Ce qui reste vrai malgré tout.
    let kept: String
    let active: Bool
    let read: () async -> Void
    let retry: () -> Void
    @ViewBuilder let content: Content
    @State private var online = AppRouter.shared.dock.online

    var body: some View {
        PageScroll(active: active, lazy: false, read: read) {
            VStack(alignment: .leading, spacing: 0) { if lost { LostScene(kept: kept, online: online, retry: retry) } else { content } }
                .modifier(EdgeToEdge(tone: ground))
        }
        .onReceive(AppRouter.shared.dock.$online) { online = $0 }
        .screenTop(title: title, tone: ground)
    }
    private var ground: Tone { lost ? LostScene.tone(online) : tone }
}

/// Une panne sans rien de gardé, jusqu'en bas de l'écran.
struct LostScene: View {
    let kept: String
    let online: Bool
    let retry: () -> Void
    static func tone(_ online: Bool) -> Tone { (online ? Trouble.silent : .offline).tone }
    var body: some View {
        Unavailable(kept: kept, full: true, retry: retry).topTitle()
            .frame(minHeight: UIScreen.main.bounds.height, alignment: .top).background(Self.tone(online).floor)
    }
}

/// Ce qu'il faut savoir avant de lire, sur un aplat Miel : un papier à bords nets (`OfflineBanner` s'y perdrait).
struct Caution: View {
    let text: String
    var font = Font.footnote.weight(.semibold)
    var body: some View {
        Text(text).font(font).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.paperHi).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
    }
}

/// Sort des marges de `PageScroll`. Tirée vers le bas, la page montre encore son aplat au-dessus d'elle, pas du papier.
struct EdgeToEdge: ViewModifier {
    let tone: Tone
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .topLeading) // en haut : si la pile paresseuse garde une hauteur d'avant, le jour va en bas, pas sous l'heure
            .background(alignment: .top) { tone.ground.frame(height: 600).offset(y: -600).accessibilityHidden(true) }
            .padding(.horizontal, -T.s4).padding(.top, -T.s2)
    }
}

/// Une rubrique de la Boutique : un aplat déchiré en haut, et son titre scotché à cheval sur la couture. Chacune recouvre la fin de la précédente :
/// les empiler avec `spacing: -RubriqueLap.lap`.
struct Rubrique<Content: View>: View {
    let title: String
    let tone: Tone
    var tilt = -2.0
    var note: String?
    /// La première rubrique d'une page : son titre scotché et sa phrase tiennent entiers au-dessus du tampon de la barre, ou toute la rubrique commence
    /// sous le premier écran (`headAboveDock`). Sur un petit iPhone, la barre tombait au milieu de la phrase.
    var whole = false
    @ViewBuilder let content: Content
    @State private var head: CGFloat = 0

    var body: some View { if whole { sheet.headAboveDock(head) } else { sheet } }
    private var sheet: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            VStack(alignment: .leading, spacing: T.s4) {
                TapedTitle(title, tone: tone, tilt: tilt, size: .points(28)).padding(.horizontal, T.s4)
                if let note { Text(note).font(.subheadline).foregroundStyle(tone.ink).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4) }
            }
            .background { if whole { GeometryReader { g in Color.clear.onAppear { head = g.size.height }.onChange(of: g.size.height) { head = $0 } } } }
            content
        }
        .padding(.bottom, RubriqueLap.lap + T.s6).frame(maxWidth: .infinity, alignment: .leading)
        .background { tone.ground.clipShape(TornEdge(.top, depth: 10, seed: TornEdge.seed(title))).padding(.top, RubriqueLap.lap) }
    }
}
/// De combien une rubrique mord sur celle d'avant : la moitié de son titre.
enum RubriqueLap { static let lap: CGFloat = 40 }

// MARK: Les nombres

/// Un nombre énorme en Bowlby, posé au ras de ses chiffres. Il compte d'une valeur à l'autre, net, quand on l'anime.
struct BigCount: View, Animatable {
    var n: Double
    let size: CGFloat
    var animatableData: Double { get { n } set { n = newValue } }
    var body: some View {
        Text(tight: String(Int(n.rounded())), size: size).font(.custom("BowlbyOne-Regular", fixedSize: size)).lineLimit(1).minimumScaleFactor(0.45)
            .padding(.top, -0.33 * size).padding(.bottom, -0.42 * size) // la police réserve 1,57 fois sa taille, un chiffre en prend 0,79
    }
    /// 84 pour trois chiffres ; plus long, il garde sa largeur. Sur un petit écran, il se réduit d'autant : la mascotte garde sa place à côté.
    @MainActor static func size(for woffees: Int) -> CGFloat {
        let full: CGFloat = switch String(woffees).count { case ...3: 84; case 4: 66; case 5: 54; default: 44 }
        return full * min(1, UIScreen.main.bounds.width / 393)
    }
}

/// Un prix : le grain et le nombre. Sur Miel, on peut l'échanger tout de suite ; l'état se lit aussi à côté.
struct Price: View {
    let woffees: Int
    var ready = false
    /// Posé sur le Cobalt de la série : hors de portée, le prix s'écrit sans pastille, et ce qui manque tient à côté.
    var onCobalt = false
    private var bare: Bool { onCobalt && !ready }
    var body: some View {
        HStack(spacing: 6) { KitIcon(.bean, size: 16, relativeTo: .headline); Text("\(woffees)").font(.bar) }
            .foregroundStyle(bare ? T.crema : T.cobalt).padding(.horizontal, bare ? 0 : 13).padding(.vertical, 3)
            .background(Capsule().fill(ready ? T.miel : .clear)).overlay(Capsule().strokeBorder(T.hairline, lineWidth: ready || onCobalt ? 0 : T.stroke))
            .fixedSize()
    }
}

// MARK: Le sticker sous le doigt

/// Un sticker qu'on touche se soulève, comme un coin qu'on décolle (`StickerView` lit `peeled`).
struct PeelStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        let up = configuration.isPressed && !still
        configuration.label.environment(\.peeled, up).opacity(configuration.isPressed && still ? 0.8 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
}
private struct PeeledKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var peeled: Bool { get { self[PeeledKey.self] } set { self[PeeledKey.self] = newValue } } }

/// Un sticker de la Boutique : en couleurs, ou imprimé en une encre tant qu'une étape manque. Ceux de la Boutique sont tous publics.
struct ShopSticker: View {
    let sticker: Shop.Sticker
    let side: CGFloat
    /// Sans compte, rien n'est encore hors de portée : tout reste en couleurs.
    var guest = false
    /// En vedette, il est posé de travers ; ailleurs, seul un sticker obtenu l'est.
    var leans = false
    var body: some View {
        if sticker.state == .locked, !guest { StickerSlot(art: sticker.art, id: sticker.id, side: side) }
        else { StickerView(art: sticker.art, id: sticker.id, side: side, tilted: leans || sticker.state == .owned) }
    }
}

// MARK: Le ticket

/// Un ticket en deux parties, le talon après les pointillés : à droite (`.trailing`) ou dessous. En très grand texte, il est toujours dessous.
struct TicketCard<Main: View, Stub: View>: View {
    var side = Edge.bottom
    var paper = T.paperHi
    var notch: CGFloat = 8
    @ViewBuilder let top: Main
    @ViewBuilder let stub: Stub
    @Environment(\.dynamicTypeSize) private var size
    @State private var cut = CGSize(width: 122, height: 72)
    private var across: Bool { side == .trailing && !size.isAccessibilitySize }
    var body: some View {
        let layout = across ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            top.padding(T.s4).frame(maxWidth: .infinity, alignment: .leading)
            stub.padding(.horizontal, across ? T.s3 : T.s4).padding(.vertical, T.s3).frame(maxWidth: across ? nil : .infinity)
                .background { GeometryReader { g in Color.clear.onAppear { cut = g.size }.onChange(of: g.size) { cut = $0 } } }
        }
        .ticketPaper(paper, stub: across ? cut.width : cut.height, from: across ? .trailing : .bottom, notch: notch)
    }
}

/// Le bouton d'un ticket : 44 pt. `main` : Miel, filet et semelle, un seul par vue ; `paper` : le même geste quand plusieurs tickets le portent ; `cobalt` : sur un coupon Miel.
struct TicketAct: ButtonStyle {
    enum Look { case main, paper, cobalt }
    var look = Look.main
    func makeBody(configuration: Configuration) -> some View { TicketKey(look: look, pressed: configuration.isPressed) { configuration.label } }
}

/// Son dessin seul, dans un coupon qui est lui-même le bouton.
struct TicketKey<Name: View>: View {
    var look = TicketAct.Look.main
    var pressed = false
    @ViewBuilder let name: Name
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: T.tap / 2, style: .circular) }
    private var fill: Color { switch look { case .main: T.miel; case .paper: T.paperHi; case .cobalt: T.cobalt } }
    private var soled: Bool { look == .main }
    private var down: Bool { pressed && !still }
    var body: some View {
        name.font(.subheadline.bold()).foregroundStyle(look == .cobalt ? T.crema : T.cobalt)
            .padding(.horizontal, T.s3).padding(.vertical, T.s1).frame(minHeight: T.tap)
            .background(shape.fill(fill)).overlay(shape.strokeBorder(T.cobalt, lineWidth: T.strokeBold))
            .background { if soled { shape.fill(T.cobalt).offset(y: down ? 1 : T.sole) } }
            .offset(y: soled && down ? T.sole - 1 : 0).padding(.bottom, soled ? T.sole : 0)
            .contentShape(shape).compositingGroup()
            .opacity(!enabled ? 0.55 : pressed && still ? 0.8 : 1).scaleEffect(down && !soled ? 0.96 : 1)
            .animation(Motion.touch, value: pressed)
    }
}

/// Un bon en une ligne de papier, à la Boutique et sur la fiche : le ticket ouvre son détail, « Présenter » le tend au comptoir.
struct SmallTicket: View {
    let title: String, detail: String
    /// nil : plusieurs bons ici, on choisit d'abord.
    let bon: String?
    /// Posé de travers, en degrés. En très grand texte, il est droit.
    var tilt = 0.0
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        ticket.foregroundStyle(T.cobalt).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : tilt))
    }
    @ViewBuilder private var ticket: some View {
        if let bon { TicketCard(side: .trailing, notch: 9) { words } stub: { PresentButton(bon: bon, title: title) } }
        else { words.padding(T.s4).ticketPaper() }
    }
    private var words: some View {
        Button { Haptic.choice(); open() } label: {
            HStack(spacing: T.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    PosterText(text: title, font: .custom("BowlbyOne-Regular", size: 19, relativeTo: .headline))
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(T.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
                if bon == nil, !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel([title, detail.replacingOccurrences(of: "\n", with: ", ")].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint(bon == nil ? "Affiche tes bons" : "Affiche le bon et ses conditions")
    }
}

/// « Présenter » : l'écran du comptoir, par-dessus tout. Le même bouton sur chaque bon d'une vue : aucun n'est plus disponible qu'un autre, et ce qui
/// presse se dit par l'échéance (`Shop.pressing`). Seul dans sa vue, il est l'action Miel ; à plusieurs, tous prennent le papier (une seule action
/// Miel par vue).
struct PresentButton: View {
    let bon: String, title: String
    /// Plusieurs bons à présenter dans la même vue.
    var several = false
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Button("Présenter") { Haptic.action(); router.shop.counter = .init(id: bon) }.buttonStyle(TicketAct(look: several ? .paper : .main)).fixedSize()
            .accessibilityLabel("Présenter, \(title)").accessibilityHint("Affiche le code en grand, pour le comptoir")
    }
}

/// L'écran du comptoir, porté par la coquille : le ticket qui l'a ouvert peut changer ou disparaître dessous. Un lien ou une feuille le ferme : ce qui est demandé ne reste pas caché.
struct CounterCover: ViewModifier {
    @ObservedObject var model: ShopModel
    let router: AppRouter
    func body(content: Content) -> some View {
        content.fullScreenCover(item: $model.counter) { CounterView(id: $0.id, model: model, forgets: $0.forgets).environmentObject(router).covering()
            #if DEBUG
            .frame(maxWidth: ShellView.asked("WCWidth"), maxHeight: ShellView.asked("WCHeight")).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) // le même petit écran que la coque
            #endif
        }
    }
}
