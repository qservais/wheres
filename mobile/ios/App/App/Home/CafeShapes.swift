import SwiftUI

// Les gabarits du catalogue : la couverture d'un quartier, puis des cafés posés comme des coupures, jamais en grille. Les cotes et le rythme sont dans
// Shared/FeedShape.swift ; ici, on dessine. En très grand texte, une seule colonne, rien ne se chevauche et rien ne penche.

// MARK: Toucher un café

/// Toute la pièce est le bouton, et VoiceOver l'entend d'une phrase : nom, quartier, distinction, état.
struct CafeDoor<Label: View>: View {
    let cafe: Cafe
    let status: OpenStatus
    /// Au moment d'ouvrir la fiche.
    var opened: () -> Void = {}
    @ViewBuilder let label: Label
    @Environment(\.photoFlight) private var flight

    var body: some View {
        door.buttonStyle(CardPress())
            .simultaneousGesture(TapGesture().onEnded { Perf.mark("tap \(cafe.slug)") })
            .accessibilityElement(children: .ignore).accessibilityLabel(phrase).accessibilityAddTraits(.isButton)
            .accessibilityInputLabels([cafe.shortName])
    }
    /// Sans vol à préparer (feuille, ancienne app), le lien du système.
    @ViewBuilder private var door: some View {
        if let flight {
            Button { opened(); flight.open(cafe.route) { AppRouter.shared.nav.push(.cafe(cafe.route)) } } label: { label }
        } else {
            NavigationLink(value: Screen.cafe(cafe.route)) { label }.simultaneousGesture(TapGesture().onEnded(opened))
        }
    }
    private var phrase: String {
        let mark = PhotoMark.first(of: cafe.badges).map { $0 == .new ? "Nouveau dans le guide" : $0.label }
        let parts = [cafe.shortName, cafe.branch, cafe.quartier, cafe.twinStreet, mark, status.spoken]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Une coupure sous le doigt (M19) : la pièce se resserre à peine, bords nets, et sa photo descend sur son ombre (`photoPressed`). Rien ne s'estompe,
/// rien ne vibre : on navigue. Relâchée ou reprise par le défilement, elle remonte d'où elle est. Animations réduites : l'opacité de `PressStyle`, sans déplacement.
struct CardPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .environment(\.photoPressed, configuration.isPressed && !still)
            .opacity(configuration.isPressed && still ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !still ? 0.985 : 1)
            .animation(Motion.touch, value: configuration.isPressed)
    }
}

extension Cafe {
    /// Le format de sa photo, décidé avant l'image ; le même jusqu'au prochain rangement de la liste.
    var shape: CGFloat { PhotoShapes.frame(for: photo?.sizes(640).url) }
}

// MARK: Un café posé

/// La photo coupée, son nom qui en mord le pied, et son état. `right` : contre le bord droit de l'écran, le nom déborde alors vers l'intérieur.
struct CafePiece: View {
    /// `cover` : la couverture seule. `lead` et `neighbour` : la couverture et le café suivant, posés ensemble.
    enum Role { case cover, lead, neighbour, wide, big, small, solo, column }
    let cafe: Cafe
    let status: OpenStatus
    let place: String
    let role: Role
    var right = false
    /// « Nouveau ! » ne s'affiche pas ici : un voisin le porte déjà. Le cadre de la photo et la phrase de VoiceOver, eux, ne changent pas.
    var hushed = false

    private var mark: PhotoMark? { PhotoMark.first(of: cafe.badges) }
    private var tag: PhotoMark? { hushed && mark == .new ? nil : mark }

    var body: some View {
        CafeDoor(cafe: cafe, status: status) {
            Group {
                if let ceiling { // la paire d'ouverture : la photo cède de la hauteur au texte, jamais l'inverse
                    PieceFit(ratio: ratio, flat: CoverPair.flat, bite: bite, per: ceiling.per, less: ceiling.less) { photo(nil); below }
                } else {
                    VStack(alignment: .leading, spacing: 0) { photo(ratio); below.padding(.top, role == .column ? T.s2 : -bite) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
    }

    /// Le nom, la rue s'il a un homonyme, puis son état.
    private var below: some View {
        VStack(alignment: .leading, spacing: 0) {
            NameTag(cafe.shortName, size: name).padding(.leading, nudge).padding(.trailing, right ? T.s2 : 0)
            Group {
                if let twin {
                    Text(twin).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5)
                }
                words.padding(.top, 5)
            }
            .padding(.leading, role == .column ? 0 : right ? T.s1 : T.s4).padding(.trailing, T.s2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `ratio` nil : la photo prend la hauteur que `PieceFit` lui laisse ; son point focal reste le sien.
    private func photo(_ ratio: CGFloat?) -> some View {
        PrintedPhoto(cafe.photo, key: cafe.slug, width: role == .cover || role == .lead || role == .column ? 1080 : 640, ratio: ratio, framing: .card(mark, key: cafe.slug))
            .source(of: cafe.route)
            .photoTag(tag, alignment: right || role == .column ? .topLeading : .topTrailing)
    }
    private var ratio: CGFloat {
        switch role {
        case .column: PhotoFrame.square // très grand texte : en 4:5, elle remplissait l'écran et le nom passait sous la barre
        case .cover, .lead: FeedShape.frame(cafe.shape, in: .cover)
        case .wide, .solo: FeedShape.frame(cafe.shape, in: .wide)
        case .neighbour, .big, .small: FeedShape.frame(cafe.shape, in: .pair)
        }
    }
    /// Le plus haut que la pièce peut être, texte compris : `per` fois sa largeur, moins `less`. La paire finit ainsi à la même hauteur.
    private var ceiling: (per: CGFloat, less: CGFloat)? {
        switch role {
        case .lead: return (per: tall / CoverPair.lead, less: 0)
        case .neighbour: return (per: tall / CoverPair.neighbour, less: CoverPair.drop)
        default: return nil
        }
    }
    /// La hauteur de la paire, pour cet écran : sous la tête du catalogue, noms, états et distances finissent au-dessus du tampon de la barre.
    private var tall: CGFloat { FeedShape.coverTall(screen: UIScreen.main.bounds.size) }
    /// Dans la paire, deux tailles voisines : le second café est un café, pas une légende du premier.
    private var name: CGFloat { switch role { case .cover: 32; case .lead: 28; case .solo, .column: 26; case .wide: 24; case .big: 22; case .neighbour: 20; case .small: 17 } }
    /// Ce que l'étiquette prend sur la photo : 16 pour la plus petite, 26 pour la plus grande.
    private var bite: CGFloat { min(26, 4 + name * 0.7) }
    private var nudge: CGFloat {
        if role == .column { return 0 }
        if !right { return T.s4 }
        switch role { case .wide, .cover, .solo: return -28; case .lead, .neighbour: return -8; default: return -12 } // la paire se touche presque : le nom ne passe pas sur le voisin
    }

    /// Deux cafés du même nom : la rue, ou l'adresse dite dans le nom, juste sous l'étiquette.
    private var twin: String? { Cafe.twinLine(cafe.branch ?? cafe.twinStreet) }
    /// Le lieu, sans ce que `twin` dit déjà.
    private var spot: String {
        guard let said = cafe.branch ?? cafe.twinStreet else { return place }
        return place.components(separatedBy: "\u{00A0}· ").filter { $0 != said }.joined(separator: "\u{00A0}· ")
    }

    private var narrow: Bool { role == .neighbour }
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Colonne étroite : l'état reste d'un trait, un cran plus petit s'il le faut ; l'heure ne passe dessous qu'en dernier recours.
            OpenLine(status: status, font: role == .small ? .footnote : .subheadline, stacked: true, tight: narrow ? .footnote : nil)
            if !spot.isEmpty { WhereLine(place: spot).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// La couverture d'un quartier et le café suivant : leurs parts de la largeur, et la hauteur que la paire ne dépasse pas, texte compris.
/// Le second prend 40 % : assez pour sa photo, son étiquette et un nom lisible à côté du premier.
enum CoverPair {
    static let lead = FeedShape.coverLead, neighbour = FeedShape.coverNeighbour
    /// Ce dont le second descend : il commence sur l'aplat, plus bas que le premier.
    static let drop = FeedShape.coverDrop
    /// Le cadre le plus plat qu'une photo accepte pour y tenir (celui d'un duo, `FeedShape.frame`).
    static let flat: CGFloat = 1.05
}

/// La photo, puis le texte qui en mord le pied. La photo garde son cadre tant que la pièce tient sous son plafond ; sinon elle raccourcit,
/// jusqu'à `flat` au plus. Une seule passe : le texte est mesuré, la photo prend le reste.
private struct PieceFit: Layout {
    let ratio: CGFloat, flat: CGFloat, bite: CGFloat, per: CGFloat, less: CGFloat

    private func heights(_ width: CGFloat, _ subviews: Subviews) -> (photo: CGFloat, text: CGFloat) {
        let text = subviews.count > 1 ? subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height : 0
        let own = width / max(ratio, 0.1), room = per * width - less - (text - bite)
        return (min(own, max(room, width / flat)), text)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let asked = proposal.width ?? 200, width = asked.isFinite ? asked : 200
        let h = heights(width, subviews)
        return CGSize(width: width, height: h.photo + max(0, h.text - bite))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count > 1 else { return }
        let h = heights(b.width, subviews)
        subviews[0].place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: h.photo))
        subviews[1].place(at: CGPoint(x: b.minX, y: b.minY + h.photo - bite), proposal: ProposedViewSize(width: b.width, height: nil))
    }
}

// MARK: Un gabarit

/// Un ou deux cafés à leur place dans la largeur. Une colonne en très grand texte.
struct CafePage: View {
    let page: FeedShape.Page
    let now: Date
    let place: (Cafe) -> String
    /// Le seul café qui porte « Nouveau ! » sur cette page d'écran (la sélection de l'Accueil : presque tous le sont, l'étiquette ne distinguait plus
    /// rien). `.each` : chacun la sienne, sauf deux voisins d'un même gabarit, où seul le premier la garde.
    enum NewTag { case each, only(String?) }
    var fresh = NewTag.each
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
        case .cover(let all): piece(cafe, n > 0 ? .neighbour : all.count > 1 ? .lead : .cover, n == 0 ? page.right : !page.right)
        case .landscape: piece(cafe, .wide, page.right)
        case .solo: piece(cafe, .solo, page.right)
        case .duo(_, _, let bigFirst): piece(cafe, (n == 0) == bigFirst ? .big : .small, n == 1)
        }
    }
    private func piece(_ cafe: Cafe, _ role: CafePiece.Role, _ right: Bool) -> CafePiece {
        CafePiece(cafe: cafe, status: cafe.status(at: now), place: place(cafe), role: role, right: right, hushed: hushed(cafe))
    }
    private func hushed(_ cafe: Cafe) -> Bool {
        if case .only(let id) = fresh { return cafe.id != id }
        guard let first = page.cafes.first, first.id != cafe.id else { return false }
        return PhotoMark.first(of: first.badges) == .new
    }
}

/// Chaque pièce contre son bord, à sa part de la largeur, plus ou moins bas. Une seule passe : ni lecture de l'écran, ni saut.
private struct CafeSpread: Layout {
    let page: FeedShape.Page
    private func pieces(_ width: CGFloat) -> [FeedShape.Piece] { FeedShape.pieces(page, width: width) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 393
        var tall: CGFloat = 0
        for (view, piece) in zip(subviews, pieces(width)) {
            let size = view.sizeThatFits(ProposedViewSize(width: piece.share * width, height: nil))
            tall = max(tall, piece.drop + size.height)
        }
        return CGSize(width: width, height: tall)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, piece) in zip(subviews, pieces(b.width)) {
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

    /// L'aplat descend de 182 sous l'en-tête : les photos commencent dessus et finissent sur le papier (la plus courte fait 56 + 143 pt à 375).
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
            // Très grand texte : un compte par ligne, sans virgule en fin de ligne, et le chevron au pied de la dernière.
            HStack(alignment: size.isAccessibilitySize ? .lastTextBaseline : .center, spacing: T.s1) {
                Text(size.isAccessibilitySize ? count.replacingOccurrences(of: ", ", with: "\n") : count).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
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
    private var city = ""
    /// Une fois par lancement et par ville ; de nouveau si le site n'a pas répondu. Deux villes ont chacune leur « Centre » : rien ne passe de l'une à l'autre.
    func load() async {
        if city != API.city { city = API.city; shelf.clear(); art = [:] }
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
            HStack(alignment: .top, spacing: 10) { // la paire d'ouverture, à ses cotes (`CoverPair`)
                cutout(0).layoutPriority(1)
                cutout(1).frame(width: 150).padding(.top, CoverPair.drop)
            }
        }
        .padding(.top, T.s5)
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement des cafés")
    }
    private func cutout(_ n: Int) -> some View {
        Scissors(cut: n).fill(T.paperLo)
            .overlay { Scissors(cut: n).stroke(T.cobalt.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [6, 5])) } // les pointillés d'EmptySlot, à la coupe des ciseaux
            .aspectRatio(PhotoFrame.portrait, contentMode: .fit)
    }
}
