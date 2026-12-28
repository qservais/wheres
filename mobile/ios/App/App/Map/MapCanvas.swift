import MapLibre
import SwiftUI

/// La carte cobalt du site, dessinée par MapLibre Native. Le style, le regroupement et les ronds des cafés viennent de `src/lib/map-style.ts`
/// (carte-style.json) : ici, on ne fait que remplir ses deux sources, `cafes` et `sel`.
struct MapCanvas: UIViewRepresentable {
    let cafes: [Cafe]
    let visited: Set<String>
    let chosen: Cafe?
    let here: CLLocationCoordinate2D?
    @ObservedObject var model: MapModel
    let picked: (Cafe) -> Void
    /// Un regroupement touché : son centre, et le zoom qui le défait.
    let opened: (CLLocationCoordinate2D, Double) -> Void

    static let start = MapContext.Camera(lat: 50.6326, lon: 5.5797, zoom: 13) // comme le site, le temps de recevoir la liste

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
        guide.mark(map)
    }

    @MainActor final class Guide: NSObject, @preconcurrency MLNMapViewDelegate, UIGestureRecognizerDelegate {
        struct Spot: Equatable { let id: String, lat: Double, lon: Double, visited: Bool }
        struct Filled: Equatable { let cafes: [Spot], chosen: Spot? }
        var view: MapCanvas
        var moved: Int?
        var filled: Filled?
        private var me: MLNPointAnnotation?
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
            let now = Filled(cafes: view.cafes.map(spot), chosen: view.chosen.map(spot))
            guard now != filled, let style = map.style, let cafes = style.source(withIdentifier: "cafes") as? MLNShapeSource, let sel = style.source(withIdentifier: "sel") as? MLNShapeSource else { return }
            if now.cafes != filled?.cafes { cafes.shape = shape(now.cafes) }
            sel.shape = shape(now.chosen.map { [$0] } ?? [])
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

        func mark(_ map: MLNMapView) {
            guard let here = view.here else { if let me { map.removeAnnotation(me); self.me = nil }; return }
            if let me { if me.coordinate.latitude != here.latitude || me.coordinate.longitude != here.longitude { me.coordinate = here; name(map) }; return }
            let new = MLNPointAnnotation(); new.coordinate = here
            me = new; map.addAnnotation(new)
        }

        /// « Toi » ne couvre jamais le nombre d'un regroupement (MeMark).
        private func name(_ map: MLNMapView) {
            guard let me, let view = map.view(for: me) as? MeView else { return }
            let at = map.convert(me.coordinate, toPointTo: map)
            let groups = map.visibleFeatures(in: CGRect(origin: at, size: .zero).insetBy(dx: -70, dy: -80), styleLayerIdentifiers: ["clusters"]).map {
                let p = map.convert($0.coordinate, toPointTo: map); return CGPoint(x: p.x - at.x, y: p.y - at.y)
            }
            view.show(MeMark(groups: groups))
        }

        // MARK: Toucher

        /// Un carré de 44 pt autour du doigt. Le café le plus proche du doigt l'emporte.
        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard tap.state == .ended, let map = tap.view as? MLNMapView else { return }
            Perf.mark("carte-toucher")
            let at = tap.location(in: map), box = CGRect(x: at.x - 22, y: at.y - 22, width: 44, height: 44)
            func far(_ f: MLNFeature) -> Double { let p = map.convert(f.coordinate, toPointTo: map); return hypot(p.x - at.x, p.y - at.y) }
            guard let hit = map.visibleFeatures(in: box, styleLayerIdentifiers: ["clusters", "points"]).min(by: { far($0) < far($1) }) else { return }
            if let group = hit as? MLNPointFeatureCluster, let source = map.style?.source(withIdentifier: "cafes") as? MLNShapeSource {
                view.opened(group.coordinate, source.zoomLevel(forExpanding: group))
            } else if let id = hit.attribute(forKey: "id") as? String, let cafe = view.cafes.first(where: { $0.id == id }) { view.picked(cafe) }
        }
        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        // MARK: Ce que la carte dit

        func mapView(_ map: MLNMapView, didFinishLoading style: MLNStyle) { filled = nil; fill(map) }
        func mapView(_ map: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            name(map)
            guard reason != .programmatic else { return } // demandé par l'app : déjà connu, et un message en retard effacerait le cadrage suivant
            let c = map.centerCoordinate, model = view.model, camera = MapContext.Camera(lat: c.latitude, lon: c.longitude, zoom: map.zoomLevel)
            DispatchQueue.main.async { model.settled(camera) } // la carte peut le dire pendant une mise à jour de SwiftUI
        }
        /// Le nombre d'un regroupement (« n22 », src/lib/map-style.ts) : dessiné ici, il ne dépend pas d'une police du réseau.
        func mapView(_ map: MLNMapView, didFailToLoadImage name: String) -> UIImage? {
            guard name.first == "n", name.dropFirst().first?.isNumber == true else { return nil }
            let text = NSAttributedString(string: String(name.dropFirst()), attributes: [.font: UIFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: UIColor(hex: DesignTokens.paperHi)])
            return UIGraphicsImageRenderer(size: text.size()).image { _ in text.draw(at: .zero) }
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
        func mapView(_ map: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? { annotation === me ? MeView(reuseIdentifier: "moi") : nil }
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
    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 28, height: 28); isUserInteractionEnabled = false
        let ring = UIView(frame: bounds); ring.backgroundColor = UIColor(hex: DesignTokens.paperHi); ring.layer.cornerRadius = 14
        let dot = UIView(frame: bounds.insetBy(dx: 3, dy: 3)); dot.backgroundColor = miel; dot.layer.cornerRadius = 11; dot.layer.borderWidth = 3; dot.layer.borderColor = cobalt.cgColor
        name.text = "Toi"; name.font = .systemFont(ofSize: 13, weight: .heavy); name.textColor = cobalt; name.backgroundColor = miel; name.textAlignment = .center
        name.frame = CGRect(x: -6, y: -30, width: 40, height: 24); name.layer.borderWidth = 1.5; name.layer.borderColor = cobalt.cgColor; name.layer.cornerRadius = 12; name.clipsToBounds = true
        dots = [ring, dot]
        halo.strokeColor = miel.cgColor; halo.fillColor = nil; halo.lineWidth = 4; layer.addSublayer(halo)
        [ring, dot, name].forEach(addSubview)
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
