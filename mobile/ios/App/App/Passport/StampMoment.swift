import SwiftUI

/// Le site a répondu. D'abord une page de passeport, et rien d'autre ; le tampon y tombe en grand, l'encre prend, et c'est le choc qui dit
/// « Tamponné ! ». Puis le cachet se range, les stickers gagnés se collent un par un, les woffees comptent.
/// Rien ici ne part avant sa réponse. Un toucher va droit à la fin. VoiceOver, « Réduire les animations » et une visite seulement notée : tout est
/// là d'emblée, le cachet se pose en fondu.
struct StampMoment<Foot: View>: View {
    let ticket: Stamp.Ticket
    let cafe: Cafe
    @ObservedObject var passport: PassportModel
    /// L'action, en bas : elle vient avec le titre.
    @ViewBuilder let foot: Foot
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size

    /// Ce qui est arrivé jusqu'ici. La page ne bouge qu'une fois : au repos (`rest`), elle cède d'un coup toute la place de la suite, qui s'y pose ensuite.
    private enum Step: Int { case page, title, rest, receipt }
    @State private var step = Step.page
    /// Le geste entier, de 0 à 1 (Strike) : le tampon, le papier et l'encre lisent le même temps, aucun ne part avant l'autre.
    @State private var strike = 0.0
    @State private var wet = 1.0
    @State private var shock = Premier()
    /// Donnés par la réponse du tampon, sinon lus dans le Passeport. nil tant qu'on lit.
    @State private var won: [Passport.Sticker]?
    /// Leur place est faite, tous ensemble (nil : pas encore lus), puis ils se collent l'un après l'autre.
    @State private var laid: [Passport.Sticker]?
    @State private var stuck: Set<String> = []
    /// Déjà partis se coller : chacun une fois.
    @State private var given: Set<String> = []
    @State private var counted = false
    @State private var over = false
    @State private var unfolded = false
    /// Les cachets d'avant, si le Passeport est déjà lu : la page est la sienne. Fixés à l'ouverture, ils ne bougent plus.
    @State private var around: [Passport.Visit] = []
    @State private var room = CGSize.zero
    /// La hauteur avant que l'action n'arrive en bas : le grand cachet se mesure à elle, il ne change pas de taille en route.
    @State private var full: CGFloat = 0
    @State private var words: CGFloat = 0

    /// Une visite nouvelle ici : confirmée à l'instant, ou notée. Un tampon du jour déjà pris, ou un retour, ne s'encre pas une seconde fois.
    private var stamps: Bool { ticket.fresh || ticket.status != .confirmed && !ticket.back }
    private var staged: Bool { ticket.fresh && !still && !UIAccessibility.isVoiceOverRunning }
    private func came(_ s: Step) -> Bool { !staged || step.rawValue >= s.rawValue }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if stamps { paper.padding(.horizontal, T.s4) }
                        said.transformEffect(.identity).background(GeometryReader { g in Color.clear.preference(key: Words.self, value: g.size.height) })
                    }
                    .background(Measure())
                }
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { if !over { finish() } }) // pas sur le pied : son bouton quitte la scène, il ne la finit pas
                .background(GeometryReader { g in Color.clear.onAppear { room = g.size; full = g.size.height }.onChange(of: g.size) { v in if !came(.rest) { full = v.height }; withAnimation(step == .page ? nil : pace(Motion.morph)) { room = v } } })
                .onChange(of: unfolded) { open in // la feuille est déjà pleine : les lignes viennent sous les yeux
                    guard open else { return }
                    Task { await pause(0.05); withAnimation(still ? nil : Motion.change) { reader.scrollTo("ticket", anchor: .bottom) } }
                }
            }
            if came(.rest) {
                foot.padding(.horizontal, T.s4).padding(.vertical, T.s3).background(T.crema).overlay(alignment: .top) { if ticket.fresh || size.isAccessibilitySize { PaperEdge() } }.background(Measure()) // une feuille à la taille de son contenu ne coupe rien : pas de filet
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) { // hors du défilement : il vient d'au-dessus de la page, rien ne lui coupe la tête
            if staged, !over { Color.clear.frame(width: big, height: big).modifier(Falling(share: strike, side: big)).frame(height: tall).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .onPreferenceChange(Words.self) { h in withAnimation(step == .page ? nil : pace(Motion.morph)) { words = h } } // la page se range à mesure, le haut ne bouge pas
        .onAppear { around = Array((passport.heard.value?.recent ?? []).filter { $0.id != ticket.visitId }.prefix(4)) }
        .task {
            guard won == nil else { return } // la feuille reparaît : ils sont déjà là
            let got = await passport.bring(ticket.won)
            let _: Bool? = await firstAnswer(within: 3) { // collés dessinés, jamais une page blanche ; un dessin qui traîne ne retient pas les autres
                await withTaskGroup(of: Void.self) { all in for s in got { all.addTask { await passport.art(s) } } }
                return true
            }
            guard !Task.isCancelled else { return }
            won = got
        }
        .task { await play() }
        .onChange(of: won) { _ in if over { lay(); stick(won ?? []) } } // arrivés après la fin : ils se collent quand même
        #if DEBUG
        .onChange(of: router.anchor) { if $0 == "feuille:passer" { finish(); router.anchor = nil } else if $0 == "feuille:detail" { unfolded = true; router.anchor = nil } }
        #endif
    }

    private var said: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            VStack(alignment: .leading, spacing: T.s1) {
                PosterText(text: ticket.title.replacingOccurrences(of: " !", with: "\u{00A0}!"), font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !ticket.fresh { Text(ticket.text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) } // confirmée à l'instant : le cachet l'a dit, la règle est dans le détail
            }
            .opacity(came(.title) ? 1 : 0).accessibilityHidden(!came(.title)) // sa place est là dès le début : la page ne bouge pas sous le tampon
            if came(.rest), !ticket.won.isEmpty, let laid { stickers(laid) } // encore en lecture : rien, plutôt qu'un nombre sans dessin
            if came(.rest) { after.opacity(came(.receipt) ? 1 : 0).allowsHitTesting(came(.receipt)).accessibilityHidden(!came(.receipt)) }
        }
        .padding(.horizontal, T.s4).padding(.vertical, T.s4).frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var after: some View {
        if ticket.fresh || ticket.woffees > 0 || !ticket.context.isEmpty || !ticket.lines.isEmpty { receipt.id("ticket") }
        if AppRouter.isV3 {
            if let bon = ticket.bon { BonAsk(title: bon.title) { dismiss(); router.visit(ShopScreen.bon(bon.id).site) } }
            if let q = ticket.question { QuestionAsk(question: q, visit: ticket.visitId) }
        }
    }

    // MARK: La page

    private var side: CGFloat { size.isAccessibilitySize ? 120 : 148 }
    private var day: String { ticket.visitedOn ?? Heure.key(ticket.confirmedAt ?? Clock.now()) }

    private var wide: CGFloat { max(0, room.width - T.s4 * 2) }
    private var least: CGFloat { side + T.s5 * 2 }
    /// Une page du passeport : elle remplit ce que le reste laisse, et n'est jamais plus basse que son cachet.
    private var tall: CGFloat { ticket.fresh ? max(least, room.height - words) : least }
    private var big: CGFloat { staged ? max(side, min(wide * 0.74, full * 0.46, 300)) : side }

    private var paper: some View {
        let near = max(0, min(84, (wide - side) / 2 - T.s2, (least - T.s2 * 3) / 2)) // deux l'un sous l'autre tiennent, même la page rangée
        return T.paperHi
            .overlay(alignment: .leading) { PageFold() }
            .overlay {
                ForEach(Array(around.enumerated()), id: \.element.id) { n, v in // aux quatre coins, comme ils sont venus
                    CachetView(id: v.id, day: v.day, side: near, pale: v.status != .confirmed)
                        .position(x: n % 2 == 0 ? near / 2 + T.s2 : wide - near / 2 - T.s2, y: tall * (n < 2 ? 0.25 : 0.75) + (tall > least * 1.2 ? CGFloat(n % 2 == 0 ? -3 : 4) : 0))
                }
            }
            .overlay {
                CachetView(id: ticket.visitId, day: day, side: big, pale: !ticket.fresh, wet: ticket.fresh ? wet : 0)
                    .modifier(Strike(share: strike, side: big, inks: staged && !over) { if shock.come() { StampShock.hit() }; arrive(.title) })
                    .scaleEffect(came(.rest) ? side / big : 1)
            }
            .frame(height: tall).clipped()
            .modifier(Dent(share: staged ? strike : 0))
    }

    // MARK: Les stickers

    private func stickers(_ laid: [Passport.Sticker]) -> some View {
        let n = laid.isEmpty ? ticket.won.count : laid.count, side: CGFloat = ticket.won.count < 3 ? 100 : 88
        return VStack(alignment: .leading, spacing: T.s2) {
            Text(n == 1 ? "1 sticker gagné" : "\(n) stickers gagnés").font(.body.bold()).foregroundStyle(T.cobalt).contentTransition(.identity)
            if laid.isEmpty {
                Text(n == 1 ? "Il t’attend dans ton Passeport." : "Ils t’attendent dans ton Passeport.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            } else {
                Rangs(columns: size.isAccessibilitySize ? 1 : min(laid.count, 3), gap: T.s2, rowGap: T.s3) {
                    ForEach(laid) { s in
                        VStack(spacing: T.s1) {
                            StickerDrop(id: s.id, art: s.art, side: side, stuck: stuck.contains(s.id))
                            Text(s.name).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).opacity(stuck.contains(s.id) ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Sticker \(s.name)")
                    }
                }
            }
        }
    }

    // MARK: Le ticket

    private var receipt: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if ticket.woffees > 0 {
                let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: T.s2))
                line {
                    CountUp(value: counted ? Double(ticket.woffees) : 0).font(.poster)
                    Text(ticket.woffees == 1 ? "woffee" : "woffees").font(.body.bold())
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(plural(ticket.woffees, "woffee gagné", "woffees gagnés"))")
            }
            ForEach(ticket.context, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            if let n = ticket.visitsHere, n > 0, ticket.context.isEmpty { Text(plural(n, "passage", "passages") + " ici.").font(.subheadline) }
            if ticket.fresh || !ticket.lines.isEmpty {
                DisclosureGroup(isExpanded: $unfolded) {
                    VStack(alignment: .leading, spacing: T.s2) {
                        ForEach(Array(ticket.lines.enumerated()), id: \.offset) { _, l in // lignes du journal, dans l'ordre du serveur
                            HStack(alignment: .firstTextBaseline) { Text(l.label).fixedSize(horizontal: false, vertical: true); Spacer(minLength: T.s3); Text("+\(l.amount)").monospacedDigit() }.accessibilityElement(children: .combine)
                        }
                        if ticket.fresh { Text(ticket.text).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                    }
                    .font(.subheadline)
                } label: { Text("Le détail").font(.subheadline.bold()) }
                .disclosureGroupStyle(Unfold())
            }
        }
        .foregroundStyle(T.cobalt).padding(.horizontal, T.s5).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .background(TicketShape().fill(T.paperHi)).overlay(TicketShape().strokeBorder(T.hairline, lineWidth: T.stroke))
    }

    // MARK: La suite des gestes

    private func play() async {
        if UIAccessibility.isVoiceOverRunning || step != .page { return finish() } // ou la feuille reparaît, le geste est fait
        if staged {
            StampShock.ready()
            await pause(0.32) // la feuille prend sa taille
            guard here else { return }
            withAnimation(pace(.linear(duration: Blow.seconds))) { strike = 1 }
            await pause(Blow.seconds * 0.9)
            guard here else { return }
            withAnimation(pace(.easeOut(duration: 1.4))) { wet = 0 } // elle sèche
        } else if stamps {
            wet = 0; counted = true
            withAnimation(Motion.change) { strike = 1 }
            knock()
        }
        // Lus d'abord : leur place fait partie du mouvement.
        for _ in 0..<12 where won == nil && !ticket.won.isEmpty && here { await pause(0.05) } // la lecture du Passeport a eu tout le geste pour arriver
        guard here else { return }
        lay(); arrive(.rest)
        await pause(DesignTokens.tMorph * 1.5) // la page s'est rangée : on colle sur du papier qui ne bouge plus, et jamais dans le coup d'avant
        let each = min(0.24, 0.72 / Double(max(1, ticket.won.count)))
        await oneByOne(won ?? [], while: { here }, pause: { await pause(each) }) { stick([$0]) }
        guard here else { return }
        arrive(.receipt)
        withAnimation(still ? nil : pace(.easeOut(duration: 0.45))) { counted = true }
        await pause(0.45)
        guard here else { return }
        over = true
        lay(); stick(won ?? [])
    }
    /// La scène continue : personne ne l'a finie, et la feuille est toujours là.
    private var here: Bool { !over && !Task.isCancelled && there }
    /// « Compléter mon passage » met une autre feuille à la place : celle-ci s'efface, plus rien ne s'y colle.
    private var there: Bool { if case .stamp = router.sheet { return true } else { return false } }
    /// Le choc n'a pas eu lieu à l'écran (animations réduites, VoiceOver, un toucher avant lui) : il se sent quand même, une fois.
    private func knock() { if stamps, shock.come() { ticket.fresh ? Haptic.success() : Haptic.action() } }
    private func arrive(_ s: Step) {
        guard step.rawValue < s.rawValue else { return }
        withAnimation(pace(Motion.morph)) { step = s }
    }
    private func lay() { if laid == nil, let won { withAnimation(still ? Motion.change : pace(Motion.morph)) { laid = won } } }
    /// Vu ici : le Passeport ne le révélera pas une seconde fois. Fermée avant, la feuille le lui laisse.
    private func stick(_ list: [Passport.Sticker], quiet: Bool = false) {
        guard there else { return }
        let new = list.filter { given.insert($0.id).inserted }
        guard !new.isEmpty else { return }
        if UIAccessibility.isVoiceOverRunning { // après ce qu'il est en train de dire
            UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: Passport.said(new), attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        }
        new.forEach { passport.stuck($0.id) }
        Task {
            await pause(0.03) // posé d'abord, collé ensuite : il tombe à sa place
            withAnimation(still ? Motion.change : pace(Motion.press)) { stuck.formUnion(new.map(\.id)) }
            await pause(still ? 0 : DesignTokens.tTouch); if !quiet { Haptic.action() }
        }
    }
    private func finish() {
        guard !over else { return }
        over = true // le tampon en l'air s'efface, il ne finit pas sa course
        var now = Transaction(); now.disablesAnimations = true
        withTransaction(now) { strike = 1 }
        lay(); arrive(.receipt)
        withAnimation(Motion.change) { wet = 0; counted = true }
        let before = shock
        knock()
        stick(won ?? [], quiet: before != shock) // un seul coup, pas deux
    }
    private func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * slow * 1_000_000_000)) }
    private func pace(_ a: Animation) -> Animation { a.speed(1 / slow) }
    /// `-WCLent 12` : la même scène douze fois plus lente, pour la juger à 60 images par seconde sur un Mac chargé. Absent d'une app publiée.
    private var slow: Double {
        #if DEBUG
        max(1, UserDefaults.standard.double(forKey: "WCLent"))
        #else
        1
        #endif
    }
}
private struct Words: PreferenceKey { static var defaultValue: CGFloat { 0 }; static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) } }

/// Le pli du livre, au bord d'une page.
struct PageFold: View { var body: some View { LinearGradient(colors: [T.espresso.opacity(0.1), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 22) } }

/// Le papier accuse le coup : toute la page s'enfonce, puis revient.
private struct Dent: ViewModifier, Animatable {
    var share: Double
    var animatableData: Double { get { share } set { share = newValue } }
    static func depth(_ share: Double) -> Double { let t = (share - Blow.hit) / 0.22; return t < 0 || t > 1 ? 0 : t < 0.15 ? t / 0.15 : pow(1 - (t - 0.15) / 0.85, 2) }
    func body(content: Content) -> some View { let d = Self.depth(share); content.scaleEffect(1 - 0.022 * d).offset(y: 5 * d) }
}

/// Le coup de tampon : il tombe, frappe, reste un rien, remonte.
private enum Blow {
    static let seconds = 0.9, hit = 0.3, lift = 0.44
    /// La hauteur de la semelle au-dessus du bas du cachet, en côtés.
    static func height(_ share: Double) -> Double {
        if share < hit { let t = share / hit; return 2.3 * (1 - t * t * t) }
        if share < lift { return 0 }
        let t = (share - lift) / (1 - lift)
        return 2.6 * t * t * (3 - 2 * t)
    }
}

/// L'encre apparaît sous la semelle à mesure qu'elle se lève. Sans tampon (visite notée, « Réduire les animations ») : le cachet se pose en fondu.
private struct Strike: ViewModifier, Animatable {
    var share: Double
    let side: CGFloat, inks: Bool
    let shock: () -> Void
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View {
        if inks {
            let height = Blow.height(share)
            content
                .mask(alignment: .bottom) { Rectangle().padding(.horizontal, -side * 0.2).frame(height: share < Blow.hit ? 0 : side * 1.3 * min(1, height)).offset(y: side * 0.12 * min(1, height * 4)) }
                .onChange(of: share >= Blow.hit) { if $0, share < 1 { shock() } }
        } else { content.opacity(share) }
    }
}

/// L'outil, au même temps que l'encre : il s'écrase un rien au choc, son ombre se resserre en approchant.
private struct Falling: ViewModifier, Animatable {
    var share: Double
    let side: CGFloat
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View {
        let height = Blow.height(share), near = min(1, height), dent = Dent.depth(share)
        content.overlay(alignment: .bottom) {
            if share > 0, share < 1 {
                StampTool(side: side * 1.08).scaleEffect(x: 1 + 0.05 * dent, y: 1 - 0.1 * dent, anchor: .bottom)
                    .rotationEffect(.degrees((share < Blow.hit ? -7 : 4) * near), anchor: .bottom).offset(y: side * (0.04 - height))
                    .background(alignment: .bottom) { Ellipse().fill(T.espresso.opacity(max(0, 0.34 * (1 - height)) + 0.2 * dent)).frame(width: side * (1.14 + 0.08 * dent), height: 16 + 6 * dent).blur(radius: 3 + 8 * near).offset(y: side * 0.08) }
            }
        }
    }
}

/// Un nombre qui monte jusqu'au sien.
private struct CountUp: View, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text("+\(Int(value.rounded()))").monospacedDigit() }
}
