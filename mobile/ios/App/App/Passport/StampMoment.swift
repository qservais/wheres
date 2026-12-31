import SwiftUI

/// Toute la visite sur une même page Cobalt : le billet attend son tampon, le site répond, le tampon tombe, « Tamponné ! » barre l'écran, et le billet
/// devient le ticket. S'il a donné un sticker, l'aplat Praline monte, puis le sticker reste collé sur le ticket. La page garde sa taille du début à la
/// fin, et l'action a sa place à elle en bas : rien ne passe dessous.
/// Rien ici ne part avant la réponse du serveur. Un toucher finit la scène en cours, jamais la suivante. VoiceOver et « Réduire les animations » :
/// tout est posé d'emblée, la vibration reste.
struct StampMoment<Head: View, Under: View, Foot: View>: View {
    /// nil : la visite n'est pas envoyée, ou sa réponse n'est pas là.
    let ticket: Stamp.Ticket?
    let cafe: Cafe
    let place: VisitCard.Place
    @ObservedObject var passport: PassportModel
    /// Ce que le serveur ou la position ont répondu, sous le billet. En très grand texte, la page y va d'elle-même : sinon l'échec resterait hors de vue.
    let news: String?
    /// Avant la réponse : le titre et « Fermer », puis, sous le billet, ce qui n'a pas sa place en bas en très grand texte.
    @ViewBuilder let head: Head
    @ViewBuilder let under: Under
    /// Avant la réponse : les actions. Après, « Ranger le ticket » prend leur place.
    @ViewBuilder let foot: Foot

    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    /// « Tamponné ! », du choc au ticket.
    @State private var word = false
    /// Le papier accuse le coup, du choc à son retour : tout le billet s'enfonce, pas la seule empreinte.
    @State private var dent = InkTime.hit
    /// Le grain est venu se poser debout sur le bord du billet, le tampon reparti.
    @State private var perched = false
    @State private var rushed = false
    @State private var laid = false
    @State private var counted = 0.0
    @State private var open = false
    /// Donnés par la réponse du tampon, sinon lus dans le Passeport. nil tant qu'on lit.
    @State private var won: [Passport.Sticker]?
    /// Ceux de la scène Praline, puis ceux qui sont restés sur le ticket.
    @State private var shown: [Passport.Sticker] = []
    @State private var glued: [Passport.Sticker] = []
    /// La scène est finie : le facultatif peut venir.
    @State private var settled = false
    /// « Ajouter un souvenir » est déplié.
    @State private var keeping = false
    @State private var away = false
    /// Le titre, le papier sous la photo, les actions : mesurés tant que rien n'est envoyé, figés ensuite.
    @State private var crown: CGFloat = 0
    @State private var paper: CGFloat = 0
    @State private var feet: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var size

    /// Tout sauf la photo. nil : pas encore mesuré, ou très grand texte, où la page défile.
    private var around: CGFloat? { size.isAccessibilitySize || crown == 0 || paper == 0 || feet == 0 ? nil : crown + paper + feet + T.s5 + T.s2 + T.s3 }
    private func keep(_ height: CGFloat, _ held: Binding<CGFloat>) {
        guard abs(height - held.wrappedValue) > 0.5 else { return }
        withAnimation(still || held.wrappedValue == 0 ? nil : Motion.change) { held.wrappedValue = height }
    }

    private var calm: Bool { still || UIAccessibility.isVoiceOverRunning }
    private var staged: Bool { ticket?.fresh == true && !calm && !rushed }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                page(VisitFit(g.size, around: around))
                base
            }
            .overlay(alignment: .bottom) { if word { StampedBand().padding(.bottom, g.size.height < 700 ? T.s4 : g.size.height * 0.03).transition(.flood(.leading, bleed: 40)) } }
            .accessibilityHidden(!shown.isEmpty)
        }
        .overlay {
            if !shown.isEmpty {
                StickerReveal(stickers: shown, onStuck: stick, onBoard: AppRouter.isV3 ? { dismiss(); router.nav.push(.passport(.board(.all))) } : nil, onContinue: back)
                    .transition(.flood(.bottom))
            }
        }
        .task(id: ticket?.visitId) { await read() }
        .task(id: ticket?.visitId) { if let ticket, !inks(ticket) { lay() } } // rien à encrer : le ticket vient tout de suite
        #if DEBUG
        .onChange(of: router.anchor) { step in // pilote de debug : « scroll:feuille:passer », « scroll:feuille:detail », « scroll:feuille:suite », « scroll:feuille:souvenir », « scroll:feuille:stickers »
            if step == "feuille:ranger", laid { router.anchor = nil; putAway() }
            else if step == "feuille:passer" { pass(); router.anchor = nil } else if step == "feuille:detail" { open = true; router.anchor = nil }
            else if step == "feuille:souvenir", settled { keeping = true; router.anchor = nil } else if step == "feuille:stickers", settled { router.anchor = nil; again() }
            else if step == "feuille:suite", settled, let then = ticket?.then { router.anchor = nil; go(then) }
        }
        #endif
    }

    private func page(_ fit: VisitFit) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    if !laid { // sa place reste jusqu'au ticket : le billet ne bouge pas sous le tampon
                        head.modifier(Tall { keep($0, $crown) }).modifier(Unveil(p: ticket == nil ? 1 : 0, from: .top)).animation(calm ? nil : Motion.sheetOut, value: ticket == nil)
                            .allowsHitTesting(ticket == nil).accessibilityHidden(ticket != nil).transition(.identity)
                    }
                    card(fit).padding(.top, laid ? (perched ? Perche.side * 0.9 : 30) : 0)
                    if ticket == nil { under.padding(.top, T.s5).id("dessous") }
                    if settled, let ticket { after(ticket).padding(.top, T.s4).transition(.unveil(.top)) }
                }
                .padding(.horizontal, T.s4).padding(.bottom, T.s5).frame(maxWidth: .infinity).id("haut")
            }
            .overflows(ticket != nil && !settled).preference(key: ToolUp.self, value: ticket != nil && !settled) // le tampon repart, et le grain saute, par le haut de l'écran, pas par une coupe
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { finish() }) // pas sur le bas : son bouton quitte la scène, il ne la finit pas
            // Défilée pour lire, sur un petit écran ou en très grand texte : le coup se voit, puis le ticket s'ouvre sur son titre.
            .onChange(of: ticket?.visitId) { id in if id != nil { withAnimation(still ? nil : Motion.sheetOut) { reader.scrollTo("place", anchor: .center) } } }
            .onChange(of: news) { now in
                guard size.isAccessibilitySize, ticket == nil else { return }
                withAnimation(still ? nil : Motion.change) { reader.scrollTo(now == nil ? "place" : "dessous", anchor: now == nil ? .center : .top) }
            }
            .onChange(of: laid) { now in if now { withAnimation(still ? nil : InkTime.pace(Motion.land)) { reader.scrollTo("haut", anchor: .top) } } }
            .onChange(of: open) { now in
                guard now else { return }
                Task { await InkTime.pause(0.05); withAnimation(still ? nil : Motion.change) { reader.scrollTo("ticket", anchor: .bottom) } }
            }
            .onChange(of: keeping) { now in // les pastilles se déplient au-dessus du bouton, jamais dessous
                guard now else { return }
                Task { await InkTime.pause(0.05); withAnimation(still ? nil : Motion.change) { reader.scrollTo("souvenir", anchor: .bottom) } }
            }
        }
    }

    private func card(_ fit: VisitFit) -> some View {
        VisitCard(cafe: cafe, place: place, fit: fit, ticket: ticket, laid: laid, rushed: rushed, counted: counted, open: $open, glued: glued, onStickers: again, onHit: hit, onPaper: { keep($0, $paper) })
            .modifier(PageDent(share: dent, settled: calm)).modifier(Unveil(p: away ? 0 : 1, from: .top, bleed: 40)).offset(y: away ? -10 : 0)
            .overlay(alignment: .topTrailing) { if perched, !away { Perche(hops: staged).padding(.trailing, T.s4).offset(y: -Perche.over).transition(.asymmetric(insertion: .identity, removal: .unveil(.bottom, bleed: 20))) } }
            .zIndex(1)
    }

    /// Le bas de la page : une seule action principale à la fois.
    private var base: some View {
        VStack(spacing: 0) {
            if ticket == nil { foot.modifier(Tall { keep($0, $feet) }).transition(.unveil(.top)) } else if laid, !away {
                Button("Ranger le ticket") { putAway() }.buttonStyle(ActStyle(main: true, on: .cobalt)).transition(.unveil(.bottom))
            }
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s3).frame(maxWidth: .infinity)
        .background(T.cobalt)
        .animation(calm ? nil : Motion.sheetOut, value: ticket == nil)
    }

    // MARK: Après le ticket

    /// Sous le billet, des lignes et rien de plus : le ticket se range tout de suite, sans rien remplir. Une seule proposition à la fois (le bon à
    /// déclarer, la question du site quand il en pose une, sinon la suite du serveur, Stamp.Ticket.Then, sur une ligne), puis « Ajouter un souvenir »,
    /// replié : la boisson, la note et la photo n'en sortent que si on le demande.
    @ViewBuilder private func after(_ t: Stamp.Ticket) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if !t.won.isEmpty, glued.isEmpty { waiting(t.won.count).padding(.bottom, T.s2) }
            if AppRouter.isV3 {
                if let bon = t.bon {
                    BonAsk(title: bon.title) { dismiss(); router.visit(ShopScreen.bon(bon.id).site) }.padding(.bottom, T.s2)
                } else if let q = t.question {
                    QuestionAsk(question: q, visit: t.visitId)
                } else {
                    next(t)
                }
                Souvenir(visit: t.visitId, model: router.write, open: $keeping) { write(t) }.id("souvenir")
            } else if let url = t.url(cafe: cafe.url) {
                CobaltLink("Voir mon ticket") { dismiss(); passport.shownOnSite(t.won); router.showTicket(cafe, url) }
                    .accessibilityHint("Ouvre le ticket complet sur le site\u{00A0}: stickers, note, photo")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// La suite, juste sous le billet : la phrase du serveur et son lien, sur une seule ligne. « Ranger le ticket » reste le bouton. Un café fermé pour
    /// de bon ne demande pas d'avis.
    @ViewBuilder private func next(_ t: Stamp.Ticket) -> some View {
        if let then = t.then, then.way != .review || cafe.status != "closed" { ThenLine(text: then.text, cta: then.cta) { go(then) } }
    }
    private func go(_ then: Stamp.Ticket.Then) {
        dismiss()
        switch then.way {
        case .site(let path): router.visit(path)
        case .review: router.write(.review(Spot(id: cafe.id, name: cafe.shortName)))
        }
    }
    private func write(_ t: Stamp.Ticket) { dismiss(); router.write(.visit(t.visitId)) }
    /// Leur dessin n'est pas arrivé : ils ne sont pas perdus, et le Passeport les collera.
    private func waiting(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(n == 1 ? "1 sticker gagné" : "\(n) stickers gagnés").font(.body.bold())
            Text(n == 1 ? "Il t’attend dans ton passeport." : "Ils t’attendent dans ton passeport.").font(.body).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(T.crema).accessibilityElement(children: .combine)
    }

    // MARK: La suite des gestes

    private func inks(_ t: Stamp.Ticket) -> Bool { t.fresh || t.status != .confirmed && !t.back }
    /// « Une note » ou « Une photo » met une autre feuille à la place : celle-ci s'efface, plus rien ne s'y colle.
    private var there: Bool { if case .stamp = router.sheet { return true } else { return false } }

    private func read() async {
        guard let ticket, won == nil else { return } // la feuille reparaît : ils sont déjà là
        let got = await passport.bring(ticket.won)
        let _: Bool? = await firstAnswer(within: 3) { // collés dessinés, jamais une page blanche ; un dessin qui traîne ne retient pas les autres
            await withTaskGroup(of: Void.self) { all in for s in got { all.addTask { await passport.art(s) } } }
            return true
        }
        if !Task.isCancelled { won = got }
    }
    /// Le tampon a touché le papier.
    private func hit() {
        guard ticket != nil, !laid else { return }
        guard staged else { return lay() }
        withAnimation(InkTime.pace(Motion.scene(0.25))) { dent = InkTime.hit + 3 / InkTime.poses }
        withAnimation(InkTime.pace(Ease.pose.over(0.24))) { word = true }
        Task {
            await InkTime.pause(6 / 12) // le tampon a quitté la page
            guard !laid else { return }
            perched = true
            withAnimation(InkTime.pace(Ease.pose.over(0.16))) { word = false } // un seul « Tamponné ! » à la fois
            await InkTime.pause(max(0.16, InkTime.ticket - 6 / 12)); lay()
        }
    }
    private func lay() {
        guard ticket != nil, !laid else { return }
        if ticket?.fresh == true { perched = true }
        withAnimation(still ? Motion.touch : InkTime.pace(Motion.land)) { laid = true; word = false }
        Task {
            if calm || rushed { counted = 1 } else {
                await InkTime.pause(0.45)
                withAnimation(InkTime.pace(Motion.scene(0.45))) { counted = 1 }
            }
            await follow()
        }
    }
    /// Le ticket se lit d'abord ; le sticker vient ensuite, s'il est prêt. Passé trois secondes, il ne coupe plus la parole : le Passeport le collera.
    private func follow() async {
        await InkTime.pause(calm || rushed ? 0.35 : 1.05) // le compte finit, puis se lit
        if ticket?.won.isEmpty == false {
            for _ in 0..<60 where won == nil && there && !away { try? await Task.sleep(nanoseconds: 50_000_000) }
            if let won, !won.isEmpty, there, !away { return withAnimation(still ? Motion.touch : InkTime.pace(Motion.flat)) { shown = won } }
        }
        settle()
    }
    private func settle() { if !away { withAnimation(still ? Motion.touch : Motion.change) { settled = true } } }

    /// Un toucher : le tampon en l'air s'efface, le cachet est là, le ticket aussi. Le sticker, lui, garde sa scène.
    private func finish() {
        guard ticket != nil, !laid else { return }
        rushed = true // InkImpact pose tout, et appelle `hit` s'il n'avait pas encore touché
        if dent != InkTime.hit { lay() }
    }
    /// Vu ici : le Passeport ne le révélera pas une seconde fois. Fermée avant, la feuille le lui laisse.
    private func stick(_ s: Passport.Sticker) {
        guard there else { return }
        passport.stuck(s.id)
        if UIAccessibility.isVoiceOverRunning, s.id == shown.last?.id { // après ce qu'il est en train de dire
            UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: Passport.said(shown), attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        }
    }
    /// Retour au ticket : le sticker y reste.
    private func back() {
        let kept = shown
        withAnimation(still ? Motion.touch : InkTime.pace(Motion.flat)) { shown = [] }
        withAnimation(still ? nil : InkTime.pace(Motion.morph)) { glued = kept }
        settle()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }
    /// Les stickers du ticket, touchés : l'aplat Praline les remontre. Ils sont déjà comptés comme vus, et « Continuer » les recolle où ils étaient.
    private func again() {
        guard laid, settled, !glued.isEmpty, shown.isEmpty, !away else { return }
        Haptic.choice()
        withAnimation(still ? Motion.touch : InkTime.pace(Motion.flat)) { shown = glued }
    }
    private func putAway() {
        guard !away else { return }
        Haptic.action()
        withAnimation(still ? nil : InkTime.pace(.easeIn(duration: InkTime.leaving))) { away = true; settled = false }
        Task { if !still { await InkTime.pause(InkTime.leaving) }; dismiss() }
    }
    #if DEBUG
    private func pass() {
        if shown.isEmpty { finish() } else { shown.forEach { passport.stuck($0.id) }; back() }
    }
    #endif
}

/// Le tampon et le grain passent sous l'heure : la bande Cobalt de `StampSheet` s'efface devant eux.
struct ToolUp: PreferenceKey { static let defaultValue = false; static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() } }

private extension View {
    /// Avant iOS 17, il est coupé sous l'heure.
    @ViewBuilder func overflows(_ on: Bool) -> some View { if #available(iOS 17, *) { scrollClipDisabled(on) } else { self } }
}

/// Le tampon reparti, le grain surgit de derrière le billet, bras levés, et retombe dessus. Temps et hauteurs de `src/scripts/grand-tampon.ts`.
private struct Perche: View {
    static let side: CGFloat = 92, over = side * 0.93
    let hops: Bool
    @State private var began = Date()
    @State private var landed = false
    var body: some View {
        Group {
            if hops, !landed { TimelineView(.animation) { now in Self.leap(now.date.timeIntervalSince(began) * 1000 / InkTime.slow) } } else { GrainDrawing(move: .celebrate, ms: GrainMove.celebrate.length, paper: true) }
        }
        .frame(width: Self.side, height: Self.side).allowsHitTesting(false).accessibilityHidden(true)
        .task { began = Date(); await InkTime.pause(1.07); landed = true }
    }
    private static let rises: [GrainCurve.Key] = [(0, 1.02, false), (170, -0.2, false), (370, 0, true)]
    private static let gesture: [GrainCurve.Key] = [(0, 150, false), (170, 334, false), (370, 520, false), (840, 1070, false)]
    private static let squash: [GrainCurve.Key] = [(0, 1.05, false), (170, 1.05, false), (370, 0.92, true), (470, 1.02, false), (560, 1, false)]
    private static func leap(_ ms: Double) -> some View {
        let tall = GrainCurve.read(squash, ms)
        return GrainDrawing(move: .celebrate, ms: GrainCurve.read(gesture, ms), paper: true)
            .scaleEffect(x: 1 / tall, y: tall, anchor: UnitPoint(x: 0.5, y: 0.94)).offset(y: GrainCurve.read(rises, ms) * side)
            .mask(alignment: .top) { Rectangle().padding(.horizontal, -side).padding(.top, -2 * side).frame(height: ms < 150 ? over : 4 * side, alignment: .top) } // derrière le billet, jusqu'à ce qu'il en passe le bord
    }
}

/// « Tamponné ! » : une bande Miel de bord à bord, de travers, qui passe au choc et s'en va avec le ticket.
private struct StampedBand: View {
    var body: some View {
        Text("Tamponné\u{00A0}!".poster).font(.custom("BowlbyOne-Regular", size: 51, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge).foregroundStyle(T.cobalt).padding(.horizontal, T.s3)
            .frame(maxWidth: .infinity, minHeight: 104).background { T.miel.padding(.horizontal, -40) }
            .rotationEffect(.degrees(-4)).allowsHitTesting(false).accessibilityHidden(true) // le ticket le dit
    }
}

/// La suite d'une visite, en une ligne qui se touche d'un bout à l'autre : ce qu'il reste à faire, puis les mots du lien et sa flèche. Sans phrase,
/// le lien seul. En très grand texte, la phrase passe au-dessus du lien.
private struct ThenLine: View {
    let text: String?
    let cta: String
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button(action: act) {
            Group {
                if let text, !size.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) { // tout sur une ligne ; une phrase longue passe au-dessus du lien, dans la même ligne à toucher
                        HStack(alignment: .firstTextBaseline, spacing: T.s3) { said(text).lineLimit(1); Spacer(minLength: 0); link.fixedSize() }
                        VStack(alignment: .leading, spacing: 2) { said(text); link }
                    }
                } else {
                    VStack(alignment: .leading, spacing: T.s1) { if let text { said(text) }; link }
                }
            }
            .foregroundStyle(T.crema).padding(.vertical, T.s2).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
    private func said(_ text: String) -> some View { Text(text).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
    private var link: some View {
        HStack(spacing: T.s1) {
            Text(cta).font(.subheadline.bold()).underline().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            KitIcon(.arrowRight, size: 16, relativeTo: .subheadline)
        }
    }
}

/// Une action qui n'est pas la principale, sur le Cobalt : des mots soulignés, 44 pt sous le doigt.
struct CobaltLink: View {
    let title: String
    let act: () -> Void
    init(_ title: String, act: @escaping () -> Void) { self.title = title; self.act = act }
    var body: some View {
        Button(action: act) {
            Text(title).font(.body.bold()).underline().multilineTextAlignment(.leading).foregroundStyle(T.crema).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

/// Le pli du livre, au bord d'une page : deux aplats à bord net.
struct PageFold: View {
    var body: some View { HStack(spacing: 0) { T.espresso.opacity(0.06).frame(width: 9); T.espresso.opacity(0.16).frame(width: 1.5) }.accessibilityHidden(true) }
}
