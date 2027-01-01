import SwiftUI

/// Ce que le grain a besoin de savoir d'un écran qui défile : où on en est, et jusqu'où on peut aller.
/// `GrainScroll` se pose sur le ScrollView, `GrainProbe` en fond de son contenu.
struct GrainProbe: View {
    struct Key: PreferenceKey {
        static var defaultValue: [Double] = []
        static func reduce(value: inout [Double], nextValue: () -> [Double]) { let next = nextValue(); if !next.isEmpty { value = next } } // un voisin sans mesure ne l'efface pas
    }
    var body: some View {
        GeometryReader { g in Color.clear.preference(key: Key.self, value: [g.frame(in: .named(GrainScroll.space)).minY, g.size.height]) }
    }
}

struct GrainScroll: ViewModifier {
    static let space = "grain"
    /// Seul l'écran du dessus parle au grain : Explorer reste vivant sous la fiche.
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    /// Position du contenu au repos, en haut : lue à la première mesure, avant tout défilement.
    @State private var rest: Double?
    @State private var viewport = 0.0

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: Self.space)
            .background(GeometryReader { g in Color.clear.onAppear { viewport = g.size.height }.onChange(of: g.size.height) { viewport = $0 } })
            .onPreferenceChange(GrainProbe.Key.self) { v in
                guard active, v.count == 2 else { return }
                if rest == nil { rest = v[0] }
                router.scrolled(to: (rest ?? v[0]) - v[0], end: v[1] - viewport)
            }
    }
}

/// En fond d'une partie qui peut grandir : si elle grandit plus haut que ce qu'on lit, le défilement avance d'autant et rien ne bouge sous les yeux.
/// Tout en haut de la page, elle grandit à vue. SwiftUI n'a pas d'équivalent avant iOS 17.
struct ScrollKeeper: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { let v = Probe(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ view: Probe, context: Context) {}
    final class Probe: UIView {
        private var last = 0.0
        override func layoutSubviews() {
            super.layoutSubviews()
            let grown = bounds.height - last
            defer { last = bounds.height }
            guard last > 0, grown != 0, let scroll = sequence(first: self as UIView, next: \.superview).first(where: { $0 is UIScrollView }) as? UIScrollView else { return }
            let top = -scroll.adjustedContentInset.top
            guard scroll.contentOffset.y > top + 1, convert(bounds, to: scroll).minY < scroll.contentOffset.y - top else { return }
            scroll.contentOffset.y = max(top, scroll.contentOffset.y + grown)
        }
    }
}

/// Une commande sous laquelle le grain ne reste pas : à l'arrêt, il monte au-dessus d'elle (Dock.settle). Lu une fois la page posée, jamais pendant le défilement.
struct GrainAside: UIViewRepresentable {
    final class Probe: UIView { var tab: AppTab? }
    private static let known = NSHashTable<Probe>.weakObjects()
    @Environment(\.shellTab) private var tab
    func makeUIView(context: Context) -> Probe { let v = Probe(); v.isUserInteractionEnabled = false; Self.known.add(v); return v }
    func updateUIView(_ v: Probe, context: Context) { v.tab = tab }
    /// Leurs cadres dans la fenêtre, sur l'onglet montré.
    static func frames(on tab: AppTab) -> [CGRect] { known.allObjects.filter { $0.window != nil && $0.tab == tab }.map { $0.convert($0.bounds, to: nil) } }
}
extension View { func grainAside() -> some View { background(GrainAside().accessibilityHidden(true)) } }
