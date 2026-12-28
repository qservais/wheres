import SwiftUI

/// Les cafés en images : un quartier s'ouvre sur une affiche (photo bord à bord, bandeau Cobalt, comme la fiche qu'elle annonce), puis deux par
/// rangée. À poser dans une LazyVStack.
struct CafeFeed: View {
    let items: [Feed.Item]
    let now: Date
    @ObservedObject var store: ExploreStore
    let rows: RowTracker
    /// Dire le quartier sur chaque carte : inutile sous son titre.
    let named: Bool
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ForEach(items) { item in
            Group {
                switch item {
                case .title(let quartier, let count, let open): QuartierTitle(name: quartier, count: count, open: open, first: item.id == items.first?.id)
                case .lead(let cafe): LeadCard(cafe: cafe, status: cafe.status(at: now), place: place(cafe, named: named)).padding(.bottom, T.s4)
                case .row(let cafes): row(cafes)
                }
            }
            .background(RowMark(id: item.id, rows: rows))
            .id(item.id)
        }
    }

    @ViewBuilder private func row(_ cafes: [Cafe]) -> some View {
        // Très grand texte : une carte par ligne, chacune sur toute la largeur.
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: T.s5)) : AnyLayout(Pair())
        layout { ForEach(cafes, id: \.id) { cafe in CafeTile(cafe: cafe, status: cafe.status(at: now), place: place(cafe, named: named)) } }
            .padding(.horizontal, T.s4).padding(.bottom, T.s5)
    }

    private func place(_ cafe: Cafe, named: Bool) -> String { [named ? cafe.quartier : nil, cafe.branch ?? (store.twins.contains(cafe.id) ? cafe.address : nil), store.distance(to: cafe)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// Une rangée : deux cartes de même largeur. Une carte seule garde cette largeur, centrée.
private struct Pair: Layout {
    private func half(_ width: CGFloat) -> CGFloat { max(0, (width - T.s3) / 2) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: half(width), height: nil)).height }.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = half(bounds.width), start = subviews.count == 1 ? bounds.midX - w / 2 : bounds.minX
        for (i, view) in subviews.enumerated() { view.place(at: CGPoint(x: start + CGFloat(i) * (w + T.s3), y: bounds.minY), proposal: ProposedViewSize(width: w, height: nil)) }
    }
}

/// Le quartier et ce qui y est ouvert ; il mène à ses cafés.
private struct QuartierTitle: View {
    let name: String
    let count: Int
    let open: Int
    /// Le premier suit les filtres de près : sa photo et son nom se voient sans défiler, même sur un petit écran.
    let first: Bool
    var body: some View {
        NavigationLink(value: Screen.list(ListFilter(quartier: name))) {
            HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                let said = Text((count == 1 ? "1 café" : "\(count) cafés") + (open == 0 ? "" : open == 1 ? ", 1 ouvert" : ", \(open) ouverts")).font(.footnote.weight(.semibold)).foregroundColor(T.muted)
                ViewThatFits(in: .horizontal) { // une ligne quand elle tient : les cafés montent d'autant
                    HStack(alignment: .firstTextBaseline, spacing: T.s2) { Text(name.poster).font(.section); said }.lineLimit(1)
                    VStack(alignment: .leading, spacing: 2) { PosterText(text: name, font: .section).multilineTextAlignment(.leading); said }
                }
                Spacer(minLength: T.s2)
                Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, T.s4).padding(.top, first ? T.s2 : T.s5).padding(.bottom, first ? T.s2 : T.s3)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).accessibilityHint("Affiche les cafés du quartier")
    }
}

private struct LeadCard: View {
    let cafe: Cafe
    let status: OpenStatus
    let place: String
    var body: some View {
        CafeLink(cafe: cafe, status: status) {
            VStack(alignment: .leading, spacing: 0) {
                CafePhoto(cafe: cafe, width: 1080, ratio: 2.15)
                VStack(alignment: .leading, spacing: T.s1) {
                    if !place.isEmpty { Text(place).font(.subheadline.weight(.semibold)).foregroundStyle(T.crema) }
                    Text(cafe.shortName.poster).font(.lead).foregroundStyle(T.crema).minimumScaleFactor(0.6).multilineTextAlignment(.leading)
                    OpenLine(status: status, onCobalt: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.cobalt)
            }
        }
    }
}

struct CafeTile: View {
    let cafe: Cafe
    let status: OpenStatus
    let place: String
    var body: some View {
        CafeLink(cafe: cafe, status: status) {
            VStack(alignment: .leading, spacing: T.s2) {
                CafePhoto(cafe: cafe, width: 640, ratio: 1.6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cafe.shortName).font(.headline).foregroundStyle(T.cobalt)
                    if !place.isEmpty { Text(place).font(.footnote).foregroundStyle(T.muted) }
                    OpenLine(status: status, font: .footnote, stacked: true).padding(.top, 2)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Toute la carte est le bouton, et VoiceOver l'entend d'une phrase : nom, quartier, état.
private struct CafeLink<Label: View>: View {
    let cafe: Cafe
    let status: OpenStatus
    private var twin: Bool { cafe.branch == nil && AppRouter.shared.store.twins.contains(cafe.id) }
    @ViewBuilder let label: Label
    var body: some View {
        NavigationLink(value: Screen.cafe(cafe.route)) { label }
            .buttonStyle(PressStyle())
            .simultaneousGesture(TapGesture().onEnded { Perf.mark("tap \(cafe.slug)") })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([cafe.shortName, cafe.branch, cafe.quartier, twin ? cafe.address : nil, status.spoken].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
    }
}

private struct CafePhoto: View {
    let cafe: Cafe
    let width: Int
    let ratio: CGFloat
    var body: some View {
        let photo = cafe.photo?.sizes(width)
        RemoteImage(url: photo?.url, others: photo?.others ?? []).aspectRatio(ratio, contentMode: .fit).modifier(PhotoSource(id: cafe.route))
    }
}

/// La première ouverture, sans liste gardée : la page a déjà sa forme.
struct FeedPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            Rectangle().frame(width: 220, height: 30).padding(.horizontal, T.s4).padding(.top, T.s5)
            Rectangle().aspectRatio(2.15, contentMode: .fit)
            HStack(spacing: T.s3) { ForEach(0..<2, id: \.self) { _ in Rectangle().aspectRatio(1.6, contentMode: .fit) } }.padding(.horizontal, T.s4)
        }
        .foregroundStyle(T.paperLo)
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement des cafés")
    }
}
