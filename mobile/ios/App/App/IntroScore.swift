import CoreGraphics
import Foundation

/// La partition de l'introduction, commune au site et à l'app : `public/motion/intro/poses.json`, lue telle quelle. Aucun temps, aucune place ici.
/// Même lecture que le site (`src/scripts/intro-scene.ts`), comparée dans `ios/tests/intro-test.swift`.
struct IntroScore {
    typealias Fields = [String: Any]
    /// Ce que la page montre : la photo (droite), son angle, et le petit grain. Sans grain, `little` est nil.
    struct Place: Equatable { var photo: CGRect, tilt: Double, little: CGRect? }

    struct Paper: Equatable { var x = 0.0, y = 0.0, turn = 0.0, size = 1.0, shade = 0.0 }
    /// Le grain, et l'instant de son geste. `x`, `y` : ses pieds. `side` : la taille de son dessin. `stretch` : sa hauteur, autour des pieds (sa largeur : l'inverse).
    struct Bean: Equatable { var move: String, at: Double, x: Double, y: Double, side: Double, turn = 0.0, stretch = 1.0, shade = 0.0
        /// Il ne touche plus le sol : le trait de sol n'est pas dessiné.
        var flies = false
        /// Ses gants à plat sur la feuille, au même instant : dessinés devant elle, sans papier autour. nil : ils n'y sont pas.
        var gloves: String?
        /// Tourné vers la photo, quand elle est à côté de lui.
        var flipped = false
        /// D'une place à l'autre, sans à-coup : `k` de 0 (`old`) à 1 (la sienne).
        func coming(from old: Bean?, _ k: Double) -> Bean {
            guard let old else { return self }
            let e = k * k * (3 - 2 * k); var b = self
            b.x = old.x + (x - old.x) * e; b.y = old.y + (y - old.y) * e; b.side = old.side + (side - old.side) * e
            return b
        }
        /// Du dessin (`box` de côté, les pieds à `foot`) à l'écran.
        func place(box: Double, foot: Double) -> CGAffineTransform {
            CGAffineTransform(translationX: x, y: y).rotated(by: turn * .pi / 180).scaledBy(x: (flipped ? -side : side) / box / stretch, y: side / box * stretch).translatedBy(x: -box / 2, y: -foot)
        }
    }
    /// Tout ce qu'on voit à un instant ; nil : la pièce n'est pas là.
    struct Frame: Equatable {
        var top = 0.0, ground: Paper?, strips: [Paper?] = [nil, nil], sparks: String?
        var bean: Bean?, sheet: Paper?, edge = 0.0
    }

    let json: Fields, first: Bool, move: String, size: CGSize, place: Place
    private let act: [GrainCurve.Key], jump: Double
    private var big: Flow = [:], small: Flow = [:], hello: Flow = [:]
    /// L'instant du geste : il salue, il enchaîne sur le même dessin, il colle la une.
    private var hail: [GrainCurve.Key] = [], joins: [GrainCurve.Key] = [], glues: [GrainCurve.Key] = []
    private(set) var v: [String: Double] = [:]
    /// Points d'écran par point.
    var pixel = 3.0
    /// Où il part derrière la photo, de sa place (0) à sa cachette (1).
    private var recoil = 0.0
    /// L'instant où le petit se pose.
    private var lands = 0.0
    /// Le grain est à côté de la photo : elle ne peut pas couvrir son visage.
    private var beside = false

    init(_ json: Fields, first: Bool, move: String, screen: CGSize, top: Double, place: Place) {
        self.json = json; self.first = first; size = screen; self.place = place
        let gesture = (json["gestes"] as? Fields)?[move] as? Fields ?? [:]
        self.move = move; act = Self.keys(gesture["temps"]); jump = (gesture["sommet"] as? NSNumber)?.doubleValue ?? 0
        let p = place.photo, g = place.little ?? CGRect(x: p.midX, y: p.midY, width: 0, height: 0)
        v = ["L": screen.width, "H": screen.height, "haut": top, "px": p.midX, "py": p.midY, "pw": p.width, "ph": p.height, "gs": g.width, "gx": g.midX, "gy": g.midY]
        func work(_ rules: Any?) { for rule in rules as? [Fields] ?? [] {
            let low = rule["min"] as? [Fields], sums = (low ?? rule["max"] as? [Fields] ?? []).map(sum)
            var value = (low == nil ? sums.max() : sums.min()) ?? 0
            if let roof = rule["plafond"] as? Fields { value = min(value, sum(roof)) }
            v[rule["nom"] as? String ?? ""] = value
        } }
        work(json["regles"])
        let wide = fields("large"); beside = sum(wide["si"]) > 0; if beside { work(wide["regles"]) }
        let tracks = fields("pistes"), opening = fields("premiere")
        big = flow((tracks["grand"] as? Fields)?["poses"]); hello = flow(opening["poses"]); hail = Self.keys(opening["temps"]); joins = Self.keys(opening["suite"]); glues = Self.keys((tracks["grand"] as? Fields)?["temps"])
        // Où le petit grain sort de derrière la photo : le point de sa trajectoire qui passe sur le bord.
        func inside(_ k: Double) -> Bool {
            let at = path(k), a = -place.tilt * .pi / 180, x = at.x - p.midX, y = at.y - p.midY
            return abs(x * cos(a) - y * sin(a)) < p.width / 2 && abs(x * sin(a) + y * cos(a)) < p.height / 2
        }
        let over = inside(0), way = (tracks["petit"] as? Fields)?[over ? "dessus" : "poses"] // il se pose sur la photo : il ressort par le bas de la feuille et remonte avec la déchirure
        small = flow(way); lands = track(way).first { $0.pose?["choc"] != nil }?.at ?? 0
        if !over { var lo = 0.0, hi = 1.0; for _ in 0..<24 { let m = (lo + hi) / 2; if inside(m) { hi = m } else { lo = m } }; recoil = hi }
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
    /// Le grain ne s'arrête pas entre deux poses : chaque grandeur a sa courbe.
    private typealias Flow = [String: [GrainCurve.Key]]
    private static func keys(_ any: Any?) -> [GrainCurve.Key] { (any as? [[NSNumber]] ?? []).map { ($0[0].doubleValue, $0[1].doubleValue, false) } }
    private func flow(_ any: Any?) -> Flow {
        var l: Flow = [:]
        for (at, new) in track(any) { for (key, x) in new ?? [:] where key != "choc" { l[key, default: []].append((at, x is Fields ? sum(x) : (x as? NSNumber)?.doubleValue ?? 0, new?["choc"] != nil)) } }
        return l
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
    /// La première fois, la partition ralentit pendant qu’il se cache.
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
    var loop: Double { number(fields("attente"), "tour", 1500) }
    /// Le papier a quitté la barre d'état.
    var clear: Double { stride(from: contact, to: length, by: 8).first { frame($0).top < (v["haut"] ?? 0) } ?? length }

    // MARK: Une image

    /// `wait` : depuis combien de temps on attend la page. `out` : de 0 à 1 quand un toucher coupe la scène ; `edge` monte alors avec.
    func frame(_ ms: Double, wait: Double = 0, out: Double = 0) -> Frame {
        let t = beat(ms)
        let tracks = fields("pistes"), leave = fields("quitter"), gone = out * sum(leave["monte"])
        var f = Frame()

        let top = tracks["haut"] as? Fields ?? [:], ends = top["bord"] as? [Fields] ?? [[:], [:]], from = sum(ends[0])
        f.top = from + (sum(ends[1]) - from) * glide(top, t) - gone

        let floor = tracks["sol"] as? Fields ?? [:], slide = floor["fluide"] as? Fields ?? [:]
        if let p = pose(track(floor["poses"]), t) {
            f.ground = Paper(x: size.width / 2, y: (v["sol"] ?? 0) + sinks(t) + sum(p["y"]) + (glide(slide, t) + out) * sum(slide["y"]), turn: number(fields("papiers", "sol"), "pente") + number(p, "r"))
        }
        let flight = tracks["envol"] as? Fields ?? [:]
        for (n, band) in (fields("papiers")["bandes"] as? [Fields] ?? []).prefix(2).enumerated() {
            guard let p = pose(track(tracks["bande\(n + 1)"]), t) else { continue }
            f.strips[n] = Paper(x: size.width / 2 + sum(p["x"]), y: sum(band["y"]) + sum(p["y"]) + glide(flight, t) * sum(flight["bandes"]) - gone,
                                turn: number(band, "pente") * (v["pente"] ?? 1) + number(p, "r"), size: number(p, "e", 1), shade: number(p, "ombre"))
        }
        if out == 0 { for step in tracks["eclats"] as? [[Any]] ?? [] where (step[0] as? NSNumber)?.doubleValue ?? 0 <= t + 1 { f.sparks = step[1] as? String } }

        let uncovered: Double
        (f.bean, uncovered) = grain(t, clock: ms, wait: wait, out: out)
        let leaf = tracks["feuille"] as? Fields ?? [:]
        if let p = pose(track(leaf["poses"]), t) {
            var y = sum(p["y"]); let pull = leaf["tire"] as? Fields ?? [:]
            if !beside, t >= number(pull, "de"), t < number(pull, "a") { // la photo descend avec ses mains : jamais sur son visage
                func now(_ key: String, _ other: Double) -> Double { big[key].map { GrainCurve.read($0, t) } ?? other }
                y = min(y, now("pieds", 0) - number(pull, "tete") * (v["S"] ?? 0) * now("e", 1) - place.photo.midY - place.photo.height / 2)
            }
            f.sheet = Paper(x: place.photo.midX + sum(p["x"]), y: place.photo.midY + y, turn: place.tilt + number(p, "r"), size: number(p, "e", 1), shade: number(p, "ombre"))
        }
        let edges = (leaf["bord"] as? [[NSNumber]] ?? []).map { ($0[0].doubleValue, $0[1].doubleValue) }
        f.edge = edges.first?.1 ?? 0
        for (a, b) in zip(edges, edges.dropFirst()) where t >= a.0 { f.edge = t >= b.0 ? b.1 : a.1 + (b.1 - a.1) * (t - a.0) / (b.0 - a.0) }
        if out > 0 { f.edge = max(f.edge, 0) + uncovered * 1.06 }
        return f
    }

    /// La même image pendant qu'il change de place : la vraie photo le veut plus grand, plus petit ou plus loin que la partition d'avant (`was`), et il y va en 100 ms.
    func frame(_ ms: Double, wait: Double = 0, out: Double = 0, from was: IntroScore?, since: Double) -> Frame {
        var f = frame(ms, wait: wait, out: out); let k = max(0, (ms - since) / 100)
        if let was, k < 1 { f.bean = f.bean?.coming(from: was.frame(ms, wait: wait, out: out).bean, k) }
        return f
    }

    /// La photo le pousse vers le bas : le sol cède avec ses pieds, qui ne le quittent pas.
    private func sinks(_ t: Double) -> Double {
        let g = fields("pistes", "grand", "chute")
        return max(0, GrainCurve.read(big["pieds"] ?? [], min(number(g, "a"), max(number(g, "de"), t))) - (v["pieds"] ?? 0))
    }
    /// Une seule image du grain à la fois : le grand jusqu'à sa cachette, le petit ensuite. Et ce que la feuille découvre si l'on coupe.
    private func grain(_ t: Double, clock ms: Double, wait: Double, out: Double) -> (Bean?, Double) {
        let track = fields("pistes", "grand"), opening = fields("temps", "premiere"), drawn = fields("dessins"), box = number(drawn, "case", 256), foot = number(drawn, "pied", 240)
        guard t < number(track, "fin") else { return (out == 0 ? little(t, box: box, foot: foot) : nil, out) }
        guard ms >= big["r"]?.first?.at ?? 0 else { return (nil, out) }
        let greets = first && ms < hello["r"]?.last?.at ?? 0, here = first && ms < number(opening, "a") + insert ? ms - insert : t // le temps du corps, sans la pause des papiers
        func p(_ key: String, _ other: Double = 0) -> Double { (greets ? hello : big)[key].map { GrainCurve.read($0, greets ? ms : here) } ?? other }
        let idle = fields("attente"), breath = wait > 0 ? sin(wait / loop * 2 * .pi) : 0
        let flies = ms < number(track, "touche") || t >= number(track, "part") || out > 0
        let hails = first && ms < number(fields("premiere"), "relais"), joining = first && ms < joins.last?.at ?? 0
        var at = (hails ? GrainCurve.read(hail, ms) : joining ? GrainCurve.read(joins, ms) : GrainCurve.read(glues, here)) + breath * number(idle, "geste")
        var hides = p("vers"), falls = 0.0, uncovered = out // de sa place à sa cachette, derrière la photo : il rapetisse en reculant
        if out > 0 { // il finit d'abord de passer derrière la feuille s'il plongeait déjà
            let leave = fields("quitter"), part = number(leave["plonge"] as? Fields ?? [:], "part", 1), done = hides > 0 ? out / part : out
            if hides > 0 { uncovered = max(0, (out - part) / (1 - part)) }
            if done >= 1 { return (nil, uncovered) }
            if hides > 0 { hides = max(done, hides); at += ((glues.last?.value ?? at) - at) * done } else { falls = done * sum(leave["grain"]) }
        }
        func slide(_ a: Double, _ b: Double) -> Double { a + (b - a) * hides }
        let S = v["S"] ?? 0, S2 = v["S2"] ?? 0
        let cast = beside ? fields("large") : track, gloves = !hails && at < number(track, "lache") ? cast["gants"] as? String : nil
        return (Bean(move: (hails ? fields("premiere") : cast)["geste"] as? String ?? move, at: at, x: slide(p("x"), v["x2"] ?? 0), y: slide(p("pieds"), (v["y2"] ?? 0) + (foot / box - 0.5) * S2) + falls,
                     side: slide(S, S2), turn: p("r"), stretch: p("e", 1) * (1 + breath * number(idle, "e")), shade: p("ombre"), flies: flies, gloves: gloves, flipped: beside && cast["miroir"] as? Bool ?? false), uncovered)
    }
    private func little(_ t: Double, box: Double, foot: Double) -> Bean? {
        guard let g = place.little, t >= small["r"]?.first?.at ?? 0 else { return nil }
        let end = number(fields("temps"), "duree")
        if t >= end - 20 { // la dernière image tombe sur la même grille que celle de la page, qui prend sa place
            func grid(_ x: Double) -> Double { (x * pixel).rounded() / pixel }
            let x = grid(g.minX), side = grid(g.maxX) - x
            return Bean(move: move, at: GrainCurve.read(act, end), x: x + side / 2, y: grid(g.minY) + side * foot / box, side: side)
        }
        func p(_ key: String, _ still: Double = 0) -> Double { small[key].map { GrainCurve.read($0, t) } ?? still }
        let at = path(recoil * p("cache")), side = g.width
        return Bean(move: move, at: GrainCurve.read(act, t), x: at.x, y: at.y + (foot / box - 0.5) * side + (p("bas") - p("sommet") * jump) * side, side: side, turn: p("r"), stretch: p("e", 1), flies: t < lands)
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
            let at = scan.currentIndex
            if let c = scan.scanCharacter(), c.isUppercase { verb = c } else { scan.currentIndex = at } // une à la fois : « ZM » en fait deux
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
