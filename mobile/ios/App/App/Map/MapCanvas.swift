import MapLibre
import SwiftUI

/// Ce que l'écran et la carte partagent. Le cadrage, le choix et la hauteur survivent à la fiche, au changement d'onglet et à une reprise.
@MainActor
final class MapModel: ObservableObject {
    struct Move: Equatable { let id: Int, camera: MapContext.Camera, animated: Bool }
    @Published var context = MapContext()
    /// Le dernier déplacement demandé à la carte.
    @Published private(set) var move: Move?
    @Published var backdrop = Backdrop()
    /// « Déjà visité », en mémoire seulement, pour le membre connecté.
    @Published var visited: Set<String> = []
    /// Un lien a posé des filtres : la carte va montrer ce qu'ils donnent.
    @Published var refit = false
    /// Le premier cadrage suit la mise en page (barre mesurée, taille de texte) tant que rien d'autre n'a bougé la carte.
    enum Framing { case core, all }
    private(set) var framing: Framing?
    /// Le fond est à relire (« Réessayer », ou le réseau revenu seul). Une carte neuve : relire le style ne redemande pas les polices manquées, et les nombres des regroupements restaient absents.
    @Published private(set) var reloads = 0

    func go(_ camera: MapContext.Camera, animated: Bool = true, framing: Framing? = nil) {
        self.framing = framing
        move = Move(id: (move?.id ?? 0) + 1, camera: camera, animated: animated && !UIAccessibility.isReduceMotionEnabled)
        context.camera = camera
    }
    /// La carte s'est posée après un geste. Avant le premier cadrage, elle ne dit rien d'utile.
    func settled(_ camera: MapContext.Camera) {
        guard context.camera != nil else { return }
        framing = nil
        context.camera = camera
    }
    func reload() { backdrop.retry(); reloads += 1 }
    func restore(_ saved: MapContext?) {
        guard let saved else { return }
        context = saved
        if let camera = saved.camera { go(camera, animated: false) }
    }
}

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
        if UserDefaults.standard.bool(forKey: "WCCarteCoupee") {
            let cut = URLSessionConfiguration.ephemeral
            cut.connectionProxyDictionary = ["HTTPSEnable": 1, "HTTPSProxy": "127.0.0.1", "HTTPSPort": 9099]
            MLNNetworkConfiguration.sharedManager.sessionConfiguration = cut
            MLNOfflineStorage.shared.clearAmbientCache { _ in }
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
            map.setCenter(CLLocationCoordinate2D(latitude: move.camera.lat, longitude: move.camera.lon), zoomLevel: move.camera.zoom, animated: move.animated)
        }
        guide.mark(map)
    }

    @MainActor final class Guide: NSObject, @preconcurrency MLNMapViewDelegate, UIGestureRecognizerDelegate {
        struct Filled: Equatable { let ids: [String], visited: Set<String>, chosen: String? }
        var view: MapCanvas
        var moved: Int?
        var filled: Filled?
        private var me: MLNPointAnnotation?
        private var late: Task<Void, Never>?
        #if DEBUG
        private var frames: [Double] = [], last = 0.0
        #endif
        init(_ view: MapCanvas) { self.view = view; super.init(); watch() }

        /// Rien n'est venu au bout de huit secondes : le fond manque.
        func watch() {
            late?.cancel()
            late = Task { [weak self] in try? await Task.sleep(nanoseconds: 8_000_000_000); if !Task.isCancelled { self?.view.model.backdrop.timedOut() } }
        }

        // MARK: Cafés

        func fill(_ map: MLNMapView) {
            let now = Filled(ids: view.cafes.map(\.id), visited: view.visited, chosen: view.chosen?.id)
            guard now != filled, let style = map.style, let cafes = style.source(withIdentifier: "cafes") as? MLNShapeSource, let sel = style.source(withIdentifier: "sel") as? MLNShapeSource else { return }
            if now.ids != filled?.ids || now.visited != filled?.visited { cafes.shape = shape(view.cafes) }
            sel.shape = shape(view.chosen.map { [$0] } ?? [])
            filled = now
            Perf.mark("carte-remplie")
        }
        private func shape(_ list: [Cafe]) -> MLNShapeCollectionFeature {
            MLNShapeCollectionFeature(shapes: list.map {
                let p = MLNPointFeature(); p.coordinate = $0.coordinate; p.attributes = ["id": $0.id, "visited": view.visited.contains($0.id)]
                return p
            })
        }

        func mark(_ map: MLNMapView) {
            guard let here = view.here else { if let me { map.removeAnnotation(me); self.me = nil }; return }
            if let me { if me.coordinate.latitude != here.latitude || me.coordinate.longitude != here.longitude { me.coordinate = here }; return }
            let new = MLNPointAnnotation(); new.coordinate = here
            me = new; map.addAnnotation(new)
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
            guard reason != .programmatic else { return } // demandé par l'app : déjà connu, et un message en retard effacerait le cadrage suivant
            let c = map.centerCoordinate, model = view.model, camera = MapContext.Camera(lat: c.latitude, lon: c.longitude, zoom: map.zoomLevel)
            DispatchQueue.main.async { model.settled(camera) } // la carte peut le dire pendant une mise à jour de SwiftUI
        }
        func mapViewDidFinishRenderingMap(_ map: MLNMapView, fullyRendered: Bool) { if fullyRendered { Perf.once("carte-ready") } }
        nonisolated func mapView(_ mapView: MLNMapView, tileDidTriggerAction operation: MLNTileOperation, x: Int, y: Int, z: Int, wrap: Int, overscaledZ: Int, sourceID: String) {
            guard sourceID == "omt", [.endParse, .error].contains(operation) else { return }
            Task { @MainActor in
                var next = view.model.backdrop
                if operation == .error { next.missed() } else { next.got() }
                if view.model.backdrop.lost, !next.lost { view.model.reload() } else if next != view.model.backdrop { view.model.backdrop = next }
            }
        }
        func mapView(_ map: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? { annotation === me ? MeView(reuseIdentifier: "moi") : nil }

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
    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 28, height: 28); isUserInteractionEnabled = false
        let cobalt = UIColor(hex: DesignTokens.cobalt), miel = UIColor(hex: DesignTokens.miel)
        let ring = UIView(frame: bounds); ring.backgroundColor = UIColor(hex: DesignTokens.paperHi); ring.layer.cornerRadius = 14
        let dot = UIView(frame: bounds.insetBy(dx: 3, dy: 3)); dot.backgroundColor = miel; dot.layer.cornerRadius = 11; dot.layer.borderWidth = 3; dot.layer.borderColor = cobalt.cgColor
        let name = UILabel(); name.text = "Toi"; name.font = .systemFont(ofSize: 13, weight: .heavy); name.textColor = cobalt; name.backgroundColor = miel; name.textAlignment = .center
        name.frame = CGRect(x: -6, y: -30, width: 40, height: 24); name.layer.borderWidth = 1.5; name.layer.borderColor = cobalt.cgColor; name.layer.cornerRadius = 12; name.clipsToBounds = true
        [ring, dot, name].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}
