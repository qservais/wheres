import CoreLocation
import Foundation

// La Carte, sans interface : ce qu'on retrouve en y revenant, le cadrage, ce que la partie découverte montre, et l'état du fond.
// Prouvée en ligne de commande (mobile/ios/tests/carte-test.swift). L'écran est dans App/Map/.

/// Ce que la Carte garde : cadrage, café choisi, hauteur du panneau. Jamais la position du visiteur. La recherche et les filtres sont ceux d'Accueil.
struct MapContext: Codable, Equatable {
    /// Centre de la vue entière et zoom, comme MapLibre : carré du monde de 512 points au zoom 0.
    struct Camera: Codable, Equatable { var lat: Double, lon: Double, zoom: Double }
    var camera: Camera?
    var chosen: CafeRoute?
    var step = PanelStep.half
}

/// Les trois hauteurs du panneau.
enum PanelStep: Int, Codable, CaseIterable, Comparable {
    case peek, half, full
    static func < (a: PanelStep, b: PanelStep) -> Bool { a.rawValue < b.rawValue }
    var spoken: String { ["replié", "à mi-hauteur", "déplié"][rawValue] }
    var up: PanelStep { PanelStep(rawValue: rawValue + 1) ?? self }
    var down: PanelStep { PanelStep(rawValue: rawValue - 1) ?? self }

    /// Où le doigt le laisse : `drag` est le déplacement prévu, élan compris (positif vers le bas). Un petit geste ne change rien ; un vrai geste
    /// change d'au moins une hauteur, et va plus loin si l'élan l'y porte.
    func dropped(_ drag: Double, heights: [Double]) -> PanelStep {
        guard abs(drag) > 40 else { return self }
        let aim = heights[rawValue] - drag
        let near = PanelStep.allCases.min { abs(heights[$0.rawValue] - aim) < abs(heights[$1.rawValue] - aim) } ?? self
        if near == self { return drag < 0 ? up : down }
        return near
    }

    /// Hauteurs, de la plus petite à la plus grande. `head` : l'en-tête du panneau ; `low` : ce que la barre couvre ; `top` : ce que le haut couvre.
    static func heights(screen: Double, head: Double, low: Double, top: Double) -> [Double] {
        let full = max(head + low, screen - top), peek = head + low
        return [peek, min(full, max(peek + 120, screen * 0.46)), full]
    }
}

/// La partie de la carte que ni le haut ni le panneau ne couvrent. La carte n'est ni tournée ni inclinée : tout se calcule ici, sans elle.
struct MapZone: Equatable {
    var width: Double, height: Double, top: Double, bottom: Double
    private var mid: CGPoint { CGPoint(x: width / 2, y: (top + max(top, height - bottom)) / 2) }
    typealias Camera = MapContext.Camera
    static let maxZoom = 18.0

    private static func world(_ lat: Double, _ lon: Double) -> CGPoint {
        let s = sin(lat * .pi / 180)
        return CGPoint(x: (lon + 180) / 360, y: 0.5 - log((1 + s) / (1 - s)) / (4 * .pi))
    }
    private static func camera(_ p: CGPoint, _ zoom: Double) -> Camera { Camera(lat: atan(sinh(.pi * (1 - 2 * p.y))) * 180 / .pi, lon: p.x * 360 - 180, zoom: zoom) }

    /// Où ce point tombe à l'écran.
    func point(_ lat: Double, _ lon: Double, _ c: Camera) -> CGPoint {
        let k = 512 * pow(2, c.zoom), a = Self.world(lat, lon), b = Self.world(c.lat, c.lon)
        return CGPoint(x: width / 2 + (a.x - b.x) * k, y: height / 2 + (a.y - b.y) * k)
    }
    /// Ce point au milieu de la partie découverte.
    func centering(_ lat: Double, _ lon: Double, zoom: Double) -> Camera {
        let k = 512 * pow(2, zoom), p = Self.world(lat, lon)
        return Self.camera(CGPoint(x: p.x, y: p.y + (height / 2 - mid.y) / k), zoom)
    }
    /// Tous ces points dans la partie découverte, avec de l'air autour.
    func fitting(_ points: [CLLocationCoordinate2D], air: Double = 40, maxZoom: Double = 15) -> Camera? {
        guard let first = points.first else { return nil }
        var a = Self.world(first.latitude, first.longitude), b = a
        for p in points.dropFirst() { let w = Self.world(p.latitude, p.longitude); a = CGPoint(x: min(a.x, w.x), y: min(a.y, w.y)); b = CGPoint(x: max(b.x, w.x), y: max(b.y, w.y)) }
        let w = max(40, width - 2 * air), h = max(40, height - top - bottom - 2 * air)
        let zoom = min(maxZoom, log2(min(w / max(b.x - a.x, 1e-12), h / max(b.y - a.y, 1e-12)) / 512)), k = 512 * pow(2, zoom)
        return Self.camera(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + (height / 2 - mid.y) / k), zoom)
    }
    /// Les cafés découverts, du plus proche du milieu au plus loin.
    func visible(_ cafes: [Cafe], _ c: Camera) -> [Cafe] {
        cafes.map { ($0, point($0.lat, $0.lon, c)) }.filter { $0.1.x >= 0 && $0.1.x <= width && $0.1.y >= top && $0.1.y <= height - bottom }
            .sorted { hypot($0.1.x - mid.x, $0.1.y - mid.y) < hypot($1.1.x - mid.x, $1.1.y - mid.y) }.map(\.0)
    }
}

/// Les lignes du panneau. Tous les cafés trouvés y sont, une fois chacun : ceux de la partie découverte, puis les autres, du plus proche au plus loin.
/// La liste suffit donc à tout atteindre sans toucher la carte.
struct MapList {
    let chosen: Cafe?, here: [Cafe], elsewhere: [Cafe]
    /// Le café choisi ouvre la liste, où qu'il soit ; le compte, lui, ne dit que ce que la carte montre.
    let count: Int, open: Int
    init(_ found: [Cafe], camera: MapContext.Camera?, zone: MapZone, chosen route: CafeRoute?, now: Date) {
        let seen = camera.map { zone.visible(found, $0) } ?? [], ids = Set(seen.map(\.id)), pick = found.first { $0.route == route }
        let mid = camera.map { CLLocation(latitude: $0.lat, longitude: $0.lon) }
        chosen = pick
        here = seen.filter { $0.id != pick?.id }
        let rest = found.filter { !ids.contains($0.id) && $0.id != pick?.id }
        elsewhere = mid.map { m in rest.map { ($0, $0.meters(from: m)) }.sorted { $0.1 < $1.1 }.map(\.0) } ?? rest
        count = seen.count
        open = seen.filter { $0.status(at: now).isOpen }.count
    }
    var title: String { count == 0 ? "Aucun café ici" : count == 1 ? "1 café ici" : "\(count) cafés ici" }
    /// Rien sous les yeux, mais des cafés trouvés plus loin : on le dit, ce n'est pas un échec.
    var detail: String? { count == 0 && !elsewhere.isEmpty ? "\(elsewhere.count) ailleurs" : open == 0 ? nil : open == 1 ? "1 ouvert" : "\(open) ouverts" }

    /// Le premier cadrage : le cœur des cafés, sans les plus excentrés (corePoints, src/lib/geo.ts).
    static func core(_ cafes: [Cafe], q: Double = 0.8) -> [Cafe] {
        guard cafes.count >= 3 else { return cafes }
        let n = Double(cafes.count), mid = CLLocation(latitude: cafes.reduce(0) { $0 + $1.lat } / n, longitude: cafes.reduce(0) { $0 + $1.lon } / n)
        let d = cafes.map { $0.meters(from: mid) }, far = d.sorted()[Int((q * n).rounded(.up)) - 1]
        return zip(cafes, d).filter { $0.1 <= far }.map(\.0)
    }

    /// « Autour de moi » : le café trouvé le plus proche. `frame` faux : trop loin des villes du guide pour bouger la carte.
    static func nearest(_ cafes: [Cafe], to here: CLLocation) -> (cafe: Cafe, said: String, frame: Bool)? {
        guard let (cafe, m) = cafes.map({ ($0, $0.meters(from: here)) }).min(by: { $0.1 < $1.1 }) else { return nil }
        return (cafe, "Le plus proche : \(cafe.shortName), à \(Cafes.label(meters: m)).", m <= Cafes.reach)
    }
}

/// Le fond de carte répond-il ? Une tuile ratée ne suffit pas : trois de suite, comme sur le site. Une seule reçue, et il est revenu.
struct Backdrop: Equatable {
    private(set) var misses = 0
    private(set) var loaded = false
    private(set) var lost = false
    mutating func got() { misses = 0; loaded = true; lost = false }
    mutating func missed() { misses += 1; if misses >= 3 { lost = true } }
    /// Le délai est passé sans rien recevoir (la description des tuiles elle-même ne vient pas).
    mutating func timedOut() { if !loaded { lost = true } }
    mutating func retry() { self = Backdrop() }
}
