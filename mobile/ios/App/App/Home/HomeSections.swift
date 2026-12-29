import SwiftUI

// Les pages intérieures de l'Accueil : la sélection en photos coupées, les envies au tableau, les quartiers en plaques de rue, le mode d'emploi, la fin.

// MARK: À découvrir

/// La sélection. Chez un membre, elle s'ouvre sur la une : une adresse où il n'est pas encore passé, ouverte si possible, sa photo contre le bord,
/// son nom et son état à côté. Elle tient au-dessus de la barre dès l'ouverture, sur un écran court aussi. Les autres suivent en gabarits du catalogue.
struct HomePicks: View {
    @ObservedObject var store: ExploreStore
    let edition: HomeEdition
    let member: Bool
    let now: Date
    /// L'ordre montré, gardé : un café qui ferme pendant qu'on lit ne change pas la une. Il se refait quand la sélection change (journal lu, visite,
    /// liste relue) ou qu'on revient à elle.
    @State private var held: [String] = []
    @State private var seen = true
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let big = type.isAccessibilitySize, bind = big ? "\u{00A0}" : " " // très grand texte : « À » ne reste pas seul sur sa ligne
        let picks = shown, lead = member && !big ? picks.first : nil
        VStack(alignment: .leading, spacing: 34) { // l'écart du catalogue entre deux gabarits
            if lead == nil {
                TapedTitle("À\(bind)découvrir" + (member ? "" : "\nà\(bind)\(edition.city)"), size: .points(26)).padding(.horizontal, T.s4).padding(.bottom, T.s2 - 34) // la première photo commence sous le papier
                if let closed = edition.closed { closedNote(closed).padding(.top, T.s2).padding(.bottom, T.s4 - 34) }
            }
            if edition.total == 0 { if store.phase == .failed { failed } else { HomeComing() } } else {
                if let lead {
                    // Le papier du titre est dans la pièce, donc dans son bouton : VoiceOver garde son en-tête, juste avant.
                    Color.clear.frame(height: 1).padding(.bottom, -35).accessibilityElement().accessibilityLabel("À découvrir").accessibilityAddTraits(.isHeader)
                    HomeLead(cafe: lead, status: lead.status(at: now), place: place(lead)).id(lead.id).transition(still ? .identity : .unveil(.bottom))
                    if let closed = edition.closed { closedNote(closed).padding(.top, T.s3 - 34) }
                }
                ForEach(FeedShape.pages(lead == nil ? picks : Array(picks.dropFirst()), cover: lead == nil, right: lead != nil, ratio: \.shape), id: \.id) { // les gabarits du catalogue
                    CafePage(page: $0, now: now, place: { place($0) }, fresh: .only(fresh)).transition(still ? .identity : .unveil(.bottom)) // jamais le fondu du système
                }
                if !member { // chez un membre, l'action principale le dit déjà plus haut
                    Button(edition.all) { HomeDoor.catalogue() }.buttonStyle(ActStyle()).padding(.horizontal, T.s4)
                }
            }
        }
        .padding(.top, lead != nil ? (ShellView.short ? T.s4 : T.s5) : T.s6 + T.s3)
        .frame(maxWidth: 600, alignment: .leading) // sur un très large écran, une photo n'occupe pas tout le mur
        .frame(maxWidth: .infinity)
        .onSight(0) { seen = $0; if $0 { hold(moving: false) } }
        .onChange(of: edition.picks.map(\.id)) { _ in if seen { hold(moving: true) } }
    }

    /// La sélection range les nouveautés devant : « Nouveau ! » sur chaque photo ne disait plus rien. Une seule étiquette, sur la première.
    private var fresh: String? { shown.first { PhotoMark.first(of: $0.badges) == .new }?.id }
    /// La sélection, la une devant. Ce qui est gardé vaut tant que ce sont les mêmes cafés.
    /// Un café qui ferme avant qu'on y arrive ne passe pas devant un autre qui reste ouvert (FeedShape.reachable). Rangé une fois : `held` garde
    /// ensuite l'ordre, ni l'heure qui passe ni la position qui arrive ne changent la une sous les yeux.
    private var wanted: [Cafe] { FeedShape.front(edition.picks, left: { $0.closesIn(at: now) }, meters: { store.meters(to: $0) }) }
    private var shown: [Cafe] {
        let known = Dictionary(store.cafes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }), kept = held.compactMap { known[$0] }
        return kept.count == held.count && !kept.isEmpty ? kept : wanted
    }
    /// `moving` : la sélection vient de changer sous les yeux, la nouvelle une monte d'un bord net. Au retour sur la page, elle est posée.
    private func hold(moving: Bool) {
        let next = wanted.map(\.id)
        guard next != held else { return }
        if moving, !held.isEmpty, !still { withAnimation(Motion.unveil) { held = next } } else { held = next }
    }

    private func closedNote(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4)
    }
    private func place(_ cafe: Cafe) -> String {
        [cafe.quartier, cafe.branch ?? cafe.twinStreet, store.distance(to: cafe)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\u{00A0}· ")
    }
    private var failed: some View {
        StateMessage(title: "La liste n’a pas pu être chargée", text: Trouble.now.text, pose: Trouble.now.pose) { RetryButton { Task { await store.refresh() } } }
    }
}

/// La une : la photo coupée contre le bord gauche, le papier « À découvrir » à cheval sur son bord droit, puis le nom en étiquette, qui la mord aussi,
/// l'état et le quartier. Toute la pièce est le bouton. « pas encore visité » ne s'écrit que si le journal du membre le dit, et jamais à côté d'une
/// étiquette (« Nouveau ! ») : une seule mention par café, sous le titre de la rubrique (FeedShape.unvisitedNote).
private struct HomeLead: View {
    let cafe: Cafe
    let status: OpenStatus
    let place: String
    private var mark: PhotoMark? { PhotoMark.first(of: cafe.badges) }
    private var fresh: Bool { FeedShape.unvisitedNote(cafe, marked: mark != nil) }
    /// Ce que l'étiquette du nom et le papier du titre prennent sur la photo, par son bord droit. Le papier a ainsi la place de ses deux mots sur une
    /// ligne, du plus petit écran au plus grand.
    private static let bite: CGFloat = 22, tape: CGFloat = 36

    var body: some View {
        CafeDoor(cafe: cafe, status: status) {
            LeadSpread(share: FeedShape.lead(short: ShellView.short), gap: T.s3) {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: 640, ratio: FeedShape.frame(cafe.shape, in: .pair), framing: .card(mark, key: cafe.slug))
                    .source(of: cafe.route)
                    .photoTag(mark, alignment: .bottomLeading) // en haut, le papier du titre ; en bas à gauche, rien ne la gêne
                words
            }
            .contentShape(Rectangle())
        }
        .accessibilityValue(fresh ? "Pas encore visité" : "")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            TapedTitle("À découvrir", size: .points(22)).allowsHitTesting(false).padding(.leading, -(Self.tape + T.s3)).padding(.bottom, T.s1)
            Group {
                if fresh { Text("pas encore visité").font(Annotation.font()).foregroundStyle(T.tomateText).fixedSize(horizontal: false, vertical: true).padding(.leading, T.s1) }
                NameTag(cafe.shortName, size: 24).padding(.leading, -(Self.bite + T.s3))
                VStack(alignment: .leading, spacing: 2) {
                    OpenLine(status: status, font: .subheadline, stacked: true)
                    if !place.isEmpty { WhereLine(place: place).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading) }
                }
                .fixedSize(horizontal: false, vertical: true).padding(.leading, T.s1)
            }
            .padding(.trailing, T.s4)
        }
    }
}

/// La photo à sa part de la largeur, contre le bord ; les mots prennent le reste, depuis le haut. Une seule passe : ni lecture de l'écran, ni saut.
private struct LeadSpread: Layout {
    let share: CGFloat, gap: CGFloat
    private func parts(_ width: CGFloat) -> (photo: CGFloat, words: CGFloat) { let photo = (share * width).rounded(); return (photo, max(0, width - photo - gap)) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 393, parts = parts(width)
        guard subviews.count == 2 else { return CGSize(width: width, height: 0) }
        let photo = subviews[0].sizeThatFits(ProposedViewSize(width: parts.photo, height: nil)), words = subviews[1].sizeThatFits(ProposedViewSize(width: parts.words, height: nil))
        return CGSize(width: width, height: max(photo.height, words.height))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let parts = parts(b.width)
        subviews[0].place(at: b.origin, proposal: ProposedViewSize(width: parts.photo, height: nil))
        subviews[1].place(at: CGPoint(x: b.minX + parts.photo + gap, y: b.minY), proposal: ProposedViewSize(width: parts.words, height: nil))
    }
}

/// La liste n'est pas encore là : la place des deux premières photos, vide.
private struct HomeComing: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: T.s4) {
            slot; slot.frame(width: 104)
        }
        .padding(.horizontal, T.s4)
        .accessibilityElement(children: .ignore).accessibilityLabel("Chargement des cafés")
    }
    private var slot: some View { EmptySlot(.rect).aspectRatio(PhotoFrame.portrait, contentMode: .fit) }
}

// MARK: Selon l'envie

/// Le tableau du comptoir : une envie par ligne, son compte dans une case.
struct HomeEnvies: View {
    let envies: [(envie: Envies.Home, count: Int)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: T.s2) {
                TapedTitle("Selon l’envie", tone: .cobalt, size: .points(27))
                VStack(spacing: 0) { ForEach(envies, id: \.envie) { EnvieRow(envie: $0.envie, count: $0.count) } }
            }
            .padding(.horizontal, T.s4).padding(.bottom, 34)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { T.cobalt.padding(.top, 38) } // la couture passe derrière le papier
            .unveil()
            Checker()
        }
    }
}

private struct EnvieRow: View {
    let envie: Envies.Home
    let count: Int
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var type
    /// La plus longue prend deux lignes : sur une seule, elle serait plus petite que ses voisines. En très grand texte, elle passe à la ligne seule.
    private var title: String { type.isAccessibilitySize ? envie.title : envie.title.replacingOccurrences(of: " de spécialité", with: "\nde spécialité") }
    var body: some View {
        Button { HomeDoor.list(ListFilter(envie: envie.slug)) } label: {
            HStack(spacing: T.s3) {
                PosterFit(title, tone: .cobalt, cap: size, lines: 1...2, slams: false).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(count)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(T.crema)
                    .padding(.horizontal, T.s1).frame(minWidth: 40, minHeight: 30).overlay { Rectangle().strokeBorder(T.crema, lineWidth: T.stroke) }
            }
            .padding(.vertical, T.s3).frame(minHeight: 66)
            .overlay(alignment: .bottom) { T.crema.opacity(0.35).frame(height: 1) }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel("\(envie.title), \(HomeEdition.cafes(count))").accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([envie.title])
    }
}

// MARK: Quartier par quartier

/// Des plaques de rue en émail : le quartier le plus fourni sur toute la largeur, son sticker collé dessus, puis les autres sur deux colonnes décalées.
/// Un nom trop long pour une colonne ferme le bloc sur toute la largeur, en Praline : ses lettres restent à la taille des autres.
struct HomeQuartiers: View {
    let quartiers: [HomeEdition.Quartier]
    let saved: Bool
    @ObservedObject private var stickers = QuartierArts.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("Quartier par quartier", tilt: 1.5, size: .points(24))
            if type.isAccessibilitySize { column(0, of: 1, from: 0) } else {
                VStack(spacing: T.s3) {
                    if let first = quartiers.first { StreetPlate(quartier: first, first: true, saved: saved, art: stickers.art[first.name], wide: true).accessibilitySortPriority(Double(quartiers.count)).zIndex(1) }
                    let long = quartiers.enumerated().filter { $0.offset > 0 && StreetPlate.long($0.element.name) }
                    HStack(alignment: .top, spacing: T.s3) { column(0, of: 2, from: 1); column(1, of: 2, from: 1).padding(.top, 28) }
                    ForEach(long, id: \.element.id) { n, quartier in
                        StreetPlate(quartier: quartier, first: false, saved: saved, wide: true).accessibilitySortPriority(Double(quartiers.count - n))
                    }
                }
                .accessibilityElement(children: .contain)
            }
        }
        .task { await QuartierArts.shared.load() }
        .padding(.horizontal, T.s4).padding(.top, T.s6)
        .frame(maxWidth: 600, alignment: .leading).frame(maxWidth: .infinity)
    }
    /// VoiceOver garde l'ordre du compte : une colonne après l'autre le mêlerait.
    private func column(_ start: Int, of columns: Int, from skipped: Int) -> some View {
        let kept = quartiers.enumerated().filter { $0.offset >= skipped && (columns == 1 || !StreetPlate.long($0.element.name)) }
        let mine = kept.enumerated().filter { $0.offset % columns == start }.map { $0.element }
        return VStack(spacing: T.s3) {
            ForEach(mine, id: \.element.id) { n, quartier in
                StreetPlate(quartier: quartier, first: n == 0, saved: saved).accessibilitySortPriority(Double(quartiers.count - n))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StreetPlate: View {
    let quartier: HomeEdition.Quartier
    /// Le plus fourni : en Miel.
    let first: Bool
    let saved: Bool
    /// Le dessin de son sticker ; le site montre les mêmes à tout le monde.
    var art: String?
    var wide = false
    @ScaledMetric(relativeTo: .title3) private var size: CGFloat = 20
    private static let sticker: CGFloat = 128
    /// Un des deux noms ne tiendrait dans une colonne qu'en petites lettres.
    static func long(_ name: String) -> Bool { name.components(separatedBy: " / ").contains { $0.count > 13 } }

    var body: some View {
        let tone: Tone = first ? .miel : wide ? .praline : .cobalt, count = Opens.among(quartier.count, quartier.open, saved: saved)
        Button { HomeDoor.list(ListFilter(quartier: quartier.name)) } label: {
            VStack(alignment: .leading, spacing: 9) {
                PosterFit(quartier.name.replacingOccurrences(of: " / ", with: wide && first ? "\n" : String(PosterCut.peer)), tone: tone, cap: size * (!wide ? 1 : first ? 1.6 : 1.2), lines: 1...2, slams: false)
                Text(count).font(.footnote.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(tone.ink)
            .padding(.leading, wide ? 18 : 14).padding(.trailing, art == nil ? 14 : Self.sticker + T.s3).padding(.vertical, T.s4)
            .frame(maxWidth: .infinity, minHeight: wide ? 116 : 84, alignment: .leading)
            .background { tone.ground.overlay { Rectangle().strokeBorder(tone.ink, lineWidth: T.stroke).padding(5) } }
            .overlay(alignment: .trailing) { if let art { StickerView(art: art, id: quartier.name, side: Self.sticker).padding(.trailing, T.s1).offset(y: 10).allowsHitTesting(false) } } // plus haut que la plaque : il en sort par le bas, où la colonne de droite lui laisse la place
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel("\(quartier.name), \(count)").accessibilityAddTraits(.isButton)
        .accessibilityHint("Affiche les cafés du quartier").accessibilityInputLabels([quartier.name])
    }
}

// MARK: Comment ça marche

/// Pour l'invité : trois vrais stickers, trois gestes. Au comptoir, ce que rapporte le premier tampon : la phrase et le montant du site (Shop.firstStamp).
/// Sans réponse, hors ligne ou devant un site d'avant ce champ, l'étape garde sa seule phrase.
struct HomeSteps: View {
    @ObservedObject private var shop = AppRouter.shared.shop

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("Comment ça marche", size: .points(24))
            // Trois rangées de même hauteur, à 24 l'une de l'autre, sur deux colonnes fixes : le sticker d'un côté, les mots de l'autre, en alternance.
            // Serrées et de tailles inégales, la deuxième semblait partager le sticker de la première.
            VStack(spacing: T.s5) {
                Step(art: .stickerPepites, tilt: -6, title: "Trouve\nun café", text: "Une envie, une rue, un quartier.")
                Step(art: .stickerTamponne, tilt: 5, title: "Passe au\ncomptoir", text: "Tamponne ta visite sur place.", gain: shop.shop?.firstStamp?.line, flipped: true)
                Step(art: .stickerFirstSip, tilt: -4, title: "Gagne des\nstickers", text: "Visite après visite.")
            }
            .padding(.top, T.s2)
            .accessibilityElement(children: .contain)
            Button("Découvrir le passeport") { AppRouter.shared.choose(.passport) }.buttonStyle(ActStyle()).padding(.top, T.s2)
            Button { AppRouter.shared.nav.push(site: "/fr/methode/") } label: {
                HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                    KitIcon(.check, size: 20, relativeTo: .subheadline)
                    Text("Aucun établissement ne paie pour figurer dans le guide.").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
            }
            .buttonStyle(PressStyle()).accessibilityHint("Ouvre notre méthode")
        }
        .padding(.horizontal, T.s4).padding(.top, T.s6)
        .frame(maxWidth: 600, alignment: .leading).frame(maxWidth: .infinity)
        .task { await shop.ahead() } // la Boutique se lit sans compte : une lecture, gardée pour son écran
    }

    private struct Step: View {
        let art: AmeArt
        let tilt: Double
        let title: String, text: String
        /// La colonne du sticker, la même pour les trois.
        private static let side: CGFloat = 132
        /// Une seconde phrase, plus appuyée, quand le site l'a donnée.
        var gain: String?
        var flipped = false
        @Environment(\.dynamicTypeSize) private var type
        @ScaledMetric(relativeTo: .title3) private var size: CGFloat = 21

        var body: some View {
            Group {
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: T.s2) { sticker(96, 0); words; more }.padding(.bottom, T.s6)
                } else {
                    VStack(alignment: .leading, spacing: T.s2) {
                        HStack(spacing: T.s4) { if flipped { words; sticker(Self.side, tilt) } else { sticker(Self.side, tilt); words } }.frame(minHeight: Self.side)
                        more // sous sa rangée, sur toute la largeur : à côté du sticker, elle butait dessus
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title.replacingOccurrences(of: "\n", with: " ")). \(text)" + (gain.map { " \($0)" } ?? ""))
        }
        private func sticker(_ side: CGFloat, _ tilt: Double) -> some View {
            art.image.resizable().scaledToFit().frame(width: side, height: side).rotationEffect(.degrees(tilt))
        }
        private var words: some View {
            VStack(alignment: .leading, spacing: T.s2) {
                PosterFit(title, cap: size, slams: false)
                Text(text).font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        @ViewBuilder private var more: some View {
            if let gain { Text(gain).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

// MARK: La fin

/// Dernière page : le grain salue derrière son panneau. La Praline continue sous la barre.
struct HomeEnd: View {
    @State private var seen = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Group {
            if type.isAccessibilitySize { VStack(alignment: .leading, spacing: T.s5) { grain; line }.padding(.horizontal, T.s4) } else { // en bout de page, le grain ne prend la place d'aucun mot
                ViewThatFits(in: .horizontal) { // sur 320, les mots passent dessous : à côté, ils seraient trop petits pour du Cobalt sur Praline
                    HStack(alignment: .top, spacing: T.s2) { grain; line.frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading).padding(.top, 64) } // 24 sous la couture
                        .padding(.leading, T.s1).padding(.trailing, T.s4)
                    VStack(alignment: .leading, spacing: T.s4) { grain; line.padding(.horizontal, T.s3) }.padding(.horizontal, T.s1)
                }
            }
        }
        .padding(.bottom, T.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            T.praline.overlay(alignment: .top) { Rectangle().fill(T.cobalt).frame(height: T.stroke) }.padding(.top, 40).padding(.bottom, -600)
        }
        .padding(.top, T.s6)
        .onSight(0.6) { seen = $0 }
        .accessibilityElement(children: .ignore).accessibilityLabel("À bientôt\u{00A0}! Le prochain café est peut-être tout près.")
    }
    private var line: some View { PosterFit("Le prochain\ncafé est\npeut-être\ntout près.", tone: .praline, cap: type.isAccessibilitySize ? 48 : 22, lines: 1...4, slams: false) }
    /// Les mots du panneau font partie du dessin : ils gardent sa taille.
    private var grain: some View {
        GrainPlayer(.wave, playing: seen).frame(width: 190)
            .overlay(alignment: .topLeading) {
                Text("À bientôt\u{00A0}!".poster).font(.custom("BowlbyOne-Regular", fixedSize: 18)).foregroundStyle(T.espresso).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(width: 148, height: 24).rotationEffect(.degrees(-1)).offset(x: 22, y: 118)
            }
    }
}
