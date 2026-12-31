import Capacitor
import SwiftUI
import UIKit

/// « Le grain colle la une » (piste C, validée par Quentin le 31/12/2026) : le logo se colle, le grain cherche, la photo du jour s'imprime sous son geste,
/// puis il plonge derrière elle et ressort à sa vraie place. Dessous, c'est le vrai Accueil, immobile : rien n'y bouge, le papier s'en va.
/// Une fois par lancement : ni au retour dans l'app, ni pour un lien, un raccourci ou une notification. Un toucher la coupe net.
/// Avec « Réduire les animations » ou VoiceOver, l'Accueil est là tout de suite. Le site voit le plugin « Intro » et ne joue pas la sienne.
@MainActor final class LaunchIntro {
    static let shared = LaunchIntro()
    private static let patience: TimeInterval = 6 // réseau trop lent : on laisse voir la page, où qu'elle en soit

    private var window: UIWindow?
    /// L'animation est à l'écran : rien de lourd sur le fil principal avant sa fin.
    var isUp: Bool { window != nil }
    /// Le papier a découvert l'heure : la barre d'état suit la page (`LightClock`).
    private(set) var uncovered = false
    /// Ouverte par un lien, un raccourci ou une notification : on va droit à ce qui est demandé.
    var direct = false
    private var shown = false, pageReady = false, leaving = false
    private var stage: IntroStage? { (window?.rootViewController as? IntroViewController)?.stage }
    private var work: Task<Void, Never>?

    /// Au lancement de l'app, avant que sa scène n'arrive à l'écran.
    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIScene.willEnterForegroundNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated { if let scene = note.object as? UIWindowScene { LaunchIntro.shared.show(in: scene) } }
        }
        // L'app est à l'écran : jouée plus tôt, l'animation passerait pendant l'ouverture, sans être vue.
        center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { LaunchIntro.shared.play() } }
        center.addObserver(forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { LaunchIntro.shared.close() } }
    }

    /// L'Accueil a de quoi se montrer, ou la webview a fini de charger, même en erreur.
    func ready() { pageReady = true }

    private func show(in scene: UIWindowScene) {
        guard !shown else { return }
        shown = true
        guard !direct, !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning else { return }
        let first = !UserDefaults.standard.bool(forKey: "intro-vue")
        UserDefaults.standard.set(true, forKey: "intro-vue")
        // Sa propre fenêtre : au-dessus de la page et de ses feuilles, sans prendre le clavier.
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.accessibilityElementsHidden = true
        window.rootViewController = IntroViewController(first: first)
        window.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(skip)))
        window.isHidden = false
        self.window = window
        IntroMarks.shared.away = true; IntroMarks.shared.bare = true
    }

    private func play() {
        guard let stage, work == nil else { return }
        Perf.mark("intro-shown")
        work = Task { [weak self] in
            await stage.load() // ses dessins, découpés pendant que l'app démarre : le papier nu reste celui de l'écran de lancement
            guard let self, !Task.isCancelled else { return }
            Perf.mark("intro-play")
            let began = CACurrentMediaTime()
            stage.search()
            await stage.more()
            var readyAt: Double?
            while !Task.isCancelled {
                let now = CACurrentMediaTime()
                if pageReady, readyAt == nil { readyAt = now }
                if pageReady, now - began > 0.12, let marks = IntroMarks.shared.now, let page = pageWindow { await stage.prepare(marks, page: page) }
                guard !Task.isCancelled else { return }
                if CACurrentMediaTime() - began >= stage.rest - 0.01 {
                    // Il cherche encore tant que la une ou sa photo arrive : jamais un cadre vide sous le papier.
                    let late = now - began > stage.rest + 2.5
                    if let marks = IntroMarks.shared.now, marks.sheet.arrived || late, stage.prepared(for: marks) { return await reveal(stage) }
                    // Prête, mais ailleurs que sur l'Accueil, ou sans rien à la une : le papier s'en va sans attendre.
                    if let readyAt, now - readyAt > 0.4, now - began > stage.rest, !IntroMarks.shared.coming || late { return leave(0.25) }
                    if now - began > Self.patience { return leave(0.25) }
                    if now - began > stage.rest + 0.35 { await stage.linger() }
                }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }
    private var pageWindow: UIWindow? { window?.windowScene?.windows.first { $0.windowLevel == .normal && !$0.isHidden } }

    private func reveal(_ stage: IntroStage) async {
        Perf.mark("intro-leave")
        stage.print()
        try? await Task.sleep(nanoseconds: UInt64(IntroStage.click * 1e9))
        guard !Task.isCancelled else { return }
        Haptic.action(); uncovered = true
        try? await Task.sleep(nanoseconds: UInt64((IntroStage.glue - IntroStage.click) * 1e9))
        guard !Task.isCancelled else { return }
        IntroMarks.shared.bare = false
        try? await Task.sleep(nanoseconds: UInt64((IntroStage.end - IntroStage.glue) * 1e9))
        guard !Task.isCancelled else { return }
        IntroMarks.shared.away = false // le vrai grain, au même endroit, sous celui de l'intro
        try? await Task.sleep(nanoseconds: 34_000_000)
        if !Task.isCancelled { close() }
    }

    @objc private func skip() { leave(0.12) }

    /// Le papier s'en va d'un bord net, et le doigt atteint déjà la page.
    private func leave(_ seconds: Double) {
        guard let window, !leaving else { return }
        leaving = true; work?.cancel()
        window.isUserInteractionEnabled = false
        IntroMarks.shared.settle(); uncovered = true
        Perf.mark("intro-leave")
        stage?.drop(seconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.close() }
    }

    private func close() {
        guard window != nil else { return }
        work?.cancel()
        Perf.mark("intro-closed")
        IntroMarks.shared.settle(); uncovered = true
        window?.isHidden = true
        window = nil
    }
}

// MARK: Où la scène finit

/// Ce que l'Accueil montre à cet instant : la feuille où la photo s'imprime (photo, plan, timbre, ticket), et la place de son grain.
@MainActor final class IntroMarks: ObservableObject {
    static let shared = IntroMarks()
    struct Sheet: Equatable { let rect: CGRect, tilt: Double, arrived: Bool }
    struct Grain: Equatable { let rect: CGRect, pose: GrainPose }
    struct Now: Equatable { let sheet: Sheet, grain: Grain? }
    /// Le grain de la page attend que celui de l'intro arrive.
    @Published fileprivate(set) var away = false
    /// Ses étiquettes et son scotch se collent une fois la photo imprimée.
    @Published fileprivate(set) var bare = false
    fileprivate func settle() { if away { away = false }; if bare { bare = false } }
    /// La une est en route : son cadre d'attente est à l'écran.
    fileprivate var slots: Set<UUID> = []
    fileprivate var coming: Bool { !slots.isEmpty }
    fileprivate var sheets: [(id: UUID, mark: Sheet)] = [], grains: [(id: UUID, mark: Grain)] = []
    /// La dernière posée : d'une une à l'autre, l'ancienne est encore là un instant.
    fileprivate var now: Now? { sheets.last.map { Now(sheet: $0.mark, grain: grains.last?.mark) } }
    fileprivate func put(_ id: UUID, sheet: Sheet?) {
        if let n = sheets.firstIndex(where: { $0.id == id }) { if let sheet { sheets[n].mark = sheet } else { sheets.remove(at: n) } } else if let sheet { sheets.append((id, sheet)) }
    }
    fileprivate func put(_ id: UUID, grain: Grain?) {
        if let n = grains.firstIndex(where: { $0.id == id }) { if let grain { grains[n].mark = grain } else { grains.remove(at: n) } } else if let grain { grains.append((id, grain)) }
    }
}
extension View {
    /// La feuille que l'intro imprime. À poser autour de sa rotation : la place se lit droite, `tilt` dit de combien elle penche.
    func introSheet(tilt: Double, arrived: Bool = true) -> some View { modifier(IntroPlace(arrived: arrived) { rect, there, id in IntroMarks.shared.put(id, sheet: rect.map { .init(rect: $0, tilt: tilt, arrived: there) }) }) }
    /// Une étiquette ou un scotch posé sur la feuille.
    func introGlue() -> some View { modifier(IntroGlue()) }
    /// Le cadre où la une va venir.
    func introSlot() -> some View { modifier(IntroPlace(arrived: true) { rect, _, id in if rect == nil { IntroMarks.shared.slots.remove(id) } else { IntroMarks.shared.slots.insert(id) } }) }
    /// Le grain de la page, où celui de l'intro finit.
    func introGrain(_ pose: GrainPose) -> some View { modifier(IntroPlace(arrived: true) { rect, _, id in IntroMarks.shared.put(id, grain: rect.map { .init(rect: $0, pose: pose) }) }).modifier(IntroAway()) }
}
private struct IntroPlace: ViewModifier {
    let arrived: Bool
    let tell: (CGRect?, Bool, UUID) -> Void
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content.background { GeometryReader { g in let r = g.frame(in: .global); Color.clear.onAppear { tell(r, arrived, id) }.onChange(of: r) { tell($0, arrived, id) }.onChange(of: arrived) { tell(r, $0, id) }.onDisappear { tell(nil, arrived, id) } } }
    }
}
private struct IntroAway: ViewModifier {
    @ObservedObject private var marks = IntroMarks.shared
    func body(content: Content) -> some View { content.opacity(marks.away ? 0 : 1).animation(nil, value: marks.away) }
}
private struct IntroGlue: ViewModifier {
    @ObservedObject private var marks = IntroMarks.shared
    func body(content: Content) -> some View { content.opacity(marks.bare ? 0 : 1).animation(nil, value: marks.bare) }
}

// MARK: La scène

private final class IntroViewController: UIViewController {
    let stage: IntroStage
    init(first: Bool) { stage = IntroStage(first: first, screen: UIScreen.main.bounds); super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }
    override func viewDidLoad() { super.viewDidLoad(); view.layer.addSublayer(stage.root) }
}

/// Du papier découpé, image par image, confié à Core Animation : la scène reste juste pendant que l'app démarre. Douze poses par seconde, vingt-quatre
/// pour le plongeon. Temps comptés en secondes depuis le début de chaque partie.
@MainActor final class IntroStage {
    /// Le déclic, les étiquettes, puis la dernière pose, comptés depuis la pose de l'appareil photo.
    static let click = 0.083, glue = 0.417, end = 0.583
    private static let step = 1.0 / 12, half = 1.0 / 24
    /// Combien dure la recherche. Tous les jours : le logo et un regard. La première fois : la carte, la loupe, la tasse vide.
    let rest: Double

    let root = CALayer()
    private let first: Bool, W: CGFloat, H: CGFloat, big: CGFloat
    private let paper = CALayer(), strips = [CALayer(), CALayer()], grain = CALayer(), behind = CALayer(), diver = CALayer(), proof = CALayer(), slot = CALayer(), riser = CALayer(), small = CALayer()
    private var cuts: [GrainPose: CGImage] = [:]
    private var ready: (marks: IntroMarks.Now, cut: CGImage?, little: CGImage?, proof: CGImage)?

    init(first: Bool, screen: CGRect) {
        self.first = first; W = screen.width; H = screen.height; big = min(250, screen.width * 0.62, screen.height * 0.33)
        rest = first ? 1.333 : 0.292
        root.frame = screen
        still {
            for layer in [paper] + strips + [behind, proof, slot, grain, small] { root.addSublayer(layer) }
            paper.frame = screen
            behind.frame = screen; behind.addSublayer(diver); slot.frame = screen; slot.addSublayer(riser)
            for layer in strips + [grain, diver, proof, riser, small] { layer.opacity = 0 }
            sheet()
        }
    }

    private func still(_ work: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); work(); CATransaction.commit() }
    private static let crema = UIColor(hex: DesignTokens.crema), cobalt = UIColor(hex: DesignTokens.cobalt), miel = UIColor(hex: DesignTokens.miel), fibre = UIColor(T.paperHi)

    // MARK: Les papiers

    /// Le papier Crema, plus haut que l'écran, et son sol Miel. Son bord haut est déchiré : on ne le voit que lorsqu'il descend.
    private func sheet() {
        let over: CGFloat = 24, r = CGRect(x: -8, y: -over, width: W + 16, height: H + 2 * over)
        func torn(_ r: CGRect, _ color: UIColor, seed: Int, lift: CGFloat = 0) -> CAShapeLayer {
            let s = CAShapeLayer(); s.path = TornEdge(.top, depth: 10, seed: seed).path(in: r.offsetBy(dx: 0, dy: lift)).cgPath; s.fillColor = color.cgColor; return s
        }
        paper.addSublayer(torn(r, Self.fibre, seed: 31, lift: -3)); paper.addSublayer(torn(r, Self.crema, seed: 31))
        let field = CGRect(x: -8, y: H * 0.72, width: W + 16, height: H * 0.28 + over)
        let ground = CALayer(); ground.name = "sol"; ground.opacity = 0
        ground.addSublayer(torn(field, Self.fibre, seed: 57, lift: -3)); ground.addSublayer(torn(field, Self.miel, seed: 57))
        let dots = CAShapeLayer(), path = CGMutablePath() // la trame du sol : serrée en haut, perdue en bas
        for row in 0..<16 { for col in 0...Int(W / 7) {
            let d = 3.6 * (1 - CGFloat(row) / 16), x = CGFloat(col) * 7 + (row % 2 == 0 ? 0 : 3.5)
            path.addEllipse(in: CGRect(x: x - d / 2, y: field.minY + 15 + CGFloat(row) * 6 - d / 2, width: d, height: d))
        } }
        dots.path = path; dots.fillColor = Self.crema.withAlphaComponent(0.75).cgColor; ground.addSublayer(dots)
        paper.addSublayer(ground)
    }
    private var ground: CALayer? { paper.sublayers?.first { $0.name == "sol" } }

    /// Un mot du logo d'origine, sur sa bande déchirée.
    private func strip(_ n: Int, _ logo: UIImage) {
        let word = n == 0 ? CGRect(x: 9, y: 17, width: 353, height: 88) : CGRect(x: 375, y: 17, width: 339, height: 88) // les deux moitiés du dessin 720 × 120
        let k = W * 0.88 / word.width, tall = word.height * k + 34, layer = strips[n], r = CGRect(x: 0, y: 0, width: W + 60, height: tall)
        layer.bounds = r; layer.position = CGPoint(x: W / 2, y: H * 0.2 + CGFloat(n) * (tall - 3))
        for (sheet, color) in [(CGFloat(4), Self.fibre), (0, n == 0 ? Self.fibre : Self.cobalt)] {
            let s = CAShapeLayer(); s.path = TornEdge([.top, .bottom], depth: 9, seed: 11 + n * 8).path(in: r.insetBy(dx: 0, dy: -sheet)).cgPath; s.fillColor = color.cgColor; layer.addSublayer(s)
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 3; format.opaque = false
        let size = CGSize(width: word.width * k, height: word.height * k), art = n == 0 ? logo : logo.withTintColor(Self.crema, renderingMode: .alwaysOriginal)
        let mot = CALayer(); mot.contents = UIGraphicsImageRenderer(size: size, format: format).image { _ in art.draw(in: CGRect(x: -word.minX * k, y: -word.minY * k, width: 720 * k, height: 120 * k)) }.cgImage
        mot.bounds.size = size; mot.position = CGPoint(x: r.midX, y: r.midY); layer.addSublayer(mot)
        let scotch = CAShapeLayer(), band = CGRect(x: 0, y: 0, width: 70, height: 19); scotch.bounds = band
        scotch.path = Dents().path(in: band).cgPath; scotch.fillColor = UIColor(hex: 0xF3CB67).cgColor; scotch.position = CGPoint(x: r.midX + W * 0.36, y: n == 0 ? 6 : tall - 4)
        scotch.transform = CATransform3DMakeRotation(n == 0 ? 0.45 : -0.45, 0, 0, 1); layer.addSublayer(scotch)
    }

    // MARK: Les dessins

    private static func cut(_ pose: GrainPose, side: CGFloat) async -> CGImage? {
        guard let art = await UIImage(named: pose.asset)?.byPreparingForDisplay() else { return nil }
        return await Task.detached(priority: .userInitiated) { GrainCut.make(art, side: side)?.cgImage }.value
    }
    func load() async {
        if let logo = AmeArt.enseigne.uiImage { still { strip(0, logo); strip(1, logo) } }
        cuts[.lookout] = await Self.cut(.lookout, side: big)
        still { for layer in [grain, diver] { layer.bounds.size = CGSize(width: big, height: big) }; grain.position = spot }
    }
    /// La suite de la première recherche se découpe pendant qu'il regarde : rien n'attend.
    func more() async {
        guard first else { return }
        for pose in [GrainPose.orient, .discover, .empty] { cuts[pose] = await Self.cut(pose, side: big) }
        frames(grain, "contents", drawn)
    }
    /// La une tarde : il ressort sa carte, sa loupe, puis scrute encore, au lieu de rester figé.
    func linger() async {
        guard !lingers else { return }
        lingers = true
        for pose in [GrainPose.orient, .discover] where cuts[pose] == nil { cuts[pose] = await Self.cut(pose, side: big) }
        let now = CACurrentMediaTime() - began
        frames(grain, "contents", drawn.filter { $0.0 < now } + (0..<12).compactMap { n in cuts[[GrainPose.orient, .discover, .lookout][n % 3]].map { (now + Double(n) * 0.5, $0) } })
    }
    private var lingers = false
    /// Le même départ pour toutes les pièces : à quelques millisecondes près, l'une manquerait à une image.
    private var began = 0.0
    private var drawn: [(Double, Any)] { (first ? [(0, .lookout), (0.5, .orient), (0.75, .discover), (1, .empty)] : [(0.0, GrainPose.lookout)]).compactMap { at in cuts[at.1].map { (at.0, $0) } } }
    private var spot: CGPoint { CGPoint(x: W / 2, y: H * 0.8 - big / 2 + 8) }

    // MARK: Chercher

    func search() {
        let s = Self.step; began = CACurrentMediaTime()
        hold(strips[0], [(0, nil), (s, (0, -14, -7, 1.08)), (2 * s, (0, 0, -3, 1))])
        hold(strips[1], [(0, nil), (2 * s, (0, 16, 7, 1.08)), (3 * s, (0, 0, 1.5, 1))])
        if let ground { frames(ground, "opacity", [(0, 0), (2 * s, 1)]) }
        // Un regard, un sursaut ; puis, la première fois, trois recherches tenues chacune trois poses.
        var beats: [(Double, Pose?)] = [(0, nil), (2 * s, (0, 10, -4, 0.97)), (3 * s, (0, 0, 0, 1))]
        if first {
            beats += [(6 * s, (0, 6, 3, 0.98)), (7 * s, (0, 0, 0, 1)), (9 * s, (-10, 4, -3, 1)), (10 * s, (6, 0, 0, 1)), (12 * s, (0, 8, -3, 0.98)), (13 * s, (0, 0, 0, 1))]
        }
        hold(grain, beats)
        frames(grain, "contents", drawn)
    }

    // MARK: Imprimer

    func prepared(for marks: IntroMarks.Now) -> Bool { ready?.marks == marks }
    /// La une telle qu'elle est à l'écran, relevée puis tramée en deux encres. Rien si elle l'est déjà.
    func prepare(_ marks: IntroMarks.Now, page: UIWindow) async {
        guard !prepared(for: marks), marks.sheet.rect.width > 40, marks.sheet.rect.height > 40 else { return }
        let box = marks.sheet.rect, frame = box.insetBy(dx: -24, dy: -24), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let shot = UIGraphicsImageRenderer(size: frame.size, format: format).image { _ in page.drawHierarchy(in: page.bounds.offsetBy(dx: -frame.minX, dy: -frame.minY), afterScreenUpdates: false) }
        let flat = UIGraphicsImageRenderer(size: box.size, format: format).image { c in // la feuille remise droite
            c.cgContext.translateBy(x: box.width / 2, y: box.height / 2); c.cgContext.rotate(by: -marks.sheet.tilt * .pi / 180)
            shot.draw(in: CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height))
        }
        guard let read = flat.cgImage, let made = await Task.detached(priority: .userInitiated, operation: { Self.halftone(read) }).value else { return }
        let pose = marks.grain?.pose ?? .photo
        var little: CGImage?
        if let grain = marks.grain { little = await Self.cut(grain.pose, side: grain.rect.width) }
        if cuts[pose] == nil { cuts[pose] = await Self.cut(pose, side: big) }
        ready = (marks, cuts[pose], little, made)
    }
    /// Des points Cobalt sur le papier du tirage, gros dans l'ombre, en biais comme à l'imprimerie.
    private nonisolated static func halftone(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height, pitch = 4.4, k = 2
        var gray = [UInt8](repeating: 255, count: w * h)
        guard let read = CGContext(data: &gray, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0),
              let out = CGContext(data: nil, width: w * k, height: h * k, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        read.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Le contraste d'une photo sombre ou pâle, ramené à toute l'échelle.
        var count = [Int](repeating: 0, count: 256); for g in gray { count[Int(g)] += 1 }
        func level(_ share: Double) -> Double { var left = Int(Double(w * h) * share); for g in 0..<256 { left -= count[g]; if left <= 0 { return Double(g) } }; return 255 }
        let dark = level(0.02), light = max(dark + 30, level(0.94)), mid = min(0.85, max(0.35, (level(0.5) - dark) / (light - dark))), curve = log(0.5) / log(mid) // une photo sombre garde ses demi-teintes
        out.setFillColor(UIColor(T.paperHi).cgColor); out.fill(CGRect(x: 0, y: 0, width: w * k, height: h * k))
        out.setFillColor(UIColor(hex: DesignTokens.cobalt).cgColor)
        let a = 22.0 * .pi / 180, reach = Int(Double(max(w, h)) / pitch) + 4
        for i in -reach...reach { for j in -reach...reach {
            let u = Double(i) * pitch, v = Double(j) * pitch, x = Double(w) / 2 + u * cos(a) - v * sin(a), y = Double(h) / 2 + u * sin(a) + v * cos(a)
            guard x > -4, y > -4, x < Double(w) + 4, y < Double(h) + 4 else { continue }
            let g = Double(gray[min(h - 1, max(0, Int(y))) * w + min(w - 1, max(0, Int(x)))])
            guard g < 249 else { continue } // la marge du tirage reste nue
            let r = pitch * 0.68 * sqrt(1 - pow(min(1, max(0, (g - dark) / (light - dark))), curve))
            if r > 0.35 { out.fillEllipse(in: CGRect(x: (x - r) * Double(k), y: (Double(h) - y - r) * Double(k), width: 2 * r * Double(k), height: 2 * r * Double(k))) }
        } }
        return out.makeImage()
    }

    /// Le déclic, le plongeon derrière la feuille, et la sortie dans le même élan : du dessous vers sa place, sans jamais redescendre.
    func print() {
        guard let ready else { return }
        began = CACurrentMediaTime()
        let s = Self.half, sheet = ready.marks.sheet, box = sheet.rect, mid = CGPoint(x: box.midX, y: box.midY), low = box.maxY, turn = sheet.tilt * .pi / 180
        let feet = max(spot.y, min(H - big * 0.38, low + big * 0.3)) // il déclenche au pied de la feuille
        func leaf(_ r: CGRect, _ torn: Bool) -> CGPath {
            var t = CGAffineTransform(translationX: mid.x, y: mid.y).rotated(by: turn).translatedBy(x: -mid.x, y: -mid.y)
            return (torn ? TornEdge(.bottom, depth: 5, seed: 71).path(in: r).cgPath : CGPath(rect: r, transform: nil)).copy(using: &t) ?? CGPath(rect: r, transform: nil)
        }
        still {
            // Hors de la feuille : ce qui passe derrière elle.
            let out = CGMutablePath(); out.addRect(root.bounds.insetBy(dx: -300, dy: -300)); out.addPath(leaf(box, true))
            let hole = CAShapeLayer(); hole.path = out; hole.fillRule = .evenOdd; behind.mask = hole
            // Au-dessus de son bord bas : ce qui en ressort par devant.
            let above = CAShapeLayer(); above.path = leaf(CGRect(x: box.minX - 300, y: box.minY - 600, width: box.width + 600, height: box.height + 594), true); slot.mask = above
            proof.bounds.size = box.size; proof.position = mid; proof.contents = ready.proof; proof.setAffineTransform(CGAffineTransform(rotationAngle: turn))
            let wipe = CAShapeLayer(); wipe.frame = proof.bounds; wipe.path = TornEdge([.top, .bottom], depth: 6, seed: 71).path(in: CGRect(x: 0, y: -8, width: box.width, height: box.height + 8)).cgPath; proof.mask = wipe
            diver.contents = ready.cut; diver.position = grain.position
            if let goal = ready.marks.grain?.rect {
                for layer in [riser, small] { layer.contents = ready.little; layer.bounds.size = goal.size; layer.position = CGPoint(x: goal.midX, y: goal.midY) }
            }
        }
        // Les bandes s'envolent d'un coup de casque.
        hold(strips[0], [(0, (0, -H * 0.2, -9, 1)), (2 * s, nil)]); hold(strips[1], [(0, (0, -H * 0.24, 8, 1)), (2 * s, nil)])
        if let cut = ready.cut { frames(grain, "contents", [(0, cut)]) }
        let click = Self.click, dive = click + 4 * s, down = feet - spot.y
        hold(grain, [(0, (0, down + 6, -3, 1)), (click, (0, down - 6, 3, 1.05)), (click + 2 * s, (0, down, 0, 1)), (dive - s, (0, down + big * 0.12, 0, 0.94)), (dive, nil)])
        frames(proof, "opacity", [(0, 0), (click, 1), (dive + 4 * s, 0)])

        // Le plongeon. `goal` au-dessus de la feuille : il la longe par derrière et ressort par le haut. Posé sur elle : il ressort par son bord bas.
        let goal = ready.marks.grain?.rect, over = goal.map { $0.midY > mid.y } ?? true, x = (goal?.midX ?? mid.x) - W / 2
        hold(diver, [(0, nil), (dive, (x * 0.25, low - spot.y + big * 0.1, 2, 0.86)), (dive + s, (x * 0.5, low - spot.y - big * 0.12, 3, 0.74)), (dive + 2 * s, (x * 0.7, low - spot.y - big * 0.32, 4, 0.62)), (dive + 3 * s, nil)])
        if let goal {
            let g = goal.height
            if over { hold(riser, [(0, nil), (dive + 3 * s, (-6, g * 0.72, 5, 0.96)), (dive + 4 * s, (-3, g * 0.42, 3, 0.98)), (dive + 5 * s, (0, g * 0.14, 1, 1)), (dive + 6 * s, nil)]) }
            else {
                still { behind.addSublayer(riser) } // le même masque : il passe derrière la feuille, puis monte au-dessus d'elle
                hold(riser, [(0, nil), (dive + 3 * s, (0, g * 0.78, 5, 0.96)), (dive + 4 * s, (0, g * 0.46, 3, 0.98)), (dive + 5 * s, (0, g * 0.16, 1, 1)), (dive + 6 * s, nil)])
            }
            hold(small, [(0, nil), (dive + 6 * s, (0, -g * 0.05, -2, 1.02)), (dive + 7 * s, (0, 0, 0, 1))])
        }
        // Le papier descend d'un seul mouvement et découvre une page qui ne bouge pas ; la couleur suit son bord.
        let tops: [(Double, CGFloat)] = [(0, 0), (click, mid.y + 24), (dive, low + 10), (dive + s, low + (H - low) * 0.18), (dive + 2 * s, low + (H - low) * 0.42), (dive + 3 * s, low + (H - low) * 0.72), (dive + 4 * s, H + 60)]
        frames(paper, "transform.translation.y", tops.map { ($0.0, $0.1) })
        if let ground { let floor = H * 0.72; frames(ground, "transform.translation.y", tops.map { ($0.0, max(0, $0.1 + 20 - floor) - $0.1) }); frames(ground, "opacity", [(0, 1)]) } // le sol ne suit que lorsque le bord l'atteint
        if let wipe = proof.mask { frames(wipe, "transform.translation.y", [(0, 0), (dive, box.height * 0.16), (dive + s, box.height * 0.4), (dive + 2 * s, box.height * 0.66), (dive + 3 * s, box.height * 0.88)].map { ($0.0, $0.1 as CGFloat) }) }
    }

    /// Coupée, ou sans une à imprimer : tout descend avec le papier.
    func drop(_ seconds: Double) {
        still { for layer in strips + [proof, small] { layer.removeAllAnimations(); layer.opacity = 0 }; behind.isHidden = true; slot.isHidden = true }
        let down = CABasicAnimation(keyPath: "transform.translation.y")
        down.toValue = H + 60; down.duration = seconds; down.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.8, 0.6); down.fillMode = .forwards; down.isRemovedOnCompletion = false
        paper.add(down, forKey: "drop"); grain.add(down, forKey: "drop")
    }

    // MARK: Pose par pose

    /// De combien une pièce s'écarte de sa place : x, y, degrés, taille. nil : elle n'est pas là.
    private typealias Pose = (x: CGFloat, y: CGFloat, turn: Double, size: CGFloat)
    private func hold(_ layer: CALayer, _ poses: [(Double, Pose?)]) {
        frames(layer, "opacity", poses.map { ($0.0, $0.1 == nil ? 0 : 1) })
        var last = CATransform3DIdentity
        frames(layer, "transform", poses.map { at, pose in
            if let pose { last = CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(pose.x, pose.y, 0), pose.turn * .pi / 180, 0, 0, 1), pose.size, pose.size, 1) }
            return (at, NSValue(caTransform3D: last))
        })
    }
    private func frames(_ layer: CALayer, _ path: String, _ stops: [(Double, Any)]) {
        guard let end = stops.last?.0 else { return }
        let whole = end + 0.01, move = CAKeyframeAnimation(keyPath: path)
        move.values = stops.map(\.1); move.keyTimes = stops.map { NSNumber(value: $0.0 / whole) } + [1]
        move.calculationMode = .discrete; move.duration = whole; move.beginTime = began
        move.fillMode = .both; move.isRemovedOnCompletion = false
        layer.add(move, forKey: path) // la partie suivante remplace la précédente
    }
}

/// Le site annonce que sa page est prête ; la présence du plugin lui dit aussi que l'app joue l'intro elle-même.
@objc(IntroPlugin)
final class IntroPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "IntroPlugin"
    let jsName = "Intro"
    let pluginMethods: [CAPPluginMethod] = [CAPPluginMethod(name: "ready", returnType: CAPPluginReturnPromise)]

    @objc func ready(_ call: CAPPluginCall) {
        if !AppRouter.isNative { DispatchQueue.main.async { LaunchIntro.shared.ready() } } // mode natif : Explorer lève l'intro
        call.resolve()
    }
}
