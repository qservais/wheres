import SwiftUI

/// Le site a répondu : le tampon tombe, l'encre prend, les stickers gagnés se collent un par un, les woffees comptent, puis le ticket.
/// Rien ici ne part avant sa réponse. Un toucher va droit à la fin. Sous VoiceOver et « Réduire les animations », tout est déjà posé.
struct StampMoment: View {
    let ticket: Stamp.Ticket
    let cafe: Cafe
    @ObservedObject var passport: PassportModel
    static let receiptID = "ticket"
    /// Le détail se déplie : la feuille amène le ticket entier sous les yeux.
    let showReceipt: () -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size

    /// Le geste entier, de 0 à 1 (Strike) : le tampon, le papier et l'encre lisent le même temps, aucun ne part avant l'autre.
    @State private var strike = 0.0
    @State private var wet = 1.0
    /// Lus dans le Passeport : la réponse du tampon ne donne que leurs identifiants. nil tant qu'on lit.
    @State private var won: [Passport.Sticker]?
    @State private var stuck: Set<String> = []
    @State private var counted = false
    @State private var over = false
    @State private var unfolded = false

    /// Une visite nouvelle ici : confirmée à l'instant, ou notée. Un tampon du jour déjà pris, ou un retour, ne s'encre pas une seconde fois.
    private var stamps: Bool { ticket.fresh || ticket.status != .confirmed && !ticket.back }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            if stamps { paper }
            VStack(alignment: .leading, spacing: T.s1) {
                PosterText(text: ticket.title.replacingOccurrences(of: " !", with: "\u{00A0}!"), font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(ticket.text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            }
            if !ticket.won.isEmpty { stickers }
            if ticket.woffees > 0 || !ticket.context.isEmpty || !ticket.lines.isEmpty { receipt.id(Self.receiptID) }
            if AppRouter.isV3 {
                if let bon = ticket.bon { BonAsk(title: bon.title) { dismiss(); router.visit(ShopScreen.bon(bon.id).site) } }
                if let q = ticket.question { QuestionAsk(question: q, visit: ticket.visitId) }
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { if !over { finish() } })
        .task {
            let got = await passport.bring(ticket.won)
            for s in got { await passport.art(s) } // collés dessinés, jamais une page blanche
            won = got
        }
        .task { await play() }
        .onChange(of: won) { _ in if over { stick(won ?? []) } } // arrivés après la fin : ils se collent quand même
        .onChange(of: unfolded) { open in // la feuille est déjà pleine : les lignes viennent sous les yeux
            guard open else { return }
            Task { await pause(0.05); withAnimation(still ? nil : Motion.change) { showReceipt() } }
        }
        #if DEBUG
        .onChange(of: router.anchor) { if $0 == "feuille:passer" { finish(); router.anchor = nil } else if $0 == "feuille:detail" { unfolded = true; router.anchor = nil } }
        #endif
    }

    // MARK: Le cachet

    private var side: CGFloat { size.isAccessibilitySize ? 120 : 148 }
    private var day: String { ticket.visitedOn ?? Heure.key(ticket.confirmedAt ?? Clock.now()) }

    private var paper: some View {
        CachetView(id: ticket.visitId, day: day, side: side, pale: !ticket.fresh, wet: ticket.fresh ? wet : 0)
            .modifier(Strike(share: strike, side: side, tool: ticket.fresh && !still) { StampShock.hit() })
            .frame(maxWidth: .infinity).padding(.vertical, T.s4).background(T.paperHi).clipped()
    }

    // MARK: Les stickers

    private var stickers: some View {
        let n = ticket.won.count, side: CGFloat = n < 3 ? 100 : 88
        return VStack(alignment: .leading, spacing: T.s2) {
            Text(n == 1 ? "1 sticker gagné" : "\(n) stickers gagnés").font(.body.bold()).foregroundStyle(T.cobalt)
            if won?.isEmpty == true {
                Text(n == 1 ? "Il t’attend dans ton Passeport." : "Ils t’attendent dans ton Passeport.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            } else {
                Rangs(columns: size.isAccessibilitySize ? 1 : min(n, 3), gap: T.s2, rowGap: T.s3) {
                    ForEach(won ?? []) { s in
                        VStack(spacing: T.s1) {
                            StickerDrop(id: s.id, art: s.art, side: side, stuck: stuck.contains(s.id))
                            Text(s.name).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).opacity(stuck.contains(s.id) ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Sticker \(s.name)")
                    }
                }
                .frame(minHeight: side + 24, alignment: .top) // leur place est prise d'avance : rien ne saute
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
                .opacity(counted ? 1 : 0)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(plural(ticket.woffees, "woffee gagné", "woffees gagnés"))")
            }
            ForEach(ticket.context, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            if let n = ticket.visitsHere, n > 0, ticket.context.isEmpty { Text(plural(n, "passage", "passages") + " ici.").font(.subheadline) }
            if !ticket.lines.isEmpty {
                DisclosureGroup(isExpanded: $unfolded) {
                    VStack(spacing: T.s2) {
                        ForEach(Array(ticket.lines.enumerated()), id: \.offset) { _, l in // lignes du journal, dans l'ordre du serveur
                            HStack(alignment: .firstTextBaseline) { Text(l.label).fixedSize(horizontal: false, vertical: true); Spacer(minLength: T.s3); Text("+\(l.amount)").monospacedDigit() }.accessibilityElement(children: .combine)
                        }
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
        if UIAccessibility.isVoiceOverRunning { return finish() }
        if ticket.fresh, !still {
            StampShock.ready()
            await pause(0.1) // la feuille change de taille
            guard !over else { return }
            withAnimation(.linear(duration: Strike.seconds)) { strike = 1 }
            await pause(Strike.seconds * 0.85)
            guard !over else { return }
            withAnimation(.easeOut(duration: 1.4)) { wet = 0 } // elle sèche
        } else if stamps {
            wet = 0
            withAnimation(Motion.change) { strike = 1 }
            if ticket.fresh { Haptic.success() } else { Haptic.action() }
            await pause(0.24)
        }
        for _ in 0..<12 where won == nil && !ticket.won.isEmpty && !over { await pause(0.05) } // la lecture du Passeport a eu tout le geste pour arriver
        let each = min(0.24, 0.72 / Double(max(1, ticket.won.count)))
        for s in won ?? [] where !over {
            stick([s])
            await pause(each)
        }
        guard !over else { return }
        withAnimation(still ? nil : .easeOut(duration: 0.45)) { counted = true }
        await pause(0.45)
        over = true
        stick(won ?? [])
    }
    /// Vu ici : le Passeport ne le révélera pas une seconde fois. Fermée avant, la feuille le lui laisse.
    private func stick(_ list: [Passport.Sticker]) {
        let new = list.filter { !stuck.contains($0.id) }
        guard !new.isEmpty else { return }
        new.forEach { passport.stuck($0.id) }
        withAnimation(still ? Motion.change : Motion.press) { stuck.formUnion(new.map(\.id)) }
        Task { await pause(still ? 0 : DesignTokens.tTouch); Haptic.action() }
    }
    private func finish() {
        guard !over else { return }
        over = true
        var now = Transaction(); now.disablesAnimations = true // le tampon en l'air s'efface, il ne finit pas sa course
        withTransaction(now) { strike = 1 }
        withAnimation(Motion.change) { wet = 0; counted = true }
        stick(won ?? [])
    }
    private func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
}

/// Le coup de tampon : il tombe, frappe, reste un rien, remonte ; l'encre apparaît sous sa semelle à mesure qu'il se lève, et le papier s'enfonce au
/// choc. Sans tampon (visite notée, « Réduire les animations ») : le cachet se pose en fondu.
private struct Strike: ViewModifier, Animatable {
    static let seconds = 0.9
    private static let hit = 0.3, lift = 0.42
    var share: Double
    let side: CGFloat, tool: Bool
    let shock: () -> Void
    var animatableData: Double { get { share } set { share = newValue } }

    /// La hauteur de la semelle au-dessus du bas du cachet, en côtés.
    private var height: Double {
        if share < Self.hit { let t = share / Self.hit; return 1.7 * (1 - t * t * t) }
        if share < Self.lift { return 0 }
        let t = (share - Self.lift) / (1 - Self.lift)
        return 2.3 * t * t * (3 - 2 * t)
    }
    private var dent: Double { share < Self.hit ? 0 : max(0, 1 - (share - Self.hit) / 0.2) }

    func body(content: Content) -> some View {
        if tool {
            content
                .mask(alignment: .bottom) { Rectangle().padding(.horizontal, -side * 0.2).frame(height: share < Self.hit ? 0 : side * 1.3 * min(1, height)).offset(y: side * 0.12 * min(1, height * 4)) }
                .overlay(alignment: .bottom) {
                    if share > 0, share < 1 {
                        StampTool(side: side * 1.08).rotationEffect(.degrees(share < Self.hit ? -7 * min(1, height) : 4 * min(1, height)), anchor: .bottom).offset(y: side * (0.04 - height))
                            .background(alignment: .bottom) { Ellipse().fill(T.espresso.opacity(0.3 * max(0, 1 - height))).frame(width: side * 1.12, height: 16).blur(radius: 3 + 8 * min(1, height)).offset(y: side * 0.08) }
                    }
                }
                .scaleEffect(1 - 0.035 * dent).offset(y: 5 * dent)
                .onChange(of: share >= Self.hit) { if $0, share < 1 { shock() } }
        } else { content.opacity(share) }
    }
}

/// Un nombre qui monte jusqu'au sien.
private struct CountUp: View, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text("+\(Int(value.rounded()))").monospacedDigit() }
}
