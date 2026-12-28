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
