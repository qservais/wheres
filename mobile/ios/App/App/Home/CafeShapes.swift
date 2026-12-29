import SwiftUI

// Les gabarits du catalogue : la couverture d'un quartier, puis des cafés posés comme des coupures, jamais en grille. Les cotes et le rythme sont dans
// Shared/FeedShape.swift ; ici, on dessine. En très grand texte, une seule colonne, rien ne se chevauche et rien ne penche.

// MARK: Toucher un café

/// Toute la pièce est le bouton, et VoiceOver l'entend d'une phrase : nom, quartier, distinction, état.
struct CafeDoor<Label: View>: View {
    let cafe: Cafe
    let status: OpenStatus
    @ViewBuilder let label: Label
    @Environment(\.photoFlight) private var flight

    var body: some View {
        door.buttonStyle(PressStyle())
            .simultaneousGesture(TapGesture().onEnded { Perf.mark("tap \(cafe.slug)") })
            .accessibilityElement(children: .ignore).accessibilityLabel(phrase).accessibilityAddTraits(.isButton)
            .accessibilityInputLabels([cafe.shortName])
    }
    /// Sans vol à préparer (feuille, ancienne app), le lien du système.
    @ViewBuilder private var door: some View {
        if let flight {
            Button { flight.open(cafe.route) { AppRouter.shared.nav.push(.cafe(cafe.route)) } } label: { label }
        } else {
            NavigationLink(value: Screen.cafe(cafe.route)) { label }
        }
    }
    private var phrase: String {
        let mark = PhotoMark.first(of: cafe.badges).map { $0 == .new ? "Nouveau dans le guide" : $0.label }
        let parts = [cafe.shortName, cafe.branch, cafe.quartier, cafe.twinStreet, mark, status.spoken]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension Cafe {
    /// Le format de sa photo, décidé avant l'image ; le même jusqu'au prochain rangement de la liste.
    var shape: CGFloat { PhotoShapes.frame(for: photo?.sizes(640).url) }
}

// MARK: Un café posé

/// La photo coupée, son nom qui en mord le pied, et son état. `right` : contre le bord droit de l'écran, le nom déborde alors vers l'intérieur.
struct CafePiece: View {
    enum Role { case cover, neighbour, wide, big, small, solo, column }
    let cafe: Cafe
    let status: OpenStatus
    let place: String
    let role: Role
    var right = false

    private var mark: PhotoMark? { PhotoMark.first(of: cafe.badges) }

    var body: some View {
        CafeDoor(cafe: cafe, status: status) {
            VStack(alignment: .leading, spacing: 0) {
                photo
                NameTag(cafe.shortName, size: name).padding(.top, role == .column ? T.s2 : -bite).padding(.leading, nudge).padding(.trailing, right ? T.s2 : 0)
                aside.padding(.top, 5)
                words.padding(.top, 5).padding(.leading, role == .column ? 0 : right ? T.s1 : T.s4).padding(.trailing, role == .neighbour ? 0 : T.s2) // sa colonne est comptée au point près
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
    }

    private var photo: some View {
        PrintedPhoto(cafe.photo, key: cafe.slug, width: role == .cover || role == .column ? 1080 : 640, ratio: ratio, framing: .card(mark, key: cafe.slug))
            .source(of: cafe.route)
            .photoTag(role == .neighbour ? nil : mark, alignment: right || role == .column ? .topLeading : .topTrailing) // 118 pt : l'étiquette couvrirait la photo
    }
    private var ratio: CGFloat {
        switch role {
        case .column: PhotoFrame.square // très grand texte : en 4:5, elle remplissait l'écran et le nom passait sous la barre
        case .cover: FeedShape.frame(cafe.shape, in: .cover)
        case .wide, .solo: FeedShape.frame(cafe.shape, in: .wide)
        case .neighbour, .big, .small: FeedShape.frame(cafe.shape, in: .pair)
        }
    }
    private var name: CGFloat { switch role { case .cover: 32; case .solo, .column: 26; case .wide: 24; case .big: 22; case .small: 17; case .neighbour: 15 } }
    /// Ce que l'étiquette prend sur la photo : 14 pour la plus petite, 26 pour la plus grande.
    private var bite: CGFloat { min(26, 4 + name * 0.7) }
    private var nudge: CGFloat {
        if role == .column { return 0 }
        if !right { return T.s4 }
        switch role { case .wide, .cover, .solo: return -28; default: return -12 }
    }

    /// Le petit voisin n'a pas la place d'une étiquette sur sa photo : sa distinction s'écrit à la main, dessous.
    @ViewBuilder private var aside: some View {
        if role == .neighbour, let mark {
            Text(mark.label).font(Annotation.font()).foregroundStyle(T.tomateText).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, right ? T.s1 : T.s4).padding(.trailing, T.s2)
        }
    }

    /// L'état seul, en un mot ou deux.
    private var brief: OpenStatus {
        var s = status
        s.lead = status.isOpen ? "Ouvert" : status.state == .unsure ? "À confirmer" : "Fermé"; s.rest = nil
        return s
    }
    @ViewBuilder private var words: some View {
        if role == .neighbour, !status.saved { // colonne étroite : le même signe, puis l'heure dessous, au bord ; VoiceOver dit la phrase entière
            VStack(alignment: .leading, spacing: 2) {
                OpenLine(status: brief, font: .footnote)
                if let rest = status.rest { Text(rest.replacingOccurrences(of: "à ", with: "à\u{00A0}")).font(.footnote).foregroundStyle(T.cobalt).multilineTextAlignment(.leading) }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                OpenLine(status: status, font: role == .small || role == .neighbour ? .footnote : .subheadline, stacked: true)
                if !place.isEmpty { WhereLine(place: place).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Un gabarit

/// Un ou deux cafés à leur place dans la largeur. Une colonne en très grand texte.
struct CafePage: View {
    let page: FeedShape.Page
    let now: Date
    let place: (Cafe) -> String
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: T.s6) { ForEach(page.cafes, id: \.id) { piece($0, .column, false) } }.padding(.horizontal, T.s4)
        } else {
            CafeSpread(page: page) { ForEach(Array(page.cafes.enumerated()), id: \.element.id) { n, cafe in seated(cafe, n) } }
        }
    }
    private func seated(_ cafe: Cafe, _ n: Int) -> some View {
        switch page.block {
        case .cover: piece(cafe, n == 0 ? .cover : .neighbour, n == 0 ? page.right : !page.right)
        case .landscape: piece(cafe, .wide, page.right)
        case .solo: piece(cafe, .solo, page.right)
        case .duo(_, _, let bigFirst): piece(cafe, (n == 0) == bigFirst ? .big : .small, n == 1)
        }
    }
    private func piece(_ cafe: Cafe, _ role: CafePiece.Role, _ right: Bool) -> CafePiece {
        CafePiece(cafe: cafe, status: cafe.status(at: now), place: place(cafe), role: role, right: right)
    }
}

/// Chaque pièce contre son bord, à sa part de la largeur, plus ou moins bas. Une seule passe : ni lecture de l'écran, ni saut.
private struct CafeSpread: Layout {
    let page: FeedShape.Page
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 393
        var tall: CGFloat = 0
        for (view, piece) in zip(subviews, FeedShape.pieces(page, width: width)) {
            let size = view.sizeThatFits(ProposedViewSize(width: piece.share * width, height: nil))
            tall = max(tall, piece.drop + size.height)
        }
        return CGSize(width: width, height: tall)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, piece) in zip(subviews, FeedShape.pieces(page, width: b.width)) {
            let wide = piece.share * b.width, x = piece.right ? b.maxX - wide : b.minX
            view.place(at: CGPoint(x: x, y: b.minY + piece.drop), proposal: ProposedViewSize(width: wide, height: nil))
        }
    }
}

// MARK: La couverture d'un quartier

/// Un quartier s'ouvre sur un aplat : son nom, combien y sont ouverts, son sticker à cheval sur la couture, et ses deux premiers cafés posés dessus.
/// L'en-tête mène à ses cafés.
struct QuartierCover: View {
    struct Opening { let name: String, count: Int, open: Int, tone: Tone }
    let opening: Opening
    let page: FeedShape.Page
    let now: Date
    let saved: Bool
    /// Le dessin de son sticker, s'il est connu. Sans lui, le nom prend toute la largeur.
    let art: String?
    let place: (Cafe) -> String
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .title2) private var usual: CGFloat = 28
    @ScaledMetric(relativeTo: .title2) private var large: CGFloat = 34

    /// L'aplat descend de 182 sous l'en-tête : les photos commencent dessus et finissent sur le papier.
    private static let below: CGFloat = 182, sticker: CGFloat = 134
    private var stuck: String? { size.isAccessibilitySize ? nil : art }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Screen.list(ListFilter(quartier: opening.name))) { head }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .ignore).accessibilityLabel("\(opening.name), \(count)")
                .accessibilityAddTraits([.isHeader, .isButton]).accessibilityHint("Affiche les cafés du quartier").accessibilityInputLabels([opening.name])
                .background { opening.tone.ground.padding(.bottom, -Self.below) }
            CafePage(page: page, now: now, place: place)
        }
        .overlay(alignment: .topTrailing) {
            if let stuck {
                StickerView(art: stuck, id: opening.name, side: Self.sticker).modifier(StuckOnce(id: opening.name))
                    .padding(.trailing, 6).offset(y: -18).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .padding(.top, T.s5) // le sticker dépasse la couture : sa place est dans la rangée, qui se range avec elle
    }

    private var count: String { Opens.among(opening.count, opening.open, saved: saved) }
    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            PosterFit(opening.name.replacingOccurrences(of: " / ", with: "\n"), tone: opening.tone, cap: stuck == nil ? large : usual, slams: false)
            HStack(spacing: T.s1) {
                Text(count).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                KitIcon(.chevronRight, size: 16, relativeTo: .subheadline)
            }
            .foregroundStyle(opening.tone.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, T.s4).padding(.trailing, stuck == nil ? T.s4 : Self.sticker + T.s3).padding(.top, 18).padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading).contentShape(Rectangle())
    }
}

/// Le sticker se colle la première fois qu'on voit son quartier, puis il est là. Animations réduites : déjà collé.
private struct StuckOnce: ViewModifier {
    @MainActor private static var done: Set<String> = []
    let id: String
    @State private var p: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @MainActor init(id: String) { self.id = id; _p = State(initialValue: Self.done.contains(id) ? 1 : 0) }

    func body(content: Content) -> some View {
        content.modifier(Press(p: still ? 1 : p)).onSight(0.6) { seen in
            guard seen, p == 0 else { return }
            Self.done.insert(id)
            withAnimation(still ? nil : Motion.land) { p = 1 }
        }
    }
    /// Il arrive de plus près et de travers ; opaque dès la première image.
    private struct Press: ViewModifier, Animatable {
        var p: Double
        var animatableData: Double { get { p } set { p = newValue } }
        func body(content: Content) -> some View {
            content.scaleEffect(1 + 0.24 * CGFloat(1 - p)).rotationEffect(.degrees(16 * (1 - p))).opacity(p > 0 ? 1 : 0)
        }
    }
}

/// Les stickers des quartiers, tels que le guide de la ville les donne (`GET /api/cities/…`, celui de l'écran Ville). Le site montre les mêmes à tout le
/// monde : aucun n'est un secret. Une copie reste sur le téléphone.
@MainActor final class QuartierArts: ObservableObject {
    static let shared = QuartierArts()
    /// Par nom de quartier.
    @Published private(set) var art: [String: String] = [:]
    private let shelf = Shelf<CityGuide>()
    private init() {
        shelf.$value.compactMap { $0 }.map { guide in
            let known = guide.pages(.quartier).compactMap { page in page.sticker.map { (page.label, $0) } }
            return Dictionary(known, uniquingKeysWith: { first, _ in first })
        }
        .removeDuplicates().assign(to: &$art)
    }
    /// Une fois par lancement ; de nouveau si le site n'a pas répondu.
    func load() async {
        guard shelf.state != .ready || shelf.old else { return }
        await shelf.load("api/cities/\(API.city).json")
    }
}

// MARK: La même liste, pas encore là

/// La première ouverture, sans liste gardée : l'aplat, et les découpes vides à leur place.
struct FeedPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: T.s3) { EmptyLine(width: 200, height: 26, tone: .praline); EmptyLine(width: 130, tone: .praline) }
                .padding(.leading, T.s4).padding(.top, T.s5).frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
                .background { Tone.praline.ground.padding(.bottom, -182) }
            HStack(alignment: .top, spacing: 13) {
                cutout(0).layoutPriority(1)
                cutout(1).frame(width: 118).padding(.top, 120)
            }
        }
        .padding(.top, T.s5)
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement des cafés")
    }
    private func cutout(_ n: Int) -> some View {
        Scissors(cut: n).fill(T.paperLo)
            .overlay { Scissors(cut: n).stroke(T.cobalt.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [6, 5])) } // les pointillés d'EmptySlot, à la coupe des ciseaux
            .aspectRatio(PhotoFrame.portrait, contentMode: .fit)
    }
}
