import SwiftUI

// Décider devant la porte : ouvert ou non, où, y aller ou tamponner, le bon qu'on peut présenter. Tout tient avant le premier défilement.

/// L'état, en affiche : un signe, un mot en Bowlby, l'heure à côté. Toucher la ligne mène aux horaires.
struct StatusLine: View {
    /// nil : on ne le sait pas encore ; la ligne garde sa place.
    let status: OpenStatus?
    let closed: Bool
    /// Ce qui se dit après l'état : un férié qui vient, d'où sortent les horaires.
    let notes: [String]
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: T.s2) {
                if let status, size.isAccessibilitySize { tall(status) } else { usual }
            }
            .frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).allowsHitTesting(!closed) // fermé pour de bon : une ligne à lire, sans la griser
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([status?.spoken ?? "Horaires"] + notes).joined(separator: ". ")).accessibilityHint(closed ? "" : "Affiche les horaires")
        .accessibilityAddTraits(closed ? [] : .isButton)
    }
    /// Très grand texte : le signe et la flèche tiennent au mot de l'état, l'heure prend toute la ligne d'après.
    private func tall(_ status: OpenStatus) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                StatusSign(status: status)
                PosterText(text: status.lead, font: .fiche(23, .title2)).foregroundStyle(StatusWords.ink(status)).frame(maxWidth: .infinity, alignment: .leading)
                arrow
            }
            if let rest = status.rest, !rest.isEmpty { Text(rest).font(.body).foregroundStyle(T.cobalt) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s1).frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var arrow: some View { if !closed { KitIcon(.chevronDown, size: 18).foregroundStyle(T.cobalt).accessibilityHidden(true) } }
    @ViewBuilder private var usual: some View {
        if let status { StatusWords(status: status) } else { PosterText(text: "Horaires", font: .fiche(23, .title2)).foregroundStyle(T.cobalt) }
        Spacer(minLength: T.s2)
        arrow
    }
}

private struct StatusWords: View {
    let status: OpenStatus
    static func ink(_ status: OpenStatus) -> Color { [.closed, .tempClosed, .closedForGood].contains(status.state) && !status.saved ? T.tomateText : T.cobalt }
    private var ink: Color { Self.ink(status) }
    private var rest: String? { status.rest.flatMap { $0.isEmpty ? nil : $0 } }
    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            StatusSign(status: status)
            ViewThatFits(in: .horizontal) { row; stacked }
        }
    }
    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(status.lead.poster).font(.fiche(23, .title2)).foregroundStyle(ink).lineLimit(1)
            if let rest { Text(rest).font(.body).foregroundStyle(T.cobalt).lineLimit(1) }
        }
    }
    /// L'heure ne tient pas à côté : elle passe dessous.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            PosterText(text: status.lead, font: .fiche(21, .title2)).foregroundStyle(ink)
            if let rest { Text(rest).font(.body).foregroundStyle(T.cobalt) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s1)
    }
}

/// Le signe : sa forme parle avant sa couleur. Plein, ouvert ; à moitié, ferme bientôt ; barré, fermé ; anneau, à confirmer ; horloge, enregistré hors ligne.
private struct StatusSign: View {
    let status: OpenStatus
    @ScaledMetric(relativeTo: .title2) private var side: CGFloat = 13
    var body: some View {
        Group {
            if status.saved { KitIcon(.clock, size: 18, relativeTo: .title2).foregroundStyle(T.cobalt) } else { drawn.frame(width: side, height: side) }
        }
        .accessibilityHidden(true)
    }
    @ViewBuilder private var drawn: some View {
        switch status.state {
        case .open: Circle().fill(T.cobalt)
        case .soon: Circle().strokeBorder(T.cobalt, lineWidth: 2).background { Circle().fill(T.cobalt).mask { HStack(spacing: 0) { Rectangle(); Color.clear } } }
        case .unsure: Circle().strokeBorder(T.muted, lineWidth: 2)
        case .closed, .tempClosed, .closedForGood: Circle().fill(T.tomate).overlay { Rectangle().fill(T.crema).frame(width: side * 0.54, height: side * 0.18) }
        }
    }
}

/// Ce qui vient bientôt contredire l'état, puis d'où il sort et de quand. Déjà dit par la ligne de l'état.
struct StatusNotes: View {
    let notes: [String]
    @Environment(\.dynamicTypeSize) private var size
    /// Elles remontent sous l'état qu'elles précisent, et l'adresse se détache d'autant : la hauteur totale ne change pas.
    private var lift: CGFloat { notes.isEmpty || size.isAccessibilitySize ? 0 : 6 }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, -lift).padding(.bottom, lift)
        .allowsHitTesting(false) // elles mordent sur la ligne de l'état, qui reste touchable en entier
        .accessibilityHidden(true)
    }
}

struct AddressLine: View {
    let cafe: Cafe
    let far: String?
    var body: some View {
        let town = [cafe.postalCode, cafe.cityName].compactMap { $0 }.joined(separator: " ")
        SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 2) {
            Text(cafe.address + (town.isEmpty ? "" : ", \(town)")).font(.body).foregroundStyle(T.cobalt).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            if let far { Text(far).font(.body.monospacedDigit()).foregroundStyle(T.muted) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(["Adresse : \(cafe.address), \(town)", far.map { "à \($0)" }].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Y aller, et tamponner : la seule action Miel de l'écran.
struct FicheActions: View {
    /// On lit d'abord le passage du jour.
    let opening: Bool
    let go: () -> Void
    let stamp: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { pile } else {
            ViewThatFits(in: .horizontal) { // 320 points, ou un texte agrandi : le dessin de l'itinéraire s'efface, puis l'une passe sous l'autre
                HStack(alignment: .top, spacing: 10) { going(drawn: true).frame(width: size > .xLarge ? nil : 132); stamping }
                HStack(alignment: .top, spacing: 10) { going(drawn: false); stamping }
                pile
            }
        }
    }
    private var pile: some View { VStack(spacing: T.s3) { stamping; going(drawn: true) } }
    private func going(drawn: Bool) -> some View {
        Button { Haptic.action(); go() } label: {
            Group { if drawn { Label("Y aller", kit: .route) } else { Text("Y aller") } }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
        }
        .buttonStyle(ActStyle()).accessibilityHint("Ouvre l’itinéraire dans Plans")
    }
    private var stamping: some View {
        Button(action: stamp) {
            if opening { HStack(spacing: T.s2) { GrainTurn(); Text("Un instant…") } } else {
                Label { Text("Tamponner") } icon: { NavPicto(.stamp, size: 22) }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
            }
        }
        .buttonStyle(ActStyle(main: true)).accessibilityHint("Ouvre le tampon de ce café")
    }
}

/// Avant de toucher « Tamponner », pas après avoir tout rempli. Le réseau n'est en cause que si le téléphone n'en a pas.
struct UnsentNote: View {
    let retry: () async -> Void
    @ObservedObject private var dock = AppRouter.shared.dock
    var body: some View {
        SideBySide(alignment: .center) {
            Text(dock.online ? "Le service ne répond pas. Ton tampon risque de ne pas s’enregistrer." : "Tamponner demande du réseau\u{00A0}: rien ne s’enregistre hors ligne.")
                .font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button("Réessayer") { Haptic.action(); Task { await retry() } }.buttonStyle(SmallAct())
        }
    }
}

/// Tamponné aujourd'hui : l'empreinte est sur la fiche, et mène à son journal. Sa propre vue : la fiche n'observe pas le passeport.
struct TodayStamp: View {
    @ObservedObject var passport: PassportModel
    let cafe: String, journal: Journal?
    /// L'écart au-dessus, seulement s'il y a une empreinte.
    var above: CGFloat = 0
    let open: () -> Void
    var body: some View {
        TimelineView(.everyMinute) { tick in // elle ne passe pas minuit
            let now = Clock.now(tick.date)
            if let trace = passport.trace(cafe, now: now) ?? Stamp.Trace(journal, now: now) { face(trace).padding(.top, above).transition(.unveil(.top)) }
        }
    }
    private func face(_ trace: Stamp.Trace) -> some View {
        Button(action: open) {
            SideBySide(alignment: .center, gap: T.s4) {
                CachetView(id: trace.id, day: trace.day, side: 104, pale: !trace.confirmed)
                HStack(spacing: T.s2) {
                    PosterText(text: trace.text, font: .fiche(17)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    KitIcon(.chevronRight, size: 16).accessibilityHidden(true)
                }
            }
            .foregroundStyle(T.cobalt).padding(.vertical, T.s2).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(trace.text).accessibilityHint("Ouvre ton journal de ce café")
    }
}

// MARK: Le bon

/// Le bon, en petit ticket Praline : ce qu'il offre, jusqu'à quand. Le corps ouvre le bon et ses conditions, le talon ouvre l'écran du comptoir.
/// Il ne juge de rien : le comptoir vérifie.
struct FicheBon: View {
    let title: String, until: String
    /// L'identifiant du bon ; nil : plusieurs bons ici, on choisit d'abord.
    let bon: String?
    let open: () -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    private static let stub: CGFloat = 104
    var body: some View {
        Group {
            if size.isAccessibilitySize {
                VStack(spacing: 0) { words; Dashes(width: 2, ink: T.cobalt).padding(.horizontal, T.s4); talon }.background(T.praline)
            } else {
                HStack(spacing: 0) {
                    words
                    Dashes(upright: true, width: 2, ink: T.cobalt).padding(.vertical, 11)
                    talon.frame(width: Self.stub)
                }
                .frame(minHeight: 73).fixedSize(horizontal: false, vertical: true)
                .background { BonShape(stub: Self.stub).fill(T.praline) }
            }
        }
        .foregroundStyle(T.espresso)
    }
    private var words: some View {
        Button { Haptic.choice(); open() } label: {
            VStack(alignment: .leading, spacing: 1) {
                // Les deux polices réservent beaucoup de blanc : on le reprend, le ticket reste un petit ticket.
                Text(bon == nil ? "Tes bons ici" : "Ton bon ici").font(Annotation.font(15)).padding(.vertical, -3).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -1.5), anchor: .leading)
                PosterText(text: title, font: .fiche(19)).padding(.vertical, -4)
                if !until.isEmpty { Text(until).font(.footnote) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, T.s4).padding(.vertical, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel([title, until].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint(bon == nil ? "Affiche tes bons" : "Affiche le bon et ses conditions")
    }
    @ViewBuilder private var talon: some View {
        if let bon {
            Button { Haptic.action(); router.shop.counter = .init(id: bon) } label: {
                Text("Présenter").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: T.rowH, maxHeight: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityLabel("Présenter, \(title)").accessibilityHint("Affiche le code en grand, pour le comptoir")
        } else {
            Button { Haptic.choice(); open() } label: { KitIcon(.chevronRight, size: 20).frame(maxWidth: .infinity, minHeight: T.rowH, maxHeight: .infinity).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).accessibilityHidden(true) // la même action que le corps
        }
    }
}

/// Un ticket à bords nets : deux encoches rondes à l'aplomb du pointillé.
private struct BonShape: Shape {
    let stub: CGFloat
    func path(in r: CGRect) -> Path {
        let x = r.maxX - stub, n: CGFloat = 8
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: x - n, y: r.minY))
            p.addArc(center: CGPoint(x: x, y: r.minY), radius: n, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: x + n, y: r.maxY))
            p.addArc(center: CGPoint(x: x, y: r.maxY), radius: n, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// Fermé pour de bon : le grain s'est endormi devant la porte. Ce que le membre a vécu ici lui reste, et on ne le dit que s'il y a quelque chose.
struct ClosedNote: View {
    let kept: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        SideBySide(alignment: .bottom) {
            if kept { Text("Tes passages ici restent dans ton journal.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s5) }
            if !size.isAccessibilitySize || !kept { GrainView(.closed).frame(width: 190).frame(maxWidth: kept ? nil : .infinity, alignment: .trailing) }
        }
    }
}
