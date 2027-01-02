import SwiftUI

// Décider devant la porte : ouvert ou non, où, y aller ou tamponner, le bon qu'on peut présenter. Tout tient avant le premier défilement.

/// L'état, en affiche : un signe, un mot en Bowlby, l'heure à côté. Toucher la ligne mène aux horaires.
struct StatusLine: View {
    /// nil : on ne le sait pas encore ; la ligne garde sa place.
    let status: OpenStatus?
    let closed: Bool
    /// Ce qui se dit après l'état : un férié qui vient, la date d'une copie.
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
        .accessibilityLabel(([status?.spoken ?? "Horaires"] + notes.map(Heure.spoken)).joined(separator: ". ")).accessibilityHint(closed ? "" : "Affiche les horaires")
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

/// Ce qui vient bientôt contredire l'état. Déjà dit par la ligne de l'état.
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
        .accessibilityElement(children: .ignore).accessibilityLabel(["Adresse : \(cafe.address), \(town)", far.map { $0.first?.isNumber == true ? "à \($0)" : $0 }].compactMap { $0 }.joined(separator: ", "))
    }
}

/// « Y aller avec… » : l'app d'itinéraire de son choix, la dernière choisie en tête.
struct GoSheet: View {
    let cafe: Cafe
    @AppStorage("wc.directions") private var last = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var open
    @Environment(\.dynamicTypeSize) private var size
    /// L'ordre se fixe à l'ouverture : rien ne bouge sous le doigt.
    @State private var apps: [Directions] = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Affiche(tone: .miel, title: "Y aller avec…", lines: 1...2, pose: .orient, place: .beside, top: 64, side: 108, cap: 40)
                VStack(spacing: 0) {
                    ForEach(apps, id: \.self) { app in
                        Button { last = app.rawValue; open(app.url(cafe)); dismiss() } label: { NavRow(title: app.label) }
                            .buttonStyle(PressStyle()).accessibilityHint("Ouvre l’itinéraire vers \(cafe.shortName)")
                    }
                }
                .padding(.horizontal, T.s4).padding(.vertical, T.s3)
            }
        }
        .onAppear { if apps.isEmpty { apps = Directions.ordered(last: last) } }
        .overlay(alignment: .topTrailing) { CloseDisc { dismiss() }.padding(.top, T.s4).padding(.trailing, T.s4) }
        .background(T.crema.ignoresSafeArea())
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(500)]).presentationDragIndicator(.hidden).squareSheet()
        .tint(T.cobalt)
    }
}

/// Y aller, et tamponner : la seule action Miel de l'écran. Sans réseau, tamponner est impossible : « Réessayer » prend sa place, à sa taille, sans le
/// Miel. Le service seul répond mal : l'essai reste permis, l'avertissement est juste au-dessus (FicheTrouble). Visite du jour déjà confirmée : « Voir ma
/// visite » à la place, avec ou sans réseau, jusqu'à ce qu'un autre tampon soit possible (Stamp.act).
struct FicheActions: View {
    var act = Stamp.Act.stamp
    /// On lit d'abord le passage du jour.
    let opening: Bool
    /// La fiche n'a pas pu être relue.
    var failed = false
    let go: () -> Void
    let stamp: () -> Void
    var review: () -> Void = {}
    var retry: () async -> Void = {}
    @ObservedObject private var dock = AppRouter.shared.dock
    @State private var trying = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    /// La lecture a échoué et le téléphone n'a pas de réseau : les deux le disent, on ne retire rien sur un seul indice.
    private var cut: Bool { failed && !dock.online }
    var body: some View {
        Group {
            if size.isAccessibilitySize { pile } else {
                ViewThatFits(in: .horizontal) { // 320 points, ou un texte agrandi : le dessin de l'itinéraire s'efface, puis l'une passe sous l'autre
                    HStack(alignment: .top, spacing: 10) { going(drawn: true).frame(width: size > .xLarge ? nil : 132); main }
                    HStack(alignment: .top, spacing: 10) { going(drawn: false); main }
                    pile
                }
            }
        }
        .animation(still ? nil : Motion.change, value: cut).animation(still ? nil : Motion.change, value: act)
    }
    private var pile: some View { VStack(spacing: T.s3) { main; going(drawn: true) } }
    private func going(drawn: Bool) -> some View {
        Button { Haptic.action(); go() } label: {
            Group { if drawn { Label("Y aller", kit: .route) } else { Text("Y aller") } }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
        }
        .buttonStyle(ActStyle()).accessibilityHint("Choisis ton app d’itinéraire")
    }
    @ViewBuilder private var main: some View {
        if act == .review { reviewing.transition(.unveil(.bottom)) } else if cut { again.transition(.unveil(.bottom)) } else { stamping.transition(.unveil(.bottom)) }
    }
    private var stamping: some View {
        Button(action: stamp) {
            if opening { HStack(spacing: T.s2) { GrainTurn(); Text("Un instant…") } } else {
                Label { Text(act == .again ? "Tamponner à nouveau" : "Tamponner") } icon: { NavPicto(.stamp, size: 22) }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
            }
        }
        .buttonStyle(ActStyle(main: true)).accessibilityHint("Ouvre le tampon de ce café")
    }
    private var reviewing: some View {
        Button { Haptic.action(); review() } label: {
            Label { Text("Voir ma visite") } icon: { NavPicto(.passport, size: 22) }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
        }
        .buttonStyle(ActStyle()).accessibilityHint("Ouvre ton journal de ce café")
    }
    private var again: some View {
        Button { Haptic.action(); trying = true; Task { await Retry.seen(retry); trying = false } } label: {
            Label("Réessayer", kit: .refresh).fixedSize(horizontal: !size.isAccessibilitySize, vertical: false)
        }
        .buttonStyle(ActStyle(busy: trying)).disabled(trying).accessibilityHint("Relit la fiche. Tamponner demande du réseau.")
    }
}

/// Une relecture demandée au doigt se voit au moins une demi-seconde : sans réseau l'échec est immédiat, et le bouton ne ferait que clignoter.
@MainActor private enum Retry {
    static func seen(_ retry: () async -> Void) async {
        let began = ProcessInfo.processInfo.systemUptime
        await retry()
        let left = 0.5 - (ProcessInfo.processInfo.systemUptime - began)
        if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
    }
}

/// La fiche n'a pas pu être relue : la cause et ce qu'elle change, dites au-dessus des actions, pas après avoir tout rempli. Deux états, deux
/// papiers. Sans réseau : le panneau Miel du hors-ligne, et « Réessayer » a pris la place de « Tamponner » (FicheActions). Du réseau mais pas de
/// réponse : un papier clair barré de Tomate, l'essai reste permis, « Réessayer » est à côté de l'avertissement.
struct FicheTrouble: View {
    /// Il reste un tampon à prendre : sinon la panne ne le menace pas.
    var stamps = true
    let retry: () async -> Void
    @ObservedObject private var dock = AppRouter.shared.dock
    @State private var trying = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        ZStack { if dock.online { silent.transition(.unveil(.top)) } else { offline.transition(.unveil(.top)) } } // le réseau revient ou s'en va : un papier remplace l'autre
            .animation(still ? nil : Motion.change, value: dock.online)
    }

    private var offline: some View {
        words(.offline, sign: .offline, ink: T.cobalt, then: "Ouverture à confirmer." + (stamps ? " Tamponner demande du réseau." : ""))
            .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel)
    }
    /// Deux lignes au plus : la cause et « Réessayer » sur la première, ce qu'elle change sur la seconde. À trois lignes et un bouton à côté, le
    /// panneau poussait « Y aller » et « Tamponner » sous la barre. « Ouverture à confirmer » est déjà dit par l'état, « Horaire enregistré ».
    private var silent: some View {
        let risk = stamps ? "Ton tampon risque de ne pas s’enregistrer." : "Ta visite du jour est déjà enregistrée."
        return Group {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: T.s2) {
                    words(.silent, sign: .alert, ink: T.tomateText, then: risk).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Réessayer", action: again).buttonStyle(SmallAct()).disabled(trying).accessibilityHint("Relit la fiche")
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    KitIcon(.alert, size: 18, relativeTo: .footnote).foregroundStyle(T.tomateText).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                            Text(Trouble.silent.title).font(.footnote.bold()).foregroundStyle(T.tomateText).frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel("\(Trouble.silent.title). \(risk)")
                            Button(action: again) {
                                Text("Réessayer").font(.footnote.bold()).underline().foregroundStyle(T.cobalt)
                                    .padding(.vertical, 14).padding(.leading, T.s3).contentShape(Rectangle()) // une cible de 44, sans épaissir le panneau
                            }
                            .buttonStyle(PressStyle()).padding(.vertical, -14).disabled(trying).accessibilityHint("Relit la fiche")
                        }
                        Text(risk).font(.footnote).foregroundStyle(T.cobalt).accessibilityHidden(true) // dit avec la cause
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, T.s2).padding(.leading, T.s3 + 4).padding(.trailing, T.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(T.paperHi)
        .overlay(alignment: .leading) { Rectangle().fill(T.tomate).frame(width: 4).accessibilityHidden(true) }
    }
    private func again() { Haptic.action(); trying = true; Task { await Retry.seen(retry); trying = false } }
    /// La cause en gras, à l'encre de son état ; ce qu'elle change, dessous, en Cobalt. Une seule phrase pour VoiceOver.
    private func words(_ cause: Trouble, sign: KitIcon.Name, ink: Color, then rest: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            KitIcon(sign, size: 18, relativeTo: .footnote).foregroundStyle(ink)
            VStack(alignment: .leading, spacing: 1) {
                Text(cause.title).font(.footnote.bold()).foregroundStyle(ink)
                Text(rest).font(.footnote).foregroundStyle(T.cobalt)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(cause.title). \(rest)")
    }
}

/// Ce qu'on sait du passage d'aujourd'hui, à chaque minute : dit par le tampon, gardé par le téléphone, ou lu dans le journal. Sa propre vue : la fiche
/// n'observe pas le passeport.
struct FicheToday<Content: View>: View {
    @ObservedObject var passport: PassportModel
    let cafe: String, journal: Journal?, zone: Calendar
    @ViewBuilder let content: (Stamp.Trace?, Date) -> Content
    var body: some View {
        TimelineView(.everyMinute) { tick in // elle ne passe pas minuit
            let now = Clock.now(tick.date)
            VStack(alignment: .leading, spacing: 0) { content(passport.trace(cafe, now: now) ?? Stamp.Trace(journal, now: now, in: zone), now) }
        }
    }
}

/// Tamponné aujourd'hui : l'empreinte est sur la fiche, et mène à son journal.
struct TodayStamp: View {
    let passport: PassportModel
    let cafe: String, journal: Journal?, zone: Calendar
    /// L'écart au-dessus, seulement s'il y a une empreinte.
    var above: CGFloat = 0
    let open: () -> Void
    var body: some View {
        FicheToday(passport: passport, cafe: cafe, journal: journal, zone: zone) { trace, _ in
            if let trace { face(trace).padding(.top, above).transition(.unveil(.top)) }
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

// MARK: Le premier écran

/// La place du premier écran, donnée par la fiche : entre les commandes du haut et la réserve de la barre, puis cette réserve jusqu'au bord.
struct FirstScreen: Equatable {
    var room: CGFloat = 0, below: CGFloat = 0
    /// Le repère où la fiche mesure ses pièces : le haut de la page.
    static let page = "fiche"
}
extension EnvironmentValues { @Entry var firstScreen = FirstScreen() }

/// Le bon ou l'empreinte du jour arrivent après la photo, et en très grand texte ils sont hauts : la barre les couperait en deux. La pièce tient
/// entière au-dessus du tampon, ou elle descend sous le premier écran (HeroHeight.push). Le repère est pris au-dessus de l'écart : il ne bouge pas
/// quand la pièce descend.
/// `clear` : hors de la fiche (`wholeAboveDock`). La ligne est alors le bas de la zone sûre, au-dessus du sommet du tampon : rien ne se lit entre la
/// capsule et le bord. En très grand texte, la barre a sa bande de papier (`dockApart`) et rien ne passe dessous : la pièce reste où elle est.
struct WholeOrBelow: ViewModifier {
    var clear = false
    /// Ce qui doit tenir avec la pièce : un intertitre ne reste pas seul au-dessus de la barre, sa première ligne partie dessous.
    var next: CGFloat = 0
    /// La hauteur de la tête qui doit tenir, quand la pièce est plus longue que l'écran (une rubrique : son titre et sa phrase). nil : la pièce entière.
    var only: CGFloat?
    @Environment(\.firstScreen) private var screen
    @Environment(\.dockApart) private var apart
    @State private var top: CGFloat = 0
    @State private var height: CGFloat = 0
    func body(content: Content) -> some View {
        let tall = only ?? height
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: clear && apart ? 0 : HeroHeight.push(top: top, height: tall > 0 ? tall + next : 0, room: screen.room, below: screen.below, clear: clear))
                .background(alignment: .top) {
                    GeometryReader { g in
                        let y = g.frame(in: .named(FirstScreen.page)).minY
                        Color.clear.onAppear { top = y }.onChange(of: y) { top = $0 }
                    }
                    .frame(height: 0)
                }
                .accessibilityHidden(true)
            content.background(GeometryReader { g in Color.clear.onAppear { height = g.size.height }.onChange(of: g.size.height) { height = $0 } })
        }
    }
}

/// La place du premier écran, pour un défilement qui n'est pas la fiche. Prise une fois et gardée tant que l'écran ne change pas de taille : un
/// clavier qui monte ne fait pas descendre les pièces.
private struct FirstScreenRoom: ViewModifier {
    @State private var memo = Memo()
    func body(content: Content) -> some View {
        GeometryReader { screen in content.environment(\.firstScreen, memo.space(room: screen.size.height, below: screen.safeAreaInsets.bottom)) }
    }
    @MainActor private final class Memo {
        private var first: FirstScreen?
        func space(room: CGFloat, below: CGFloat) -> FirstScreen {
            if let first, abs(first.room + first.below - room - below) < 1 { return first }
            let now = FirstScreen(room: room, below: below)
            first = now
            return now
        }
    }
}

extension View {
    /// La règle de la fiche, pour tout écran : à l'arrivée, une ligne ou un groupe qui ne tient pas entier au-dessus du tampon commence sous le
    /// premier écran. Trois poses : `firstScreen()` autour du défilement, `firstScreenPage()` sur ce qui défile, `wholeAboveDock()` sur chaque pièce
    /// qui pourrait tomber sur la barre. Sans les deux premières, la troisième ne fait rien.
    func firstScreen() -> some View { modifier(FirstScreenRoom()) }
    func firstScreenPage() -> some View { coordinateSpace(name: FirstScreen.page) }
    /// `next` : la hauteur de ce qui suit et doit rester avec (la première ligne sous un intertitre).
    func wholeAboveDock(next: CGFloat = 0) -> some View { modifier(WholeOrBelow(clear: true, next: next)) }
    /// La même règle pour une pièce plus longue que l'écran : seule sa tête, haute de `head`, doit tenir. Sinon la pièce entière commence dessous.
    func headAboveDock(_ head: CGFloat) -> some View { modifier(WholeOrBelow(clear: true, only: head)) }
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
