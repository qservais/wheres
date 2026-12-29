import SwiftUI

/// Les cafés, mis en page. Par quartier : une couverture, puis des gabarits qui changent de bord. Sans quartier : les mêmes gabarits, sans aplat.
/// `results` : ce qu'on a cherché se lit d'une traite, une ligne par café. À poser dans une LazyVStack.
struct CafeFeed: View {
    let items: [Feed.Item]
    let now: Date
    @ObservedObject var store: ExploreStore
    let rows: RowTracker
    /// Dire le quartier sur chaque carte : inutile sous son titre.
    let named: Bool
    var results = false
    @ObservedObject private var stickers = QuartierArts.shared
    @Environment(\.accessibilityReduceMotion) private var still

    /// Une rangée de la pile. Son repère est celui de `Feed.Item` : le quartier, ou le café qui l'ouvre.
    struct Row: Identifiable {
        enum Kind { case cover(QuartierCover.Opening, FeedShape.Page), page(FeedShape.Page), result(Cafe) }
        let id: String, kind: Kind
        var cafes: [Cafe] { switch kind { case .cover(_, let page), .page(let page): page.cafes; case .result(let cafe): [cafe] } }
    }

    init(items: [Feed.Item], now: Date, store: ExploreStore, rows: RowTracker, named: Bool, results: Bool = false) {
        self.items = items; self.now = now; self.store = store; self.rows = rows; self.named = named; self.results = results
    }

    var body: some View {
        ForEach(Self.lay(items, results: results)) { row in
            line(row).background(RowMark(id: row.id, rows: rows)).id(row.id)
        }
    }

    @ViewBuilder private func line(_ row: Row) -> some View {
        switch row.kind {
        case .cover(let opening, let page):
            QuartierCover(opening: opening, page: page, now: now, saved: store.staleSince != nil, art: stickers.art[opening.name], place: place).padding(.bottom, Self.air).transition(.identity)
        case .page(let page): CafePage(page: page, now: now, place: place).padding(.bottom, Self.air).transition(.identity) // jamais le fondu du système
        case .result(let cafe): result(cafe).transition(still ? .identity : .unveil(.top))
        }
    }
    private static let air: CGFloat = 34

    private func result(_ cafe: Cafe) -> some View {
        let status = cafe.status(at: now)
        return CafeDoor(cafe: cafe, status: status) {
            CafeRow(cafe: cafe, status: status, distance: store.distance(to: cafe), zoom: true, chevron: false, large: true)
                .overlay(alignment: .bottom) { PaperEdge().padding(.horizontal, T.s4) }
        }
    }

    private func place(_ cafe: Cafe) -> String {
        let parts = [named ? cafe.quartier : nil, cafe.branch ?? cafe.twinStreet, store.distance(to: cafe)]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\u{00A0}· ")
    }

    /// Les rangées, dans l'ordre reçu. Un quartier prend l'aplat suivant, et sa couverture change de bord.
    @MainActor static func lay(_ items: [Feed.Item], results: Bool = false) -> [Row] {
        var parts: [(title: (name: String, count: Int, open: Int)?, cafes: [Cafe])] = []
        for item in items {
            switch item {
            case .title(let name, let count, let open): parts.append(((name, count, open), []))
            case .lead(let cafe): add([cafe])
            case .row(let cafes): add(cafes)
            }
        }
        func add(_ cafes: [Cafe]) { if parts.isEmpty { parts.append((nil, cafes)) } else { parts[parts.count - 1].cafes += cafes } }
        if results { return parts.flatMap(\.cafes).map { Row(id: $0.id, kind: .result($0)) } }

        let grounds: [Tone] = [.praline, .miel, .cobalt]
        return parts.enumerated().flatMap { n, part -> [Row] in
            let pages = FeedShape.pages(part.cafes, right: n % 2 == 1, ratio: \.shape)
            let plain = pages.map { Row(id: $0.id, kind: .page($0)) }
            guard let title = part.title, let first = pages.first else { return plain }
            let opening = QuartierCover.Opening(name: title.name, count: title.count, open: title.open, tone: grounds[n % 3])
            return [Row(id: "q:" + title.name, kind: .cover(opening, first))] + plain.dropFirst()
        }
    }
}
