import CoreGraphics
import Foundation

/// La partition de l'introduction, commune au site et à l'app : `public/motion/intro/poses.json`, lue telle quelle. Aucun temps, aucune place ici.
/// Même lecture que le site (`docs/audit/accueil/intro/c/scene.js`), comparée dans `ios/tests/intro-test.swift`.
struct IntroScore {
    typealias Fields = [String: Any]
    /// Ce que la page montre : la photo (droite), son angle, et le petit grain. Sans grain, `little` est nil.
    struct Place: Equatable { var photo: CGRect, tilt: Double, little: CGRect? }

    struct Paper: Equatable { var x = 0.0, y = 0.0, turn = 0.0, size = 1.0, shade = 0.0 }
    struct Bean: Equatable { var art: String, x: Double, y: Double, onFeet: Bool, turn: Double, shade: Double, size = 1.0 }
    /// Tout ce qu'on voit à un instant ; nil : la pièce n'est pas là.
    struct Frame: Equatable {
        var top = 0.0, ground: Paper?, strips: [Paper?] = [nil, nil], sparks: String?
        var bean: Bean?, little: Paper?, sheet: Paper?, edge = 0.0
    }

    let json: Fields, first: Bool, move: Fields, size: CGSize, place: Place
    private(set) var v: [String: Double] = [:]
    private var recoil = 0.0 // il se pose sur la photo : il l'attend dessous, à sa place, et la déchirure le montre

    init(_ json: Fields, first: Bool, move: String, screen: CGSize, top: Double, place: Place) {
        self.json = json; self.first = first; size = screen; self.place = place
        self.move = (json["gestes"] as? Fields)?[move] as? Fields ?? [:]
        let p = place.photo, g = place.little ?? CGRect(x: p.midX, y: p.midY, width: 0, height: 0)
        v = ["L": screen.width, "H": screen.height, "haut": top, "px": p.midX, "py": p.midY, "pw": p.width, "ph": p.height, "gs": g.width, "gx": g.midX, "gy": g.midY]
        for rule in json["regles"] as? [Fields] ?? [] {
            let low = rule["min"] as? [Fields], sums = (low ?? rule["max"] as? [Fields] ?? []).map(sum)
            var value = (low == nil ? sums.max() : sums.min()) ?? 0
            if let roof = rule["plafond"] as? Fields { value = min(value, sum(roof)) }
            v[rule["nom"] as? String ?? ""] = value
        }
        // Où le petit grain sort de derrière la photo : le point de sa trajectoire qui passe sur le bord.
        func inside(_ k: Double) -> Bool {
            let at = path(k), a = -place.tilt * .pi / 180, x = at.x - p.midX, y = at.y - p.midY
            return abs(x * cos(a) - y * sin(a)) < p.width / 2 && abs(x * sin(a) + y * cos(a)) < p.height / 2
        }
        if !inside(0) { var lo = 0.0, hi = 1.0; for _ in 0..<24 { let m = (lo + hi) / 2; if inside(m) { hi = m } else { lo = m } }; recoil = hi }
    }

    // MARK: Lire

    func fields(_ keys: String...) -> Fields { keys.reduce(json) { $0[$1] as? Fields ?? [:] } }
    func number(_ f: Fields, _ key: String, _ other: Double = 0) -> Double { (f[key] as? NSNumber)?.doubleValue ?? other }
    /// Une place est une somme : `{"S": 0.5, "cte": 3}` vaut 0,5 S + 3.
    func sum(_ any: Any?) -> Double { (any as? Fields ?? [:]).reduce(0) { $0 + ((($1.value as? NSNumber)?.doubleValue) ?? 0) * ($1.key == "cte" ? 1 : v[$1.key] ?? 0) } }
    private typealias Track = [(at: Double, pose: Fields?)]
    private func track(_ any: Any?) -> Track { (any as? [[Any]] ?? []).map { (($0[0] as? NSNumber)?.doubleValue ?? 0, $0[1] as? Fields) } }
    /// La dernière pose atteinte ; ce qu'elle ne dit pas reste celui d'avant. nil : la pièce n'est plus là.
    private func pose(_ track: Track, _ t: Double) -> Fields? {
        var p: Fields?
        for (at, new) in track { if at > t + 1 { break }; p = new.map { (p ?? [:]).merging($0) { $1 } } }
        return p
    }
    private func ease(_ any: Any?, _ x: Double) -> Double {
        let c = (any as? [NSNumber] ?? []).map(\.doubleValue); guard c.count == 4 else { return min(1, max(0, x)) }
        if x <= 0 { return 0 }; if x >= 1 { return 1 }
        var lo = 0.0, hi = 1.0, t = x
        func z(_ p: Double, _ q: Double) -> Double { 3 * (1 - t) * (1 - t) * t * p + 3 * (1 - t) * t * t * q + t * t * t }
        for _ in 0..<24 { if z(c[0], c[2]) < x { lo = t } else { hi = t }; t = (lo + hi) / 2 }
        return z(c[1], c[3])
    }
    private func glide(_ f: Fields, _ t: Double) -> Double { ease(f["courbe"], (t - number(f, "de")) / (number(f, "a") - number(f, "de"))) }
    private func path(_ k: Double) -> CGPoint {
        let from = fields("pistes", "petit", "depuis"), g = CGPoint(x: v["gx"] ?? 0, y: v["gy"] ?? 0)
        return CGPoint(x: g.x + (sum(from["x"]) - g.x) * k, y: g.y + (sum(from["y"]) - g.y) * k)
    }

    // MARK: Les temps, en millisecondes

    private var insert: Double { first ? number(fields("temps", "premiere"), "insere") : 0 }
    var length: Double { number(fields("temps"), "duree") + insert + slower }
    /// La première fois, le relais du grain prend son temps.
    private var relay: Fields { fields("temps", "premiere", "relais") }
    private var slower: Double { first ? number(relay, "plus") : 0 }
    /// L'instant de la partition, au temps de la montre.
    private func beat(_ ms: Double) -> Double {
        let begins = number(fields("temps", "premiere"), "a")
        if !first || ms < begins { return ms }
        if ms < begins + insert { return number(fields("temps"), "tenue") - 1 }
        let t = ms - insert, a = number(relay, "de"), b = number(relay, "a")
        return t <= a ? t : t >= b + slower ? t - slower : a + (t - a) * (b - a) / (b - a + slower)
    }
    var contact: Double { number(fields("temps"), "contact") + insert }
    /// Jusqu'où l'on joue sans la page.
    var hold: Double { number(fields("temps"), "tenue") + insert - 1 }
    var quit: Double { number(fields("temps"), "quitter", 150) }
    var loop: Double { number(fields("attente"), "boucle", 4000) }
    /// Le papier a quitté la barre d'état.
    var clear: Double { stride(from: contact, to: length, by: 8).first { frame($0).top < (v["haut"] ?? 0) } ?? length }
    /// Les dessins à préparer : ceux du début, et ceux du geste.
    var opening: [String] { ["fete3", "lookout"] + (first ? track(json["premiere"]).compactMap { $0.pose?["d"] as? String } : []) }
    var gesture: [String] { [move["grand"]].compactMap { $0 as? String } }

    // MARK: Une image

    /// `wait` : depuis combien de temps on attend la page. `out` : de 0 à 1 quand un toucher coupe la scène ; `edge` monte alors avec.
    func frame(_ ms: Double, wait: Double = 0, out: Double = 0) -> Frame {
        let begins = number(fields("temps", "premiere"), "a"), still = number(fields("temps"), "tenue") - 1
        let t = beat(ms)
        let tracks = fields("pistes"), leave = fields("quitter"), gone = out * sum(leave["monte"])
        var f = Frame()

        let top = tracks["haut"] as? Fields ?? [:], ends = top["bord"] as? [Fields] ?? [[:], [:]], from = sum(ends[0])
        f.top = from + (sum(ends[1]) - from) * glide(top, t) - gone

        let floor = tracks["sol"] as? Fields ?? [:], slide = floor["fluide"] as? Fields ?? [:]
        if let p = pose(track(floor["poses"]), t) {
            f.ground = Paper(x: size.width / 2, y: (v["sol"] ?? 0) + sum(p["y"]) + (glide(slide, t) + out) * sum(slide["y"]), turn: number(fields("papiers", "sol"), "pente") + number(p, "r"))
        }
        let flight = tracks["envol"] as? Fields ?? [:]
        for (n, band) in (fields("papiers")["bandes"] as? [Fields] ?? []).prefix(2).enumerated() {
            guard let p = pose(track(tracks["bande\(n + 1)"]), t) else { continue }
            f.strips[n] = Paper(x: size.width / 2 + sum(p["x"]), y: sum(band["y"]) + sum(p["y"]) + glide(flight, t) * sum(flight["bandes"]) - gone,
                                turn: number(band, "pente") * (v["pente"] ?? 1) + number(p, "r"), size: number(p, "e", 1), shade: number(p, "ombre"))
        }
        if out == 0 { for step in tracks["eclats"] as? [[Any]] ?? [] where (step[0] as? NSNumber)?.doubleValue ?? 0 <= t + 1 { f.sparks = step[1] as? String } }

        var uncovered = out
        let big = tracks["grand"] as? Fields ?? [:], enter = track(big["entree"])
        // Le geste se pose par son centre : il oublie les pieds de la recherche.
        let act: Track = track(big["geste"]).map { at, p in (at, p?.merging(["d": move["grand"] ?? "photo", "pieds": NSNull()]) { $1 }) }
        let all = enter + track(big["coup"]) + act
        var p: Fields?
        if wait > 0 {
            let idle = pose(track(fields("attente")["poses"]), wait.truncatingRemainder(dividingBy: loop)) ?? [:]
            p = (pose(all, still) ?? [:]).merging(idle) { $1 }
        } else if first, ms > begins, ms < begins + insert { p = (pose(enter, still) ?? [:]).merging(pose(track(json["premiere"]), ms) ?? [:]) { $1 } } else { p = pose(all, t) }
        if let p {
            let dives = p["plonge"] as? Bool == true, feet = p["pieds"] as? Fields
            var bean = Bean(art: p["d"] as? String ?? "lookout", x: sum(p["x"]), y: sum(feet ?? p["y"]), onFeet: feet != nil, turn: number(p, "r"), shade: number(p, "ombre"))
            var hides = number(p, "vers"), stays = true // de sa place à sa cachette, derrière la photo : il rapetisse en reculant
            if out > 0 { // il finit d'abord de passer derrière la feuille s'il plongeait déjà
                let part = number(leave["plonge"] as? Fields ?? [:], "part", 1), done = dives ? out / part : out
                if dives { uncovered = max(0, (out - part) / (1 - part)); hides = max(hides, done) } else { bean.y += done * sum(leave["grain"]) }
                stays = done < 1
            }
            if hides > 0, let S = v["S"], let x = v["x2"], let y = v["y2"], let small = v["S2"] { bean.x += (x - bean.x) * hides; bean.y += (y - bean.y) * hides; bean.size += (small / S - 1) * hides }
            f.bean = stays ? bean : nil
        }
        let steps = track((tracks["petit"] as? Fields)?["poses"])
        if out == 0, place.little != nil, var p = pose(steps, t) { // si l'on coupe, la page a déjà rendu le sien
            // Il se pose sur la photo : il l'attend dessous dans la pose où on le verra, et la déchirure lui découvre d'abord les pieds.
            if p["bord"] as? Bool == true, recoil == 0, let next = steps.first(where: { $0.1?["bord"] as? Bool != true })?.1 { p = next }
            let at = path(p["bord"] as? Bool == true ? recoil : 0)
            f.little = Paper(x: at.x, y: at.y - number(p, "sommet") * number(move, "sommet") * (v["gs"] ?? 0), turn: number(p, "r"))
        }
        let leaf = tracks["feuille"] as? Fields ?? [:]
        if let p = pose(track(leaf["poses"]), t) {
            f.sheet = Paper(x: place.photo.midX + sum(p["x"]), y: place.photo.midY + sum(p["y"]), turn: place.tilt + number(p, "r"), size: number(p, "e", 1), shade: number(p, "ombre"))
        }
        let edges = (leaf["bord"] as? [[NSNumber]] ?? []).map { ($0[0].doubleValue, $0[1].doubleValue) }
        f.edge = edges.first?.1 ?? 0
        for (a, b) in zip(edges, edges.dropFirst()) where t >= a.0 { f.edge = t >= b.0 ? b.1 : a.1 + (b.1 - a.1) * (t - a.0) / (b.0 - a.0) }
        if out > 0 { f.edge = max(f.edge, 0) + uncovered * 1.06 }
        return f
    }

    // MARK: Le papier

    /// Un bord déchiré, de x0 à x1 autour de y = 0 : l'encre s'arrête à `ink`, la fibre claire dépasse à `fibre`. La même suite que le site pour le même papier.
    static func torn(_ x0: Double, _ x1: Double, seed: Int, teeth: Double, fibre: Double, down: Bool) -> (ink: [CGPoint], fibre: [CGPoint]) {
        var g = UInt32(seed), a: [CGPoint] = [], b: [CGPoint] = [], w = 0.0, x = x0
        func next() -> Double { g = g &* 1_664_525 &+ 1_013_904_223; return Double(g) / 4_294_967_296 }
        while x <= x1 + 8 {
            w = w * 0.82 + (next() - 0.5) * teeth
            let y = sin(x / 47 + Double(seed)) * 2.2 + w, right = x + next() * 2
            a.append(CGPoint(x: x, y: y)); b.append(CGPoint(x: right, y: y + (down ? 1 : -1) * (1.2 + next() * fibre)))
            x += 4 + next() * 6
        }
        return (a, b)
    }
    /// Un tracé du logo : des commandes absolues, sans abréviation.
    static func path(_ d: String) -> CGPath {
        let path = CGMutablePath(), scan = Scanner(string: d); scan.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n")
        var verb: Character = "M"
        func n() -> CGFloat { CGFloat(scan.scanDouble() ?? 0) }
        func p() -> CGPoint { let x = n(); return CGPoint(x: x, y: n()) }
        while !scan.isAtEnd {
            let was = scan.currentIndex
            if let c = scan.scanCharacters(from: .uppercaseLetters)?.first { verb = c }
            switch verb {
            case "M": path.move(to: p()); verb = "L"
            case "L": path.addLine(to: p())
            case "H": path.addLine(to: CGPoint(x: n(), y: path.currentPoint.y))
            case "V": path.addLine(to: CGPoint(x: path.currentPoint.x, y: n()))
            case "C": let a = p(), b = p(); path.addCurve(to: p(), control1: a, control2: b)
            case "Q": let a = p(); path.addQuadCurve(to: p(), control: a)
            default: path.closeSubpath()
            }
            if scan.currentIndex == was { break } // un signe inconnu : on s'arrête là
        }
        return path
    }
}
