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
    /// `-WCLent 12` : la même scène douze fois plus lente, comme dans StampMoment. Absent d'une app publiée.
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
        let up = settled ? 1 : share < InkTime.hit ? 0 : min(1, InkTime.height(share))
        content
            .mask(alignment: .bottom) { Rectangle().padding(.horizontal, -side * 0.2).frame(height: side * 1.3 * up).offset(y: side * 0.12 * min(1, up * 4)) }
            .onChange(of: share >= InkTime.hit) { if $0, !settled { onHit() } }
    }
}

/// L'outil, au même temps que l'encre : il s'écrase un rien au choc, son ombre se resserre en approchant. Il n'existe que pendant le geste.
struct InkTool: View, Animatable {
    var share: Double
    let side: CGFloat
    var animatableData: Double { get { share } set { share = newValue } }
    var body: some View {
        let height = InkTime.height(share), near = min(1, height), dent = InkTime.depth(share)
        Color.clear.frame(width: side, height: side)
            .overlay(alignment: .bottom) {
                if share > 0, share < 1 {
                    StampTool(side: side * 1.08).scaleEffect(x: 1 + 0.05 * dent, y: 1 - 0.1 * dent, anchor: .bottom)
                        .rotationEffect(.degrees((share < InkTime.hit ? -7 : 4) * near), anchor: .bottom).offset(y: side * (0.04 - height))
                        .background(alignment: .bottom) { Ellipse().fill(T.espresso.opacity(max(0, 0.34 * (1 - height)) + 0.2 * dent)).frame(width: side * (1.14 + 0.08 * dent), height: 16 + 6 * dent).blur(radius: 3 + 8 * near).offset(y: side * 0.08) }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Le papier accuse le coup : toute la page s'enfonce de 2,2 % et de 5 pt, puis revient.
struct PageDent: ViewModifier, Animatable {
    var share: Double
    var settled = false
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View { let d = settled ? 0 : InkTime.depth(share); content.scaleEffect(1 - 0.022 * d).offset(y: 5 * d) }
}

// MARK: Le mot (M14)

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

/// Le ticket d'un passage. En tête, le café et le jour ; dessous, ce que la visite a donné ; au talon, les woffees et rien d'autre.
/// Le papier se pose, l'en-tête Miel monte, les lignes s'impriment, le talon compte. Le facultatif (boisson, note, photo) vient sous le ticket, pas dedans.
/// Il ne sert qu'une fois : pour le rejouer, lui donner un autre `.id`, sinon le talon reste détaché.
struct PaperTicket: View {
    /// En attente, posé, rangé : il part par le bas, plus vite qu'il n'est venu.
    enum Stage { case waiting, laid, away }
    /// Du papier qui se pose au dernier woffee compté, et la sortie.
    static let seconds = 1.2, leaves = 0.24

    let title: String
    var detail: String?
    var lines: [TicketLine] = []
    /// Zéro : pas de talon.
    var woffees = 0
    let stage: Stage
    var rushed = false
    /// Le talon se détache d'un geste de côté : la même action que le bouton « Fermer » de l'écran, jamais la seule façon d'y arriver. nil : il tient.
    var onTear: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var p = 0.0
    @State private var away = 0.0
    @State private var seen = false
    private var calm: Bool { still || UIAccessibility.isVoiceOverRunning }

    var body: some View {
        TicketFace(title: title, detail: detail, lines: lines, woffees: woffees, settled: calm || rushed, onTear: onTear, p: p)
            .modifier(TicketAway(p: away))
            .opacity(seen ? 1 : 0).allowsHitTesting(stage == .laid).accessibilityHidden(stage != .laid)
            .onAppear { move(stage) }.onChange(of: stage) { move($0) }
    }
    private func move(_ now: Stage) {
        switch now {
        case .waiting: p = 0; away = 0; seen = false
        case .laid:
            guard !seen || away > 0 else { return }
            away = 0
            withAnimation(calm ? Motion.touch : nil) { seen = true }
            withAnimation(calm || rushed ? nil : InkTime.pace(Motion.scene(Self.seconds))) { p = 1 }
        case .away:
            if calm { withAnimation(Motion.touch) { seen = false } } else { withAnimation(InkTime.pace(.easeIn(duration: Self.leaves))) { away = 1 } }
        }
    }
}

/// Le ticket à un instant donné : un seul temps, des fenêtres dedans.
private struct TicketFace: View, Animatable {
    let title: String, detail: String?, lines: [TicketLine], woffees: Int, settled: Bool
    let onTear: (() -> Void)?
    var p: Double
    var animatableData: Double { get { p } set { p = newValue } }

    private var now: Double { (settled ? 1 : p) * PaperTicket.seconds }
    /// Le papier se pose : de travers, un rien de l'autre côté, à plat.
    private static let sway = Keys([(0, -2.5, .pose), (0.6, 0.7, .pose), (1, 0, .pose)]), drop = Keys([(0, -16, .pose), (0.6, 0, .pose)])
    /// Quatre départs au plus : la suite vient avec le dernier.
    private func starts(_ row: Int) -> Double { 0.45 + 0.09 * Double(min(row, 3)) }
    private func printed(_ row: Int) -> Double { Ease.pose(span(now, starts(row), starts(row) + 0.32)) }

    var body: some View {
        let t = span(now, 0, 0.55)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head.modifier(Unveil(p: Ease.pose(span(now, 0.2, 0.6))))
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: T.s2) { ForEach(Array(lines.enumerated()), id: \.offset) { n, l in row(l).modifier(Unveil(p: printed(n))) } }
                        .padding(.horizontal, T.s4).padding(.vertical, T.s3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TicketHalf(cut: woffees > 0 ? .bottom : nil))
            if woffees > 0 {
                TicketStub(woffees: woffees, printed: printed(lines.count), counted: span(now, starts(lines.count), starts(lines.count) + 0.45), onTear: onTear)
            }
        }
        .foregroundStyle(T.cobalt)
        .modifier(Unveil(p: Ease.pose(t / 0.25), from: .top)) // bord net : il n'apparaît pas, il se déroule
        .rotationEffect(.degrees(Self.sway(t)), anchor: .top)
        .offset(y: Self.drop(t))
        .accessibilityElement(children: .contain)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 2) {
            PosterText(text: title, font: .lead).fixedSize(horizontal: false, vertical: true)
            if let detail { Text(detail).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
    private func row(_ l: TicketLine) -> some View {
        SideBySide(alignment: .firstTextBaseline, gap: T.s3, stacked: 0) {
            Text(l.label).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let amount = l.amount { Text("+\(amount)").bold().monospacedDigit() }
        }
        .font(.subheadline).multilineTextAlignment(.leading).accessibilityElement(children: .combine)
    }
}

/// Le talon : les woffees. Tiré de côté, il pivote sur sa ligne de trous, se déchire et tombe ; lâché trop tôt, il revient.
private struct TicketStub: View {
    let woffees: Int, printed: Double, counted: Double
    let onTear: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var still
    /// La part tirée, de -1 à 1 : le signe est le côté. Un geste interrompu la rend d'elle-même.
    @GestureState(resetTransaction: Transaction(animation: Motion.morph)) private var pull = 0.0
    @State private var torn = 0.0

    var body: some View {
        WoffeeCount(woffees: woffees, share: counted).modifier(Unveil(p: printed))
            .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TicketHalf(cut: .top))
            .modifier(StubTear(tear: still ? 0 : torn != 0 ? torn : pull))
            .opacity(still && torn != 0 ? 0 : 1)
            .contentShape(Rectangle())
            .simultaneousGesture(drag, including: onTear == nil ? .subviews : .all) // la page défile encore sous le doigt
            .accessibilityElement(children: .combine)
            .accessibilityActions { if onTear != nil { Button("Détacher le talon") { tear(1) } } }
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
        withAnimation(still ? Motion.touch : InkTime.pace(.easeIn(duration: PaperTicket.leaves))) { torn = 2 * way }
        Task { @MainActor in await InkTime.pause(PaperTicket.leaves); onTear() }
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

/// Une moitié de TicketShape, coupée au milieu de ses encoches, une rangée de trous le long de la coupe. Les deux se touchent : un seul ticket. nil : le ticket entier.
struct TicketHalf: ViewModifier {
    let cut: VerticalEdge?
    /// Ce qui dépasse derrière la coupe, plus grand que l'arrondi et l'encoche.
    private static let past: CGFloat = 40
    private var shape: TicketShape { TicketShape(stub: cut == nil ? nil : Self.past) }
    func body(content: Content) -> some View {
        content.background(T.paperHi)
            .mask { whole(shape.fill(.black)) }
            .overlay { whole(shape.strokeBorder(T.hairline, lineWidth: T.stroke)).allowsHitTesting(false) }
            .mask { Perforation(cut: cut) }
    }
    /// Le ticket dépasse sous la coupe ; pour le talon, le même, retourné.
    private func whole<V: View>(_ v: V) -> some View { v.padding(.bottom, cut == nil ? 0 : -Self.past).scaleEffect(x: 1, y: cut == .top ? -1 : 1) }
}

/// Un rectangle, mordu de demi-trous le long d'un bord.
private struct Perforation: Shape {
    let cut: VerticalEdge?
    func path(in r: CGRect) -> Path {
        let hole: CGFloat = 2, step: CGFloat = 9, room = r.width - T.s4 * 2
        guard let cut, room > step else { return Path(r) }
        let n = Int(room / step), first = r.midX - CGFloat(n - 1) * step / 2
        let holes = (0..<n).map { first + CGFloat($0) * step }
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            if cut == .top { for x in holes { p.addLine(to: CGPoint(x: x - hole, y: r.minY)); p.addArc(center: CGPoint(x: x, y: r.minY), radius: hole, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true) } }
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            if cut == .bottom { for x in holes.reversed() { p.addLine(to: CGPoint(x: x + hole, y: r.maxY)); p.addArc(center: CGPoint(x: x, y: r.maxY), radius: hole, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true) } }
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        }
    }
}

// MARK: Les woffees

/// Un gain qui se compte. Hors du ticket, l'écran anime `share` de 0 à 1, en 0,45 s ; VoiceOver lit le total dès le départ.
struct WoffeeCount: View, Animatable {
    let woffees: Int
    var share = 1.0
    @ScaledMetric(relativeTo: .title) private var bean: CGFloat = 22
    var animatableData: Double { get { share } set { share = newValue } }
    var body: some View {
        let now = Int((Double(woffees) * (1 - pow(1 - min(1, max(0, share)), 2))).rounded())
        SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 0) {
            HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                Image("NavBean").resizable().scaledToFit().frame(width: bean, height: bean).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                Text("+\(woffees)").hidden().overlay(alignment: .leading) { Text("+\(now)").fixedSize() }.font(.poster.monospacedDigit()) // la place du total, dès le premier chiffre
            }
            Text(woffees < 2 ? "woffee" : "woffees").font(.body.bold())
        }
        .foregroundStyle(T.cobalt)
        .accessibilityElement(children: .ignore).accessibilityLabel(plural(woffees, "woffee gagné", "woffees gagnés"))
    }
}

#if DEBUG
/// La scène entière, puis ses pièces à l'arrêt. Un toucher sur la page va droit à la fin.
struct AmeEncreDemo: View {
    @State private var round = 0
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
            }
            .padding(T.s4)
        }
        .background(T.crema.ignoresSafeArea())
    }

    private struct Scene: View {
        @State private var struck = false
        @State private var hit = false
        @State private var rushed = false
        @State private var stage = PaperTicket.Stage.waiting
        var body: some View {
            VStack(alignment: .leading, spacing: T.s4) {
                Color.clear.frame(height: 160) // la place d'où vient le tampon
                InkImpact(visit: "demoA", day: "2026-12-28", side: 180, struck: struck, rushed: rushed) {
                    hit = true
                    Task { @MainActor in if !rushed { await InkTime.pause(InkTime.ticket) }; if stage == .waiting { stage = .laid } }
                } page: { T.paperHi.frame(height: 240).overlay(alignment: .leading) { PageFold() } }
                    .contentShape(Rectangle()).onTapGesture { rushed = true }
                StampedWord(shown: hit, rushed: rushed)
                PaperTicket(title: "Café du coin", detail: "Lundi 28 décembre 2026", lines: [TicketLine(label: "Visite confirmée", amount: 10), TicketLine(label: "Première fois ici", amount: 5), TicketLine(label: "Troisième café de la semaine.")],
                            woffees: 15, stage: stage, rushed: rushed) { stage = .away }
            }
            .onAppear { struck = true }
            .onChange(of: rushed) { if $0, hit, stage == .waiting { stage = .laid } } // touché entre le choc et le ticket : il est là aussitôt
        }
    }
}

#Preview("Encre") { AmeEncreDemo() }
#endif
