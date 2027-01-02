import SwiftUI

/// À visiter : la feuille de route de ce que j'ai gardé. Ouverts d'abord, la distance si la position est déjà permise. Retirer s'annule sur place.
struct ToVisitView: View {
    @ObservedObject var model: MeModel
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @State private var openOnly = false
    /// L'ordre se fixe à l'ouverture : un café ne bouge pas sous le doigt parce que l'heure tourne.
    @State private var sortedAt = Clock.now()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        MeStage(screen: .toVisit, title: "À visiter", value: model.favoris, tone: .praline, model: model) { guest } head: { mine in
            if let mine {
                if mine.toVisit.isEmpty { empty(mine) } else { TimelineView(.everyMinute) { tick in RouteHead(sorted: sorted(mine), now: Clock.now(tick.date), saved: store.staleSince != nil, openOnly: openOnly, toggle: { set { openOnly.toggle() } }) } }
            } else { Affiche(tone: .praline, title: "À visiter", pose: .explore, side: 104, cap: 54) { EmptyLine(width: 170, tone: .praline) }.topTitle() }
        } content: { mine in
            if let mine {
                if !mine.toVisit.isEmpty { TimelineView(.everyMinute) { tick in sheet(sorted(mine), now: Clock.now(tick.date)) } }
            } else { RouteShape() }
        }
        .task { await store.refreshIfOld() }
        .onAppear { sortedAt = Clock.now() }
    }

    // MARK: Rien à montrer

    private var guest: some View {
        Horizon(title: "Garde tes\nprochaines\nadresses", text: "Touche le signet d’un café\u{00A0}: il t’attend ici, avec ses horaires. Il te faut un compte, sans mot de passe à retenir.", move: .lookout) {
            Button("Me connecter") { Haptic.action(); router.signIn(from: .toVisit) }.buttonStyle(ActStyle(main: true))
            Button("Explorer les cafés") { router.backToExplore() }.buttonStyle(ActStyle())
        }
    }
    private func empty(_ mine: Favoris) -> some View {
        let fresh = mine.visited.isEmpty
        return Horizon(title: fresh ? "Rien\nde prévu" : "Tout est visité.\nChapeau.", text: "Touche le signet d’un café\u{00A0}: il t’attend ici, avec ses horaires.", move: fresh ? .lookout : .celebrate) {
            Button { router.backToExplore() } label: { Label("Explorer les cafés", kit: .explore) }.buttonStyle(ActStyle(main: true))
        }
    }

    // MARK: La feuille de route

    private func sorted(_ mine: Favoris) -> Sorted {
        let all = mine.rows(store.cafes, now: sortedAt, meters: store.meters(to:))
        return Sorted(all: all, left: all.filter { !model.removed.contains($0.id) })
    }
    private func sheet(_ it: Sorted, now: Date) -> some View {
        let shown = openOnly ? it.all.filter { $0.opens(now) } : it.all.filter { !$0.closed }, gone = it.all.filter(\.closed)
        return VStack(alignment: .leading, spacing: T.s4) {
            if let since = store.staleSince, !store.refreshing { OfflineBanner(text: ExploreView.stale(since)) }
            if shown.isEmpty, openOnly {
                Text(store.staleSince == nil ? "Aucun n’est ouvert en ce moment." : "Aucun selon l’horaire enregistré.").font(.body).foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.vertical, T.s5)
            }
            if !shown.isEmpty {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { n, row in
                        VStack(spacing: 0) {
                            if n > 0 { RouteDots(from: n - 1) }
                            RouteStop(row: row, place: n, now: now, distance: row.cafe.flatMap(store.distance), removed: model.removed.contains(row.id), busy: model.busy.contains(row.id), keep: keep(row))
                        }
                    }
                }
            }
            if !gone.isEmpty { // on n'y ira plus : à part, avec une seule chose à faire
                MeGroup(title: "Fermés pour de bon") {
                    ForEach(gone) { row in GoneLine(row: row, removed: model.removed.contains(row.id), busy: model.busy.contains(row.id), keep: keep(row)) }
                }
                .padding(.horizontal, T.s4).padding(.top, T.s5)
            }
        }
        .padding(.top, T.s4).padding(.bottom, T.s6)
    }
    private func keep(_ row: Favoris.Row) -> (Bool) -> Void { { wanted in Task { await model.keep(row.item, wanted: wanted) } } }
    private func set(_ change: () -> Void) { still ? change() : withAnimation(Motion.change, change) }
}

/// Rien encore sur la feuille : le grain guette au bord de l'aplat, et une note au feutre lui parle, dans le blanc à sa gauche.
/// En très grand texte, la scène commune : la place va aux mots.
private struct Horizon<Acts: View>: View {
    let title, text: String
    let move: GrainMove
    @ViewBuilder let acts: Acts
    @State private var seen = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if size.isAccessibilitySize { SceneState(tone: .praline, title: title, text: text, pose: move.rest) { acts } } else {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: T.s4) {
                    PosterFit(title, tone: .praline, cap: 66).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4)
                    lookout
                }
                .padding(.top, 80).padding(.bottom, T.s4)
                .background { Tone.praline.ground.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(title))).ignoresSafeArea(edges: .top) }
                VStack(alignment: .leading, spacing: T.s4) {
                    Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: T.s3) { acts }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
            }
            .task { // après le titre : une chose à la fois
                try? await Task.sleep(nanoseconds: 700_000_000)
                if !Task.isCancelled { seen = true }
            }
        }
    }
    /// Sur un petit iPhone, l'action reste au-dessus de la barre.
    private var side: CGFloat { min(262, UIScreen.main.bounds.height * 0.28) }
    private var lookout: some View {
        HStack(alignment: .top, spacing: 0) {
            Annotation("Un bon café à garder\u{00A0}?", ink: T.espresso).frame(maxWidth: 140).padding(.top, side * 0.14)
            Spacer(minLength: 0)
            GrainPlayer(move, playing: seen).frame(width: side, height: side).layoutPriority(1)
        }
        .padding(.leading, T.s4).padding(.trailing, T.s1)
    }
}

/// Les cafés gardés, dans l'ordre de l'ouverture ; `left` : sans ceux qu'on vient de retirer.
private struct Sorted { let all, left: [Favoris.Row] }
private extension Favoris.Row { func opens(_ now: Date) -> Bool { cafe?.status(at: now).isOpen == true } }

/// Le titre, combien m'attendent, et la bascule « Ouverts ».
private struct RouteHead: View {
    let sorted: Sorted
    let now: Date
    let saved: Bool
    let openOnly: Bool
    let toggle: () -> Void
    var body: some View {
        let open = sorted.left.filter { $0.opens(now) }.count, waiting = sorted.left.filter { !$0.closed }.count
        Affiche(tone: .praline, title: "À visiter", pose: .explore, side: 104, cap: 54) {
            let label = saved ? Opens.chip(open, saved: true) : open == 0 ? "Ouverts" : "Ouverts · \(open)"
            SideBySide(alignment: .center) {
                FilterChip(label: label, on: openOnly, toggle: toggle).accessibilityLabel(Opens.spoken(open, saved: saved)).layoutPriority(1)
                Text(Favoris.title(waiting)).font(.subheadline.bold()).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true)
            }
        }
        .topTitle()
    }
}

/// Les trois places d'une photo sur la feuille : à fond perdu à gauche, coupée à droite, coupée à gauche. Puis on recommence.
@MainActor private struct RouteSpot {
    let width, height, edge, tilt: CGFloat
    let right: Bool
    /// Les mesures sont celles d'un écran de 393 ; plus étroit, la photo cède, jamais les mots.
    static let screen = UIScreen.main.bounds.width
    private static let scale = min(1.12, screen / 393)
    private static let all = [
        RouteSpot(width: 200, height: 236, edge: 0, tilt: 0, right: false),
        RouteSpot(width: 155, height: 188, edge: 16, tilt: 1.6, right: true),
        RouteSpot(width: 176, height: 200, edge: 14, tilt: -1.6, right: false)
    ]
    static func at(_ n: Int) -> RouteSpot { all[n % all.count] }
    var size: CGSize { CGSize(width: width * Self.scale, height: height * Self.scale) }
    /// Le milieu de la photo, dans la largeur de l'écran.
    var middle: CGFloat { right ? Self.screen - edge - size.width / 2 : edge + size.width / 2 }
}

/// Un pointillé d'une photo à la suivante, dans le blanc entre elles : il ne traverse aucun mot. Un décor, pas un itinéraire.
private struct RouteDots: View {
    let from: Int
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { Color.clear.frame(height: T.s6) } else {
            RouteCurve(start: RouteSpot.at(from).middle + (RouteSpot.at(from).right ? 0 : 40), end: RouteSpot.at(from + 1).middle)
                .stroke(T.cobalt, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.01, 10]))
                .frame(height: 52).padding(.vertical, T.s1).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
private struct RouteCurve: Shape {
    let start, end: CGFloat
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: start, y: r.minY + 4))
            p.addCurve(to: CGPoint(x: end, y: r.maxY - 2), control1: CGPoint(x: start, y: r.maxY + 6), control2: CGPoint(x: end, y: r.minY - 8))
        }
    }
}

/// Un café de la feuille : sa photo, son nom, son état, et deux gestes. Retiré, sa photo laisse sa place en pointillés, et rien ne saute.
private struct RouteStop: View {
    let row: Favoris.Row
    let place: Int
    let now: Date
    let distance: String?
    let removed: Bool
    let busy: Bool
    let keep: (Bool) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    @AccessibilityFocusState private var undo: Bool

    private var spot: RouteSpot { RouteSpot.at(place) }
    private var big: Bool { size.isAccessibilitySize }

    var body: some View {
        layout {
            if big || !spot.right { picture; words } else { words; picture }
        }
        .accessibilityElement(children: .contain)
        .animation(still ? nil : Motion.unveil, value: removed)
        .onChange(of: removed) { now in if now { Task { undo = true } } } // au retrait seulement : un café qui revient à l'écran ne reprend pas VoiceOver
    }
    private var layout: AnyLayout { big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s4)) : AnyLayout(HStackLayout(alignment: .top, spacing: T.s4)) }

    // MARK: La photo

    @ViewBuilder private var picture: some View {
        if big { art.frame(maxWidth: .infinity).aspectRatio(PhotoFrame.portrait, contentMode: .fit) } else {
            art.frame(width: spot.size.width, height: spot.size.height).rotationEffect(.degrees(spot.tilt))
                .padding(spot.right ? .trailing : .leading, spot.edge)
        }
    }
    private var art: some View {
        ZStack {
            if removed { EmptySlot(.rect) } else { photo.transition(still ? .identity : .unveil(.top)) }
        }
    }
    @ViewBuilder private var photo: some View {
        if let cafe = row.cafe {
            CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: big ? 1080 : 640, ratio: nil, framing: big || spot.tilt == 0 ? .edge : .scissors(for: cafe.slug)).source(of: cafe.route)
            }
            .accessibilityValue(distance ?? "").accessibilitySortPriority(1) // le café, puis ses deux gestes, même quand la photo est à droite
        } else { PhotoFallback(key: row.item.slug).accessibilityHidden(true) }
    }

    // MARK: Les mots

    private var words: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if removed { taken } else { known; acts }
        }
        .padding(.top, big ? 0 : T.s4).padding(big ? .horizontal : spot.right ? .leading : .trailing, T.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var taken: some View {
        Text("\(row.item.name) : retiré").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        Button("Annuler") { keep(true) }.buttonStyle(SmallAct()).disabled(busy).accessibilityLabel("Annuler, garder \(row.item.name)").accessibilityFocused($undo)
    }
    /// Les mots mènent aussi à la fiche ; VoiceOver les a déjà entendus sur la photo.
    @ViewBuilder private var known: some View {
        if let cafe = row.cafe {
            CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
                VStack(alignment: .leading, spacing: T.s1) {
                    PosterFit(cafe.shortName, cap: 46, slams: false).padding(.bottom, T.s1)
                    whereabouts(cafe).font(.subheadline.weight(.semibold))
                    OpenLine(status: cafe.status(at: now), stacked: true)
                }
                .foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityHidden(true)
        } else { // hors de la liste du guide : ce que le site en sait encore
            let away = !row.closed && row.item.citySlug != API.city // d'une autre ville du guide : sa fiche s'ouvre
            Button { AppRouter.shared.nav.push(.cafe(row.item.route)) } label: {
                VStack(alignment: .leading, spacing: T.s1) {
                    PosterFit(row.item.name, cap: big ? 48 : 34, slams: false)
                    Text(away ? "\(row.item.address), \(row.item.cityName)" : row.item.address).font(.subheadline).foregroundStyle(T.muted).multilineTextAlignment(.leading)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(PressStyle()).allowsHitTesting(away).accessibilityElement(children: .combine).accessibilityRemoveTraits(away ? [] : .isButton)
        }
    }
    /// Le lieu et la distance sur une ligne ; s'ils n'y tiennent pas, une ligne chacun, sans point qui pend au bout.
    @ViewBuilder private func whereabouts(_ cafe: Cafe) -> some View {
        let spot = [cafe.branch ?? cafe.quartier, cafe.twinStreet].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let parts = [spot, distance ?? ""].filter { !$0.isEmpty }
        if !parts.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text(parts.joined(separator: " · ")).lineLimit(1)
                Text(parts.joined(separator: "\n"))
            }
        }
    }
    private var acts: some View {
        HStack(spacing: T.s3) {
            Button { keep(false) } label: { KitIcon(.bookmarkFilled) }.buttonStyle(RoundAct(on: true)).disabled(busy).accessibilityLabel("Retirer \(row.item.name) de « À visiter »")
            if let cafe = row.cafe {
                Button { router.showOnMap(cafe) } label: { KitIcon(.map) }.buttonStyle(RoundAct()).accessibilityLabel("Voir \(row.item.name) sur la carte")
            }
        }
        .padding(.leading, T.cut)
    }
}

/// Un café fermé pour de bon : son nom, son adresse, et le retirer.
private struct GoneLine: View {
    let row: Favoris.Row
    let removed: Bool
    let busy: Bool
    let keep: (Bool) -> Void
    @AccessibilityFocusState private var undo: Bool
    var body: some View {
        SideBySide(alignment: .center) {
            if removed {
                Text("\(row.item.name) : retiré").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button("Annuler") { keep(true) }.buttonStyle(SmallAct()).disabled(busy).accessibilityLabel("Annuler, garder \(row.item.name)").accessibilityFocused($undo)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.item.name).font(.body.bold()).foregroundStyle(T.cobalt)
                    Text(row.item.address).font(.subheadline).foregroundStyle(T.muted)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                Button("Retirer") { keep(false) }.buttonStyle(SmallAct()).disabled(busy).accessibilityLabel("Retirer \(row.item.name) de « À visiter »")
            }
        }
        .padding(.vertical, T.s3).frame(minHeight: T.rowH).overlay(alignment: .bottom) { Hairline() }
        .onChange(of: removed) { now in if now { Task { undo = true } } }
    }
}

/// La feuille avant sa première réponse : les places des photos, en pointillés.
private struct RouteShape: View {
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s6) {
            ForEach(0..<(size.isAccessibilitySize ? 1 : 3), id: \.self) { n in
                let spot = RouteSpot.at(n)
                HStack(alignment: .top, spacing: T.s4) {
                    if spot.right { lines.padding(.leading, T.s4) }
                    EmptySlot(.rect).frame(width: spot.size.width, height: spot.size.height).padding(spot.right ? .trailing : .leading, max(spot.edge, 2))
                    if !spot.right { lines.padding(.trailing, T.s4) }
                }
            }
        }
        .padding(.top, T.s4).accessibilityElement(children: .ignore).accessibilityLabel("Chargement")
    }
    private var lines: some View {
        VStack(alignment: .leading, spacing: T.s3) { EmptyLine(width: 130, height: 26); EmptyLine(width: 110); EmptyLine(width: 140) }.padding(.top, T.s4).frame(maxWidth: .infinity, alignment: .leading)
    }
}
