import SwiftUI
import UIKit

// Le livret : un passeport qu'on ouvre et qu'on feuillette (M17, M18). Un seul nombre mène la feuille en l'air, de 0 posée à 1 tournée : le doigt
// l'écrit, l'animation l'écrit, et l'un reprend toujours là où l'autre s'est arrêté. Papier plat, ombres en aplat, jamais de courbure.

/// Le passeport. `selection` est la page ouverte ; nil : le livret est fermé, sur sa couverture (sans couverture : la première page).
/// Trois feuilles montées au plus : celle d'avant, celle qu'on lit, et la suivante, déjà dessous. Le livret garde sa proportion tant que ses pages
/// y tiennent ; en très grand texte, il s'allonge. Une page qui n'emploie pas `PageFace` laisse ses 44 derniers points au pied de page.
struct BookView<Page: Identifiable, Cover: View, Content: View>: View {
    private let pages: [Page]
    @Binding private var selection: Page.ID?
    private let label: String
    private let ratio: CGFloat
    private let name: (Page) -> String?
    private let single: String?
    private let cover: Cover
    private let content: (Page) -> Content

    /// Deux feuilles et la part tournée de la première : `a` se lève et découvre `b`. Au repos, `b` est la page suivante, prête.
    private struct Fold: Equatable { var a: Int, b: Int, p = 0.0 }
    private struct Slot: Identifiable { let id: Page.ID?, index: Int }
    @State private var fold: Fold
    @State private var pulse = Pulse()
    @State private var landed = 0
    @Environment(\.leafTotal) private var total
    @Environment(\.accessibilityReduceMotion) private var still

    /// - Parameters:
    ///   - label: ce que VoiceOver dit du repère de page.
    ///   - ratio: largeur sur hauteur du livret.
    ///   - name: le nom d'une page, dit par VoiceOver après son numéro.
    ///   - single: le nom du feuillet d'un livret qui n'en a qu'un. Le pied l'écrit à la place du numéro, sans chevron : l'écran offre lui-même de revenir à la couverture.
    init(pages: [Page], selection: Binding<Page.ID?>, label: String = "Passeport", ratio: CGFloat = 0.785, name: @escaping (Page) -> String? = { _ in nil }, single: String? = nil,
         @ViewBuilder cover: () -> Cover, @ViewBuilder page: @escaping (Page) -> Content) {
        self.pages = pages; self.label = label; self.ratio = ratio; self.name = name; self.single = single; self.cover = cover(); content = page
        _selection = selection
        let first = Cover.self == EmptyView.self ? 1 : 0, open = selection.wrappedValue.flatMap { id in pages.firstIndex { $0.id == id } }.map { $0 + 1 } ?? first
        _fold = State(initialValue: Fold(a: open, b: open + 1))
    }

    // La feuille 0 est la couverture, la page n est la feuille n.
    private var first: Int { Cover.self == EmptyView.self ? 1 : 0 }
    private var last: Int { pages.count }
    /// La feuille demandée. Une page disparue de la liste : on reste où l'on est.
    private var now: Int {
        guard let selection else { return first }
        return pages.firstIndex { $0.id == selection }.map { $0 + 1 } ?? max(first, min(fold.a, last))
    }
    private func id(at i: Int) -> Page.ID? { pages.indices.contains(i - 1) ? pages[i - 1].id : nil }
    private var mounted: [Slot] {
        Set([fold.a - 1, fold.a, fold.b]).filter { $0 >= first && $0 <= last }.sorted().map { Slot(id: id(at: $0), index: $0) }
    }

    var body: some View {
        BookStack(ratio: ratio) {
            ForEach(mounted) { s in leaf(s.index).zIndex(s.index == fold.a ? 1 : 0).transition(.identity) }
        }
        .background { board }
        .overlay(alignment: .bottom) { if pages.indices.contains(now - 1) { mark.padding(Board.page) } }
        .background { SidePan(can: can, act: hold) }
        .onChange(of: selection) { _ in go(to: now) }
        .onChange(of: landed) { _ in settle() }
        .onChange(of: pages.map(\.id)) { _ in if !pulse.held, id(at: aim) != selection || aim > last { lay(now) } } // des pages ajoutées à la fin ne coupent pas celle qui tourne
        .onChange(of: still) { _ in pulse.held = false; lay(now) }
        .onAppear { if pulse.goal != nil { lay(now) } }
        .onDisappear { if pulse.held { pulse.held = false; lay(now) } }
    }

    // MARK: Le dessin

    @ViewBuilder private func leaf(_ i: Int) -> some View {
        let air = i == fold.a, turn = Turning(p: still ? 0 : air ? fold.p : i < fold.a ? 1 : 0, cover: i == 0, pulse: air && !still ? pulse : nil)
        Group {
            if i == 0 {
                cover.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()).onTapGesture { step(1) }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityHint("Ouvre le livret").accessibilityAction { step(1) }
                    .modifier(turn)
            } else if pages.indices.contains(i - 1) {
                content(pages[i - 1]).environment(\.leafPlace, LeafPlace(at: i, of: last, back: i > first && single == nil, name: single, title: name(pages[i - 1])))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .overlay { Cast(p: i == fold.b && !still ? fold.p : 1, sweep: fold.a == 0 ? Turning.cover : Turning.page).fill(T.espresso.opacity(0.16)).allowsHitTesting(false).accessibilityHidden(true) }
                    .accessibilityElement(children: .contain)
                    .modifier(turn).padding(Board.page)
            }
        }
        .opacity(still && !air ? 0 : 1)
        .allowsHitTesting(i == now).accessibilityHidden(i != now)
    }

    /// Le plat de la couverture dépasse autour des pages, le dos est cousu à gauche. La tranche s'amincit avec ce qu'il reste à lire.
    private var board: some View {
        ZStack {
            T.espresso.opacity(0.2).offset(y: 5)
            T.cobalt
            Seam()
            ForEach((0..<max(0, min(2, last - max(1, fold.a)))).reversed(), id: \.self) { n in
                (n == 0 ? T.paperHi : T.paperLo).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1) }.padding(Board.page).offset(x: CGFloat(n + 1) * 3)
            }
        }
        .accessibilityHidden(true)
    }

    /// Le repère : les commandes ne tournent pas avec la page, elles restent sous le doigt et sous VoiceOver. Leur dessin est celui du pied de page.
    private var mark: some View {
        HStack(spacing: 0) {
            corner(now == 1 ? "Fermer le livret" : "Page précédente", on: now > first && single == nil) { step(-1) }
            Color.clear.frame(maxWidth: .infinity).frame(height: T.tap).allowsHitTesting(false)
                .accessibilityElement().accessibilityLabel(label).accessibilityValue(spoken(now))
                .accessibilityAdjustableAction { way in
                    switch way {
                    case .increment: step(1, said: false)
                    case .decrement: step(-1, said: false)
                    @unknown default: break
                    }
                }
                .accessibilityActions {
                    if now < last { Button("Page suivante") { step(1) } }
                    if now > first { Button(now == 1 ? "Fermer le livret" : "Page précédente") { step(-1) } }
                }
            corner("Page suivante", on: now < last) { step(1) }
        }
    }
    private func corner(_ label: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Color.clear.frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
            .buttonStyle(.plain).disabled(!on).accessibilityHidden(!on).accessibilityLabel(label)
    }
    private func spoken(_ i: Int) -> String {
        guard pages.indices.contains(i - 1) else { return "Couverture" }
        return [single ?? LeafPlace.says(i, of: last, total: total), name(pages[i - 1])].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Le mouvement

    /// La feuille où l'on sera une fois celle-ci posée.
    private var aim: Int { (pulse.goal ?? fold.p) > 0.5 ? fold.b : fold.a }
    private func step(_ by: Int, said: Bool = true) {
        let to = now + by
        guard to >= first, to <= last else { return }
        selection = id(at: to) // l'état est vrai avant l'image
        if said { UIAccessibility.post(notification: .pageScrolled, argument: spoken(to)) }
    }

    /// Tourne jusqu'à la feuille voulue, voisine ou non : une seule se lève. Si une autre est en l'air, elle finit d'abord, et `settle` reprend.
    private func go(to: Int) {
        guard !pulse.held else { return }
        if still {
            guard to != fold.a else { return }
            Haptic.choice()
            withAnimation(min(to, fold.a) == 0 ? Motion.touch : nil) { fold = Fold(a: to, b: to + 1) } // la couverture s'efface en 0,15 s, une page change net
            return
        }
        if let goal = pulse.goal, abs(pulse.p - goal) > 0.01 {
            if to != aim { pulse.armed = true } // vers le même côté, la vibration déjà promise reste due
            if to == fold.a { run(to: 0) } else if to == fold.b { run(to: 1) }
            return
        }
        let here = aim
        guard to != here else { return }
        lay(here)
        pulse.armed = true
        if to > here {
            quiet { fold = Fold(a: here, b: to) }
            run(to: 1)
        } else {
            quiet { fold = Fold(a: to, b: here, p: 1) }
            pulse.p = 1
            if to == here - 1 { return run(to: 0) }
            pulse.goal = 0
            Task { @MainActor in // une page lointaine n'est pas encore montée : une image pour la poser à l'envers, puis elle revient
                try? await Task.sleep(nanoseconds: 34_000_000)
                if pulse.goal == 0, !pulse.held { run(to: 0) }
            }
        }
    }

    /// Lâche la feuille vers 0 ou 1. `push` : la vitesse du doigt, en parts du chemin restant ; nil : personne ne la tenait.
    private func run(to goal: Double, push: Double? = nil) {
        guard fold.p != goal else {
            if pulse.goal == nil { landed += 1 } // lâchée exactement au bout : rien ne bougera, on la pose
            return
        }
        pulse.goal = goal
        let count = $landed // le compteur seul : garder tout le livret ferait une boucle de mémoire
        pulse.arrived = { count.wrappedValue += 1 }
        withAnimation(push.map { Turning.release($0) } ?? Turning.pace(cover: fold.a == 0)) { fold.p = goal }
    }

    /// Arrivée : la feuille passe derrière, la suivante se monte dessous. Une autre page demandée entre-temps part maintenant.
    private func settle() {
        guard !pulse.held, pulse.goal == nil else { return }
        lay(max(first, min(aim, last)))
        go(to: now)
    }
    private func lay(_ i: Int) {
        pulse.goal = nil; pulse.p = 0; pulse.armed = false
        quiet { fold = Fold(a: i, b: i + 1) }
    }
    private func quiet(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }

    // MARK: Le doigt

    /// Une feuille en l'air se reprend toujours. Au bout du livre, le geste ne part pas : il reste au système (retour, défilement).
    private func can(_ dx: CGFloat) -> Bool {
        if pulse.goal != nil, pulse.p > 0.01, pulse.p < 0.99 { return true }
        let i = pulse.p > 0.5 ? fold.b : fold.a
        return dx < 0 ? i < last : i > first
    }
    private func hold(_ hand: SidePan.Hold) {
        switch hand {
        case .take(let dx):
            guard !still else { return }
            if pulse.goal != nil, pulse.p > 0.01, pulse.p < 0.99 { quiet { fold.p = pulse.p } } // là où elle est, pas là où elle allait
            else {
                let i = pulse.p > 0.5 ? fold.b : fold.a
                quiet { fold = dx < 0 ? Fold(a: i, b: i + 1) : Fold(a: i - 1, b: i, p: 1) }
            }
            pulse.goal = nil; pulse.p = fold.p; pulse.from = fold.p; pulse.armed = true; pulse.held = true
        case .move(let x):
            guard pulse.held else { return }
            quiet { fold.p = min(1, max(0, pulse.from - Double(x))) }
        case .drop(let x, let speed):
            if still { // sans animation, le geste reste : la page change au lâcher
                let throwTo = x + speed * 0.2
                if abs(throwTo) > 0.25 { step(throwTo < 0 ? 1 : -1, said: false) }
                return
            }
            guard pulse.held else { return }
            pulse.held = false
            let pace = -Double(speed), reach = fold.p + pace * 0.2
            let goal: Double = reach > 0.5 && fold.b <= last ? 1 : 0, rest = goal - fold.p
            run(to: goal, push: rest == 0 ? 0 : min(12, max(0, pace / rest)))
            let to = goal == 1 ? fold.b : fold.a
            if to != now { selection = id(at: to) }
        }
    }
}

extension BookView where Cover == EmptyView {
    /// Un carnet sans couverture : il est toujours ouvert.
    init(pages: [Page], selection: Binding<Page.ID?>, label: String = "Passeport", ratio: CGFloat = 0.785, name: @escaping (Page) -> String? = { _ in nil }, @ViewBuilder page: @escaping (Page) -> Content) {
        self.init(pages: pages, selection: selection, label: label, ratio: ratio, name: name, cover: { EmptyView() }, page: page)
    }
}

// MARK: Les papiers

/// La couverture : aplat Cobalt tramé, dos cousu, cadre fin. Son contenu est centré, en Crema.
struct BookCover<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.foregroundStyle(T.crema).multilineTextAlignment(.center)
            .padding(.leading, Board.page.leading).padding(T.s5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    T.cobalt
                    Grit(ink: T.crema)
                    Seam()
                    Rectangle().strokeBorder(T.crema, lineWidth: 1).padding(T.s3).padding(.leading, T.s2)
                }
                .accessibilityHidden(true)
            }
    }
}

/// Une page : son papier, le pli à gauche, son pied de page (numéro, retour, coin à tourner). Hors d'un livret, sans pied.
struct PageFace<Content: View>: View {
    var tone: Color = T.paperHi
    /// Le pied et le pli : Cobalt sur le papier, Crema sur une page Cobalt.
    var ink: Color = T.cobalt
    /// Le coin à tourner : Praline, ou Cobalt sur une page Crema ou Miel ; son chevron passe alors en Crema.
    var corner = Color(hex: DesignTokens.praline)
    /// Faux : le contenu va jusqu'aux bords (carte, aplat, photo) et pose ses marges lui-même. Le pied garde sa place.
    var inset = true
    @ViewBuilder var content: Content
    @Environment(\.leafTotal) private var total
    @Environment(\.leafPlace) private var place

    var body: some View {
        content
            .padding(.leading, inset ? T.s5 : 0).padding(.trailing, inset ? T.s4 : 0).padding(.top, inset ? T.s4 : 0)
            .padding(.bottom, place == nil ? (inset ? T.s4 : 0) : T.tap)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tone)
            .overlay(alignment: .leading) { Gutter().fill(ink.opacity(0.16)).frame(width: 14).allowsHitTesting(false).accessibilityHidden(true) }
            .overlay(alignment: .bottom) { if let place { foot(place) } }
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1).allowsHitTesting(false) }
    }

    /// Un dessin seulement : le livret pose ses vraies commandes par-dessus, à la même place.
    private func foot(_ p: LeafPlace) -> some View {
        HStack(spacing: 0) {
            KitIcon(.chevronLeft, size: 18).foregroundStyle(ink).frame(width: T.tap, height: T.tap).opacity(p.back ? 1 : 0)
            Text(p.foot(total: total)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
            KitIcon(.chevronRight, size: 18).foregroundStyle(corner == T.cobalt ? T.crema : T.cobalt).offset(x: 6, y: 6).frame(width: T.tap, height: T.tap)
                .background(alignment: .bottomTrailing) { DogEar().fill(corner).frame(width: 54, height: 54) }.opacity(p.at < p.of ? 1 : 0)
        }
        .font(.footnote.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility1) // le pied garde ses 44 points, VoiceOver dit la page
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// La place d'une page dans son livret, dite par lui à `PageFace`.
struct LeafPlace: Equatable {
    let at: Int, of: Int, back: Bool, name: String?
    /// Le nom de la page.
    let title: String?
    /// Le pied. Tant que le total n'est pas connu, le numéro seul ne dit pas où l'on est : le nom de la page l'accompagne.
    func foot(total known: Bool) -> String {
        if let name { return name }
        if !known, let title { return "\(title), page \(at)" }
        return Self.says(at, of: of, total: known)
    }
    static func says(_ at: Int, of last: Int, total: Bool) -> String { total && last > 1 ? "Page \(at) sur \(last)" : "Page \(at)" }
}
private struct LeafTotalKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// Faux tant que la suite du livret se lit encore : le total grandirait sous les yeux, il ne se dit pas.
    var leafTotal: Bool { get { self[LeafTotalKey.self] } set { self[LeafTotalKey.self] = newValue } }
}
private struct LeafPlaceKey: EnvironmentKey { static let defaultValue: LeafPlace? = nil }
extension EnvironmentValues { fileprivate(set) var leafPlace: LeafPlace? { get { self[LeafPlaceKey.self] } set { self[LeafPlaceKey.self] = newValue } } }

/// Ce que le plat laisse autour des pages : la couture à gauche, la tranche à droite.
private enum Board { static let page = EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 11) }

/// La couture du dos.
private struct Seam: View {
    var body: some View {
        Upright().stroke(T.crema, style: StrokeStyle(lineWidth: 2.5, dash: [6, 5])).frame(width: 2.5).padding(.vertical, 14).padding(.leading, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    private struct Upright: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } } }
}
/// Les pages serrées contre le dos : quatre filets, pas un dégradé.
private struct Gutter: Shape { func path(in r: CGRect) -> Path { Path { p in for x in stride(from: r.minX, to: r.maxX, by: 4) { p.addRect(CGRect(x: x, y: r.minY, width: 1, height: r.height)) } } } }
private struct DogEar: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() } } }
/// La trame du papier, dessinée une fois : ensuite, la feuille tourne sans rien redessiner.
private struct Grit: View {
    let ink: Color
    var body: some View {
        Canvas { c, size in
            var dots = Path()
            for y in stride(from: 3.0, to: size.height, by: 6) { for x in stride(from: 3.0, to: size.width, by: 6) { dots.addRect(CGRect(x: x, y: y, width: 1, height: 1)) } }
            c.fill(dots, with: .color(ink.opacity(0.22)))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: La feuille

/// Ce que la feuille montre vraiment, à chaque image : c'est de là que le doigt la reprend. Une vibration par geste, à la moitié du chemin.
private final class Pulse {
    var p = 0.0, from = 0.0
    /// Où l'animation la mène ; nil : elle est posée, ou tenue.
    var goal: Double?
    var held = false, armed = false
    var arrived: () -> Void = {}
    func see(_ now: Double) {
        if armed, (p < 0.5) != (now < 0.5) { armed = false; DispatchQueue.main.async { Haptic.choice() } }
        p = now
        if let goal, abs(now - goal) < 0.001 { self.goal = nil; let done = arrived; DispatchQueue.main.async { done() } } // jamais pendant le dessin
    }
}

/// Une feuille sur son dos : à 90° elle montre son envers, puis se range sous la couture, bord net. La couverture s'arrête à 100°.
private struct Turning: ViewModifier, Animatable {
    static let cover = 100.0, page = 180.0
    var p: Double
    let cover: Bool
    let pulse: Pulse?
    var animatableData: Double { get { p } set { p = newValue } }

    func body(content: Content) -> some View {
        pulse?.see(p)
        let q = min(1, max(0, p)), angle = q * (cover ? Self.cover : Self.page), over = angle >= 90
        let veil = cover ? 0.35 * q : 0.18 * sin(Double.pi * q), left = 1 - max(0, q - 0.8) / 0.2
        return content.opacity(over ? 0 : 1)
            .overlay { ZStack { cover ? T.cobalt : T.paperHi; Grit(ink: cover ? T.crema : T.cobalt); Rectangle().strokeBorder(T.cobalt, lineWidth: 1) }.opacity(over ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true) }
            .overlay { T.espresso.opacity(veil).allowsHitTesting(false).accessibilityHidden(true) }
            .clipShape(Tucked(left: left))
            .rotation3DEffect(.degrees(-angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.1)
            .opacity(q < 1 ? 1 : 0)
    }

    /// Personne ne la tient : la courbe de la maison pour ce qui se regarde (`turn`), 0,75 s la couverture, 0,55 s une page.
    static func pace(cover: Bool) -> Animation {
        let turn = cover ? Motion.turn : Motion.page
        #if DEBUG
        return turn.speed(1 / max(1, UserDefaults.standard.double(forKey: "WCLent")))
        #else
        return turn
        #endif
    }
    /// Lâchée par le doigt : le ressort critique de `Motion.morph`, qui part à la vitesse de la main.
    static func release(_ push: Double) -> Animation {
        let w = 2 * Double.pi / DesignTokens.tMorph
        return .interpolatingSpring(mass: 1, stiffness: w * w, damping: 2 * w, initialVelocity: push)
    }
}
/// Ce qu'il reste d'une feuille qui se range, compté depuis le dos.
private struct Tucked: Shape { let left: Double; func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(left), height: r.height)) } }

/// L'ombre portée sur la page du dessous : un aplat qui dépasse un rien de la feuille levée.
private struct Cast: Shape {
    var p: Double
    let sweep: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func path(in r: CGRect) -> Path {
        let q = min(1, max(0, p)), a = q * sweep * .pi / 180
        guard q < 1 else { return Path() }
        let flat = max(0, cos(a)), rim = 0.1 * sin(a) * min(1, (1 - q) * 4) // le débord s'éteint avant l'arrivée, même pour la couverture
        return Path(CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(min(1, flat + rim)), height: r.height))
    }
}

/// Toutes les feuilles au même format : la proportion du livret, ou la plus haute des pages montées si elle n'y tient pas.
private struct BookStack: Layout {
    let ratio: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: w, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.reduce(w / ratio, max))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for v in subviews { v.place(at: b.origin, proposal: ProposedViewSize(b.size)) }
    }
}

// MARK: La main

/// Un glissement de côté, et rien d'autre. Un geste de SwiftUI posé dans une page prend parfois le défilement avec lui ; celui-ci se décide au départ :
/// de haut en bas il renonce aussitôt et l'écran défile, de côté le défilement attend. Il vit sur le défilement qui porte le livret, et ne prend que
/// les doigts posés sur lui ; un toucher va toujours aux boutons de la page.
private struct SidePan: UIViewRepresentable {
    /// `move` et `drop` comptent en largeurs de livret : lues sur la zone au moment du geste, jamais gardées.
    enum Hold { case take(CGFloat), move(CGFloat), drop(CGFloat, CGFloat) }
    let can: @MainActor (CGFloat) -> Bool
    let act: @MainActor (Hold) -> Void

    func makeCoordinator() -> Hand { Hand(self) }
    func makeUIView(context: Context) -> Zone {
        let zone = Zone()
        zone.isUserInteractionEnabled = false
        zone.pan.maximumNumberOfTouches = 1
        zone.pan.addTarget(context.coordinator, action: #selector(Hand.moved(_:)))
        zone.pan.delegate = context.coordinator
        context.coordinator.zone = zone
        return zone
    }
    func updateUIView(_ zone: Zone, context: Context) { context.coordinator.side = self }
    static func dismantleUIView(_ zone: Zone, coordinator: Hand) { zone.pan.view?.removeGestureRecognizer(zone.pan) }

    /// La place du livret à l'écran. Elle confie son geste au défilement qui la porte, à défaut à la vue la plus haute.
    final class Zone: UIView {
        let pan = UIPanGestureRecognizer()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            pan.view?.removeGestureRecognizer(pan)
            guard window != nil else { return }
            var host: UIView = self
            while !(host is UIScrollView), let up = host.superview, !(up is UIWindow) { host = up }
            host.addGestureRecognizer(pan)
        }
    }

    final class Hand: NSObject, UIGestureRecognizerDelegate {
        var side: SidePan
        weak var zone: Zone?
        init(_ side: SidePan) { self.side = side }
        @objc func moved(_ g: UIPanGestureRecognizer) {
            let w = max(1, zone?.bounds.width ?? 1), x = g.translation(in: zone).x / w, v = g.velocity(in: zone).x / w
            switch g.state {
            case .began: side.act(.take(v)); g.setTranslation(.zero, in: zone) // elle part sous le doigt, sans saut
            case .changed: side.act(.move(x))
            case .ended: side.act(.drop(x, v))
            case .cancelled, .failed: side.act(.drop(x, 0))
            default: break
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { zone.map { $0.bounds.contains(touch.location(in: $0)) } ?? false }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: zone)
            return abs(v.x) > abs(v.y) * 1.5 && side.can(v.x)
        }
        /// Le bord gauche de l'écran reste au retour du système ; les autres glissements attendent que celui-ci ait choisi.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { other is UIScreenEdgePanGestureRecognizer }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer && !(other is UIScreenEdgePanGestureRecognizer) }
    }
}

#if DEBUG
/// Le livret, sa couverture, et des onglets qui sautent d'une page à l'autre ; l'écran défile derrière. À voir aussi en très grand texte et sans animations.
struct AmeLivretDemo: View {
    private struct Sheet: Identifiable { let id: String, title: String, tone: Color, ink: Color; var corner = Color(hex: DesignTokens.praline) }
    private let sheets = [
        Sheet(id: "ville", title: "Liège", tone: T.cobalt, ink: T.crema), Sheet(id: "tampons", title: "Mes tampons", tone: T.paperHi, ink: T.cobalt),
        Sheet(id: "quartiers", title: "Quartiers de Liège", tone: T.crema, ink: T.cobalt, corner: T.cobalt), Sheet(id: "semaine", title: "Ma semaine", tone: T.miel, ink: T.cobalt, corner: T.cobalt),
        Sheet(id: "villes", title: "Mes villes", tone: T.paperHi, ink: T.cobalt),
    ]
    @State private var open: String?
    @State private var touched = 0
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                PosterText(text: "Livret", font: .poster).foregroundStyle(T.cobalt)
                Flow { ForEach(sheets) { s in FilterChip(label: s.title, on: open == s.id) { open = open == s.id ? nil : s.id } } }
                BookView(pages: sheets, selection: $open, name: { $0.title }) {
                    BookCover {
                        VStack(spacing: T.s4) {
                            Text("Where’s Coffee?").font(.subheadline.bold())
                            PosterText(text: "Mon passeport", font: .poster)
                            Image("NavBean").resizable().scaledToFit().frame(width: 96, height: 96).accessibilityHidden(true)
                        }
                    }
                } page: { s in
                    PageFace(tone: s.tone, ink: s.ink, corner: s.corner) {
                        VStack(alignment: .leading, spacing: T.s4) {
                            PosterText(text: s.title, font: .poster).foregroundStyle(s.ink)
                            Button("Touché \(touched) fois") { touched += 1 }.buttonStyle(ActStyle(main: true))
                        }
                    }
                }
                PosterText(text: "Sans couverture", font: .section).foregroundStyle(T.cobalt)
                AmeLivretCarnet()
                Color.clear.frame(height: 400)
            }
            .padding(T.s3)
        }
        .background(T.crema.ignoresSafeArea())
        .task { try? await Task.sleep(nanoseconds: 450_000_000); if open == nil { open = "ville" } } // la première fois, il s'ouvre seul
    }
}
private struct AmeLivretCarnet: View {
    private struct Month: Identifiable { let id: String }
    @State private var at: String? = "Novembre"
    var body: some View {
        BookView(pages: ["Octobre", "Novembre", "Décembre"].map(Month.init), selection: $at, label: "Carnet", ratio: 1.3, name: { $0.id }) { m in
            PageFace { PosterText(text: m.id, font: .poster).foregroundStyle(T.cobalt) }
        }
    }
}

#Preview { AmeLivretDemo() }
#endif
