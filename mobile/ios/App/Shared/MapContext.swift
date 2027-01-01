import Combine
import CoreGraphics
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
    /// Tirés de la position du visiteur (« Autour de moi ») : avec le café le plus proche et le zoom, elle se recalcule. Ils ne s'écrivent jamais.
    /// Déplacer la carte n'y change rien, le zoom dit encore la distance : seul un cadrage ou un choix qui ne doit rien à la position les remplace.
    var cameraFromHere = false, chosenFromHere = false
    private enum CodingKeys: String, CodingKey { case camera, chosen, step }
    /// La seule forme écrite (Resume.clean).
    var saved: MapContext { MapContext(camera: cameraFromHere ? nil : camera, chosen: chosenFromHere ? nil : chosen, step: step) }
}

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
    /// Un doigt a touché la carte : ses crédits se replient.
    @Published private(set) var touched = false
    func touch() { if !touched { touched = true } }
    /// Un lien a posé des filtres : la carte va montrer ce qu'ils donnent.
    @Published var refit = false
    /// Un café à montrer (« Voir sur la carte ») : il attend la mise en page si la Carte n'a jamais été ouverte.
    private var wanted: Cafe?
    func reveal(_ cafe: Cafe) {
        choose(cafe); context.step = .half
        if let zone = setting?.zone { go(zone.centering(cafe.lat, cafe.lon, zoom: street)) } else { wanted = cafe }
    }
    /// Le fond est à relire (« Réessayer », retour sur la Carte, réseau revenu) : une carte neuve, MapLibre garde sinon ses demandes manquées.
    @Published private(set) var reloads = 0

    /// Le premier cadrage suit la mise en page (barre mesurée, taille de texte) tant que rien d'autre n'a bougé la carte ni changé la liste.
    private enum Framing { case core, all }
    private var framing: Framing?
    struct Setting: Equatable { let found: [CafeRoute], zone: MapZone, refit: Bool }
    private var setting: Setting?

    /// Le premier cadrage, ou celui d'un lien filtré. Ensuite filtrer ne bouge jamais la carte, comme sur le site.
    func frame(_ now: Setting, cafes: [Cafe]) {
        let was = setting; setting = now
        if let cafe = wanted { wanted = nil; refit = false; return go(now.zone.centering(cafe.lat, cafe.lon, zoom: street), animated: false) }
        if let was, was.found != now.found, context.camera != nil { framing = nil }
        guard !now.found.isEmpty, context.camera == nil || refit || (framing != nil && was?.zone != now.zone) else { return }
        #if DEBUG
        if let c = UserDefaults.standard.string(forKey: "WCCam")?.split(separator: ",").compactMap({ Double($0) }), c.count == 3 { return go(MapContext.Camera(lat: c[0], lon: c[1], zoom: c[2]), animated: false) }
        #endif
        let ids = Set(now.found), found = cafes.filter { ids.contains($0.route) }
        let next = refit ? .all : framing ?? .core, animated = refit && context.camera != nil
        refit = false
        if let camera = now.zone.fitting((next == .all ? found : MapList.core(found)).map(\.coordinate)) { go(camera, animated: animated); framing = next }
    }
    func go(_ camera: MapContext.Camera, animated: Bool = true, fromHere: Bool = false) {
        framing = nil
        move = Move(id: (move?.id ?? 0) + 1, camera: camera, animated: animated)
        context.camera = camera; context.cameraFromHere = fromHere
    }
    func choose(_ cafe: Cafe, fromHere: Bool = false) { context.chosen = cafe.route; context.chosenFromHere = fromHere }
    /// La rue d'un café touché, sans dézoomer. Après « Autour de moi », un zoom fixe : l'ancien dit la distance.
    var street: Double { context.cameraFromHere ? 16 : max(context.camera?.zoom ?? 15, 15) }
    /// La carte s'est posée après un geste. Avant le premier cadrage, elle ne dit rien d'utile.
    func settled(_ camera: MapContext.Camera) {
        touch()
        guard context.camera != nil else { return }
        framing = nil
        context.camera = camera
    }
    func reload() { backdrop.retry(); reloads += 1 }
    private var up: Bool?
    var offline: Bool { up == false }
    /// Ce qu'on attend avant de dire que le fond manque, en secondes. Sans réseau, inutile de laisser des points sur du vide.
    var patience: Double { offline ? 1 : 8 }
    /// Le réseau du téléphone (AppRouter.watchNetwork). Revenu après une coupure, il vaut un seul nouvel essai, si le fond manque. Vrai : il vient de revenir.
    @discardableResult func network(up now: Bool) -> Bool {
        let back = up == false && now
        up = now
        if back, backdrop.lost || !backdrop.loaded || backdrop.misses > 0 { reload() }
        return back
    }
    /// Une autre ville : chacune garde son cadrage et son café choisi, le temps du lancement.
    private var places: [String: MapContext] = [:]
    func move(from old: String, to new: String, start: MapContext.Camera) {
        places[old] = context; framing = nil; wanted = nil; refit = false
        context = places[new] ?? MapContext(step: context.step)
        let known = context.camera
        go(known ?? start, animated: false, fromHere: context.cameraFromHere)
        if known == nil { context.camera = nil } // jamais ouverte : le premier cadrage viendra de sa liste
    }
    func restore(_ saved: MapContext?) {
        guard let saved else { return }
        context = saved
        if let camera = saved.camera { go(camera, animated: false) }
    }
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

/// Ce que le panneau occupe, et ce que la carte laisse voir. Sans fond, la liste prend l'écran ; le cadrage garde les hauteurs ordinaires, pour qu'une recherche ne le défasse pas
/// et qu'on le retrouve au retour du réseau.
struct MapRoom {
    static let credits = 48.0
    /// Les hauteurs du panneau affiché.
    let panel: [Double]
    private let usual: [Double], width: Double, height: Double, top: Double
    init(width: Double, height: Double, head: Double, low: Double, top: Double, lost: Bool) {
        self.width = width; self.height = height; self.top = top
        usual = PanelStep.heights(screen: height, head: head, low: low, top: top + Self.credits)
        panel = lost ? Array(repeating: height - top, count: 3) : usual
    }
    /// Déplié, on lit la liste : la vue de référence reste celle de mi-hauteur.
    func zone(_ step: PanelStep) -> MapZone { MapZone(width: width, height: height, top: top, bottom: usual[min(step, .half).rawValue] + Self.credits) }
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
    /// Ce point est dans la partie découverte.
    func shows(_ lat: Double, _ lon: Double, _ c: Camera) -> Bool {
        let p = point(lat, lon, c)
        return p.x >= 0 && p.x <= width && p.y >= top && p.y <= height - bottom
    }
    /// Les cafés découverts, du plus proche du milieu au plus loin.
    func visible(_ cafes: [Cafe], _ c: Camera) -> [Cafe] {
        cafes.filter { shows($0.lat, $0.lon, c) }.map { ($0, point($0.lat, $0.lon, c)) }
            .sorted { hypot($0.1.x - mid.x, $0.1.y - mid.y) < hypot($1.1.x - mid.x, $1.1.y - mid.y) }.map(\.0)
    }
}

/// Les lignes du panneau. Tous les cafés trouvés y sont, une fois chacun : ceux de la partie découverte, puis les autres, du plus proche au plus loin.
/// La liste suffit donc à tout atteindre sans toucher la carte.
struct MapList {
    let chosen: Cafe?, here: [Cafe], elsewhere: [Cafe]
    /// Le café choisi ouvre sa partie, « ici » ou « Ailleurs » ; le compte, lui, ne dit que ce que la carte montre.
    let count: Int, open: Int
    /// Trouvés, mais hors de la partie découverte, café choisi compris.
    let away: Int
    /// Le café choisi est dans la partie découverte. Sinon il ouvre « Ailleurs » : sous « 3 cafés ici », il mentirait.
    let chosenHere: Bool
    /// Ouverts parmi tous les cafés trouvés : le nombre de la pastille « Ouverts maintenant ».
    let openAll: Int
    /// Des horaires gardés sur le téléphone : aucun ouvert ne se compte.
    let saved: Bool
    /// Les lignes vont du plus proche de toi au plus loin : leurs distances se lisent dans l'ordre. Faux : l'ordre part du milieu de la carte,
    /// et une distance depuis toi le contredirait.
    let fromMe: Bool
    /// `me` : ta position. Elle ne règle l'ordre que si la carte la montre.
    /// Pas de fond de carte : la liste est l'écran. Elle dit tout, sans « ici » ni « Ailleurs ».
    let plain: Bool
    init(_ found: [Cafe], camera: MapContext.Camera?, zone: MapZone, chosen route: CafeRoute?, me: CLLocation? = nil, plain: Bool = false, now: Date) {
        self.plain = plain
        let me = plain ? me : me.flatMap { m in camera.flatMap { zone.shows(m.coordinate.latitude, m.coordinate.longitude, $0) ? m : nil } }
        let near = { (cafes: [Cafe], from: CLLocation) in cafes.map { ($0, $0.meters(from: from)) }.sorted { $0.1 < $1.1 }.map(\.0) }
        let inView = plain ? found : camera.map { zone.visible(found, $0) } ?? [], seen = me.map { near(inView, $0) } ?? inView, ids = Set(seen.map(\.id)), pick = found.first { $0.route == route }
        let start = me ?? camera.map { CLLocation(latitude: $0.lat, longitude: $0.lon) }
        fromMe = me != nil
        chosen = pick
        here = seen.filter { $0.id != pick?.id }
        let rest = found.filter { !ids.contains($0.id) && $0.id != pick?.id }
        elsewhere = start.map { near(rest, $0) } ?? rest
        count = seen.count; away = found.count - seen.count
        chosenHere = pick.map { ids.contains($0.id) } ?? false
        open = seen.filter { $0.status(at: now).isOpen }.count
        openAll = found.filter { $0.status(at: now).isOpen }.count
        saved = found.contains { $0.status(at: now).saved }
    }
    var title: String { plain ? (count == 1 ? "1 café" : "\(count) cafés") : count == 0 ? "Aucun café ici" : count == 1 ? "1 café ici" : "\(count) cafés ici" }
    /// Rien sous les yeux, mais des cafés trouvés plus loin : on le dit, ce n'est pas un échec.
    /// Sous « 33 cafés ici » : les ouverts d'ici, et eux seuls. Le total de la ville se lit dans la pastille « Ouverts maintenant » (`openAll`) :
    /// deux comptes sur une ligne se disputaient le regard.
    var detail: String? {
        if count == 0 { return away > 0 ? "\(away) ailleurs" : nil }
        return saved ? nil : Self.opened(open)
    }
    /// Le titre une fois passé dans « Ailleurs » : le compte « ici » ne vaut plus pour ce qu'on lit.
    var awayDetail: String { (away == 1 ? "1 café" : "\(away) cafés") + (saved ? "" : ", \(Self.opened(openAll - open).lowercased())") }
    /// Zéro se dit aussi : sans cette ligne, l'en-tête changerait de hauteur en entrant dans « Ailleurs ».
    private static func opened(_ n: Int) -> String { n == 0 ? "Aucun ouvert" : n == 1 ? "1 ouvert" : "\(n) ouverts" }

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
        return (cafe, "Le plus proche : \([cafe.shortName, cafe.branch].compactMap { $0 }.joined(separator: ", ")), \(Cafes.at(meters: m)).", m <= Cafes.reach)
    }
}

/// Le fond de carte répond-il ? Une tuile ratée ne suffit pas : trois de suite, comme sur le site. Une seule reçue du réseau, et il est revenu ;
/// une tuile du cache dit seulement que la carte n'est pas vide.
struct Backdrop: Equatable {
    private(set) var misses = 0
    private(set) var loaded = false
    private(set) var lost = false
    /// Un nouvel essai est en route : le fond reste dit manquant jusqu'à sa première tuile, la carte vide ne se remontre pas.
    private(set) var trying = false
    /// Une tuile est là, même gardée sur l'appareil : si seul le délai avait parlé, il parlait trop tôt. `offline` : pendant un nouvel essai sans réseau, une tuile gardée ne prouve rien.
    mutating func got(network: Bool, offline: Bool = false) {
        if trying, offline, !network { return }
        loaded = true; if network { misses = 0 }; if misses < 3 { lost = false; trying = false }
    }
    mutating func missed() { misses += 1; if misses >= 3 { lost = true; trying = false } }
    /// Le délai est passé sans rien recevoir (la description des tuiles elle-même ne vient pas).
    mutating func timedOut() { if !loaded { lost = true }; trying = false }
    mutating func retry() { misses = 0; loaded = false; trying = lost }
}

/// « Toi » face aux regroupements voisins, mesurés depuis la position. Posée sur un regroupement, la position reste un petit point à sa vraie
/// place, et seule l'étiquette s'écarte, reliée par un trait ; à côté, l'étiquette passe dessous si le dessus est pris, ou se tait.
struct MeMark: Equatable {
    static let radius: CGFloat = 28 // le plus grand regroupement (src/lib/map-style.ts), son bord compris
    static let label = CGSize(width: 40, height: 24)
    /// Le regroupement qui te contient, son milieu depuis ta position : il porte l'anneau, relié au mot. nil : tu as ton rond entier.
    let ring: CGPoint?
    /// Ta vraie place, en petit sur le regroupement, tant qu'elle ne couvre pas son nombre. Sinon l'anneau suffit, et le point revient quand le groupe s'ouvre.
    let dot: Bool
    let name: CGPoint?
    /// Ce qu'un nombre de deux chiffres occupe, le petit point compris.
    static let number = CGSize(width: 17, height: 13)
    /// L'épingle du café choisi, au-dessus de sa pointe.
    static let pin = CGSize(width: 62, height: 75)

    /// `chosen` : la pointe de l'épingle du café choisi, depuis ta position. L'étiquette ne la couvre jamais.
    init(groups: [CGPoint], chosen: CGPoint? = nil) {
        let under = groups.filter { hypot($0.x, $0.y) < Self.radius }.min { hypot($0.x, $0.y) < hypot($1.x, $1.y) }
        let base = under ?? .zero, gap: CGFloat = under == nil ? 32 : Self.radius + Self.label.height / 2
        let wide = Self.radius + Self.label.width / 2, high = Self.radius + Self.label.height / 2
        func clear(_ at: CGPoint) -> Bool {
            guard let chosen else { return true }
            let half = Self.label.height / 2
            return abs(chosen.x - at.x) >= (Self.pin.width + Self.label.width) / 2 || at.y + half <= chosen.y - Self.pin.height || at.y - half >= chosen.y
        }
        func free(_ at: CGPoint) -> Bool { clear(at) && groups.allSatisfy { abs($0.x - at.x) >= wide || abs($0.y - at.y) >= high } }
        let over = CGPoint(x: base.x, y: base.y - gap), below = CGPoint(x: base.x, y: base.y + gap)
        ring = under; dot = under.map { abs($0.x) >= Self.number.width || abs($0.y) >= Self.number.height } ?? true
        name = free(over) ? over : free(below) ? below : under == nil ? nil : !clear(over) && clear(below) ? below : over // le petit point seul ne se verrait pas : l'étiquette reste
    }
}
