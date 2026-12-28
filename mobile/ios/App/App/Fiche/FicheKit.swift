import SwiftUI
import UIKit

// Ce que la fiche a en propre : lire et poser le défilement, le cœur et le signet qui bougent, un bloc titré, une rangée de cafés.

/// Le défilement de la fiche, en points depuis le haut : iOS 16 et 17 ne savent pas poser une position exacte en SwiftUI.
@MainActor final class ScrollHandle {
    private(set) weak var view: UIScrollView?
    /// Où le sélecteur touche la barre.
    var pin = 0.0
    /// Le bas du bandeau : passé sous la barre, le nom du café y prend sa place. Lu sur la vue qui défile : un saut d'un bout à l'autre ne le manque pas.
    var edge = 0.0 { didSet { look() } }
    var passed: (Bool) -> Void = { _ in }
    private var past = false
    private var watch: NSKeyValueObservation?
    fileprivate func follow(_ found: UIScrollView?) {
        guard found !== view else { return }
        view = found
        watch = found?.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } }
    }
    private func look() {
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

/// Le cœur : il rebondit quand on le donne, jamais quand le site nous apprend qu'il l'était. « Réduire les animations » : un fondu.
struct HeartMark: View {
    let liked: Bool?
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var size = 1.0
    var body: some View {
        ZStack {
            Image("IconHeart").resizable().foregroundStyle(ink).opacity(liked == true ? 0 : 1)
            Image("IconHeartFilled").resizable().foregroundStyle(T.tomate).opacity(liked == true ? 1 : 0)
        }
        .frame(width: 22, height: 22).scaleEffect(size)
        .animation(Motion.change, value: liked)
        .onChange(of: liked) { [liked] now in
            guard liked == false, now == true, !still else { return }
            size = 0.6
            DispatchQueue.main.async { withAnimation(Motion.beat) { size = 1 } }
        }
    }
}

/// Le signet « À visiter » : il se remplit de bas en haut, et se vide de même.
struct BookmarkMark: View {
    let kept: Bool?
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let on = kept == true
        ZStack {
            Image("IconBookmark").resizable()
            Image("IconBookmarkFilled").resizable().opacity(still && !on ? 0 : 1)
                .mask { Rectangle().scaleEffect(y: on || still ? 1 : 0, anchor: .bottom) }
        }
        .foregroundStyle(ink).frame(width: 22, height: 22)
        .animation(kept == nil ? nil : Motion.change, value: on)
    }
}

/// Une partie de la fiche : un filet, un titre, le contenu.
struct FicheBlock<Content: View>: View {
    let title: String
    /// L'ancre où l'on amène la partie, posée au-dessus d'elle.
    var anchor: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Hairline()
            SectionTitle(text: title).padding(.top, T.s2)
            content
        }
        .background(alignment: .top) { if let anchor { Color.clear.frame(height: 1).id(anchor) } }
    }
}

/// Un texte et sa valeur, l'un sous l'autre en très grand texte.
struct FicheLine: View {
    let left: String, right: String
    var strong = false
    /// La valeur ressort (un prix).
    var mark = false
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: T.s3))
        layout {
            Text(left).fontWeight(strong || size.isAccessibilitySize ? .bold : .regular).frame(maxWidth: .infinity, alignment: .leading)
            Text(right).fontWeight(strong ? .bold : mark ? .semibold : .regular).multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.body.monospacedDigit()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(left) : \(right.replacingOccurrences(of: "–", with: " à "))")
    }
}

/// Des cafés côte à côte, le suivant entamé au bord : on voit qu'il y en a d'autres. Un seul, ou deux : centrés.
struct CafeRail: View {
    let title: String
    let cafes: [(cafe: Cafe, place: String)]
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        FicheBlock(title: title) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: T.s3) {
                    ForEach(cafes, id: \.cafe.id) { item in
                        CafeTile(cafe: item.cafe, status: item.cafe.status(at: Clock.now()), place: item.place).frame(width: size.isAccessibilitySize ? 260 : 148)
                    }
                }
                .padding(.horizontal, T.s4).frame(minWidth: width)
            }
            .padding(.horizontal, -T.s4)
        }
    }
}

/// Une ligne qui quitte l'app : le site du café, un appel, une source.
struct OutRow: View {
    let title: String, icon: String
    let url: URL
    var body: some View {
        Link(destination: url) {
            HStack(spacing: T.s3) {
                Image(systemName: icon).frame(width: DesignTokens.iconRow).accessibilityHidden(true)
                Text(title).font(.body.bold()).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
    }
    /// Un lien du contrat n'ouvre qu'une page web : rien d'autre ne sort de la fiche.
    static func web(_ s: String?) -> URL? { s.flatMap(URL.init(string:)).flatMap { ["https", "http"].contains($0.scheme ?? "") ? $0 : nil } }
}
