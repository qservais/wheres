import MapLibre
import SwiftUI

/// La carte cobalt du site, dessinée par MapLibre Native. Le fond et le regroupement viennent de `src/lib/map-style.ts`, les épingles de
/// `scripts/map-style.mjs` (carte-style.json). Ici, on remplit sa source `cafes`, on donne ses images, et on plante l'épingle du café choisi.
struct MapCanvas: UIViewRepresentable {
    let cafes: [Cafe]
    let visited: Set<String>
    let chosen: Cafe?
    let here: CLLocationCoordinate2D?
    @ObservedObject var model: MapModel
    let picked: (Cafe) -> Void
    /// Un regroupement touché : son centre, et le zoom qui le défait.
    let opened: (CLLocationCoordinate2D, Double) -> Void

    /// Le centre de la ville, le temps de recevoir sa liste.
    @MainActor static var start: MapContext.Camera { AppRouter.shared.accueil.ville.map { MapContext.Camera(lat: $0.lat, lon: $0.lon, zoom: 13) } ?? MapContext.Camera(lat: 50.6326, lon: 5.5797, zoom: 13) }

    func makeCoordinator() -> Guide { Guide(self) }

    func makeUIView(context: Context) -> MLNMapView {
        #if DEBUG
        // `-WCCarteCoupee YES` : aucune tuile n'arrive, pour voir la Carte hors ligne (mobile/ios/tests/README.md).
        if let mode = UserDefaults.standard.string(forKey: "WCCarteCoupee") {
            let cut = URLSessionConfiguration.ephemeral
            cut.connectionProxyDictionary = ["HTTPSEnable": 1, "HTTPSProxy": "127.0.0.1", "HTTPSPort": 9099]
            MLNNetworkConfiguration.sharedManager.sessionConfiguration = cut
            if mode != "cache" { MLNOfflineStorage.shared.clearAmbientCache { _ in } } // « cache » : ce qui a déjà été vu reste
        }
        #endif
        let map = MLNMapView(frame: UIScreen.main.bounds, styleURL: Bundle.main.url(forResource: "carte-style", withExtension: "json"))
        map.delegate = context.coordinator
        map.automaticallyAdjustsContentInset = false // la partie découverte se calcule dans MapZone : la carte ne bouge pas quand le panneau monte
        map.allowsRotating = false; map.allowsTilting = false
        map.showsCompassView = false; map.showsLogoView = false
        map.showsAttributionButton = false // les crédits sont dans l'écran, au-dessus du panneau (CarteView)
        map.maximumZoomLevel = MapZone.maxZoom
        map.backgroundColor = UIColor(hex: DesignTokens.crema)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Guide.tapped))
        tap.delegate = context.coordinator // sans attendre un second toucher : un café répond tout de suite
        map.addGestureRecognizer(tap)
        let camera = model.context.camera ?? Self.start
        context.coordinator.moved = model.move?.id
        map.setCenter(CLLocationCoordinate2D(latitude: camera.lat, longitude: camera.lon), zoomLevel: camera.zoom, animated: false)
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let guide = context.coordinator
        guide.view = self
        guide.fill(map)
        if let move = model.move, guide.moved != move.id {
            guide.moved = move.id
            map.setCenter(CLLocationCoordinate2D(latitude: move.camera.lat, longitude: move.camera.lon), zoomLevel: move.camera.zoom, animated: move.animated && !UIAccessibility.isReduceMotionEnabled)
        }
        guide.plant(map)
        guide.mark(map)
    }

    @MainActor final class Guide: NSObject, @preconcurrency MLNMapViewDelegate, UIGestureRecognizerDelegate {
        struct Spot: Equatable { let id: String, lat: Double, lon: Double, visited: Bool }
        var view: MapCanvas
        var moved: Int?
        var filled: [Spot]?
        private var me: MLNPointAnnotation?
        private var pin: MLNPointAnnotation?
        /// Le café que `pin` montre.
        private var pinned: String?
        /// Vrai après le premier passage : revenir sur la Carte ne replante rien, seul un nouveau choix tombe.
        private var ready = false
        private var drops = false
        /// « Toi » vient d'être trouvé pendant qu'on regarde la carte : son rond se pose, une fois. Déjà connu à l'ouverture, il est là.
        private var lands = false, marked = false
        private var late: Task<Void, Never>?
        #if DEBUG
        private var frames: [Double] = [], last = 0.0
        #endif
        init(_ view: MapCanvas) {
            self.view = view; super.init(); watch()
        }
        deinit { late?.cancel() }

        /// Rien n'est venu à temps : le fond manque.
        func watch() {
            let wait = UInt64(view.model.patience * 1_000_000_000)
            late = Task { [weak self] in try? await Task.sleep(nanoseconds: wait); if !Task.isCancelled { self?.view.model.backdrop.timedOut() } }
        }

        // MARK: Cafés

        func fill(_ map: MLNMapView) {
            let now = view.cafes.map(spot)
            guard now != filled, let cafes = map.style?.source(withIdentifier: "cafes") as? MLNShapeSource else { return }
            cafes.shape = shape(now)
            filled = now
            Perf.mark("carte-remplie")
        }
        private func spot(_ c: Cafe) -> Spot { Spot(id: c.id, lat: c.lat, lon: c.lon, visited: view.visited.contains(c.id)) }
        private func shape(_ list: [Spot]) -> MLNShapeCollectionFeature {
            MLNShapeCollectionFeature(shapes: list.map {
                let p = MLNPointFeature(); p.coordinate = CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon); p.attributes = ["id": $0.id, "visited": $0.visited]
                return p
            })
        }

        /// L'épingle du café choisi, au-dessus de toutes les autres : le petit modèle reste dessous, à la même place.
        func plant(_ map: MLNMapView) {
            defer { ready = true }
            guard view.chosen?.id != pinned else { return }
            defer { name(map) } // l'étiquette « Toi » s'écarte de l'épingle, ou reprend sa place
            if let pin { map.removeAnnotation(pin) }
            pin = nil; pinned = view.chosen?.id
            single(map)
            guard let cafe = view.chosen else { return }
            drops = ready && !UIAccessibility.isReduceMotionEnabled
            let new = MLNPointAnnotation(); new.coordinate = CLLocationCoordinate2D(latitude: cafe.lat, longitude: cafe.lon)
            pin = new; map.addAnnotation(new)
        }

        /// Le petit modèle du café choisi se retire du plan : la grande épingle le dit déjà. Quand elle s'écarte de « Toi », il restait sinon posé sur
        /// l'ancre, sous le filet, et on lisait deux repères pour un seul café. À l'ancre : le pied du filet et ton rond, rien d'autre.
        func single(_ map: MLNMapView) {
            guard let points = map.style?.layer(withIdentifier: "points") as? MLNSymbolStyleLayer else { return }
            points.predicate = pinned.map { NSPredicate(format: "cluster != YES AND %K != %@", "id", $0) } ?? NSPredicate(format: "cluster != YES")
        }

        func mark(_ map: MLNMapView) {
            defer { marked = true }
            guard let here = view.here else { if let me { map.removeAnnotation(me); self.me = nil; name(map) }; return } // plus de « Toi » : l'épingle reprend sa pointe
            if let me { if me.coordinate.latitude != here.latitude || me.coordinate.longitude != here.longitude { me.coordinate = here; name(map) }; return }
            let new = MLNPointAnnotation(); new.coordinate = here
            lands = marked && !UIAccessibility.isReduceMotionEnabled
            me = new; map.addAnnotation(new)
        }

        /// « Toi » ne couvre jamais le nombre d'un regroupement, ni l'épingle du café choisi (MeMark). Et quand la pointe de l'épingle tombe
        /// sur ton rond, c'est son dessin qui s'écarte, relié à sa vraie place (PinLean).
        private func name(_ map: MLNMapView) {
            let spot = me.map { map.convert($0.coordinate, toPointTo: map) }
            let tip = spot.flatMap { at in pin.map { map.convert($0.coordinate, toPointTo: map) }.map { CGPoint(x: $0.x - at.x, y: $0.y - at.y) } }
            let lean = PinLean(tip: tip)
            if let pin, let drawn = map.view(for: pin) as? PinView { drawn.lean(lean?.shift ?? .zero) }
            guard let me, let at = spot, let view = map.view(for: me) as? MeView else { return }
            let groups = map.visibleFeatures(in: CGRect(origin: at, size: .zero).insetBy(dx: -70, dy: -80), styleLayerIdentifiers: ["clusters"]).map {
                let p = map.convert($0.coordinate, toPointTo: map); return CGPoint(x: p.x - at.x, y: p.y - at.y)
            }
            view.show(MeMark(groups: groups, chosen: lean?.drawn ?? tip))
        }

        // MARK: Toucher

        /// Un carré de 44 pt autour du doigt. L'épingle ou le regroupement le plus proche du doigt l'emporte.
        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard tap.state == .ended, let map = tap.view as? MLNMapView else { return }
            Perf.mark("carte-toucher"); view.model.touch()
            let at = tap.location(in: map), box = CGRect(x: at.x - 22, y: at.y - 22, width: 44, height: 44)
            func far(_ f: MLNFeature) -> Double {
                let p = map.convert(f.coordinate, toPointTo: map), up = f is MLNPointFeatureCluster ? 0 : PinView.heart // on vise le corps de l'épingle, pas sa pointe
                return hypot(p.x - at.x, p.y - up - at.y)
            }
            guard let hit = map.visibleFeatures(in: box, styleLayerIdentifiers: ["clusters", "points"]).min(by: { far($0) < far($1) }) else { return }
            if let group = hit as? MLNPointFeatureCluster, let source = map.style?.source(withIdentifier: "cafes") as? MLNShapeSource {
                view.opened(group.coordinate, source.zoomLevel(forExpanding: group))
            } else if let id = hit.attribute(forKey: "id") as? String, let cafe = view.cafes.first(where: { $0.id == id }) { view.picked(cafe) }
        }
        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        // MARK: Ce que la carte dit

        func mapView(_ map: MLNMapView, didFinishLoading style: MLNStyle) { filled = nil; fill(map); single(map) }
        func mapView(_ map: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            name(map)
            guard reason != .programmatic else { return } // demandé par l'app : déjà connu, et un message en retard effacerait le cadrage suivant
            let c = map.centerCoordinate, model = view.model, camera = MapContext.Camera(lat: c.latitude, lon: c.longitude, zoom: map.zoomLevel)
            DispatchQueue.main.async { model.settled(camera) } // la carte peut le dire pendant une mise à jour de SwiftUI
        }
        /// Les images du style : les épingles du kit, et le nombre d'un regroupement (« n22 »), dessiné ici pour ne pas dépendre d'une police du réseau.
        func mapView(_ map: MLNMapView, didFailToLoadImage name: String) -> UIImage? {
            switch name {
            case "pin-visited": return AmeArt.pinVisited.uiImage
            case "pin-unvisited": return AmeArt.pinUnvisited.uiImage
            default: break
            }
            guard name.first == "n", name.dropFirst().first?.isNumber == true else { return nil }
            return number(String(name.dropFirst()))
        }
        /// En Bowlby, calé sur la hauteur des chiffres : la ligne de la police, elle, les poserait trop bas dans le disque.
        private func number(_ digits: String) -> UIImage {
            let font = UIFont.bowlby(15), text = NSAttributedString(string: digits, attributes: [.font: font, .foregroundColor: UIColor(hex: DesignTokens.paperHi)])
            let air: CGFloat = 2, size = CGSize(width: ceil(text.size().width), height: ceil(font.capHeight) + air * 2)
            return UIGraphicsImageRenderer(size: size).image { _ in text.draw(at: CGPoint(x: 0, y: size.height - air - font.ascender)) }
        }
        /// Au repos, les regroupements sont les bons : avant, leurs milieux datent du cadrage précédent.
        func mapViewDidBecomeIdle(_ map: MLNMapView) { name(map) }
        func mapViewRegionIsChanging(_ map: MLNMapView) { if let me, (map.view(for: me) as? MeView)?.ringed == true { name(map) } } // l'anneau reste sur son groupe
        func mapViewDidFinishRenderingMap(_ map: MLNMapView, fullyRendered: Bool) { name(map); if fullyRendered { Perf.once("carte-ready") } }
        nonisolated func mapView(_ mapView: MLNMapView, tileDidTriggerAction operation: MLNTileOperation, x: Int, y: Int, z: Int, wrap: Int, overscaledZ: Int, sourceID: String) {
            guard sourceID == "omt", [.loadFromNetwork, .endParse, .error].contains(operation) else { return }
            Task { @MainActor in
                var next = view.model.backdrop
                if operation == .error { next.missed() } else { next.got(network: operation == .loadFromNetwork, offline: view.model.offline) } // `endParse` vient aussi du cache : il ne prouve pas que le réseau est là
                if next != view.model.backdrop { view.model.backdrop = next }
            }
        }
        func mapView(_ map: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            if annotation === me { let view = MeView(reuseIdentifier: "moi"); view.lands = lands; lands = false; return view }
            return annotation === pin ? PinView(drops: drops) : nil
        }
        func mapView(_ map: MLNMapView, didAdd views: [MLNAnnotationView]) { name(map) }

        #if DEBUG
        /// `-WCPerf YES` : cadence des images pendant un mouvement, écrite quand il s'arrête.
        func mapViewDidFinishRenderingFrame(_ map: MLNMapView, fullyRendered: Bool) {
            let t = CACurrentMediaTime()
            if last > 0, t - last < 0.25 { frames.append((t - last) * 1000) } else if frames.count > 20 {
                let s = frames.sorted(); Perf.mark("cadence \(s.count) images, médiane \(Int(s[s.count / 2])) ms, p95 \(Int(s[s.count * 95 / 100])) ms, pire \(Int(s.last!)) ms"); frames = []
            } else { frames = [] }
            last = t
        }
        #endif
    }
}

/// « Toi », comme sur le site : un rond Miel cerclé de Cobalt et son étiquette. Lue sur l'appareil, elle n'en sort pas.
private final class MeView: MLNAnnotationView {
    private let name = UILabel()
    private var dots: [UIView] = []
    private let cobalt = UIColor(hex: DesignTokens.cobalt), miel = UIColor(hex: DesignTokens.miel)
    /// L'anneau du regroupement où tu es, et le trait qui le relie à « Toi ».
    private let halo = CAShapeLayer()
    /// Vrai : le rond se pose à son entrée sur le plan, une fois (Guide.mark).
    var lands = false
    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 28, height: 28); isUserInteractionEnabled = false
        let ring = UIView(frame: bounds); ring.backgroundColor = UIColor(hex: DesignTokens.paperHi); ring.layer.cornerRadius = 14
        let dot = UIView(frame: bounds.insetBy(dx: 3, dy: 3)); dot.backgroundColor = miel; dot.layer.cornerRadius = 11; dot.layer.borderWidth = 3; dot.layer.borderColor = cobalt.cgColor
        name.text = "TOI"; name.font = .bowlby(13); name.textColor = cobalt; name.backgroundColor = miel; name.textAlignment = .center // un bout de papier, posé de biais
        name.bounds = CGRect(origin: .zero, size: MeMark.label); name.center = CGPoint(x: 14, y: -18); name.transform = CGAffineTransform(rotationAngle: -3 * .pi / 180)
        dots = [ring, dot]
        halo.strokeColor = miel.cgColor; halo.fillColor = nil; halo.lineWidth = 4; layer.addSublayer(halo)
        [ring, dot, name].forEach(addSubview)
    }
    /// Le rond touche le plan comme un scotch : d'une fois et demie sa taille à la sienne, le temps d'un toucher, sans rebond ni fondu. Sa place ne bouge pas, et la
    /// taille finale reste celle que `show` a décidée (réduit dans l'anneau d'un regroupement).
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard lands, window != nil else { return }
        lands = false
        let land = CABasicAnimation(keyPath: "transform.scale")
        land.fromValue = 1.5; land.duration = DesignTokens.tTouch
        land.timingFunction = CAMediaTimingFunction(controlPoints: Float(Ease.contact.x1), Float(Ease.contact.y1), Float(Ease.contact.x2), Float(Ease.contact.y2))
        dots.forEach { $0.layer.add(land, forKey: "pose") }
    }
    private(set) var ringed = false
    func show(_ mark: MeMark) {
        ringed = mark.ring != nil
        let mid = CGPoint(x: bounds.midX, y: bounds.midY)
        dots.forEach { $0.transform = mark.ring == nil ? .identity : CGAffineTransform(scaleX: 0.4, y: 0.4); $0.isHidden = !mark.dot }
        let path = UIBezierPath()
        if let at = mark.ring {
            let c = CGPoint(x: mid.x + at.x, y: mid.y + at.y), r = MeMark.radius
            path.append(UIBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)))
            if let to = mark.name { let up: CGFloat = to.y < at.y ? -1 : 1; path.move(to: CGPoint(x: c.x, y: c.y + r * up)); path.addLine(to: CGPoint(x: c.x, y: mid.y + to.y)) }
        }
        CATransaction.begin(); CATransaction.setDisableActions(true); halo.path = path.cgPath; CATransaction.commit() // il suit la carte, sans traîner
        name.isHidden = mark.name == nil
        if let at = mark.name { name.center = CGPoint(x: mid.x + at.x, y: mid.y + at.y) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}

/// L'épingle du café choisi : elle tombe sur sa coordonnée, sèche, et six rayons Tomate s'ouvrent derrière elle, une fois. Ensuite elle ne bouge plus,
/// sauf pour dégager le rond « Toi » : le dessin glisse alors de côté, et un filet d'encre le tient à sa vraie place (`lean`).
private final class PinView: MLNAnnotationView {
    /// Du milieu du corps d'une petite épingle à sa pointe.
    static let heart: CGFloat = 23
    private static let side: CGFloat = 114, pin = MeMark.pin
    /// Du milieu des rayons, qui est celui du corps, à la pointe.
    private static let reach: CGFloat = 44
    private let rays = UIImageView(image: AmeArt.spark.uiImage), body = UIImageView(image: AmeArt.pinSelected.uiImage)
    /// Les rayons et le corps : ce qui s'écarte de « Toi ». Le filet et son pied, eux, restent sur la coordonnée.
    private let art = UIView(), thread = CAShapeLayer(), foot = CAShapeLayer()
    private var leans = CGVector.zero
    private var waits: Bool
    /// La chute est en cours jusque-là : s'écarter en même temps brouillerait le geste.
    private var busy = 0.0

    init(drops: Bool) {
        waits = drops
        super.init(reuseIdentifier: nil)
        frame = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
        centerOffset = CGVector(dx: 0, dy: -Self.reach); isUserInteractionEnabled = false; isEnabled = false
        layer.zPosition = 1 // devant « Toi » : sa pointe reste entière sur le rond
        let ink = UIColor(hex: DesignTokens.espresso).cgColor, at = Self.anchor
        thread.strokeColor = ink; thread.fillColor = nil; thread.lineWidth = 2.5; thread.lineCap = .round
        foot.fillColor = ink; foot.path = UIBezierPath(ovalIn: CGRect(x: at.x - 3.5, y: at.y - 3.5, width: 7, height: 7)).cgPath; foot.isHidden = true
        [thread, foot].forEach(layer.addSublayer)
        art.frame = bounds; art.isUserInteractionEnabled = false
        rays.frame = bounds
        body.frame = CGRect(x: (Self.side - Self.pin.width) / 2, y: Self.side / 2 + Self.reach - Self.pin.height, width: Self.pin.width, height: Self.pin.height)
        [rays, body].forEach(art.addSubview)
        addSubview(art)
    }
    /// La pointe, là où la carte pose la coordonnée.
    private static var anchor: CGPoint { CGPoint(x: side / 2, y: side / 2 + reach) }

    /// Le dessin se pose à `shift` de sa coordonnée ; zéro : il y revient. Le pied marque la vraie place, le filet y mène.
    /// Le glissement est court et sec, le filet se tire avec lui ; sans mouvement (Réduire les animations, chute en cours), tout est posé d'un coup.
    func lean(_ shift: CGVector) {
        guard shift != leans else { return }
        leans = shift
        let at = Self.anchor, away = shift != .zero, line = UIBezierPath()
        if away { line.move(to: at); line.addLine(to: CGPoint(x: at.x + shift.dx, y: at.y + shift.dy)) }
        let moves = window != nil && !UIAccessibility.isReduceMotionEnabled && CACurrentMediaTime() > busy
        CATransaction.begin(); CATransaction.setDisableActions(true)
        thread.path = line.cgPath; foot.isHidden = !away
        CATransaction.commit()
        let place = { self.art.transform = CGAffineTransform(translationX: shift.dx, y: shift.dy) }
        guard moves else { return place() }
        let c = DesignTokens.easeOut
        if away {
            let pull = CABasicAnimation(keyPath: "strokeEnd")
            pull.fromValue = 0; pull.toValue = 1; pull.duration = 0.18
            pull.timingFunction = CAMediaTimingFunction(controlPoints: Float(c.x1), Float(c.y1), Float(c.x2), Float(c.y2))
            thread.add(pull, forKey: "filet")
        }
        UIViewPropertyAnimator(duration: 0.18, controlPoint1: CGPoint(x: c.x1, y: c.y1), controlPoint2: CGPoint(x: c.x2, y: c.y2), animations: place).startAnimation()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard waits, window != nil else { return }
        waits = false; busy = CACurrentMediaTime() + 0.5; fall()
    }
    /// La chute dure 0,15 s et s'arrête net ; les rayons partent du corps à cet instant, bord net.
    private func fall() {
        let start = CACurrentMediaTime(), hit = 0.15
        let drop = CABasicAnimation(keyPath: "transform.translation.y")
        drop.fromValue = -46; drop.toValue = 0; drop.duration = hit; drop.timingFunction = CAMediaTimingFunction(name: .easeIn)
        body.layer.add(drop, forKey: "chute")

        let mid = CGPoint(x: rays.bounds.midX, y: rays.bounds.midY), out = Self.side * 0.71
        func disc(_ r: CGFloat) -> CGPath { UIBezierPath(ovalIn: CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2)).cgPath }
        let hole = CAShapeLayer(); hole.frame = rays.bounds; hole.path = disc(out)
        rays.layer.mask = hole
        let c = DesignTokens.easeOut, open = CABasicAnimation(keyPath: "path")
        open.fromValue = disc(1); open.toValue = disc(out); open.duration = 0.32; open.beginTime = start + hit; open.fillMode = .backwards
        open.timingFunction = CAMediaTimingFunction(controlPoints: Float(c.x1), Float(c.y1), Float(c.x2), Float(c.y2))
        hole.add(open, forKey: "rayons")
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}

private extension UIFont {
    static func bowlby(_ size: CGFloat) -> UIFont { UIFont(name: "BowlbyOne-Regular", size: size) ?? .systemFont(ofSize: size, weight: .black) }
}
