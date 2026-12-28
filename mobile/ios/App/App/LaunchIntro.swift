import Capacitor
import UIKit

/// L'animation d'ouverture du site (« return », src/scripts/intro.ts), jouée par le téléphone : elle est là dès la première image,
/// pendant que la page charge, puis au retour après une vraie pause. Le site voit le plugin « Intro » et ne rejoue pas la sienne.
/// Dessins : scripts/app-intro-png.mjs. Temps, courbes et places : ceux de intro.ts et intro.css, à changer ensemble.
final class LaunchIntro {
    static let shared = LaunchIntro()
    private static let pause: TimeInterval = 5 * 60 // en deçà, on revient d'un message ou d'un plan : rien ne rejoue
    private static let patience: TimeInterval = 6 // réseau trop lent : on laisse voir la page, où qu'elle en soit

    private var window: UIWindow?
    /// L'animation est à l'écran : rien de lourd sur le fil principal avant sa fin.
    var isUp: Bool { window != nil }
    private var leftAt: Date?
    private var started = false
    private var rested = false
    private var pageReady = false

    /// Au lancement de l'app, avant que sa scène n'arrive à l'écran.
    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIScene.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let scene = note.object as? UIWindowScene else { return }
            if let leftAt, Date().timeIntervalSince(leftAt) < Self.pause { return }
            show(in: scene)
        }
        // L'app est à l'écran : jouée plus tôt, l'animation passerait pendant l'ouverture, sans être vue.
        center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.play()
        }
        center.addObserver(forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.leftAt = Date()
            self?.close()
        }
    }

    /// La page est analysée et stylée (src/scripts/native.ts), ou la webview a fini de charger, même en erreur.
    func ready() {
        pageReady = true
        if rested { leave() }
    }

    private func show(in scene: UIWindowScene) {
        guard window == nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let first = !UserDefaults.standard.bool(forKey: "intro-vue")
        UserDefaults.standard.set(true, forKey: "intro-vue")
        // Sa propre fenêtre : au-dessus de la webview et de ses feuilles, sans prendre le clavier.
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.accessibilityElementsHidden = true
        window.rootViewController = IntroViewController(first: first)
        window.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(skip)))
        window.isHidden = false
        self.window = window
        started = false
        rested = false
        after(Self.patience, window) { $0.leave() }
    }

    private func play() {
        guard let window, !started else { return }
        started = true
        Perf.mark("intro-play")
        (window.rootViewController as? IntroViewController)?.intro.play()
        after(IntroLayer.rest, window) { $0.rested = true; if $0.pageReady { $0.leave() } }
    }

    @objc private func skip() {
        if pageReady { leave() }
    }

    private func leave() {
        guard let window, window.isUserInteractionEnabled else { return }
        window.isUserInteractionEnabled = false
        Perf.mark("intro-leave")
        (window.rootViewController as? IntroViewController)?.intro.leave()
        after(IntroLayer.exit, window) { $0.close() }
    }

    private func close() {
        if window != nil { Perf.mark("intro-closed") }
        window?.isHidden = true
        window = nil
    }

    /// Sans effet si l'intro a été fermée ou rejouée entre-temps.
    private func after(_ delay: TimeInterval, _ window: UIWindow, _ work: @escaping (LaunchIntro) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            work(self)
        }
    }
}

private final class IntroViewController: UIViewController {
    let intro: IntroLayer

    init(first: Bool) {
        intro = IntroLayer(first: first) { UIImage(named: $0)?.cgImage }
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.layer.addSublayer(intro)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        intro.place(in: view.bounds)
    }
}

/// Le dessin et ses mouvements, confiés à Core Animation : ils restent fluides pendant que l'app démarre.
final class IntroLayer: CALayer {
    static let rest: TimeInterval = 0.78, exit: TimeInterval = 0.32
    private static let out = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)

    private let book = CALayer(), bean = CALayer(), seal = CALayer(), text = CALayer()
    private let poses: [CGImage?]

    init(first: Bool, image: (String) -> CGImage?) {
        poses = (0..<4).map { image("IntroBean\($0)") }
        super.init()
        backgroundColor = CGColor(srgbRed: 245 / 255, green: 237 / 255, blue: 218 / 255, alpha: 1) // Crema
        book.contents = image("IntroBook")
        seal.contents = image("IntroSeal")
        text.contents = image(first ? "IntroFirst" : "IntroBack")
        bean.contents = poses[2]
        for part in [book, bean, seal, text] {
            part.opacity = 0 // papier nu, comme l'écran de lancement, jusqu'à play()
            addSublayer(part)
        }
    }

    func play() {
        move(book, 0, 0.31, ["transform.translation.x": [-39, 0], "transform.rotation.z": [-12, -5].map(Self.rad), "transform.scale": [0.8, 1], "opacity": [0, 1]])
        move(bean, 0, 0.1, ["opacity": [0, 1]])
        // « Tamponné ! » apparaît au contact du tampon, pas avant.
        move(seal, 0.315, 0.175, ["transform.scale": [1.9, 0.94, 1], "transform.rotation.z": [-18, -13, -13].map(Self.rad), "opacity": [0, 1, 1]], [0, 0.72, 1])
        move(text, 0.25, 0.23, ["transform.translation.y": [12, 0], "opacity": [0, 1]])
        // Monte, descend, contact, petit rebond : une pose après l'autre, sans fondu.
        let stamp = CAKeyframeAnimation(keyPath: "contents")
        stamp.values = [0, 1, 2, 3, 2].map { poses[$0] as Any }
        stamp.keyTimes = [0, 0.16, 0.225, 0.315, 0.38, 0.5].map { NSNumber(value: $0 / 0.5) }
        stamp.calculationMode = .discrete
        stamp.duration = 0.5
        bean.add(stamp, forKey: "stamp")
    }

    override init(layer: Any) {
        poses = []
        super.init(layer: layer)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private static func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }

    private func move(_ layer: CALayer, _ start: TimeInterval, _ duration: TimeInterval, _ moves: [String: [Double]], _ times: [NSNumber]? = nil) {
        for (path, values) in moves {
            let change = CAKeyframeAnimation(keyPath: path)
            change.values = values
            change.keyTimes = times
            change.timingFunction = Self.out
            change.beginTime = CACurrentMediaTime() + start
            change.duration = duration
            change.fillMode = .both
            change.isRemovedOnCompletion = false
            layer.add(change, forKey: path)
        }
    }

    /// Mêmes places que intro.css, écran en hauteur (l'app ne tourne pas).
    func place(in screen: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = screen
        let w = screen.width, h = screen.height
        let bookW = w * 0.45, bookH = bookW / 0.76, beanW = w * 0.39, sealW = w * 0.27
        let left = (w - bookW - 8 - beanW) / 2, top = (h - bookH) / 2
        let shadow = bookW * 8 / 193.5 // marge de l'ombre dans le dessin
        func put(_ layer: CALayer, _ box: CGRect, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
            layer.anchorPoint = anchor
            layer.bounds.size = box.size
            layer.position = CGPoint(x: box.minX + box.width * anchor.x, y: box.minY + box.height * anchor.y)
        }
        // Le carnet pivote sur sa reliure.
        put(book, CGRect(x: left, y: top, width: bookW, height: bookH).insetBy(dx: -shadow, dy: -shadow), anchor: CGPoint(x: shadow / (bookW + 2 * shadow), y: 0.5))
        put(bean, CGRect(x: left + bookW + 8, y: (h - beanW) / 2, width: beanW, height: beanW))
        put(seal, CGRect(x: w * 0.07 + w * 0.86 * 0.04, y: top + bookH * 0.98 - sealW, width: sealW, height: sealW))
        let size = min(24, max(15, h * 0.032)) / 24
        put(text, CGRect(x: (w - 361 * size) / 2, y: h * 0.84 - 27 * size, width: 361 * size, height: 27 * size))
        CATransaction.commit()
    }

    /// La sortie : tout monte d'un bloc.
    func leave() {
        let up = CABasicAnimation(keyPath: "transform.translation.y")
        up.toValue = -bounds.height * 1.05
        up.duration = Self.exit
        up.timingFunction = CAMediaTimingFunction(controlPoints: 0.76, 0, 0.24, 1)
        up.fillMode = .forwards
        up.isRemovedOnCompletion = false
        add(up, forKey: "leave")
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
