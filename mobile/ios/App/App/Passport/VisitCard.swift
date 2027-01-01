import SwiftUI

/// Le billet d'une visite, un seul papier du début à la fin : la photo du café et la place du tampon, puis le coup, puis le ticket. L'en-tête descend sur
/// la photo, le talon se déroule dessous ; le nom du café et le cachet, eux, ne changent jamais de vue. Le nom et la date n'y sont écrits qu'une fois.
/// Il ne décide de rien : StampMoment lui dit où en est la scène, et seule la réponse du serveur la fait avancer.
struct VisitCard: View {
    /// Ce que dit la place du tampon tant que le ticket n'est pas là.
    enum Place: Equatable {
        case empty, busy(String), noted
        /// Le cachet du jour y est déjà. Sans son passage, la phrase le dit.
        case stamped(id: String?, day: String)
    }

    let cafe: Cafe
    let place: Place
    let fit: VisitFit
    /// La réponse du serveur ; nil : la visite n'est pas envoyée.
    var ticket: Stamp.Ticket?
    /// Le ticket est posé : l'en-tête, la ligne et le talon sont là.
    var laid = false
    /// Un toucher a passé la scène.
    var rushed = false
    /// Le talon compte, de 0 à 1.
    var counted = 0.0
    var open: Binding<Bool> = .constant(false)
    /// Les stickers déjà collés, contre le cachet : deux silhouettes au plus, la première déborde sur la couture.
    var glued: [Passport.Sticker] = []
    /// Les stickers se touchent : on les revoit en grand.
    var onStickers: () -> Void = {}
    /// Au choc, une seule fois.
    var onHit: () -> Void = {}
    /// La hauteur du papier sous la photo, avant l'envoi : la photo prend ce qui reste.
    var onPaper: (CGFloat) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    private var big: Bool { size.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            upper.zIndex(1) // le tampon vient d'au-dessus, et le sticker passe devant le talon
            if laid, let ticket, ticket.woffees > 0 { stub(ticket).transition(.unveil(.top)) }
        }
        .foregroundStyle(T.cobalt).frame(width: fit.width)
        .accessibilityElement(children: .contain)
    }

    private var upper: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            VStack(alignment: .leading, spacing: 0) {
                PosterFit(cafe.shortName, cap: fit.name, lines: 1...2, slams: false)
                Text(line).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .id(line).transition(.nextStep).padding(.top, T.s2) // l'ancienne est déjà partie : jamais deux textes l'un sur l'autre
                slot.padding(.top, T.s4).padding(.bottom, laid ? T.s5 : 18)
                if laid, let ticket, ticket.woffees == 0, !details(ticket).isEmpty { VisitDetail(lines: details(ticket), open: open).padding(.bottom, T.s2) }
            }
            .padding(.horizontal, 20).padding(.top, T.s4)
            .modifier(Tall { if ticket == nil { onPaper($0) } })
            .enBloc() // la ligne du ticket arrive avec le nom qui remonte, jamais dessous
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TicketHalf(cut: laid && (ticket?.woffees ?? 0) > 0 ? .bottom : nil))
    }

    // MARK: La photo, puis l'en-tête

    /// La photo est derrière : l'en-tête descend sur elle, et le papier suit sans saut.
    private var top: some View {
        ZStack(alignment: .top) { // pas un Group : il donnerait à chaque état son propre fond, et la photo partirait avec le premier
            if laid, let ticket { head(ticket).transition(.unveil(.top)) } else { Color.clear.frame(height: picture).transition(.identity) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(alignment: .top) {
            // Coupée au bas de l'en-tête, elle reste entière dessous tant qu'il descend : elle ne s'en va qu'une fois couverte.
            Color.clear.overlay(alignment: .top) { photo.frame(height: picture) }.clipped().modifier(Covered(p: laid ? 1 : 0)).accessibilityHidden(true)
        }
    }
    private var picture: CGFloat { cafe.photo == nil || big ? min(120, fit.photo) : fit.photo } // très grand texte : la place du tampon se voit en entier
    @ViewBuilder private var photo: some View {
        if cafe.photo == nil { T.miel.overlay { Trame(.grain, tone: .miel) } } // aucune image inventée
        else { PrintedPhoto(cafe.photo, key: cafe.slug, width: 640, ratio: nil) }
    }
    /// Miel pour un tampon ou un retour ; Crema pour une visite notée, pas confirmée, ou un tampon déjà pris.
    private func head(_ t: Stamp.Ticket) -> some View {
        let tone: Tone = t.fresh || t.back ? .miel : .crema
        return PosterFit(t.title.replacingOccurrences(of: " !", with: "\u{00A0}!"), tone: tone, cap: 44, lines: 1...(big ? 3 : 1), slams: false)
            .padding(.horizontal, 20).padding(.top, T.s4).padding(.bottom, 28).frame(maxWidth: .infinity, alignment: .leading)
            .background { tone.ground.clipShape(TornEdge(.bottom, depth: 8, seed: TornEdge.seed(cafe.id))) }
    }

    // MARK: Une ligne, et une seule

    private var line: String {
        guard laid, let t = ticket else { return [cafe.branch, cafe.quartier].compactMap { $0 }.joined(separator: " · ") }
        if !t.fresh { return t.text }
        if let first = t.context.first { return first }
        if let n = t.visitsHere, n > 0 { return plural(n, "passage", "passages") + " ici." }
        return t.text
    }
    /// Tout le reste, dans l'ordre du serveur : ses lignes, ce qui les suit, puis la règle. Ce que le billet dit déjà n'y revient pas.
    private func details(_ t: Stamp.Ticket) -> [TicketLine] {
        var all = TicketLine.list(t)
        if t.fresh, !t.context.isEmpty { all.remove(at: t.lines.count) }
        if t.fresh, line != t.text { all.append(TicketLine(label: t.text)) }
        return all
    }

    // MARK: La place du tampon

    private var pale: Bool { ticket.map { $0.status != .confirmed && !$0.back } ?? false }
    /// Une visite nouvelle ici : confirmée à l'instant, ou notée. Un tampon du jour déjà pris, ou un retour, ne s'encre pas une seconde fois.
    private var inks: Bool { ticket.map { $0.fresh || $0.status != .confirmed && !$0.back } ?? false }
    private var day: String? { ticket.map { $0.visitedOn ?? Heure.key($0.confirmedAt ?? Clock.now(), in: cafe.calendar) } }

    /// Sur le ticket : un sticker va venir, le cachet lui laisse sa place, côte à côte ; sinon, le cachet la prend toute.
    /// Une matrice ronde a ses blancs de côté ; les autres vont d'un bord à l'autre, et cèdent ce que les stickers demandent.
    private var small: CGFloat {
        guard let t = ticket else { return fit.small }
        if t.won.isEmpty { return t.fresh ? fit.full : fit.small }
        if big || Cachet(t.visitId).frame == .circular { return fit.small }
        return min(fit.small, max(150, fit.width - 40 + WonPile.out + WonPile.bite - WonPile.wide(pile, t.won.count)))
    }
    /// Où finit l'encre, depuis la marge du texte : les stickers partent de là, et mordent à peine sur le cadre. Une matrice ronde ne remplit que le
    /// milieu de son dessin ; les autres vont presque d'un bord à l'autre.
    private var inkEnd: CGFloat {
        let round = ticket.map { Cachet($0.visitId).frame == .circular } ?? false
        return small * (round ? 0.6 : 0.96) // ronde : son encre va de 0,2 à 0,8, et elle est calée à gauche (`flush`)
    }
    /// Le côté d'un sticker du ticket : seul, il est aussi grand que le cachet ; à deux, ils se partagent la place.
    private var pile: CGFloat { (ticket?.won.count ?? glued.count) > 1 ? min(118, fit.width * 0.33) : min(148, fit.width * 0.41) }
    /// La place que les stickers tiennent à côté du cachet, dès le ticket posé : rien ne bouge quand ils reviennent de l'aplat Praline.
    private var stuck: CGFloat? {
        guard laid, !big, let t = ticket, !t.won.isEmpty else { return nil }
        return WonPile.tall(pile, t.won.count) - WonPile.down
    }

    /// Le cachet rond laisse un blanc de chaque côté de sa matrice : sur le ticket, il se cale sur la marge du texte, et le sticker a sa place à côté.
    private var flush: CGFloat {
        guard laid, let t = ticket, !t.won.isEmpty, Cachet(t.visitId).frame == .circular else { return 0 }
        return -small * 72 / 360
    }

    private var slot: some View {
        let k = laid ? small / fit.stamp : 1
        let wide = big ? fit.width - 40 : fit.place.width // très grand texte : toute la largeur du papier
        let room = laid ? CGSize(width: small, height: small * CachetView.ratio) : CGSize(width: wide, height: fit.place.height)
        return VStack(alignment: .leading, spacing: T.s4) {
            InkImpact(visit: ticket?.visitId ?? "", day: day, side: fit.stamp, pale: pale, struck: inks, rushed: rushed, onHit: onHit) {
                page.frame(width: wide, height: big ? nil : fit.place.height).frame(minHeight: fit.place.height)
            }
            .scaleEffect(k)
            .frame(width: room.width, height: big && !laid ? nil : room.height)
            .offset(x: flush)
            .frame(maxWidth: .infinity, minHeight: stuck, alignment: laid ? .leading : .center)
            if big { reward }
        }
        .id("place")
        .overlay(alignment: .bottomLeading) { if !big { reward.offset(x: inkEnd - WonPile.bite, y: WonPile.down) } }
    }
    /// Le papier sous le tampon : la place et ses quatre équerres, ou le cachet qui y est déjà.
    @ViewBuilder private var page: some View {
        if let t = ticket {
            // Déjà là avant l'envoi, il garde sa taille et glisse à sa place : seul un nouveau cachet tombe en grand.
            if inks { Color.clear.transition(.identity) } else { CachetView(id: t.visitId, day: day, side: fit.stamp).fixedSize().scaleEffect(laid ? 1 : resting / fit.stamp).transition(.identity) }
        } else {
            ZStack {
                StampCorners(pinch: busy ? 1 : 0).stroke(T.cobalt, style: StrokeStyle(lineWidth: 2.5, lineCap: .butt, lineJoin: .miter)).accessibilityHidden(true)
                waiting.padding(.horizontal, big ? T.s3 : 20).padding(.vertical, T.s4)
            }
            .animation(still ? Motion.touch : Motion.change, value: place)
            .transition(.unveil(.bottom))
        }
    }
    /// Le cachet déjà pris tient entre les équerres ; en très grand texte, la place grandit avec lui.
    private var resting: CGFloat { big ? fit.small : fit.kept }
    private var busy: Bool { if case .busy = place { true } else { false } }
    @ViewBuilder private var waiting: some View {
        switch place {
        case .empty: hand("ton tampon ici", 24).accessibilityHidden(true) // l'action le dit
        case .busy(let text): hand(text, 20)
        case .noted: SideBySide(alignment: .center, gap: T.s2) { KitIcon(.visitDeclared, size: 24); Text("Visite notée aujourd’hui").font(.body.bold()).fixedSize(horizontal: false, vertical: true) }.dynamicTypeSize(...most).accessibilityElement(children: .combine)
        case .stamped(let id?, let day): CachetView(id: id, day: day, side: resting)
        case .stamped(nil, _): hand("Tamponné aujourd’hui", 22)
        }
    }
    /// Au-delà, « Enregistrement » ou « aujourd’hui » se couperait au milieu du mot.
    private var most: DynamicTypeSize { fit.width < 330 ? .xxxLarge : .accessibility1 }
    private func hand(_ text: String, _ points: CGFloat) -> some View {
        Text(text).font(Annotation.font(points, relativeTo: .title3)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...most).rotationEffect(.degrees(big ? 0 : -5)).id(text).transition(.asymmetric(insertion: .unveil(.leading), removal: .identity))
    }

    // MARK: Le sticker gagné

    /// Le gain, contre le cachet : un sticker, ou deux silhouettes décalées. Le groupe se touche, et l'aplat Praline les remontre en grand.
    @ViewBuilder private var reward: some View {
        if laid, !glued.isEmpty {
            Button(action: onStickers) { WonPile(stickers: glued, side: pile) }
                .buttonStyle(PeelStyle())
                .transition(.modifier(active: StickerLands(p: 0, still: still), identity: StickerLands(p: 1, still: still)))
                .accessibilityLabel((glued.count == 1 ? "Sticker gagné\u{00A0}: " : plural(glued.count, "sticker gagné", "stickers gagnés") + "\u{00A0}: ") + glued.map(\.name).joined(separator: ", "))
                .accessibilityHint(glued.count == 1 ? "Le revoir en grand" : "Les revoir en grand")
        }
    }

    // MARK: Le talon

    private func stub(_ t: Stamp.Ticket) -> some View {
        let lines = details(t), count = Gain(woffees: t.woffees, share: counted)
        return VStack(alignment: .leading, spacing: 0) {
            if lines.isEmpty { count.frame(minHeight: T.tap) } else {
                ViewThatFits(in: .horizontal) { // le nombre garde son mot ; un gros gain en très grand texte envoie « Le détail » dessous
                    if !big { HStack(alignment: .center, spacing: 0) { count; Spacer(minLength: T.s2); VisitUnfold(open: open) } }
                    VStack(alignment: .leading, spacing: 0) { count; VisitUnfold(open: open) }
                }
            }
            if open.wrappedValue { VisitLines(lines: lines).padding(.top, T.s1).transition(.unveil(.top)) }
        }
        .padding(.horizontal, 20).padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TicketHalf(cut: .top)).id("ticket")
    }
}

/// Ce que l'en-tête finit de couvrir : là jusqu'au bout du mouvement, puis plus rien, pour ne pas paraître dans les creux de sa déchirure.
private struct Covered: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View { content.opacity(p < 0.985 ? 1 : 0) }
}

/// La hauteur d'une vue, dite à chaque changement.
struct Tall: ViewModifier {
    let tell: (CGFloat) -> Void
    init(_ tell: @escaping (CGFloat) -> Void) { self.tell = tell }
    func body(content: Content) -> some View {
        content.background { GeometryReader { g in Color.clear.onAppear { tell(g.size.height) }.onChange(of: g.size.height) { tell($0) } }.accessibilityHidden(true) }
    }
}

/// Les mesures du billet, d'après la feuille. Sur un petit iPhone, la photo et la place se resserrent ; le bouton garde sa place.
struct VisitFit: Equatable {
    /// `name` : la taille du nom du café, le mot le plus grand du billet avant l'envoi.
    let width, name, photo, stamp, small, full, kept: CGFloat
    let place: CGSize
    /// `around` : tout ce qui n'est pas la photo, une fois mesuré. Un message de plus en bas la réduit, au lieu de couper le billet. Elle vise le cadre le
    /// plus large permis à une photo debout (PhotoShapes), et ne le dépasse que si l'écran manque de hauteur.
    init(_ sheet: CGSize, around: CGFloat? = nil) {
        let low = sheet.height < 700
        let wide = max(220, min(420, sheet.width - T.s4 * 2))
        width = wide
        name = low ? 36 : 40
        photo = around.map { min(wide / 1.34, max(96, sheet.height - $0)) } ?? min(196, max(104, sheet.height - 560))
        place = CGSize(width: min(276, width - 40), height: low ? 128 : 140)
        stamp = min(352, width - 9, (place.height + (low ? 30 : 44)) / CachetView.ratio) // l'empreinte déborde de sa place, pas du billet
        small = min(252, width - 70)
        kept = min(small, (place.height - 12) / CachetView.ratio)
        full = low ? small : min(stamp, width - 40, 300)
    }
}

/// Le détail d'un ticket sans talon : le même mot, sur le billet.
private struct VisitDetail: View {
    let lines: [TicketLine]
    let open: Binding<Bool>
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VisitUnfold(open: open)
            if open.wrappedValue { VisitLines(lines: lines).transition(.unveil(.top)) }
        }
        .id("ticket")
    }
}

private struct VisitUnfold: View {
    let open: Binding<Bool>
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button { Haptic.choice(); withAnimation(still ? Motion.touch : Motion.change) { open.wrappedValue.toggle() } } label: {
            HStack(spacing: T.s1) {
                Text("Le détail").font(.subheadline.bold())
                KitIcon(.chevronDown, size: 16, relativeTo: .subheadline).rotationEffect(.degrees(open.wrappedValue ? 180 : 0))
            }
            .frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Le détail").accessibilityValue(open.wrappedValue ? "Déplié" : "Replié")
    }
}

private struct VisitLines: View {
    let lines: [TicketLine]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in row(l) }
        }
    }
    private func row(_ l: TicketLine) -> some View {
        SideBySide(alignment: .firstTextBaseline, gap: T.s3, stacked: 0) {
            Text(l.label).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let amount = l.amount { Text("+\(amount)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline)) }
        }
        .font(.subheadline).padding(.vertical, 10).overlay(alignment: .top) { Hairline() }.accessibilityElement(children: .combine)
    }
}

/// Le gain du talon : il se compte encore, mais à la taille d'une ligne de reçu. Le cachet, le sticker et le nom du café restent les plus grands du billet.
private struct Gain: View, Animatable {
    let woffees: Int
    var share = 1.0
    var animatableData: Double { get { share } set { share = newValue } }
    var body: some View {
        let now = max(1, Int((Double(woffees) * (1 - pow(1 - min(1, max(0, share)), 2))).rounded()))
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(tight: "+\(woffees)", size: 30).hidden().overlay(alignment: .leading) { Text(tight: "+\(now)", size: 30).fixedSize() } // la place du total, dès le premier chiffre ; jamais « +0 »
                .font(.custom("BowlbyOne-Regular", size: 30, relativeTo: .title2)).lineLimit(1).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            Text(woffees < 2 ? "woffee" : "woffees").font(.subheadline.bold()).lineLimit(1)
        }
        .foregroundStyle(T.cobalt).modifier(Unveil(p: min(1, share * 6)))
        .accessibilityElement(children: .ignore).accessibilityLabel(plural(woffees, "woffee gagné", "woffees gagnés"))
    }
}

/// Les stickers d'une visite, collés ensemble contre le cachet : le premier devant, le deuxième glissé derrière, plus haut et plus loin. Au-delà de
/// deux, une étiquette dit le compte, en mots ; aucun dessin n'est inventé pour ceux qu'on ne voit pas.
private struct WonPile: View {
    let stickers: [Passport.Sticker]
    let side: CGFloat
    /// Ce que le groupe peut dépasser dans la marge de droite, ce qu'il passe sous la couture, et ce qu'il mord sur le cachet : rien, six points
    /// d'air les séparent, aucune lettre de l'encre n'est touchée.
    static let out: CGFloat = 12, down: CGFloat = 34, bite: CGFloat = -6
    /// La place d'un groupe, à peu près : un dessin tient dans son côté.
    static func wide(_ side: CGFloat, _ count: Int) -> CGFloat { side * (count > 1 ? 1 + shift.x : 1) }
    static func tall(_ side: CGFloat, _ count: Int) -> CGFloat { side * (count > 1 ? 1 + shift.y : 1) }
    /// Le deuxième part assez haut et assez loin pour que son nom se lise entier derrière le premier.
    private static let shift: (x: CGFloat, y: CGFloat) = (0.62, 0.5)

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if stickers.count > 1 {
                StickerView(art: stickers[1].art, id: stickers[1].id, side: side * 0.92).padding(.leading, side * Self.shift.x).padding(.bottom, side * Self.shift.y)
            }
            if let first = stickers.first { StickerView(art: first.art, id: first.id, side: side) }
        }
        .overlay(alignment: .bottomTrailing) {
            if stickers.count > 2 { // « +1 » se lisait comme un woffee
                Text(plural(stickers.count, "sticker", "stickers")).font(.footnote.bold()).foregroundStyle(T.crema).lineLimit(1).fixedSize()
                    .padding(.horizontal, T.s2).padding(.vertical, T.s1).background(T.cobalt).rotationEffect(.degrees(-4)).offset(x: T.s2, y: -T.s2)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Les quatre équerres de la place du tampon. `pinch` : elles se resserrent pendant l'envoi.
private struct StampCorners: Shape {
    var pinch: Double
    var animatableData: Double { get { pinch } set { pinch = newValue } }
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: 2 + 12 * CGFloat(pinch), dy: 2 + 10 * CGFloat(pinch)), arm: CGFloat = 22
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: b.minX, y: b.minY), 1, 1), (CGPoint(x: b.maxX, y: b.minY), -1, 1),
            (CGPoint(x: b.maxX, y: b.maxY), -1, -1), (CGPoint(x: b.minX, y: b.maxY), 1, -1),
        ]
        return Path { p in
            for (c, x, y) in corners {
                p.move(to: CGPoint(x: c.x + arm * x, y: c.y))
                p.addLine(to: c)
                p.addLine(to: CGPoint(x: c.x, y: c.y + arm * y))
            }
        }
    }
}

/// Le sticker revient de l'aplat Praline : grand et de travers, il rapetisse jusqu'à sa place contre le cachet, se redresse, puis s'y appuie
/// (×1,04, l'appui du collage, `StickDown`) : il touche le papier, il n'y glisse pas. Animations réduites : il y est.
private struct StickerLands: ViewModifier, Animatable {
    var p: Double
    let still: Bool
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View {
        let far = still ? 0 : CGFloat(1 - p)
        let touch = still ? 0 : span(p, 0.86, 1), press = CGFloat(touch < 0.4 ? touch / 0.4 : (1 - touch) / 0.6)
        content.scaleEffect((1 + 1.9 * far) * (1 + 0.04 * press), anchor: .bottomLeading).rotationEffect(.degrees(9 * Double(far)), anchor: .bottomLeading).offset(x: 20 * far, y: -60 * far)
    }
}
