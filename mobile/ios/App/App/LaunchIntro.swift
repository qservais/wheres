import Capacitor
import SwiftUI
import UIKit

/// « Le grain colle la une » (piste C, validée par Quentin le 31/12/2026) : le logo se colle, le grain reçoit la photo du jour, ploie, la presse et la lisse,
/// puis il saute derrière elle d'un bloc et ressort à sa vraie place. Dessous, c'est le vrai Accueil, immobile : rien n'y bouge, le papier s'en va.
/// Une fois par lancement : ni au retour dans l'app, ni pour un lien, un raccourci ou une notification. Un toucher la coupe net.
/// Avec « Réduire les animations » ou VoiceOver, l'Accueil est là tout de suite. Le site voit le plugin « Intro » et ne joue pas la sienne.
@MainActor final class LaunchIntro {
    static let shared = LaunchIntro()

    private var window: UIWindow?
    /// L'animation est à l'écran : rien de lourd sur le fil principal avant sa fin.
    var isUp: Bool { window != nil }
    /// Le papier a découvert l'heure : la barre d'état suit la page (`LightClock`).
    private(set) var uncovered = false
    /// Ouverte par un lien, un raccourci ou une notification : on va droit à ce qui est demandé.
    var direct = false
    private var shown = false, pageReady = false, leaving = false
    private var stage: IntroStage? { (window?.rootViewController as? IntroViewController)?.stage }
    private var work: Task<Void, Never>?, loading: Task<Void, Never>?

    /// Au lancement de l'app, avant que sa scène n'arrive à l'écran.
    func start() {
        Task.detached(priority: .userInitiated) { _ = GrainBook.shared } // lu ici, jamais pendant le premier dessin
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
        // Sa propre fenêtre : au-dessus de la page et de ses feuilles, sans prendre le clavier.
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.accessibilityElementsHidden = true
        window.rootViewController = IntroViewController(IntroStage(first: first, screen: window.bounds.size, top: max(window.safeAreaInsets.top, scene.statusBarManager?.statusBarFrame.height ?? 0)))
        let touch = UILongPressGestureRecognizer(target: self, action: #selector(skip)); touch.minimumPressDuration = 0 // un tap, un glissement ou un doigt posé : dès le contact
        window.addGestureRecognizer(touch)
        window.isHidden = false
        self.window = window
        loading = Task { [stage] in await stage?.load() } // ses papiers et ses dessins, pendant que l'app démarre
        IntroMarks.shared.away = true; IntroMarks.shared.bare = true; IntroMarks.shared.tagged = false
    }

    private func play() {
        guard let stage, work == nil, !leaving else { return }
        Perf.mark("intro-shown")
        #if DEBUG // « -WCPasse 0.4 » : la même sortie que sous le doigt, 0,4 s après l'arrivée à l'écran
        if let after = UserDefaults.standard.object(forKey: "WCPasse") as? NSString { DispatchQueue.main.asyncAfter(deadline: .now() + after.doubleValue) { self.leave() } }
        #endif
        work = Task { [weak self] in
            await self?.loading?.value // le papier nu est celui de l'écran de lancement
            guard let self, !Task.isCancelled else { return }
            Perf.mark("intro-play")
            let began = CACurrentMediaTime(); var cue = IntroCue(hold: stage.holds, patience: Self.printing)
            // Elle joue avec ce que le téléphone a déjà, et n'attend jamais le site. Le grain n'entre qu'une fois la place de la feuille connue.
            while !Task.isCancelled {
                let marks = pageReady && pageSettled ? IntroMarks.shared.now.flatMap { $0.sheet.rect.width > 40 && $0.sheet.rect.height > 40 && ($0.sheet.arrived || !$0.sheet.own) ? $0 : nil } : nil, now = CACurrentMediaTime() - began
                switch cue.step(now, page: marks?.place, fits: marks.map(stage.fits) ?? true, printed: marks.map(stage.prepared) ?? false) {
                case .enter: if let marks { IntroMarks.shared.held = true; stage.enter(marks) }
                case .reveal: return await reveal(stage)
                case .leave: return leave()
                case .wait:
                    // La photo n'est pas sur le téléphone : la feuille part sans elle, à pois. Un ticket, lui, ne se devine pas.
                    let left = stage.holds > 0 ? stage.left : Self.printing - now
                    if let marks, let page = pageWindow, !stage.prepared(for: marks), marks.sheet.arrived || (!marks.sheet.own && left < 0.1) { await stage.prepare(marks, page: page); continue }
                    try? await Task.sleep(nanoseconds: 16_000_000)
                }
            }
        }
    }
    /// Le temps que la page se pose et que sa feuille s'imprime, sur le papier nu de l'écran de lancement.
    private static let printing: TimeInterval = 0.35
    private var pageWindow: UIWindow? { window?.windowScene?.windows.first { $0.windowLevel == .normal && !$0.isHidden } }

    /// La barre du système s'efface après la première mise en page : avant, tout est 106 points trop bas.
    private var pageSettled: Bool { if let page = pageWindow, let top = IntroMarks.shared.top { return abs(top - page.safeAreaInsets.top) < 1 } else { return false } }

    private func reveal(_ stage: IntroStage) async {
        Perf.mark("intro-leave")
        UserDefaults.standard.set(true, forKey: "intro-vue") // la longue, une fois vraiment vue
        IntroMarks.shared.bare = false // le papier couvre encore la page
        let at = stage.reveal()
        func wait(_ from: Double, _ to: Double) async -> Bool { try? await Task.sleep(nanoseconds: UInt64(max(0, to - from) * 1e9)); return !Task.isCancelled }
        guard await wait(0, at.contact) else { return }
        Haptic.action()
        guard await wait(at.contact, at.clear) else { return }
        uncovered = true
        let tag = max(at.clear, at.shown) // l'étiquette se colle sur la photo toute découverte
        guard await wait(at.clear, tag) else { return }
        IntroMarks.shared.tagged = true
        guard await wait(tag, at.end) else { return }
        IntroMarks.shared.away = false // le vrai grain, au même endroit, sous celui de l'intro
        try? await Task.sleep(nanoseconds: 34_000_000)
        if !Task.isCancelled { close() }
    }

    @objc private func skip(_ touch: UIGestureRecognizer) { if touch.state == .began { leave() } }
    /// Un autre écran s'ouvre pendant qu'elle joue (lien, notification) : elle ne colle pas cette page-là.
    func yield() { leave() }

    /// Le papier s'en va d'un bord net, et le doigt atteint déjà la page.
    private func leave() {
        guard let window, !leaving else { return }
        leaving = true; work?.cancel()
        window.isUserInteractionEnabled = false
        IntroMarks.shared.settle(); uncovered = true
        Perf.mark("intro-leave")
        let seconds = stage?.drop() ?? 0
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
    /// `own` : une feuille d'écriture, le ticket d'une visite ; elle s'imprime telle quelle, au trait. `key` : ce qu'elle montre. Un autre café au même endroit est une autre feuille.
    struct Sheet: Equatable { let rect: CGRect, tilt: Double, border: CGFloat, arrived: Bool, own: Bool, key: String }
    struct Grain: Equatable { let rect: CGRect, move: GrainMove }
    struct Now: Equatable { let sheet: Sheet, grain: Grain?
        var place: IntroScore.Place { .init(photo: sheet.rect, tilt: sheet.tilt, little: grain?.rect) }
    }
    /// Le grain de la page attend que celui de l'intro arrive.
    @Published fileprivate(set) var away = false
    /// La feuille est posée : « À la une » se colle, sans attendre la fin du geste du grain.
    @Published fileprivate(set) var tagged = true
    /// Ses étiquettes et son scotch se collent une fois la photo imprimée.
    @Published fileprivate(set) var bare = false
    /// Le haut de la page à l'écran. Pas publié : seule l'intro le lit.
    var top: CGFloat?
    /// La scène est mesurée sur cette page : la une ne change plus sous elle.
    @Published fileprivate(set) var held = false
    /// Le papier découvre la page, ou s'apprête à le faire.
    var opening: Bool { away && (held || !bare) }
    fileprivate func settle() { if away { away = false }; if bare { bare = false }; if !tagged { tagged = true }; if held { held = false } }
    fileprivate var sheets: [(id: UUID, mark: Sheet)] = [], grains: [(id: UUID, mark: Grain)] = []
    /// La dernière posée : d'une une à l'autre, l'ancienne est encore là un instant.
    fileprivate var now: Now? { sheets.last.flatMap { s in UIScreen.main.bounds.contains(CGPoint(x: s.mark.rect.midX, y: s.mark.rect.midY)) ? Now(sheet: s.mark, grain: grains.last?.mark) : nil } }
    fileprivate func put(_ id: UUID, sheet: Sheet?) {
        if let n = sheets.firstIndex(where: { $0.id == id }) { if let sheet { sheets[n].mark = sheet } else { sheets.remove(at: n) } } else if let sheet { sheets.append((id, sheet)) }
    }
    fileprivate func put(_ id: UUID, grain: Grain?) {
        if let n = grains.firstIndex(where: { $0.id == id }) { if let grain { grains[n].mark = grain } else { grains.remove(at: n) } } else if let grain { grains.append((id, grain)) }
    }
}
extension View {
    /// La feuille que l'intro imprime. À poser autour de sa rotation : la place se lit droite, `tilt` dit de combien elle penche.
    func introSheet(tilt: Double, border: CGFloat = 0, arrived: Bool = true, own: Bool = false, key: String = "") -> some View { modifier(IntroPlace(state: .init(arrived: arrived, key: key)) { rect, now, id in IntroMarks.shared.put(id, sheet: rect.map { .init(rect: $0, tilt: tilt, border: border, arrived: now.arrived, own: own, key: now.key) }) }) }
    /// Une étiquette ou un scotch posé sur la feuille.
    func introGlue() -> some View { modifier(IntroGlue()) }
    /// L'étiquette de la une se colle la dernière, la photo découverte : jamais une tranche rouge au-dessus de la feuille.
    func introLast() -> some View { modifier(IntroLast()) }
    /// Le grain de la page, où celui de l'intro finit.
    func introGrain(_ move: GrainMove) -> some View { modifier(IntroPlace { rect, _, id in IntroMarks.shared.put(id, grain: rect.map { .init(rect: $0, move: move) }) }).modifier(IntroAway()) }
}
private struct IntroPlace: ViewModifier {
    struct Now: Equatable { var arrived = true, key = "" }
    var state = Now()
    let tell: (CGRect?, Now, UUID) -> Void
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content.background { GeometryReader { g in let r = g.frame(in: .global); Color.clear.onAppear { tell(r, state, id) }.onChange(of: r) { tell($0, state, id) }.onChange(of: state) { tell(r, $0, id) }.onDisappear { tell(nil, state, id) } } }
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

private struct IntroLast: ViewModifier {
    @ObservedObject private var marks = IntroMarks.shared
    func body(content: Content) -> some View { content.scaleEffect(x: marks.tagged ? 1 : 0, anchor: UnitPoint(x: 0.06, y: 0.5)).animation(marks.tagged ? .timingCurve(0.3, 1.4, 0.5, 1, duration: 0.22) : nil, value: marks.tagged) }
}

// MARK: La scène

private final class IntroViewController: UIViewController {
    let stage: IntroStage
    init(_ stage: IntroStage) { self.stage = stage; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }
    override func viewDidLoad() { super.viewDidLoad(); view.layer.addSublayer(stage.root) }
}

/// La partition jouée par Core Animation : chaque pièce reçoit d'avance ses places, soixante par seconde. La scène reste juste pendant que l'app démarre.
@MainActor final class IntroStage {
    let root = CALayer()
    private let json: IntroScore.Fields, first: Bool, screen: CGSize, top: Double
    private(set) var score: IntroScore
    private let paper = CALayer(), ground = CALayer(), strips = [CALayer(), CALayer()], stripShades = [CALayer(), CALayer()], sparks = CALayer(), farSparks = CALayer()
    private let bean = CALayer(), beanShade = CALayer(), sheet = CALayer(), sheetShade = CALayer(), print = CALayer()
    private let masks = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
    /// La déchirure du bas de la feuille : l'encre, et la fibre qui dépasse.
    private var tear: (ink: [CGPoint], fibre: [CGPoint]) = ([], [])
    /// Le dos du coin qui rebique, et son ombre.
    private let corner = CAShapeLayer(), cornerShade = CAShapeLayer()
    /// Le grain, forme par forme, sur son papier ; l'ombre est ce même papier.
    private let cut = CAShapeLayer(), beanFar = CAShapeLayer(), slit = CAShapeLayer()
    private var shapes: [CAShapeLayer] = []
    private var ready: (marks: IntroMarks.Now, proof: CGImage)?
    /// La lecture en cours : d'où elle est partie, et quand.
    private var began = 0.0, from = 0.0, until = 0.0
    private var ms: Double { from + (CACurrentMediaTime() - began) * 1000 }

    init(first: Bool, screen: CGSize, top: Double) {
        self.first = first; self.screen = screen; self.top = top
        json = Bundle.main.url(forResource: "poses", withExtension: "json", subdirectory: "intro").flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? IntroScore.Fields } ?? [:]
        // Tant que la page n'est pas là : la place qu'a d'habitude la photo d'une une.
        let wide = screen.width - 28, usual = IntroScore.Place(photo: CGRect(x: 14, y: screen.height * 0.26, width: wide, height: min(wide, screen.height * 0.42)), tilt: -1.5, little: nil)
        score = IntroScore(json, first: first, move: "photo", screen: screen, top: top, place: usual)
        root.frame = CGRect(origin: .zero, size: screen)
        still {
            for layer in [paper, ground, stripShades[0], strips[0], stripShades[1], strips[1], beanShade, bean, sparks, farSparks, sheetShade, sheet] { layer.anchorPoint = .zero; root.addSublayer(layer) }
            for layer in root.sublayers ?? [] where layer !== paper { layer.opacity = 0 }
            beanShade.addSublayer(beanFar); bean.addSublayer(cut); bean.mask = slit; beanShade.opacity = 0.2
            for layer in [cut, beanFar] { layer.lineJoin = .round }
            sheetOfPaper()
        }
    }
    private func still(_ work: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); work(); CATransaction.commit() }

    // MARK: Les papiers

    private static let margin: CGFloat = 40
    private func color(_ name: Any?) -> UIColor {
        let hex = (json["couleurs"] as? IntroScore.Fields)?[name as? String ?? ""] as? String ?? ""
        return UInt32(hex.dropFirst(), radix: 16).map { UIColor(hex: $0) } ?? UIColor(hex: DesignTokens.crema)
    }
    private static let shade = UIColor(red: 27 / 255, green: 23 / 255, blue: 20 / 255, alpha: 0.2)
    private func offset(_ height: Double) -> CGSize { let o = score.fields("ombre"); return CGSize(width: height * score.number(o, "x"), height: height * score.number(o, "y")) }
    private nonisolated static func outline(_ a: [CGPoint], _ b: [CGPoint], lift: CGFloat = 0, drop: CGFloat = 0) -> CGPath {
        let p = CGMutablePath(); p.addLines(between: a.map { CGPoint(x: $0.x, y: $0.y + lift) } + b.reversed().map { CGPoint(x: $0.x, y: $0.y + drop) }); p.closeSubpath(); return p
    }

    /// Le papier Crema, plein écran, le bord déchiré en bas : son origine est ce bord.
    private func sheetOfPaper() {
        let p = score.fields("papiers", "haut"), m = Self.margin, W = screen.width, lid = [CGPoint(x: -m, y: -screen.height - 200), CGPoint(x: W + m, y: -screen.height - 200)]
        let edge = IntroScore.torn(-m, W + m, seed: Int(score.number(p, "graine")), teeth: score.number(p, "dents"), fibre: score.number(p, "fibre"), down: true), far = offset(score.number(p, "ombre"))
        for (line, ink, at) in [(edge.fibre, Self.shade, far), (edge.fibre, color("fibreSurClair"), .zero), (edge.ink, color(p["couleur"]), .zero)] {
            let s = CAShapeLayer(); s.path = Self.outline(lid, line); s.fillColor = ink.cgColor; s.position = CGPoint(x: at.width, y: at.height); paper.addSublayer(s)
        }
        paper.setAffineTransform(CGAffineTransform(translationX: 0, y: screen.height + 14))
    }

    private struct Drawn: @unchecked Sendable { let ground: CGImage?, strips: [(ink: CGImage?, shade: CGImage?, size: CGSize)] }
    /// Le sol et les deux bandes, peints une fois, hors du fil principal.
    private func papers() async {
        let score = score, W = screen.width, H = screen.height, m = Self.margin, crema = color("crema"), fibre = color("fibre"), miel = color("miel"), tape = color("scotch")
        let floor = score.fields("papiers", "sol"), bands = score.fields("papiers")["bandes"] as? [IntroScore.Fields] ?? [], tall = groundHeight, teeth = score.fields("papiers", "haut")
        let inks = bands.map { (border: color($0["bord"]), paper: color($0["papier"]), ink: color($0["encre"])) }
        let made = await Task.detached(priority: .userInitiated) { () -> Drawn in
            let format = UIGraphicsImageRendererFormat(); format.scale = 3; format.opaque = false
            let ground = UIGraphicsImageRenderer(size: CGSize(width: W + 2 * m, height: tall), format: format).image { r in
                let c = r.cgContext; c.translateBy(x: m, y: m)
                let e = IntroScore.torn(-m, W + m, seed: Int(score.number(floor, "graine")), teeth: score.number(floor, "dents"), fibre: score.number(floor, "fibre"), down: false), foot = [CGPoint(x: -m, y: H), CGPoint(x: W + m, y: H)]
                for (line, ink) in [(e.fibre, fibre), (e.ink, miel)] { c.addPath(Self.outline(line, foot)); c.setFillColor(ink.cgColor); c.fillPath() }
                let q = floor["trame"] as? IntroScore.Fields ?? [:], step = score.number(q, "pas", 9), rows = Int(score.number(q, "rangs"))
                c.setFillColor(crema.withAlphaComponent(score.number(q, "opacite", 1)).cgColor)
                for j in 0..<rows { for x in stride(from: -m + Double(j % 2) * step / 2, to: W + m, by: step) {
                    let d = 2 * score.number(q, "rayon") * pow(1 - Double(j) / Double(rows), score.number(q, "force", 1))
                    c.fillEllipse(in: CGRect(x: x - d / 2, y: score.number(q, "depart") + Double(j) * score.number(q, "interligne") - d / 2, width: d, height: d))
                } }
            }.cgImage
            let logo = Bundle.main.url(forResource: "logo", withExtension: "json", subdirectory: "intro").flatMap { try? Data(contentsOf: $0) }
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: [[String: Any]]] } ?? [:]
            let K = score.v["K"] ?? 0.8
            let strips = zip(bands, inks).map { p, ink -> (ink: CGImage?, shade: CGImage?, size: CGSize) in
                let h = score.number(p, "h") * K, size = CGSize(width: W + 2 * m, height: h + 2 * m), seed = Int(score.number(p, "graine"))
                let image = UIGraphicsImageRenderer(size: size, format: format).image { r in
                    let c = r.cgContext; c.translateBy(x: m, y: m + h / 2)
                    let up = IntroScore.torn(-m, W + m, seed: seed, teeth: score.number(teeth, "dents"), fibre: score.number(teeth, "fibre"), down: false), low = IntroScore.torn(-m, W + m, seed: seed + 5, teeth: score.number(teeth, "dents"), fibre: score.number(teeth, "fibre"), down: true)
                    for (a, b, fill) in [(up.fibre, low.fibre, ink.border), (up.ink, low.ink, ink.paper)] { c.addPath(Self.outline(a, b, lift: -h / 2, drop: h / 2)); c.setFillColor(fill.cgColor); c.fillPath() }
                    let text = p["texte"] as? IntroScore.Fields ?? [:]
                    c.saveGState(); c.translateBy(x: W / 2 - score.number(text, "x") * K, y: -score.number(text, "y") * K); c.scaleBy(x: K, y: K); c.setFillColor(ink.ink.cgColor)
                    for letter in logo[p["mot"] as? String ?? ""] ?? [] { c.saveGState(); if let cut = letter["coupe"] as? String { c.addPath(IntroScore.path(cut)); c.clip() }; c.addPath(IntroScore.path(letter["d"] as? String ?? "")); c.fillPath(using: .evenOdd); c.restoreGState() }
                    c.restoreGState()
                    let s = p["scotch"] as? IntroScore.Fields ?? [:], w = score.number(s, "w") * K / 2, e = score.number(s, "h") * K / 2, n = 4
                    c.translateBy(x: W / 2 + score.number(s, "x") * K, y: score.number(s, "y") * K); c.rotate(by: score.number(s, "angle") * .pi / 180)
                    let side = (0...2 * n).map { i in (x: -w + Double(i % 2) * 2, y: -e + Double(i) * e / Double(n)) }
                    c.addLines(between: side.map { CGPoint(x: $0.x, y: $0.y) } + side.reversed().map { CGPoint(x: -$0.x, y: $0.y) }); c.setFillColor(tape.cgColor); c.fillPath()
                }
                return (image.cgImage, Self.shadow(image), size)
            }
            return Drawn(ground: ground, strips: strips)
        }.value
        still {
            ground.contents = made.ground; ground.bounds.size = CGSize(width: W + 2 * m, height: tall)
            for (n, strip) in made.strips.prefix(2).enumerated() { for (layer, image) in [(strips[n], strip.ink), (stripShades[n], strip.shade)] { layer.contents = image; layer.bounds.size = strip.size } }
        }
    }
    /// Toute la hauteur de l'écran : il est peint avant qu'on sache où la vraie photo le fait commencer.
    private var groundHeight: CGFloat { screen.height + 2 * Self.margin + screen.width * tan(abs(score.number(score.fields("papiers", "sol"), "pente")) * .pi / 180) }
    /// La même pièce, d'une seule encre pâle : son ombre portée. Une ombre n'a pas besoin de plus d'un point par point.
    private nonisolated static func shadow(_ image: UIImage) -> CGImage? {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        return UIGraphicsImageRenderer(size: image.size, format: format).image { c in image.draw(at: .zero); UIColor(red: 27 / 255, green: 23 / 255, blue: 20 / 255, alpha: 0.2).setFill(); c.fill(CGRect(origin: .zero, size: image.size), blendMode: .sourceIn) }.cgImage
    }

    private var lengths: [String: Double] = [:]
    func load() async {
        async let book: Void = Task.detached(priority: .userInitiated) { _ = GrainBook.shared }.value
        await papers(); await book
        lengths = GrainBook.shared?.gestures.mapValues(\.length) ?? [:]; score.lengths = lengths
    }

    // MARK: Imprimer la page du jour

    func prepared(for marks: IntroMarks.Now) -> Bool { ready?.marks == marks }
    /// La feuille telle qu'elle est à l'écran, relevée puis tramée en deux encres. Sans photo encore : Cobalt à pois.
    func prepare(_ marks: IntroMarks.Now, page: UIWindow) async {
        guard !prepared(for: marks), marks.sheet.rect.width > 40, marks.sheet.rect.height > 40 else { return }
        let box = marks.sheet.rect, rule = score.fields("papiers", "feuille"), border = marks.sheet.own ? 0 : max(marks.sheet.border, score.number(rule, "marge")), cobalt = color(rule["encre"]), white = color(rule["papier"]), crema = color("crema")
        var gray: CGImage?
        let own = marks.sheet.own, fine: CGFloat = own ? 3 : 1 // un texte se relève à la finesse de l'écran
        if marks.sheet.arrived {
            let frame = box.insetBy(dx: -24, dy: -24), format = UIGraphicsImageRendererFormat(); format.scale = fine; format.opaque = true
            let shot = UIGraphicsImageRenderer(size: frame.size, format: format).image { _ in page.drawHierarchy(in: page.bounds.offsetBy(dx: -frame.minX, dy: -frame.minY), afterScreenUpdates: false) }
            gray = UIGraphicsImageRenderer(size: box.size, format: format).image { c in // la feuille remise droite
                c.cgContext.translateBy(x: box.width / 2, y: box.height / 2); c.cgContext.rotate(by: -marks.sheet.tilt * .pi / 180)
                shot.draw(in: CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height))
            }.cgImage
        }
        let read = gray, score = score
        let made = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            let format = UIGraphicsImageRendererFormat(); format.scale = 3; format.opaque = true
            let inner = CGRect(origin: .zero, size: box.size).insetBy(dx: border, dy: border), dots = read.flatMap { Self.halftone($0, border: border, fine: own ? 3 : nil, rule: rule["trame"] as? IntroScore.Fields ?? [:], score: score, ink: cobalt, paper: white) }
            return UIGraphicsImageRenderer(size: box.size, format: format).image { c in
                white.setFill(); c.fill(CGRect(origin: .zero, size: box.size))
                if let dots { UIImage(cgImage: dots).draw(in: inner); return }
                cobalt.setFill(); c.fill(inner); crema.setFill()
                let s = rule["sansImage"] as? IntroScore.Fields ?? [:], step = score.number(s, "pas", 15), r = score.number(s, "rayon", 1.5), whole = inner.insetBy(dx: r, dy: r)
                for (j, y) in stride(from: step / 2, to: box.height, by: step / 2).enumerated() { for x in stride(from: j % 2 == 1 ? step : step / 2, to: box.width, by: step) where whole.contains(CGPoint(x: x, y: y)) { c.cgContext.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) } }
            }.cgImage
        }.value
        guard let made else { return }
        ready = (marks, made)
    }
    /// Gris étirés, courbe réglée sur la part d'encre voulue, points à 45°. Un dessin au trait sur papier clair passe en négatif.
    /// `fine` : un ticket, relevé à tant de pixels par point. Ni étiré ni inversé : l'encre foncée est pleine, le papier nu, et seuls les tons moyens prennent des points.
    private nonisolated static func halftone(_ image: CGImage, border: CGFloat, fine: Int? = nil, rule: IntroScore.Fields, score: IntroScore, ink: UIColor, paper: UIColor) -> CGImage? {
        let k = 3 / (fine ?? 1), edge = Int(border.rounded()) * (fine ?? 1), w = (image.width - 2 * edge) * k, h = (image.height - 2 * edge) * k
        guard w > 0, h > 0, let cut = image.cropping(to: CGRect(x: edge, y: edge, width: w / k, height: h / k)) else { return nil }
        var gray = [UInt8](repeating: 255, count: w * h), out = [UInt8](repeating: 255, count: w * h * 4), count = [Int](repeating: 0, count: 256)
        guard let read = CGContext(data: &gray, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
        read.interpolationQuality = .high; read.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h))
        for g in gray { count[Int(g)] += 1 }
        func level(_ share: Double) -> Int { var seen = 0; for g in 0..<256 { seen += count[g]; if Double(seen) >= share * Double(w * h) { return g } }; return 255 }
        let lo = level(score.number(rule, "bas")), hi = max(lo + 1, level(score.number(rule, "haut", 1)))
        func flat(_ g: Int) -> Double { min(1, max(0, Double(g - lo) / Double(hi - lo))) }
        var mean = (0..<256).reduce(0.0) { $0 + flat($1) * Double(count[$1]) } / Double(w * h)
        let negative = mean > score.number(rule, "negatif", 1); if negative { mean = 1 - mean }
        let limits = (rule["gamma"] as? [NSNumber] ?? [0.6, 2.4]).map(\.doubleValue), gamma = min(limits[1], max(limits[0], log(1 - score.number(rule, "couverture", 0.5)) / log(min(0.99, max(0.01, mean)))))
        let light = (0..<256).map { fine != nil ? Float(min(1.15, max(-0.15, (Double($0) / 255 - 0.35) * 2.17 - 0.15))) : Float(pow(negative ? 1 - flat($0) : flat($0), gamma)) } // une valeur par gris, une fois
        let step = score.number(rule, "pas", 3.7) * 3, turn = score.number(rule, "angle", 45) * .pi / 180, ca = cos(turn) * 2 * .pi / step, sa = sin(turn) * 2 * .pi / step
        // cos(a + b) par ses quatre facteurs : deux tables au lieu de deux cosinus par point.
        let cx = (0..<w).map { Float(cos(Double($0) * ca)) }, sx = (0..<w).map { Float(sin(Double($0) * ca)) }, dx = (0..<w).map { Float(cos(Double($0) * sa)) }, ex = (0..<w).map { Float(sin(Double($0) * sa)) }
        func rgb(_ c: UIColor) -> [Float] { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return [r, g, b].map { Float($0 * 255) } }
        let from = rgb(paper), to = rgb(ink), sharp = Float(step / 3)
        for y in 0..<h {
            let a = Double(y) * sa, b = Double(y) * ca, ay = Float(cos(a)), by = Float(sin(a)), cy = Float(cos(b)), dy = Float(sin(b))
            for x in 0..<w {
                let i = y * w + x, wave = (cx[x] * ay - sx[x] * by + cy * dx[x] + dy * ex[x]) / 4 + 0.5, m = min(1, max(0, (wave - light[Int(gray[i])]) * sharp + 0.5))
                for j in 0..<3 { out[4 * i + j] = UInt8(from[j] + (to[j] - from[j]) * m) }
            }
        }
        return CGContext(data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
    }

    // MARK: Jouer

    var holds: Double { score.hold / 1000 }
    /// Ce qu'il reste du guet, en secondes.
    var left: Double { began == 0 ? holds : holds - ms / 1000 }
    /// Le guet, à sa taille et à sa place définitives.
    func enter(_ marks: IntroMarks.Now) { score = scored(marks); run(0, score.hold) }
    func fits(_ marks: IntroMarks.Now) -> Bool { scored(marks).fits }
    private func scored(_ marks: IntroMarks.Now) -> IntroScore {
        var s = IntroScore(json, first: first, move: marks.grain?.move.rawValue ?? "photo", screen: screen, top: top, place: marks.place)
        s.pixel = UIScreen.main.scale; s.lengths = lengths; return s
    }
    /// De l'arrivée de la feuille à la page découverte. Rend la durée de chaque étape, en secondes.
    func reveal() -> (contact: Double, clear: Double, shown: Double, end: Double) {
        if let ready { if score.hold == 0 { score = scored(ready.marks) }; still { fit(ready.proof) } }
        let start = score.hold; run(start, score.length)
        return ((score.contact - start) / 1000, (score.clear - start) / 1000, (score.shown - start) / 1000, (score.length - start) / 1000)
    }
    /// Coupée : tout s'écarte de là où il est, et la page est déjà rendue au doigt.
    func drop() -> Double {
        let at = began == 0 ? 0 : min(ms, until), long = score.quit, bare = began == 0 || until == 0
        began = CACurrentMediaTime()
        bake(length: long) { [score] in
            var f = score.frame(at, out: max(0.001, min(1, $0 / long)))
            if bare { f = IntroScore.Frame(top: f.top) } // rien n'avait commencé : le papier nu s'en va seul
            return f
        }
        return long / 1000
    }
    private func run(_ a: Double, _ b: Double) { from = a; until = b; began = CACurrentMediaTime(); bake(length: b - a) { [score] in score.frame(a + $0) } }

    /// La feuille, son papier et ses éclats, au cadre exact de la photo.
    private func fit(_ proof: CGImage) {
        let p = score.fields("papiers", "feuille"), box = score.place.photo.size, w = box.width / 2, h = box.height / 2, over = score.number(p, "deborde")
        tear = IntroScore.torn(-w - 6, w + 6, seed: Int(score.number(p, "graine")), teeth: score.number(p, "dents"), fibre: score.number(p, "fibre"), down: true)
        let area = CGRect(x: -w, y: -h, width: box.width, height: box.height + over + 14)
        func piece(_ ink: UIColor, _ mask: CAShapeLayer) -> CALayer { // l'origine de son masque est le milieu de la feuille
            let l = CALayer(); l.anchorPoint = .zero; l.position = area.origin; l.bounds = CGRect(origin: .zero, size: area.size); l.backgroundColor = ink.cgColor; l.masksToBounds = true
            mask.anchorPoint = .zero; mask.position = CGPoint(x: w, y: h); l.mask = mask; return l
        }
        for layer in [sheet, sheetShade] { layer.sublayers?.forEach { $0.removeFromSuperlayer() } }
        sheetShade.addSublayer(piece(Self.shade, masks[0]))
        sheet.addSublayer(piece(color(p["papier"]), masks[1]))
        let face = piece(color(p["papier"]), masks[2]); print.anchorPoint = .zero; print.frame = CGRect(origin: .zero, size: box); print.contents = proof; face.addSublayer(print); sheet.addSublayer(face)
        cornerShade.fillColor = Self.shade.cgColor; corner.fillColor = color("clair").cgColor; corner.strokeColor = color(p["encre"]).cgColor; corner.lineWidth = 1.4; corner.lineJoin = .round; sheet.addSublayer(cornerShade); sheet.addSublayer(corner)
        // Les éclats du déclic, aux quatre coins.
        let q = score.fields("papiers", "eclats"), corners = q["coins"] as? [[NSNumber]] ?? [], widths = (q["largeur"] as? [NSNumber] ?? [2, 4]).map(\.doubleValue)
        for (layer, far) in [(sparks, false), (farSparks, true)] {
            layer.sublayers?.forEach { $0.removeFromSuperlayer() }
            let path = CGMutablePath()
            for c in corners { for e in [-1.0, 0, 1] {
                let sx = c[0].doubleValue, sy = c[1].doubleValue, n = score.number(q, e == 0 ? "long" : "court"), r0 = far ? n + 3 : 0, r1 = far ? n + score.number(q, "loin") : n, k = far ? 0.65 : 1, w0 = widths[0] * k, w1 = widths[1] * k
                let at = CGAffineTransform(translationX: sx * (w - score.number(q, "rentre")) + e * score.number(q, "ecart"), y: sy * (h + score.number(q, "sort"))).rotated(by: atan2(sy, sx * 0.3 + e * score.number(q, "eventail")))
                path.addLines(between: [CGPoint(x: r0, y: -w0), CGPoint(x: r1, y: -w1), CGPoint(x: r1 + 2, y: w1), CGPoint(x: r0, y: w0)], transform: at); path.closeSubpath()
            } }
            let s = CAShapeLayer(); s.path = path; s.fillColor = color(q["couleur"]).cgColor; layer.addSublayer(s)
            layer.setAffineTransform(CGAffineTransform(translationX: score.place.photo.midX, y: score.place.photo.midY).rotated(by: score.place.tilt * .pi / 180))
        }
    }

    /// Le grain redessiné à chaque image : ses contours sont donnés d'avance, comme les places des papiers.
    private func grain(_ beans: [IntroScore.Bean?], _ set: (CALayer, String, [Any]) -> Void) {
        guard let book = GrainBook.shared else { return }
        let d = score.fields("dessins"), box = score.number(d, "case", 256), foot = score.number(d, "pied", 240), none = CGMutablePath(), scale = UIScreen.main.scale
        let drawn = beans.map { b in b.map { book.drawing($0.move, at: $0.at, flies: $0.flies, place: $0.place(box: box, foot: foot)) } }
        let inks = book.inks.map { UIColor(hex: $0).cgColor }, border = beans.map { ($0?.side ?? 0) / box * book.border }
        cut.fillColor = UIColor(hex: book.paper).cgColor; cut.strokeColor = cut.fillColor
        beanFar.fillColor = Self.shade.withAlphaComponent(1).cgColor; beanFar.strokeColor = beanFar.fillColor
        for layer in [cut, beanFar] { layer.contentsScale = scale }
        set(bean, "opacity", drawn.map { $0 == nil ? 0 : 1 }); set(cut, "path", drawn.map { $0?.whole ?? none }); set(cut, "lineWidth", border)
        set(beanShade, "opacity", beans.map { ($0?.shade ?? 0) > 0.2 ? 0.2 : 0 }); set(beanFar, "path", drawn.map { $0?.whole ?? none }); set(beanFar, "lineWidth", border)
        set(beanFar, "transform", beans.map { let o = offset($0?.shade ?? 0); return NSValue(caTransform3D: CATransform3DMakeTranslation(o.width, o.height, 0)) })
        for layer in [bean, beanShade] { set(layer, "zPosition", beans.map { $0?.behind == false ? 1 : $0?.under == true ? -1 : 0 }) } // d'un bloc devant la feuille, puis d'un bloc derrière ; le petit, sous tous les papiers
        while shapes.count < drawn.map({ $0?.shapes.count ?? 0 }).max() ?? 0 { let s = CAShapeLayer(); s.contentsScale = scale; shapes.append(s); bean.addSublayer(s) }
        for (n, layer) in shapes.enumerated() {
            let here = drawn.map { d in d.flatMap { n < $0.shapes.count ? $0.shapes[n] : nil } }
            set(layer, "path", here.map { $0?.path ?? none }); set(layer, "fillColor", here.map { inks[$0?.ink ?? 0] })
        }
    }

    /// Toutes les images d'avance, données d'un bloc à Core Animation.
    private func bake(length: Double, _ frame: (Double) -> IntroScore.Frame) {
        let step = 1000.0 / 60, count = max(1, Int((length / step).rounded(.up))), frames = (0...count).map { frame(min(length, Double($0) * step)) }
        let m = Self.margin
        func set(_ layer: CALayer, _ key: String, _ values: [Any]) {
            let move = CAKeyframeAnimation(keyPath: key); move.values = values; move.keyTimes = (0...values.count).map { NSNumber(value: Double($0) / Double(values.count)) }
            move.calculationMode = .discrete; move.duration = Double(values.count) * step / 1000; move.beginTime = began; move.fillMode = .both; move.isRemovedOnCompletion = false
            layer.add(move, forKey: key) // la partie suivante remplace la précédente
        }
        /// Une pièce posée par `anchor`, compté depuis son coin.
        func place(_ layer: CALayer, _ poses: [IntroScore.Paper?], anchor: CGPoint, shade: Bool = false) {
            var last = CGAffineTransform.identity
            set(layer, "opacity", poses.map { $0 == nil || (shade && $0?.shade == 0) ? 0 : 1 })
            set(layer, "transform", poses.map { p in
                if let p { let o = shade ? offset(p.shade) : .zero; last = CGAffineTransform(translationX: p.x + o.width, y: p.y + o.height).rotated(by: p.turn * .pi / 180).scaledBy(x: p.size, y: p.size).translatedBy(x: -anchor.x, y: -anchor.y) }
                return NSValue(caTransform3D: CATransform3DMakeAffineTransform(last))
            })
        }
        still {
            set(paper, "transform.translation.y", frames.map(\.top))
            place(ground, frames.map(\.ground), anchor: CGPoint(x: screen.width / 2 + m, y: m))
            for n in 0..<2 { for (layer, shade) in [(strips[n], false), (stripShades[n], true)] { place(layer, frames.map { $0.strips[n] }, anchor: CGPoint(x: layer.bounds.width / 2, y: layer.bounds.height / 2), shade: shade) } }
            set(sparks, "opacity", frames.map { $0.sparks == "longs" ? 1 : 0 }); set(farSparks, "opacity", frames.map { $0.sparks == "loin" ? 1 : 0 })
            grain(frames.map(\.bean), set)
            let photo = score.place, whole = CGPath(rect: root.bounds.insetBy(dx: -screen.width, dy: -screen.height), transform: nil)
            set(slit, "path", frames.map { f in
                guard let y = f.slit else { return whole }
                var tilt = CGAffineTransform(translationX: photo.photo.midX, y: photo.photo.midY).rotated(by: photo.tilt * .pi / 180)
                return CGPath(rect: CGRect(x: -2 * screen.width, y: y, width: 4 * screen.width, height: 4 * screen.height), transform: &tilt)
            })
            for (layer, shade) in [(sheet, false), (sheetShade, true)] { place(layer, frames.map { $0.cut >= 1.05 ? nil : $0.sheet }, anchor: .zero, shade: shade) }
            func shape(_ points: [CGPoint]) -> CGPath { let p = CGMutablePath(); p.addLines(between: points); p.closeSubpath(); return p }
            /// Le même tracé tant que rien ne bouge.
            func lines(_ make: (IntroScore.Frame) -> CGPath) -> [CGPath] { var last: (cut: Double, curl: Double, path: CGPath)?; return frames.map { f in if let last, last.cut == f.cut, last.curl == f.curl { return last.path }; let p = make(f); last = (f.cut, f.curl, p); return p } }
            let fibre = lines { shape(score.outline(tear.fibre, cut: $0.cut, curl: $0.curl)) }, ink = lines { shape(score.outline(tear.ink, cut: $0.cut, curl: $0.curl)) }
            for (mask, paths) in zip(masks, [fibre, fibre, ink]) { set(mask, "path", paths) }
            set(corner, "path", lines { shape(score.corner($0.curl)?.back ?? []) }); set(cornerShade, "path", lines { shape(score.corner($0.curl)?.shade ?? []) })
        }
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
