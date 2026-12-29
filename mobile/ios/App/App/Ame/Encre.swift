import SwiftUI

// L'encre et le papier d'une visite confirmée : le coup de tampon (M13), le mot (M14), le ticket et son talon (M15).
// Rien ici ne part avant la réponse du serveur : l'écran le dit (`struck`, `shown`, `stage`). `rushed`, un toucher : tout est à sa place aussitôt.
// VoiceOver et « Réduire les animations » : tout est posé d'emblée, la vibration reste.

/// Les temps de la scène, en secondes ou en part du coup.
enum InkTime {
    /// Le coup entier ; la semelle touche à `hit`, quitte le papier à `lift`.
    static let strike = 0.9, hit = 0.3, lift = 0.44
    /// La feuille prend sa taille, puis le tampon tombe. L'encre met `dry` à sécher.
    static let settle = 0.32, dry = 1.4
    /// Du choc au ticket.
    static let ticket = 0.6

    /// La hauteur de la semelle au-dessus du papier, en côtés du cachet.
    static func height(_ share: Double) -> Double {
        if share < hit { let t = share / hit; return 2.3 * (1 - t * t * t) }
        if share < lift { return 0 }
        let t = (share - lift) / (1 - lift)
        return 2.6 * t * t * (3 - 2 * t)
    }
    /// L'enfoncement du papier : tout de suite, puis il revient.
    static func depth(_ share: Double) -> Double { let t = (share - hit) / 0.22; return t < 0 || t > 1 ? 0 : t < 0.15 ? t / 0.15 : pow(1 - (t - 0.15) / 0.85, 2) }

    static func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * slow * 1_000_000_000)) }
    static func pace(_ a: Animation) -> Animation { a.speed(1 / slow) }
    /// `-WCLent 12` : la même scène douze fois plus lente, lue ici seule. Absent d'une app publiée.
    private static var slow: Double {
        #if DEBUG
        max(1, UserDefaults.standard.double(forKey: "WCLent"))
        #else
        1
        #endif
    }
}

// MARK: Le coup de tampon (M13)

/// Une page, et le cachet qu'elle reçoit : le tampon tombe, frappe, la page s'enfonce, l'encre se découvre sous la semelle, puis sèche.
/// Le tampon vient de plus haut que la page : la poser hors de tout conteneur qui coupe, ou composer soi-même avec InkStampView, InkTool et PageDent.
struct InkImpact<Page: View>: View {
    /// Le passage et son jour : le même cachet qu'au Passeport.
    let visit: String
    let day: String?
    let side: CGFloat
    /// Où il frappe, dans la page.
    var at = UnitPoint.center
    /// Une visite notée, sans confirmation : une encre presque à sec, posée sans mise en scène.
    var pale = false
    /// Le serveur a répondu.
    let struck: Bool
    var rushed = false
    var delay = InkTime.settle
    /// Au contact, une seule fois : c'est lui qui appelle le mot et la suite.
    var onHit: () -> Void = {}
    @ViewBuilder let page: Page
    @Environment(\.accessibilityReduceMotion) private var still
    /// Le geste entier, de 0 à 1 : l'outil, le papier et l'encre lisent le même temps.
    @State private var share = 0.0
    @State private var wet = 1.0
    @State private var laid = false
    @State private var shock = Premier()

    /// Tout est posé d'emblée, en 0,15 s. Une visite notée, elle, se découvre derrière un bord net, sans outil.
    private var hush: Bool { still || UIAccessibility.isVoiceOverRunning }
    private var calm: Bool { hush || pale }

    var body: some View {
        page
            .overlay {
                GeometryReader { g in
                    InkStampView(visit: visit, day: day, side: side, pale: pale, wet: pale ? 0 : wet, share: share, settled: laid || calm) { hit() }
                        .modifier(Unveil(p: pale && !hush && !laid ? 0 : 1, bleed: side * 0.12))
                        .opacity(hush && !laid ? 0 : 1)
                        .position(x: g.size.width * at.x, y: g.size.height * at.y)
                }
                .allowsHitTesting(false)
            }
            .modifier(PageDent(share: share, settled: laid || calm))
            .overlay {
                if !laid, !calm {
                    GeometryReader { g in InkTool(share: share, side: side).position(x: g.size.width * at.x, y: g.size.height * at.y) }
                        .allowsHitTesting(false)
                }
            }
            .zIndex(1) // l'outil passe devant ses voisins
            .task(id: struck) { if struck { await play() } }
            .onChange(of: rushed) { if $0, struck { settle() } }
    }

    private func play() async {
        guard !laid else { return }
        guard !calm, !rushed, share == 0 else { return settle() } // ou la feuille reparaît : le geste est fait
        StampShock.ready()
        await InkTime.pause(delay)
        guard !Task.isCancelled, !laid else { return }
        withAnimation(InkTime.pace(Motion.scene(InkTime.strike))) { share = 1 }
        await InkTime.pause(InkTime.strike * 0.9)
        guard !Task.isCancelled, !laid else { return }
        withAnimation(InkTime.pace(.easeOut(duration: InkTime.dry))) { wet = 0 }
        await InkTime.pause(InkTime.strike * 0.15)
        guard !Task.isCancelled, !laid else { return }
        hit() // une image sautée ne mange pas la suite
        laid = true
    }
    /// Droit à la fin : l'outil en l'air s'efface, le cachet est là.
    private func settle() {
        guard !laid else { return }
        withAnimation(hush ? Motion.touch : pale && !rushed ? InkTime.pace(Motion.print) : nil) { laid = true }
        withAnimation(calm ? nil : Motion.change) { wet = 0 }
        hit()
    }
    private func hit() {
        guard shock.come() else { return }
        if pale { Haptic.action() } else if calm || laid { Haptic.success() } else { StampShock.hit() }
        onHit()
    }
}

/// L'empreinte seule : l'encre apparaît sous la semelle à mesure qu'elle se lève.
struct InkStampView: View {
    let visit: String
    let day: String?
    let side: CGFloat
    var pale = false
    /// De 1, à peine frappée, à 0, sèche.
    var wet = 0.0
    /// Le geste, de 0 à 1.
    var share = 1.0
    /// Posée : le temps du geste ne compte plus.
    var settled = false
    var onHit: () -> Void = {}
    var body: some View { CachetView(id: visit, day: day, side: side, pale: pale, wet: wet).modifier(InkUnderSole(share: share, side: side, settled: settled, onHit: onHit)) }
}

private struct InkUnderSole: ViewModifier, Animatable {
    var share: Double
    let side: CGFloat, settled: Bool
    let onHit: () -> Void
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View {
        let up = settled ? 1 : share < InkTime.hit ? 0 : min(1, InkTime.height(share)), tall = side * CachetView.ratio
        content
            .mask(alignment: .bottom) { Rectangle().padding(.horizontal, -side * 0.2).frame(height: tall * 1.4 * up).offset(y: side * 0.1 * min(1, up * 4)) }
            .onChange(of: share >= InkTime.hit) { if $0, !settled { onHit() } }
    }
}

/// L'outil, au même temps que l'encre : il s'écrase un rien au choc, son ombre à plat se resserre en approchant. Il n'existe que pendant le geste.
struct InkTool: View, Animatable {
    var share: Double
    /// La largeur du cachet qu'il frappe.
    let side: CGFloat
    var animatableData: Double { get { share } set { share = newValue } }
    /// La semelle, un peu plus étroite que l'empreinte ; les hauteurs du geste se comptent en semelles.
    private var sole: CGFloat { side * 0.75 }
    var body: some View {
        Color.clear.frame(width: side, height: side * CachetView.ratio)
            .overlay(alignment: .bottom) { if share > 0, share < 1 { tool } }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private var tool: some View {
        let height = InkTime.height(share), near = min(1, height), dent = InkTime.depth(share)
        let lean = (share < InkTime.hit ? -7 : 4) * near
        return StampTool(side: sole).scaleEffect(x: 1 + 0.05 * dent, y: 1 - 0.1 * dent, anchor: .bottom)
            .rotationEffect(.degrees(lean), anchor: .bottom).offset(y: -sole * height)
            .background(alignment: .bottom) {
                Ellipse().fill(T.espresso.opacity(0.16 * max(0, 1 - height) + 0.1 * dent))
                    .frame(width: sole * (1.06 + 0.14 * near), height: 14 + 10 * near).offset(y: 7)
            }
    }
}

/// Le papier accuse le coup : toute la page s'enfonce de 2,2 % et de 5 pt, puis revient.
struct PageDent: ViewModifier, Animatable {
    var share: Double
    var settled = false
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View { let d = settled ? 0 : InkTime.depth(share); content.scaleEffect(1 - 0.022 * d).offset(y: 5 * d) }
}

#if DEBUG
// MARK: Le mot (M14). Dans la galerie seulement : l'app a pris `StampMoment`.

/// « Tamponné ! », au choc : l'aplat Miel passe de gauche à droite en 0,24 s, le mot se découvre dessus, et tout est là avant le ticket.
struct StampedWord: View {
    var text = "Tamponné\u{00A0}!"
    var font = Font.poster
    var tilt = -2.0
    /// Le choc a eu lieu.
    let shown: Bool
    var rushed = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var p = 0.0
    @State private var seen = false
    private static let seconds = 0.52
    private var calm: Bool { still || UIAccessibility.isVoiceOverRunning }

    var body: some View {
        Plate(text: text, font: font, settled: calm || rushed, seconds: Self.seconds, p: p)
            .rotationEffect(.degrees(tilt)).opacity(seen ? 1 : 0).accessibilityHidden(!seen)
            .onAppear { move(shown) }.onChange(of: shown) { move($0) }
    }
    private func move(_ now: Bool) {
        guard now else { p = 0; seen = false; return }
        guard !seen else { return }
        withAnimation(calm ? Motion.touch : nil) { seen = true }
        withAnimation(calm || rushed ? nil : InkTime.pace(Motion.scene(Self.seconds))) { p = 1 }
        if UIAccessibility.isVoiceOverRunning { // après ce qu'il est en train de dire
            UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        }
    }

    private struct Plate: View, Animatable {
        let text: String, font: Font, settled: Bool, seconds: Double
        var p: Double
        var animatableData: Double { get { p } set { p = newValue } }
        var body: some View {
            let s = (settled ? 1 : p) * seconds
            PosterText(text: text, font: font).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                .modifier(Unveil(p: Ease.pose(span(s, 0.12, seconds)), bleed: T.s1))
                .padding(.horizontal, T.s3).padding(.vertical, T.s1)
                .background { T.miel.modifier(Unveil(p: Ease.pose(span(s, 0, 0.24)), from: .leading)) }
                .accessibilityAddTraits(.isHeader)
        }
    }
}

#endif

// MARK: Le ticket (M15)

/// Une ligne du ticket : ce qui s'est passé, et ce que ça vaut s'il y a lieu.
struct TicketLine: Equatable {
    let label: String
    var amount: Int?

    /// Les lignes d'une réponse du serveur, dans son ordre. Un seul gain, égal au total : le talon en dit déjà le montant, la ligne ne le répète pas.
    static func list(_ ticket: Stamp.Ticket) -> [TicketLine] {
        let told = ticket.lines.count == 1 && ticket.lines[0].amount == ticket.woffees
        return ticket.lines.map { TicketLine(label: $0.label, amount: told ? nil : $0.amount) } + ticket.context.map { TicketLine(label: $0) }
    }
}

extension InkTime {
    /// La sortie du papier.
    static let leaving = 0.24
}

#if DEBUG
// Le ticket entier, dans la galerie seulement : l'app a pris `VisitCard`, qui garde ses moitiés (`TicketHalf`) et son compte.

/// En attente, posé, rangé : il part par le haut, plus vite qu'il n'est venu.
enum TicketStage { case waiting, laid, away }

/// Le ticket d'un passage. Un aplat déchiré en tête, ce que la visite a donné, puis `content`, au choix de l'écran (photo, nom du café, cachet, sticker
/// qui déborde sur la couture) ; au talon, les woffees. Coins vifs : le découpage tient aux deux encoches et aux pointillés.
/// Le papier se pose, l'en-tête descend, les lignes s'impriment, le talon compte. Le facultatif (boisson, note, photo) vient sous le ticket, pas dedans.
/// Il ne sert qu'une fois : pour le rejouer, lui donner un autre `.id`, sinon le talon reste détaché.
struct PaperTicket<Content: View>: View {
    let title: String
    let detail: String?
    let lines: [TicketLine]
    /// Zéro : pas de talon.
    let woffees: Int
    let stage: TicketStage
    let rushed: Bool
    /// Miel pour un gain ; Crema pour une visite notée, pas confirmée ou déjà tamponnée.
    let tone: Tone
    /// Le rayon des encoches.
    let notch: CGFloat
    /// Les lignes attendent au talon, sous « Le détail ».
    let tucked: Bool
    /// Le talon se détache d'un geste de côté : la même action que le bouton « Ranger le ticket » de l'écran, jamais la seule façon d'y arriver. nil : il tient.
    let onTear: (() -> Void)?
    let content: Content
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var p = 0.0
    @State private var away = 0.0
    @State private var seen = false
    private var calm: Bool { still || UIAccessibility.isVoiceOverRunning }

    init(title: String, detail: String? = nil, lines: [TicketLine] = [], woffees: Int = 0, stage: TicketStage, rushed: Bool = false, tone: Tone = .miel,
         notch: CGFloat = 8, tucked: Bool = false, onTear: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.detail = detail; self.lines = lines; self.woffees = woffees; self.stage = stage; self.rushed = rushed
        self.tone = tone; self.notch = notch; self.tucked = tucked; self.onTear = onTear; self.content = content()
    }

    var body: some View {
        TicketFace(title: title, detail: detail, lines: lines, woffees: woffees, tone: tone, notch: notch, tucked: tucked && woffees > 0, settled: calm || rushed, onTear: onTear, content: content, p: p)
            .modifier(TicketAway(p: away))
            .opacity(seen ? 1 : 0).allowsHitTesting(stage == .laid).accessibilityHidden(stage != .laid)
            .onAppear { move(stage) }.onChange(of: stage) { move($0) }
    }
    private func move(_ now: TicketStage) {
        switch now {
        case .waiting: p = 0; away = 0; seen = false
        case .laid:
            guard !seen || away > 0 else { return }
            away = 0
            withAnimation(calm ? Motion.touch : nil) { seen = true }
            withAnimation(calm || rushed ? nil : InkTime.pace(Motion.scene(InkTime.laying))) { p = 1 }
        case .away:
            if calm { withAnimation(Motion.touch) { seen = false } } else { withAnimation(InkTime.pace(.easeIn(duration: InkTime.leaving))) { away = 1 } }
        }
    }
}

extension PaperTicket where Content == EmptyView {
    init(title: String, detail: String? = nil, lines: [TicketLine] = [], woffees: Int = 0, stage: TicketStage, rushed: Bool = false, tone: Tone = .miel,
         notch: CGFloat = 8, tucked: Bool = false, onTear: (() -> Void)? = nil) {
        self.init(title: title, detail: detail, lines: lines, woffees: woffees, stage: stage, rushed: rushed, tone: tone, notch: notch, tucked: tucked, onTear: onTear) { EmptyView() }
    }
}

extension InkTime {
    /// Du papier qui se pose au dernier woffee compté.
    static let laying = 1.2
    /// Le papier se pose : de travers, un rien de l'autre côté, à plat.
    fileprivate static let sway = Keys([(0, -2.5, .pose), (0.6, 0.7, .pose), (1, 0, .pose)]), drop = Keys([(0, -16, .pose), (0.6, 0, .pose)])
}

/// Le ticket à un instant donné : un seul temps, des fenêtres dedans.
private struct TicketFace<Content: View>: View, Animatable {
    let title: String, detail: String?, lines: [TicketLine], woffees: Int, tone: Tone, notch: CGFloat, tucked: Bool, settled: Bool
    let onTear: (() -> Void)?
    let content: Content
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }

    private var now: Double { (settled ? 1 : p) * InkTime.laying }
    private var shown: [TicketLine] { tucked ? [] : lines }
    /// Quatre départs au plus : la suite vient avec le dernier.
    private func starts(_ row: Int) -> Double { 0.45 + 0.09 * Double(min(row, 3)) }
    private func printed(_ row: Int) -> Double { Ease.pose(span(now, starts(row), starts(row) + 0.32)) }

    var body: some View {
        let t = span(now, 0, 0.55)
        VStack(spacing: 0) {
            upper.zIndex(1) // un sticker collé sur la couture passe devant le talon
            if woffees > 0 {
                TicketStub(woffees: woffees, lines: tucked ? lines : [], notch: notch, printed: printed(shown.count + 1), counted: span(now, starts(shown.count + 1), starts(shown.count + 1) + 0.45), onTear: onTear)
            }
        }
        .foregroundStyle(T.cobalt)
        .modifier(Unveil(p: Ease.pose(t / 0.25), from: .top)) // bord net : il n'apparaît pas, il se déroule
        .rotationEffect(.degrees(InkTime.sway(t)), anchor: .top)
        .offset(y: InkTime.drop(t))
        .accessibilityElement(children: .contain)
    }

    private var upper: some View {
        VStack(alignment: .leading, spacing: 0) {
            TicketHead(title: title, detail: detail, tone: tone).modifier(Unveil(p: Ease.pose(span(now, 0.2, 0.6)), from: .top))
            if !shown.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) { ForEach(Array(shown.enumerated()), id: \.offset) { n, l in TicketRow(line: l).modifier(Unveil(p: printed(n))) } }
                    .padding(.horizontal, T.s4).padding(.vertical, T.s3)
            }
            if Content.self != EmptyView.self {
                content.padding(.horizontal, T.s4).padding(.top, shown.isEmpty ? T.s4 : 0).padding(.bottom, T.s5).modifier(Unveil(p: printed(shown.count), from: .top))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TicketHalf(cut: woffees > 0 ? .bottom : nil, notch: notch))
    }
}

/// L'en-tête : un aplat, le mot énorme, un bord déchiré.
private struct TicketHead: View {
    let title: String, detail: String?, tone: Tone
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) { word(44); word(36); word(30); PosterText(text: Self.bound(title), font: .poster).fixedSize(horizontal: false, vertical: true) }
            if let detail { Text(detail).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s4).frame(maxWidth: .infinity, alignment: .leading)
        .background { tone.ground.clipShape(TornEdge(.bottom)) }
        .accessibilityElement(children: .ignore).accessibilityLabel([title, detail].compactMap { $0 }.joined(separator: ", ")).accessibilityAddTraits(.isHeader)
    }
    private func word(_ size: CGFloat) -> some View {
        Text(Self.bound(title).poster).font(.custom("BowlbyOne-Regular", size: size, relativeTo: .title)).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
    /// « ! » ne passe jamais seul à la ligne.
    private static func bound(_ text: String) -> String { text.replacingOccurrences(of: " !", with: "\u{00A0}!") }
}

private struct TicketRow: View {
    let line: TicketLine
    var body: some View {
        SideBySide(alignment: .firstTextBaseline, gap: T.s3, stacked: 0) {
            Text(line.label).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let amount = line.amount { Text("+\(amount)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline)) }
        }
        .font(.subheadline).multilineTextAlignment(.leading).accessibilityElement(children: .combine)
    }
}

/// Le talon : les woffees, et le détail s'il attend là. Tiré de côté, il pivote sur ses pointillés, se déchire et tombe ; lâché trop tôt, il revient.
private struct TicketStub: View {
    let woffees: Int, lines: [TicketLine], notch: CGFloat, printed: Double, counted: Double
    let onTear: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size
    /// La part tirée, de -1 à 1 : le signe est le côté. Un geste interrompu la rend d'elle-même.
    @GestureState(resetTransaction: Transaction(animation: Motion.morph)) private var pull = 0.0
    @State private var torn = 0.0
    @State private var open = false

    var body: some View {
        inside.modifier(Unveil(p: printed))
            .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TicketHalf(cut: .top, notch: notch))
            .modifier(StubTear(tear: still ? 0 : torn != 0 ? torn : pull))
            .opacity(still && torn != 0 ? 0 : 1)
            .contentShape(Rectangle())
            .simultaneousGesture(drag, including: onTear == nil ? .subviews : .all) // la page défile encore sous le doigt
            .accessibilityElement(children: .contain)
    }
    private var inside: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            SideBySide(alignment: .center, gap: T.s3, stacked: 0) {
                WoffeeCount(woffees: woffees, share: counted, named: lines.isEmpty)
                    .accessibilityActions { if onTear != nil { Button("Détacher le talon") { tear(1) } } }
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !lines.isEmpty {
                    VStack(alignment: size.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                        Text(woffees < 2 ? "woffee" : "woffees").font(.body.bold()).accessibilityHidden(true) // déjà dit par le nombre
                        unfold
                    }
                }
            }
            if open { ForEach(Array(lines.enumerated()), id: \.offset) { _, l in TicketRow(line: l).padding(.vertical, T.s1).overlay(alignment: .top) { Hairline() }.transition(.unveil(.top)) } }
        }
    }
    private var unfold: some View {
        Button { withAnimation(still ? Motion.touch : Motion.change) { open.toggle() } } label: {
            HStack(spacing: T.s1) { Text("Le détail").font(.subheadline.bold()); KitIcon(.chevronDown, size: 16, relativeTo: .subheadline).rotationEffect(.degrees(open ? 180 : 0)) }
                .frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Le détail").accessibilityValue(open ? "Déplié" : "Replié")
    }
    private var drag: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($pull) { v, state, _ in
                guard state != 0 || abs(v.translation.width) > abs(v.translation.height) else { return }
                state = min(1, max(-1, Double(v.translation.width) / 90))
            }
            .onEnded { v in
                let x = v.translation.width, far = v.predictedEndTranslation.width
                guard abs(x) > abs(v.translation.height), abs(x) > 64 || abs(far) > 180 && far * x > 0 else { return }
                tear(x < 0 ? -1 : 1)
            }
    }
    private func tear(_ way: Double) {
        guard torn == 0, let onTear else { return }
        Haptic.action()
        withAnimation(still ? Motion.touch : InkTime.pace(.easeIn(duration: InkTime.leaving))) { torn = 2 * way }
        Task { @MainActor in await InkTime.pause(InkTime.leaving); onTear() }
    }
}

/// De 0 à 1, le talon pend par un bout ; de 1 à 2, il tombe, découpé par le bas.
private struct StubTear: ViewModifier, Animatable {
    var tear: Double
    var animatableData: Double { get { tear } set { tear = newValue } }
    func body(content: Content) -> some View {
        let way: Double = tear < 0 ? -1 : 1, hangs = min(1, abs(tear)), falls = min(1, max(0, abs(tear) - 1))
        content.modifier(Unveil(p: 1 - falls, from: .top))
            .rotationEffect(.degrees(way * (6 * hangs + 10 * falls)), anchor: tear < 0 ? .topTrailing : .topLeading)
            .offset(x: way * (4 * hangs + 24 * falls), y: 3 * hangs + 56 * falls)
    }
}

/// Rangé : il remonte de 10 pt, et le bas s'efface d'abord.
private struct TicketAway: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }
    func body(content: Content) -> some View { content.modifier(Unveil(p: 1 - p, from: .top)).offset(y: -10 * p) }
}

#endif

/// Le contour d'un ticket : coins vifs, une encoche ronde à chaque bout de la couture. `stub` : la taille du talon, comptée depuis le bord `from` ;
/// zéro met les encoches au bord, pour une moitié de ticket ; nil, un simple rectangle.
struct TicketCut: Shape {
    var stub: CGFloat?
    var from = Edge.bottom
    var notch: CGFloat = 8
    func path(in r: CGRect) -> Path {
        guard let stub, notch > 0 else { return Path(r) }
        let bites = Path { p in for c in Self.ends(r, stub, from) { p.addEllipse(in: CGRect(x: c.x - notch, y: c.y - notch, width: 2 * notch, height: 2 * notch)) } }
        return Path(Path(r).cgPath.subtracting(bites.cgPath))
    }
    /// Les deux bouts de la couture.
    fileprivate static func ends(_ r: CGRect, _ stub: CGFloat, _ from: Edge) -> [CGPoint] {
        switch from {
        case .bottom: [CGPoint(x: r.minX, y: r.maxY - stub), CGPoint(x: r.maxX, y: r.maxY - stub)]
        case .top: [CGPoint(x: r.minX, y: r.minY + stub), CGPoint(x: r.maxX, y: r.minY + stub)]
        case .trailing: [CGPoint(x: r.maxX - stub, y: r.minY), CGPoint(x: r.maxX - stub, y: r.maxY)]
        case .leading: [CGPoint(x: r.minX + stub, y: r.minY), CGPoint(x: r.minX + stub, y: r.maxY)]
        }
    }
}

/// Les pointillés, d'une encoche à l'autre.
private struct TicketSeam: Shape {
    let stub: CGFloat, from: Edge, notch: CGFloat
    func path(in r: CGRect) -> Path {
        let ends = TicketCut.ends(r, stub, from), gap = notch + 4, across = from == .bottom || from == .top
        return Path { p in
            p.move(to: CGPoint(x: ends[0].x + (across ? gap : 0), y: ends[0].y + (across ? 0 : gap)))
            p.addLine(to: CGPoint(x: ends[1].x - (across ? gap : 0), y: ends[1].y - (across ? 0 : gap)))
        }
    }
    static let dash = StrokeStyle(lineWidth: T.stroke, dash: [6, 5])
}

extension View {
    /// Pose la vue sur un ticket : papier à coins vifs, encoches, pointillés, ombre à plat. `stub` : la taille du talon depuis le bord `from`
    /// (`.trailing` pour un bon couché) ; nil : ni encoche ni pointillés. Rien n'est coupé : un sticker peut déborder.
    func ticketPaper(_ paper: Color = T.paperHi, stub: CGFloat? = nil, from: Edge = .bottom, notch: CGFloat = 8) -> some View {
        let cut = TicketCut(stub: stub, from: from, notch: notch)
        return background {
            ZStack {
                cut.fill(T.espresso.opacity(0.16)).offset(y: 3)
                cut.fill(paper)
                if let stub { TicketSeam(stub: stub, from: from, notch: notch).stroke(T.cobalt.opacity(0.4), style: TicketSeam.dash) }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Une moitié de ticket, coupée au milieu de ses encoches : celle d'avant la couture (`.bottom`, `.trailing`) porte les pointillés, celle d'après
/// (`.top`, `.leading`) est le talon. Bout à bout, elles font un seul ticket, quelle que soit la taille du texte. nil : le ticket entier, sans talon.
struct TicketHalf: ViewModifier {
    let cut: Edge?
    var notch: CGFloat = 8
    var paper = T.paperHi
    private var before: Bool { cut == .bottom || cut == .trailing }
    func body(content: Content) -> some View {
        let shape = TicketCut(stub: cut == nil ? nil : 0, from: cut ?? .bottom, notch: notch)
        content.background {
            ZStack {
                if cut != .bottom { shape.fill(T.espresso.opacity(0.16)).offset(y: 3) } // sous la couture, le talon est du même papier : pas d'ombre
                shape.fill(paper)
                if before, let cut { TicketSeam(stub: 0, from: cut, notch: notch).stroke(T.cobalt.opacity(0.4), style: TicketSeam.dash) }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: Les woffees

extension Text {
    /// Un nombre dans la police d'affiche : son « 1 » garde un blanc à droite qui coupait « 130 » en deux, et « 1/8 » plus encore, sous la barre penchée.
    init(tight number: String, size: CGFloat) {
        let signs = Array(number)
        var line = Text(verbatim: "")
        for (n, sign) in signs.enumerated() {
            let next: Character? = n + 1 < signs.count ? signs[n + 1] : nil
            let gap: CGFloat = sign != "1" || next == nil ? 0 : next == "/" ? -0.17 : -0.1
            line = line + Text(verbatim: String(sign)).kerning(gap * size)
        }
        self = line
    }
}

/// Un gain qui se compte. Hors du ticket, l'écran anime `share` de 0 à 1, en 0,45 s ; VoiceOver lit le total dès le départ.
struct WoffeeCount: View, Animatable {
    let woffees: Int
    var share = 1.0
    /// Faux : l'écran écrit « woffees » ailleurs. VoiceOver le dit toujours.
    var named = true
    var animatableData: Double { get { share } set { share = newValue } }
    var body: some View {
        let now = Int((Double(woffees) * (1 - pow(1 - min(1, max(0, share)), 2))).rounded())
        SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 0) {
            Text(tight: "+\(woffees)", size: 58).hidden().overlay(alignment: .leading) { Text(tight: "+\(now)", size: 58).fixedSize() } // la place du total, dès le premier chiffre
                .font(.custom("BowlbyOne-Regular", size: 58, relativeTo: .largeTitle)).lineLimit(1).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            if named { Text(woffees < 2 ? "woffee" : "woffees").font(.body.bold()).lineLimit(1) }
        }
        .foregroundStyle(T.cobalt)
        .accessibilityElement(children: .ignore).accessibilityLabel(plural(woffees, "woffee gagné", "woffees gagnés"))
    }
}

#if DEBUG
/// La scène entière, puis ses pièces à l'arrêt. Un toucher sur la page va droit à la fin.
struct AmeEncreDemo: View {
    @State private var round = 0
    /// Un passage par matrice.
    private static let ten: [String] = Cachet.Frame.allCases.compactMap { f in (0..<400).map { "essai-\($0)" }.first { Cachet($0).frame == f } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                Scene().id(round)
                Button("Rejouer") { round += 1 }.buttonStyle(ActStyle(main: true))
                Hairline()
                SectionTitle(text: "Le coup, arrêté")
                HStack(spacing: T.s4) { ForEach([0.29, 0.36, 0.6], id: \.self) { s in ZStack { InkStampView(visit: "demoB", day: "2026-12-28", side: 88, wet: 1, share: s); InkTool(share: s, side: 88) }.frame(maxWidth: .infinity) } }
                    .padding(.top, 150)
                SectionTitle(text: "Visite notée")
                InkImpact(visit: "demoC", day: "2026-12-28", side: 120, pale: true, struck: true) { T.paperHi.frame(height: 160) }
                SectionTitle(text: "Sans gain")
                PaperTicket(title: "Café du coin", detail: "28 décembre 2026", lines: [TicketLine(label: "Déjà tamponné aujourd’hui.")], stage: .laid, rushed: true)
                WoffeeCount(woffees: 1)
                SectionTitle(text: "Les dix matrices")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: T.s4) { ForEach(Self.ten, id: \.self) { CachetView(id: $0, day: "2026-12-28", side: 150) } }
                HStack { CachetView(id: "demoA", day: "2026-04-05", side: 72); CachetView(id: "demoB", day: nil, side: 100, pale: true); CachetView(id: "demoC", day: nil, side: 100, core: .bean) }
                SectionTitle(text: "Le talon de côté")
                HStack { Text("Un café offert").bold(); Spacer(); Text("Présenter").bold() }
                    .foregroundStyle(T.cobalt).padding(T.s4).ticketPaper(stub: 104, from: .trailing)
            }
            .padding(T.s4)
        }
        .background(T.crema.ignoresSafeArea())
    }

    private struct Scene: View {
        @State private var struck = false
        @State private var hit = false
        @State private var rushed = false
        @State private var stage = TicketStage.waiting
        var body: some View {
            VStack(alignment: .leading, spacing: T.s4) {
                Color.clear.frame(height: 160) // la place d'où vient le tampon
                InkImpact(visit: "demoA", day: "2026-12-28", side: 180, struck: struck, rushed: rushed) {
                    hit = true
                    Task { @MainActor in if !rushed { await InkTime.pause(InkTime.ticket) }; if stage == .waiting { stage = .laid } }
                } page: { T.paperHi.frame(height: 240).overlay(alignment: .leading) { PageFold() } }
                    .contentShape(Rectangle()).onTapGesture { rushed = true }
                StampedWord(shown: hit, rushed: rushed)
                PaperTicket(title: "Tamponné !", lines: [TicketLine(label: "Visite confirmée", amount: 10), TicketLine(label: "Première fois ici", amount: 5), TicketLine(label: "Troisième café de la semaine.")],
                            woffees: 15, stage: stage, rushed: rushed, tucked: true, onTear: { stage = .away }) {
                    VStack(alignment: .leading, spacing: T.s3) {
                        PosterText(text: "Café du coin", font: .poster)
                        Text("Ton 13e café à Liège.").font(.body.weight(.semibold))
                        CachetView(id: "demoA", day: "2026-12-28", side: 220).overlay(alignment: .bottomTrailing) { StickerView(art: "/brand/stickers/png/quartiers/outremeuse.png", id: "outremeuse", side: 104).offset(x: 96, y: 36) }
                    }
                }
            }
            .onAppear { struck = true }
            .onChange(of: rushed) { if $0, hit, stage == .waiting { stage = .laid } } // touché entre le choc et le ticket : il est là aussitôt
        }
    }
}

#Preview("Encre") { AmeEncreDemo() }
#endif
