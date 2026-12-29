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
    /// Les stickers déjà collés : le premier déborde sur la couture, le nombre des autres s'écrit à côté.
    var glued: [Passport.Sticker] = []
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TicketHalf(cut: laid && (ticket?.woffees ?? 0) > 0 ? .bottom : nil))
    }

    // MARK: La photo, puis l'en-tête

    /// La photo est derrière : elle se retire vers le haut pendant que l'en-tête descend, et le papier suit sans saut.
    private var top: some View {
        Group {
            if laid, let ticket { head(ticket).transition(.unveil(.top)) } else { Color.clear.frame(height: picture).transition(.identity) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(alignment: .top) {
            photo.frame(height: picture).modifier(Unveil(p: laid ? 0 : 1, from: .top)).accessibilityHidden(true)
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
    private var day: String? { ticket.map { $0.visitedOn ?? Heure.key($0.confirmedAt ?? Clock.now()) } }

    /// Sur le ticket : un sticker va venir, il lui laisse sa place ; sinon, le cachet la prend.
    private var small: CGFloat { ticket.map { $0.fresh && $0.won.isEmpty } == true ? fit.full : fit.small }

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
            InkImpact(visit: ticket?.visitId ?? "", day: day, side: fit.stamp, pale: pale, struck: inks, rushed: rushed, delay: InkTime.settle, onHit: onHit) {
                page.frame(width: wide, height: big ? nil : fit.place.height).frame(minHeight: fit.place.height)
            }
            .scaleEffect(k)
            .frame(width: room.width, height: big && !laid ? nil : room.height)
            .offset(x: flush)
            .frame(maxWidth: .infinity, alignment: laid ? .leading : .center)
            if big { reward }
        }
        .id("place")
        .overlay(alignment: .bottomTrailing) { if !big { reward.offset(x: 30, y: 34) } }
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

    @ViewBuilder private var reward: some View {
        if laid, let first = glued.first {
            VStack(alignment: big ? .leading : .trailing, spacing: T.s1) {
                // Le total, en mots : « +1 » se lisait comme un woffee, « et 1 autre » ne disait pas de quoi.
                if glued.count > 1 { Text(plural(glued.count, "sticker", "stickers")).font(.subheadline.bold()).padding(.trailing, big ? 0 : 20) }
                StickerView(art: first.art, id: first.id, side: min(126, fit.width * 0.34))
            }
            .transition(.modifier(active: StickerLands(p: 0, still: still), identity: StickerLands(p: 1, still: still)))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore).accessibilityLabel(glued.map { "Sticker \($0.name)" }.joined(separator: ", "))
        }
    }

    // MARK: Le talon

    private func stub(_ t: Stamp.Ticket) -> some View {
        let lines = details(t), count = WoffeeCount(woffees: t.woffees, share: counted)
        return VStack(alignment: .leading, spacing: T.s1) {
            if lines.isEmpty { count } else {
                ViewThatFits(in: .horizontal) { // le nombre garde son mot ; un gros gain sur un petit écran envoie « Le détail » dessous
                    if !big { HStack(spacing: 0) { count; Spacer(minLength: T.s2); VisitUnfold(open: open) } }
                    VStack(alignment: .leading, spacing: 0) { count; VisitUnfold(open: open) }
                }
            }
            if open.wrappedValue { VisitLines(lines: lines).transition(.unveil(.top)) }
        }
        .padding(.horizontal, 20).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TicketHalf(cut: .top)).id("ticket")
    }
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
        stamp = min(352, width - 9, (place.height + (low ? 44 : 68)) / CachetView.ratio) // l'empreinte déborde de sa place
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
        Button { withAnimation(still ? Motion.touch : Motion.change) { open.wrappedValue.toggle() } } label: {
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

/// Le sticker revient de l'aplat Praline : grand, il rapetisse jusqu'à sa place sur la couture. Animations réduites : il y est.
private struct StickerLands: ViewModifier, Animatable {
    var p: Double
    let still: Bool
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View {
        let far = still ? 0 : CGFloat(1 - p)
        content.scaleEffect(1 + 1.9 * far, anchor: .bottomTrailing).offset(x: -40 * far, y: -60 * far)
    }
}
