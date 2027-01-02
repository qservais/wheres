import SwiftUI
import UIKit

// Ce que la fiche a en propre : lire et poser le défilement, le cœur et le signet qui se remplissent, l'étiquette Miel, le papier qui se pose, une ligne et sa valeur, un lien sortant.

/// Le défilement de la fiche, en points depuis le haut : iOS 16 et 17 ne savent pas poser une position exacte en SwiftUI.
@MainActor final class ScrollHandle {
    private(set) weak var view: UIScrollView?
    /// Où le sélecteur touche la barre.
    var pin = 0.0
    /// Le bas du bandeau : passé sous la barre, le nom du café y prend sa place. Lu sur la vue qui défile : un saut d'un bout à l'autre ne le manque pas.
    var edge = 0.0 { didSet { look() } }
    var passed: (Bool) -> Void = { _ in }
    /// La page a-t-elle bougé, pour `RisesWithScroll`.
    let start = ScrollStart()
    private var past = false
    private var watch: [NSKeyValueObservation] = []
    fileprivate func follow(_ found: UIScrollView?) {
        guard found !== view else { return }
        view = found
        if found != nil { start.open() }
        // Le doigt et `go(to:)` passent par `contentOffset` ; un `scrollTo` de SwiftUI déplace parfois le cadre sans le dire : on écoute les deux, sinon
        // le bandeau compact attendait le geste suivant et la page défilait à nu sous la pastille de retour.
        watch = [found?.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } },
                 found?.observe(\.bounds) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } }].compactMap { $0 }
    }
    /// À relire après un déplacement demandé par le code : rien ne change si l'état est déjà le bon.
    func look() {
        // Relu au tour suivant : pendant la première mise en page, la marge peut arriver avant la position, et la page semble défilée sans geste.
        if start.turns(at: y) { DispatchQueue.main.async { if self.start.turns(at: self.y) { self.start.turn() } } }
        let now = edge > 0 && y > edge - 4
        guard now != past else { return }
        past = now
        DispatchQueue.main.async { self.passed(now) } // jamais pendant une mise en page
    }
    var y: Double { view.map { Double($0.contentOffset.y + $0.adjustedContentInset.top) } ?? 0 }
    func go(to y: Double, animated: Bool = false) {
        guard let view else { return }
        view.layoutIfNeeded()
        view.setContentOffset(CGPoint(x: 0, y: y - view.adjustedContentInset.top), animated: animated)
    }
}

/// La page est-elle quittée par le haut ? Elle ne le dit qu'en partant et en revenant : entre les deux, aucune vue ne se recalcule.
@MainActor final class ScrollStart: ObservableObject {
    @Published private(set) var moved = false
    /// La fiche est posée. Avant, les premières mesures placent les pièces sans bruit ; après, ce qui arrive en retard (un bon) se voit bouger.
    private(set) var settled = false
    fileprivate func open() { Task { try? await Task.sleep(nanoseconds: 400_000_000); settled = true } }
    /// Partir demande deux points, revenir le haut exact : rien ne bat entre les deux, et tirer vers le bas n'est pas avancer.
    fileprivate func turns(at y: Double) -> Bool { moved ? y <= 0.5 : y > 2 }
    fileprivate func turn() { moved.toggle() }
}

/// Une pièce de la fiche que la barre couperait à l'ouverture : posée sous l'écran (`rest`), elle monte d'un trait à sa place dès que la page bouge,
/// et redescend de même quand on revient tout en haut : la barre n'y coupe rien.
/// Un décalage à l'image, jamais de la hauteur en plus. Ramenée point par point avec le doigt, elle laissait voir un grand vide à mi-course (RT-43-01).
struct RisesWithScroll: ViewModifier {
    @ObservedObject var start: ScrollStart
    let rest: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.offset(y: start.moved ? 0 : rest).animation(still ? nil : Motion.change, value: start.moved).animation(still || !start.settled ? nil : Motion.change, value: rest)
    }
}

/// À poser en fond du contenu : trouve la vue qui défile autour.
struct ScrollProbe: UIViewRepresentable {
    let handle: ScrollHandle
    final class Finder: UIView {
        var handle: ScrollHandle?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var up = superview
            while let v = up, !(v is UIScrollView) { up = v.superview }
            if window != nil { handle?.follow(up as? UIScrollView) }
        }
    }
    func makeUIView(context: Context) -> Finder { let v = Finder(); v.handle = handle; v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ view: Finder, context: Context) {}
}

/// Le cœur se remplit de bas en haut, et rebondit quand on le donne ; jamais quand le site nous apprend qu'il l'était. Le contour reste : sur le Cobalt,
/// la Tomate seule ne se lirait pas.
struct HeartMark: View {
    let liked: Bool?
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var size = 1.0
    var body: some View {
        FillingMark(on: liked == true, known: liked != nil, empty: "IconHeart", full: "IconHeartFilled", ink: ink, inside: T.tomate)
            .scaleEffect(size)
            .onChange(of: liked) { [liked] now in
                guard liked == false, now == true, !still else { return }
                size = 0.6
                DispatchQueue.main.async { withAnimation(Motion.beat) { size = 1 } }
            }
    }
}

/// Le signet « À visiter » : il se remplit de bas en haut, et se vide de même. Quand on le pose soi-même, il se glisse dans la page : il tombe de six
/// points et s'arrête net (`press`), sans rebond ; le rebond reste au cœur. Jamais quand le site nous apprend qu'il y était.
struct BookmarkMark: View {
    let kept: Bool?
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var lift: CGFloat = 0
    var body: some View {
        FillingMark(on: kept == true, known: kept != nil, empty: "IconBookmark", full: "IconBookmarkFilled", ink: ink, inside: ink)
            .offset(y: lift)
            .onChange(of: kept) { [kept] now in
                guard kept == false, now == true, !still else { return }
                lift = -6
                DispatchQueue.main.async { withAnimation(Motion.press) { lift = 0 } }
            }
    }
}

extension AnyTransition {
    /// Un nombre qui change (cœurs, rang d'une photo, cafés sous les yeux) : un seul bord net monte, le nouveau chiffre dessous, l'ancien dessus.
    /// À la place du fondu flouté du système. L'appelant donne l'animation, et aucune avec « Réduire les animations ».
    static var inkRise: AnyTransition { .asymmetric(insertion: .unveil(.bottom), removal: .unveil(.top)) }
}

private struct FillingMark: View {
    let on: Bool, known: Bool
    let empty: String, full: String
    let ink: Color, inside: Color
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            Image(decorative: full).renderingMode(.template).resizable().foregroundStyle(inside)
                .mask { Rectangle().scaleEffect(y: on ? 1 : 0, anchor: .bottom) }
            Image(decorative: empty).renderingMode(.template).resizable().foregroundStyle(ink)
        }
        .frame(width: 23, height: 23)
        .animation(known && !still ? Motion.change : nil, value: on)
    }
}

/// Un mot sur un papier Miel coupé droit : une distance, un point commun, « Visite confirmée », le nombre de photos.
struct MielTag: View {
    let text: String
    var font: Font = .subheadline.bold()
    var tilt = 0.0
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Text(text).font(font).foregroundStyle(T.cobalt).multilineTextAlignment(.leading)
            .padding(.horizontal, T.s2).padding(.vertical, 5)
            .background(T.miel)
            .rotationEffect(.degrees(size.isAccessibilitySize ? 0 : tilt)) // très grand texte : rien de penché
    }
}

/// Un papier qui se pose, une fois, après le nom : il tombe de quatorze points en se redressant (M9). `delay` : son tour.
struct PaperDrop: ViewModifier {
    let delay: Double
    @State private var laid: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    /// `done` : déjà posé quand la page se redessine.
    init(delay: Double, done: Bool = false) { self.delay = delay; _laid = State(initialValue: done) }
    func body(content: Content) -> some View {
        let down = laid || still
        content
            .opacity(down ? 1 : 0).animation(nil, value: down) // il est là, ou il n'y est pas : jamais un fondu
            .rotationEffect(.degrees(down ? 0 : -7), anchor: .top).offset(y: down ? 0 : -14)
            .animation(Motion.land, value: down)
            .task {
                guard !laid else { return }
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                laid = true
            }
    }
}

/// Une vue qui vient d'être choisie se déroule sous son intercalaire, bord net. `plays` faux : à l'ouverture de la fiche, elle est déjà là.
/// Le bord descend jusqu'au bas de l'écran, pas jusqu'au bas de la vue : sur des « Infos » de trois écrans, il sortait du cadre en deux images et
/// la vue semblait posée d'un coup. Arrivé en bas de l'écran, la découpe s'en va : la suite est déjà là, dessous.
struct Unrolled: ViewModifier {
    let plays: Bool
    @State private var p: Double
    /// Du haut de la vue au bas de l'écran : la course du bord. Relue tant qu'il descend, la page reprenant sa position juste après le choix.
    @State private var reach = UIScreen.main.bounds.height
    /// Le bord descend encore : ensuite, plus rien ne se mesure pendant le défilement.
    @State private var rolling: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    init(plays: Bool) { self.plays = plays; _p = State(initialValue: plays ? 0 : 1); _rolling = State(initialValue: plays) }
    func body(content: Content) -> some View {
        content.clipShape(Roll(p: still ? 1 : p, reach: reach))
            .background {
                if rolling, !still {
                    GeometryReader { g in
                        let top = g.frame(in: .global).minY
                        Color.clear.onAppear { aim(top) }.onChange(of: top) { aim($0) }
                    }
                    .accessibilityHidden(true)
                }
            }
            .onAppear { if p < 1 { withAnimation(still ? nil : Motion.unveil) { p = 1 } } }
            .task {
                guard rolling else { return }
                try? await Task.sleep(nanoseconds: 450_000_000) // la feuille est posée ; quittée avant, la vue n'existe plus
                rolling = false
            }
    }
    private func aim(_ top: CGFloat) {
        let to = max(120, UIScreen.main.bounds.height - top)
        if abs(to - reach) > 1 { reach = to }
    }
    private struct Roll: Shape {
        var p: Double
        let reach: CGFloat
        var animatableData: Double { get { p } set { p = newValue } }
        func path(in r: CGRect) -> Path {
            guard p < 1 else { return Path(r.insetBy(dx: -r.width - 400, dy: -r.height - 400)) } // plus aucune découpe : un scotch qui dépasse reste entier
            return Path(CGRect(x: r.minX - r.width, y: r.minY, width: r.width * 3, height: min(r.height, reach) * CGFloat(max(0, p))))
        }
    }
}

/// Un texte et sa valeur, l'un sous l'autre en très grand texte.
struct FicheLine: View {
    let left: String, right: String
    /// La valeur ressort (un prix).
    var mark = false
    /// La valeur dit une absence (« Fermé »).
    var quiet = false
    /// La valeur dit une fermeture à ne pas manquer.
    var alert = false
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        SideBySide(alignment: .firstTextBaseline, stacked: 2) {
            Text(left).fontWeight(size.isAccessibilitySize ? .bold : .regular).frame(maxWidth: .infinity, alignment: .leading)
            Text(right).fontWeight(mark || alert ? .bold : .regular).foregroundStyle(alert ? T.tomateText : quiet ? T.muted : T.cobalt).multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.body.monospacedDigit()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(left) : \(Self.spoken(right))")
    }
    static func spoken(_ s: String) -> String { Heure.spoken(s).replacingOccurrences(of: "–", with: " à ") }
}

/// Un pointillé d'imprimeur, entre deux lignes de la carte ou au talon d'un ticket.
struct Dashes: View {
    var upright = false
    var width: CGFloat = 1
    var ink: Color = T.cobalt.opacity(0.45)
    var body: some View {
        DashLine(upright: upright).stroke(ink, style: StrokeStyle(lineWidth: width, dash: upright ? [5, 5] : [4, 3]))
            .frame(width: upright ? width : nil, height: upright ? nil : width).accessibilityHidden(true)
    }
    private struct DashLine: Shape {
        let upright: Bool
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: upright ? CGPoint(x: r.midX, y: r.minY) : CGPoint(x: r.minX, y: r.midY))
                p.addLine(to: upright ? CGPoint(x: r.midX, y: r.maxY) : CGPoint(x: r.maxX, y: r.midY))
            }
        }
    }
}

/// Une ligne qui quitte l'app : le site du café, un appel, une source.
struct OutRow: View {
    let title: String, icon: KitIcon.Name
    let url: URL
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize // très grand texte : les dessins laissent la ligne aux mots, « Instagram » s'y couperait
        Link(destination: url) {
            HStack(spacing: T.s3) {
                if !big { KitIcon(icon, size: 24).accessibilityHidden(true) }
                Text(title).font(.body.bold()).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if !big { KitIcon(.arrowUpRight, size: 16).accessibilityHidden(true) }
            }
            .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
    }
    /// Un lien du contrat n'ouvre qu'une page web : rien d'autre ne sort de la fiche.
    static func web(_ s: String?) -> URL? { s.flatMap(URL.init(string:)).flatMap { ["https", "http"].contains($0.scheme ?? "") ? $0 : nil } }
}

/// Le même lien en pastille, pour une rangée courte : l'allure d'`AttrChip`, 44 pt sous le doigt.
struct OutChip: View {
    let title: String, icon: KitIcon.Name
    let url: URL
    var body: some View {
        Link(destination: url) {
            HStack(spacing: 6) { KitIcon(icon, size: 20, relativeTo: .subheadline).accessibilityHidden(true); Text(title).font(.subheadline.weight(.semibold)) }
                .foregroundStyle(T.cobalt).padding(.horizontal, 14).padding(.vertical, T.s1).frame(minHeight: T.tap)
                .background(Capsule().fill(T.paperHi)).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: T.stroke)).contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

extension Font {
    /// Bowlby One à la taille que donne la composition de la fiche. Il suit la taille de texte de l'iPhone.
    static func fiche(_ size: CGFloat, _ style: Font.TextStyle = .headline) -> Font { .custom("BowlbyOne-Regular", size: size, relativeTo: style) }
}
