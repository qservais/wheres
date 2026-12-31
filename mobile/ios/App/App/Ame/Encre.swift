import SwiftUI

// L'encre et le papier d'une visite confirmée : le coup de tampon (M13), le mot (M14), le ticket et son talon (M15).
// Rien ici ne part avant la réponse du serveur : l'écran le dit (`struck`, `shown`, `stage`). `rushed`, un toucher : tout est à sa place aussitôt.
// VoiceOver et « Réduire les animations » : tout est posé d'emblée, la vibration reste.

/// Les temps de la scène, en secondes ou en part du coup.
enum InkTime {
    /// Douze poses par seconde, comme le grand tampon du site (`src/scripts/grand-tampon.ts`) : le coup à la septième, l'outil parti après la quatorzième.
    static let poses = 14.0, strike = poses / 12, hit = 7 / poses, dry = 1.4
    static func pose(_ share: Double) -> Int { Int((share * poses + 0.001).rounded(.down)) }
    /// Du choc au ticket.
    static let ticket = 0.6

    /// La page descend d'un cran au choc, et revient en trois poses.
    static func dent(_ share: Double) -> CGSize {
        let n = pose(share) - 7, steps = [CGSize(width: 2, height: 7), CGSize(width: -2, height: -3), CGSize(width: 1, height: 1)]
        return steps.indices.contains(n) ? steps[n] : .zero
    }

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
/// La page qui l'entoure prend le choc (`PageDent`) : l'outil, lui, ne descend pas avec elle.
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
        let n = InkTime.pose(share)
        content
            .mask { if settled { Rectangle().padding(-side) } else { ZStack { Lifted(pose: n).padding(-side * 0.2); InkGaps(state: (n - 10) / 2).blendMode(.destinationOut) }.compositingGroup() } }
            .onChange(of: n >= 7) { if $0, !settled { onHit() } }
    }
    /// Ce que la tranche déjà soulevée découvre : rien avant le coup, rien au travers du bloc. Le tracé dépasse l'empreinte d'un cinquième de sa largeur.
    private struct Lifted: Shape {
        let pose: Int
        func path(in r: CGRect) -> Path {
            guard pose >= 10 else { return Path() }
            guard let p = InkTool.pose(pose) else { return Path(r) }
            let side = r.width / 1.4, u = InkTool.unit(side), foot = r.minY + side * (0.2 + CachetView.ratio), lean = tan(p.turn * .pi / 180)
            let edge = { (x: CGFloat) in foot + (p.y - 22) * u + lean * (x - r.midX - p.x * u) }
            return Path { q in
                q.move(to: CGPoint(x: r.minX, y: edge(r.minX))); q.addLine(to: CGPoint(x: r.maxX, y: edge(r.maxX)))
                q.addLine(to: CGPoint(x: r.maxX, y: max(r.maxY, edge(r.maxX)))); q.addLine(to: CGPoint(x: r.minX, y: max(r.maxY, edge(r.minX)))); q.closeSubpath()
            }
        }
    }
}

/// Les manques de l'encre fraîche, toujours aux mêmes endroits : ils se resserrent en trois états, puis l'encre a pris.
private struct InkGaps: View {
    let state: Int
    /// En parts de l'empreinte, comme sur le site : même hasard rejouable, mêmes trois comptes.
    private static let grains: [[[CGPoint]]] = {
        var seed = 1212
        func roll() -> Double { seed = seed * 16807 % 2147483647; return Double(seed) / 2147483647 }
        return [150, 80, 34].map { count in
            (0..<count).map { _ in
                let x = roll() * 330, y = roll() * 190, r = 0.5 + pow(roll(), 3) * 3.2
                return (0..<5).map { k in let t = Double(k) / 5 * 2 * .pi, q = r * (0.6 + roll() * 0.7); return CGPoint(x: (x + q * 1.5 * cos(t)) / 330, y: (y + q * sin(t)) / 190) }
            }
        }
    }()
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            for (n, set) in Self.grains.enumerated() where n >= max(0, state) { for g in set { path.addLines(g.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }); path.closeSubpath() } }
            ctx.fill(path, with: .color(.black))
        }
    }
}

/// Le grand tampon « W? » du site, gomme Praline, au même temps que l'encre : l'ombre grandit, deux poses d'élan, la chute, l'écrasé, une pose tenue,
/// puis il se décolle par un bord et s'en va par le haut. Il n'existe que pendant le geste.
struct InkTool: View, Animatable {
    var share: Double
    /// La largeur du cachet qu'il frappe.
    let side: CGFloat
    var animatableData: Double { get { share } set { share = newValue } }

    struct Pose { let x: CGFloat, y: CGFloat, turn: Double, sx: CGFloat, sy: CGFloat; init(_ x: CGFloat, _ y: CGFloat, _ turn: Double, _ sx: CGFloat = 1, _ sy: CGFloat = 1) { self.x = x; self.y = y; self.turn = turn; self.sx = sx; self.sy = sy } }
    /// Les poses du site, comptées du milieu du pied de l'empreinte. L'encre lit la même.
    static func pose(_ n: Int) -> Pose? { poses.indices.contains(n) ? poses[n] : nil }
    private static let poses: [Pose?] = [nil, nil, Pose(-17, -118, -8.8), Pose(-9, -106, -7), Pose(-5, -124, -9), Pose(-2, -142, -11), Pose(-1, -52, -5, 0.98, 1.06),
                                         Pose(0, 1, 0, 1.05, 0.92), Pose(0, 0, 0), Pose(0, 0, -0.7, 1, 1.01), Pose(2, -11, 3.1, 0.985, 1.045), Pose(5, -84, 4.4, 1, 1.03), Pose(10, -262, 5.8, 1, 1.03), Pose(15, -520, 7.2, 1, 1.03)]
    /// L'ombre : sa place, sa taille. Remontée d'un rien : le billet est moins haut que la page du site, elle doit y tomber.
    private static let shades: [(x: CGFloat, y: CGFloat, size: CGFloat)?] = [nil, (-45, -6, 0.42), (5, -8, 0.86), (17, -10, 1), (11, -12, 0.94), (9, -14, 0.86), (4, -18, 0.97), (2, -25, 1.04), (1, -26, 1.01), (1, -26, 1.01), (3, -27, 0.98)]
    /// La gomme, large de 364, couvre l'empreinte et déborde à peine.
    static func unit(_ side: CGFloat) -> CGFloat { side * 1.04 / 364 }

    var body: some View {
        let n = InkTime.pose(share), pose = Self.pose(n), shade = share > 0 && Self.shades.indices.contains(n) ? Self.shades[n] : nil, dent = InkTime.dent(share), u = Self.unit(side)
        return Color.clear.frame(width: side, height: side * CachetView.ratio)
            .overlay(alignment: .bottom) {
                if pose != nil || shade != nil {
                    Canvas { ctx, size in
                        ctx.translateBy(x: size.width / 2 - dent.width, y: size.height - 60 * u - dent.height); ctx.scaleBy(x: u, y: u)
                        if let shade { var c = ctx; c.translateBy(x: shade.x, y: shade.y); c.scaleBy(x: shade.size, y: shade.size); c.fill(Art.shadow, with: .color(T.espresso.opacity(0.17))) }
                        if let pose {
                            ctx.translateBy(x: pose.x, y: pose.y); ctx.rotate(by: .degrees(pose.turn)); ctx.scaleBy(x: pose.sx, y: pose.sy)
                            for piece in Art.pieces { ctx.fill(piece.path, with: .color(piece.ink)) }
                        }
                    }
                    .frame(width: 480 * u, height: 960 * u).offset(y: 60 * u) // la place de l'élan et du départ
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Les tracés du sticker « Tamponné ! », redressés, et leur gomme : ceux du site.
    private enum Art {
        static let shadow = Path(IntroScore.path("M-188 -30C-120 -37 110 -35 186 -31C196 -14 194 20 187 31C100 37 -110 36 -186 32C-196 14 -195 -16 -188 -30Z"))
        static let pieces: [(path: Path, ink: Color)] = {
            let base = CGAffineTransform(translationX: 0, y: -27).scaledBy(x: 3.8, y: 3.8 * 1.3).translatedBy(x: -285.6, y: -251.6).turned
            let handle = CGAffineTransform(translationX: 0, y: -27 - 122 * 1.3).scaledBy(x: 3.8 * 0.56, y: 3.8 * 0.45).translatedBy(x: -285.6, y: -251.6 + 32).turned.translatedBy(x: -1.9, y: 5.2)
            let letters = CGAffineTransform(translationX: -62, y: -138).scaledBy(x: 0.66, y: 0.66)
            func drawn(_ d: String, _ t: CGAffineTransform = .identity) -> Path { Path(IntroScore.path(d)).applying(t) }
            return [
                (drawn("M-181 -52C-184 -34 -184 -20 -181 -9C-150 -5.5 -60 -7.5 20 -6.5C90 -6 150 -5 182 -8.5C185 -22 185 -36 181 -52Z"), T.espresso),
                (drawn("M-172 -46C-174 -34 -174 -24 -172 -16.5C-120 -14 -40 -15.5 30 -15C90 -14.2 140 -14 173 -16C175 -26 175 -36 173 -46Z"), T.praline),
                (drawn(manche, handle), T.espresso), (drawn(reflet, handle), T.crema), (drawn(bloc, base), T.espresso), (drawn(creux, base), T.miel), (drawn(w, letters), T.cobalt),
            ]
        }()
        private static let bloc = "M 306 257.3 C 294 253.1 246.2 235.7 236.5 232 C 222.7 226.8 221 225.7 221 222.2 C 221 219 230.9 195.8 233.5 192.9 C 237.4 188.6 244 190.3 291.5 208.2 C 324.7 220.7 327.4 222 328.8 226 C 329.8 228.9 329.4 230.4 324.3 242.8 C 321.2 250.3 318.4 256.8 318 257.1 C 316.7 258.7 310.2 258.8 306 257.3 Z"
        private static let creux = "M 313.7 249.7 C 314.2 249 316.4 244.3 318.4 239.2 C 321.6 231.6 322 229.7 321 228.5 C 320.3 227.6 319.2 227 318.6 227 C 318 227 308.7 223.6 298 219.5 C 263.5 206.4 239.6 197.9 238.4 198.3 C 237.8 198.6 235.4 203.4 233 209 C 229.2 218.3 228.9 219.4 230.4 220.5 C 231.2 221.2 239.7 224.5 249.2 228 C 258.7 231.5 276.6 238 289 242.6 C 314.5 251.9 312.4 251.3 313.7 249.7 Z"
        private static let manche = "M 293.2 203.5 C 288.7 201.6 282.8 199.4 280.1 198.5 C 272.6 196 272.2 194.9 277.4 191.2 C 285.4 185.6 289.1 174.4 287 162 C 284.1 145.2 290.8 135.9 305.7 136 C 323.7 136.1 334.9 150.7 327 163.7 C 325.9 165.4 321.7 169.3 317.5 172.4 C 305.2 181.5 299.5 192.1 301.8 201.3 C 302.4 203.6 302.5 205.7 302.2 206.1 C 301.8 206.5 297.8 205.3 293.2 203.5 Z"
        private static let reflet = "M 298.6 148 C 300.5 146.3 302.9 145 304 145 C 306.3 145 306.6 142.2 304.4 141.3 C 300.8 139.9 294 145.1 294 149.2 C 294 151.6 294.6 151.4 298.6 148 Z"
        private static let w = "M 25 96 C 20.2 94.8 18.3 91.7 16.5 82 C 15.6 77.3 14 69 12.9 63.5 C 11.9 58 9.2 43.9 7 32.2 C 1.6 3.7 1.5 4 21.1 4 C 35.6 4 35.7 4 39.3 21.9 C 41.9 34.9 43.3 38.9 44.4 35.9 C 44.6 35.1 46.9 28 49.5 20.2 C 54.5 4.5 55 4 62.8 4 C 70 4 71.1 5.4 76.5 21.8 C 79.3 30.5 81.5 35.8 82.1 35.2 C 82.6 34.7 83.9 28.6 85 21.6 C 87.7 3.7 87.1 4.4 100.9 3.6 C 117.4 2.7 117.9 3.6 114.5 29.8 C 107.1 86.5 106 92.2 102.5 94.5 C 99.3 96.6 85.8 97.5 80.2 96 C 75.1 94.6 74.6 93.9 69.1 76.5 C 63.6 59.5 62.2 57.6 60.5 64.7 C 57.6 77.3 51.6 93.1 49.4 94.6 C 46.5 96.5 30.6 97.4 25 96 Z M 136 96 C 123 92.7 124.4 67.4 137.6 66.8 C 155.6 66 159.3 68.5 159.2 81.1 C 159.1 88.5 157.5 92.6 153.8 94.5 C 150.3 96.3 140.6 97.2 136 96 Z M 131.1 61.3 C 129 59.9 128.8 59.1 129.2 54.3 C 129.8 47.1 132.1 44.3 140.7 40 C 150 35.4 152 33.5 152 29.3 C 152 26.6 151.4 25.7 149.4 24.7 C 145.8 23.1 143.7 24.7 142.2 30.3 C 140.6 35.8 136.3 37.6 127.8 36.4 C 120.5 35.4 118.6 32.5 119.3 23.3 C 120.5 6.5 127.3 2.3 151.5 3.2 C 168.9 3.8 175.6 8.4 178 21.5 C 180.5 34.7 176.4 44.7 165.8 51.5 C 161.2 54.5 158.8 56.7 158.4 58.5 C 157.5 62.1 154.4 63 143.1 63 C 135.7 63 132.8 62.6 131.1 61.3 Z"
    }
}
private extension CGAffineTransform {
    /// `rotate(-20.4 300 200)` : le sticker penche, l'outil est droit.
    var turned: CGAffineTransform { translatedBy(x: 300, y: 200).rotated(by: -20.4 * .pi / 180).translatedBy(x: -300, y: -200) }
}

/// Le papier accuse le coup : toute la page descend d'un cran, puis revient en trois poses.
struct PageDent: ViewModifier, Animatable {
    var share: Double
    var settled = false
    var animatableData: Double { get { share } set { share = newValue } }
    func body(content: Content) -> some View { content.offset(settled ? .zero : InkTime.dent(share)) }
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
                HStack(spacing: T.s4) { ForEach([0.3, 0.51, 0.73], id: \.self) { s in ZStack { InkStampView(visit: "demoB", day: "2026-12-28", side: 88, wet: 1, share: s); InkTool(share: s, side: 88) }.frame(maxWidth: .infinity) } }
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
