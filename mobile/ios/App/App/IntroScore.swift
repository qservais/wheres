import CoreGraphics
import Foundation

/// Quand l'introduction entre, colle et renonce. La scène se mesure une seule fois, avant que le grain ne soit vu : sol, personnage et feuille gardent leur taille jusqu'au bout.
struct IntroCue {
    enum Step: Equatable { case wait, enter, reveal, leave }
    /// Le guet avant la feuille, puis le temps laissé à la page pour se poser et à sa feuille pour s'imprimer. En secondes.
    let hold: Double, patience: Double
    private(set) var place: IntroScore.Place?
    private var seen: IntroScore.Place?, entered = 0.0

    init(hold: Double, patience: Double) { self.hold = hold; self.patience = patience }

    /// `page` : où la scène finit, nil tant que la page n'est pas dessinée. Rien de connu à temps, ou la page bouge sous la scène : l'Accueil paraît, sans elle.
    mutating func step(_ now: Double, page: IntroScore.Place?, fits: Bool, printed: Bool) -> Step {
        if page != nil, !fits { return .leave }
        if let place {
            guard let page, page.near(place) else { return .leave }
            guard now - entered >= hold - 0.01 else { return .wait }
            return printed ? .reveal : now - entered >= hold + 0.05 ? .leave : .wait
        }
        defer { seen = page }
        if let page, seen == page, hold == 0 ? printed : true { place = page; entered = now; return hold == 0 ? .reveal : .enter } // deux lectures pareilles : la page est posée
        return now >= patience ? .leave : .wait
    }
}

/// La partition de l'introduction, commune au site et à l'app : `public/motion/intro/poses.json`, lue telle quelle. Aucun temps, aucune place ici.
/// Même lecture que le site (`src/scripts/intro-scene.ts`), comparée dans `ios/tests/intro-test.swift`. Deux jeux entiers : la première ouverture, et tous les jours.
/// L'app reste debout sur un iPhone : les règles « large » (la photo loin à droite) ne servent qu'au site.
struct IntroScore {
    typealias Fields = [String: Any]
    /// Ce que la page montre : la photo (droite), son angle, et le petit grain. Sans grain, `little` est nil.
    struct Place: Equatable { var photo: CGRect, tilt: Double, little: CGRect?
        func near(_ o: Place) -> Bool {
            func close(_ a: CGRect, _ b: CGRect) -> Bool { max(abs(a.minX - b.minX), abs(a.minY - b.minY), abs(a.width - b.width), abs(a.height - b.height)) < 1 }
            return close(photo, o.photo) && tilt == o.tilt && (little == nil) == (o.little == nil) && close(little ?? .zero, o.little ?? .zero)
        }
    }

    struct Paper: Equatable { var x = 0.0, y = 0.0, turn = 0.0, size = 1.0, shade = 0.0 }
    /// Le grain, d'un bloc, et l'instant de son geste. `x`, `y` : ses pieds. `side` : la taille de son dessin. `stretch` : sa hauteur, autour des pieds (sa largeur : l'inverse).
    struct Bean: Equatable { var move: String, at: Double, x: Double, y: Double, side: Double, turn = 0.0, stretch = 1.0, shade = 0.0
        /// Il ne touche plus le sol : le trait de sol n'est pas dessiné.
        var flies = false
        /// La feuille passe devant lui, tout entier.
        var behind = false
        /// Le petit grain à côté de la photo : sous le papier Crema et le logo, qui le découvrent en partant.
        var under = false
        /// D'une place à l'autre, sans à-coup : `k` de 0 (`old`) à 1 (la sienne).
        /// Du dessin (`box` de côté, les pieds à `foot`) à l'écran.
        func place(box: Double, foot: Double) -> CGAffineTransform {
            CGAffineTransform(translationX: x, y: y).rotated(by: turn * .pi / 180).scaledBy(x: side / box / stretch, y: side / box * stretch).translatedBy(x: -box / 2, y: -foot)
        }
    }
    /// Tout ce qu'on voit à un instant ; nil : la pièce n'est pas là. `cut` : de 0 à 1,06, la feuille se déchire de bas en haut. `curl` : son coin qui rebique.
    struct Frame: Equatable {
        var top = 0.0, ground: Paper?, strips: [Paper?] = [nil, nil], sparks: String?
        var bean: Bean?, sheet: Paper?, cut = 0.0, curl = 0.0
        /// Le petit grain posé sur la photo ne se voit que sous cette ligne, comptée depuis le milieu de la photo, dans son biais : la déchirure.
        var slit: Double?
    }

    let json: Fields, first: Bool, move: String, size: CGSize, place: Place
    /// La durée de chaque geste (`GrainBook`).
    var lengths: [String: Double] = [:]
    private let game: Fields, gesture: Fields
    private var big: Flow = [:], small: Flow = [:], leaf: Flow = [:]
    private(set) var v: [String: Double] = [:]
    /// Points d'écran par point.
    var pixel = 3.0
    /// Où le petit sort de derrière la photo, encore caché en entier : de sa place (0) à sa cachette (1).
    private var recoil = 1.0
    /// Sa place est sur la photo : il finit de retomber quand la feuille se déchire.
    private var over = false
    /// Le petit paraît, le petit se pose.
    private var leaves = 0.0, lands = 0.0

    init(_ json: Fields, first: Bool, move: String, screen: CGSize, top: Double, place: Place) {
        self.json = json; self.first = first; size = screen; self.place = place; self.move = move
        game = json[first ? "premiere" : "quotidienne"] as? Fields ?? [:]; gesture = (json["gestes"] as? Fields)?[move] as? Fields ?? [:]
        let p = place.photo, g = place.little ?? CGRect(x: p.midX, y: p.midY, width: 0, height: 0)
        v = ["L": screen.width, "H": screen.height, "haut": top, "px": p.midX, "py": p.midY, "pw": p.width, "ph": p.height, "gs": g.width, "gx": g.midX, "gy": g.midY]
        for rule in json["regles"] as? [Fields] ?? [] {
            let low = rule["min"] as? [Fields], sums = (low ?? rule["max"] as? [Fields] ?? []).map(sum)
            var value = (low == nil ? sums.max() : sums.min()) ?? 0
            if let roof = rule["plafond"] as? Fields { value = min(value, sum(roof)) }
            v[rule["nom"] as? String ?? ""] = value
        }
        big = flow(play("grand")["poses"]); leaf = flow(play("feuille")["poses"])
        func inside(_ k: Double, _ room: Double = 0) -> Bool {
            let at = path(k), a = -place.tilt * .pi / 180, x = at.x - p.midX, y = at.y - p.midY
            return abs(x * cos(a) - y * sin(a)) < p.width / 2 && abs(x * sin(a) + y * cos(a)) < p.height / 2 - room
        }
        over = inside(0)
        if !over { recoil = (0...50).map { Double($0) / 50 }.first { inside($0, 0.55 * g.width) } ?? 1 }
        let way = play("petit")[over ? "dessus" : "poses"]
        small = flow(way); leaves = track(way).first?.at ?? 0; lands = track(way).first { $0.pose?["choc"] != nil }?.at ?? 0
    }
    private func play(_ key: String) -> Fields { game[key] as? Fields ?? [:] }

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
    private func read(_ any: Any?, _ t: Double) -> Double { GrainCurve.read(Self.keys(any), t) }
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
    /// De la place du petit grain (0) à sa cachette (1), derrière la photo.
    private func path(_ k: Double) -> CGPoint {
        let g = CGPoint(x: v["gx"] ?? 0, y: v["gy"] ?? 0)
        return CGPoint(x: g.x + ((v["x3"] ?? 0) - g.x) * k, y: g.y + ((v["y3"] ?? 0) - g.y) * k)
    }

    // MARK: Les temps, en millisecondes

    var length: Double { number(game, "duree") }
    /// La photo touche son support.
    var contact: Double { number(game, "contact") }
    /// L'instant où la feuille entre : jusque-là, on joue sans la page.
    var hold: Double { number(game, "tenue") }
    /// Très grand texte : la photo descend trop bas pour que le grain la colle, debout et entier. Pas d'introduction, plutôt qu'un grain minuscule.
    var fits: Bool { (v["S"] ?? 0) >= 120 }
    var quit: Double { number(fields("temps"), "quitter", 150) }
    /// La photo est toute découverte.
    var shown: Double { Self.keys(play("feuille")["coupe"]).last?.at ?? length }
    /// Le papier a quitté la barre d'état.
    var clear: Double { stride(from: contact, to: length, by: 8).first { frame($0).top < (v["haut"] ?? 0) } ?? length }

    // MARK: Une image

    /// `out` : de 0 à 1 quand un toucher coupe la scène ; `cut` monte alors avec.
    func frame(_ t: Double, out: Double = 0) -> Frame {
        var f = Frame()
        func climb(_ g: Fields) -> Double { ease(g["courbe"], (t - number(g, "de")) / (number(g, "a") - number(g, "de"))) + out }
        let high = play("haut"), floor = play("sol"), slide = floor["sort"] as? Fields ?? [:], slope = number(fields("papiers", "sol"), "pente"), sol = v["sol"] ?? 0
        f.top = size.height + 14 + climb(high) * sum(high["monte"])
        if let p = pose(track(floor["poses"]), t) {
            f.ground = Paper(x: size.width / 2, y: sol + sum(p["y"]) + climb(slide) * (size.height - sol + tan(abs(slope) * .pi / 180) * size.width + 24), turn: slope + number(p, "r"))
        }
        // Le logo reste tant que son papier est là : le bord qui monte emporte les deux bandes d'un bloc.
        let bands = (fields("papiers")["bandes"] as? [Fields] ?? []).prefix(2), lifted = bands.last.map { min(0, f.top - (sum($0["y"]) + number($0, "h") * (v["K"] ?? 0) / 2 + 12)) } ?? 0
        for (n, band) in bands.enumerated() {
            guard let p = pose(track(game["bande\(n + 1)"]), t) else { continue }
            f.strips[n] = Paper(x: size.width / 2 + sum(p["x"]), y: sum(band["y"]) + sum(p["y"]) + lifted, turn: number(band, "pente") * (v["pente"] ?? 1) + number(p, "r"), size: number(p, "e", 1), shade: number(p, "ombre"))
        }
        if out == 0 { for step in game["eclats"] as? [[Any]] ?? [] where (step[0] as? NSNumber)?.doubleValue ?? 0 <= t + 1 { f.sparks = step[1] as? String } }

        let uncovered: Double
        (f.bean, uncovered) = grain(t, out: out)
        if t >= leaf["r"]?.first?.at ?? 0 {
            func p(_ key: String, _ other: Double = 0) -> Double { leaf[key].map { GrainCurve.read($0, t) } ?? other }
            f.sheet = Paper(x: place.photo.midX + p("x"), y: place.photo.midY + p("y"), turn: place.tilt + p("r"), size: p("e", 1), shade: p("ombre"))
        }
        // La déchirure ne devance jamais la page qui se découvre : rien de vide sous la photo.
        let free = (place.photo.maxY - f.top) / place.photo.height
        f.cut = min(max(0, read(play("feuille")["coupe"], t)), max(0, free)) + uncovered * 1.06
        if over, out == 0, t >= number(play("grand"), "fin"), f.bean != nil, f.cut < 1 { let beyond = number(fields("papiers", "feuille"), "deborde"); f.slit = place.photo.height / 2 + beyond - f.cut * (place.photo.height + beyond + 6) }
        f.curl = read(play("feuille")["coin"], t)
        return f
    }

    /// Une seule image du grain à la fois : le grand, à sa taille, jusqu'à ce que la feuille le cache en entier ; le petit ensuite. Et ce que la feuille découvre si l'on coupe.
    private func grain(_ t: Double, out: Double) -> (Bean?, Double) {
        let g = play("grand"), drawn = fields("dessins"), box = number(drawn, "case", 256), foot = number(drawn, "pied", 240)
        guard t < number(g, "fin") else { return (out == 0 ? little(t, box: box, foot: foot) : nil, out) }
        guard t >= big["r"]?.first?.at ?? 0 else { return (nil, out) }
        func p(_ key: String, _ other: Double = 0) -> Double { big[key].map { GrainCurve.read($0, t) } ?? other }
        let move = g["geste"] as? String ?? "", behind = t >= number(g, "passe"), leave = fields("quitter")
        var at = t + number(g, "depart"), falls = 0.0, uncovered = out
        if out > 0, behind { // il finit d'abord de se cacher
            let part = number(leave["plonge"] as? Fields ?? [:], "part", 1)
            uncovered = max(0, (out - part) / (1 - part))
            if out >= part { return (nil, uncovered) }
            at += ((lengths[move] ?? at) - at) * min(1, out / part)
        } else { falls = out * sum(leave["grain"]) }
        return (Bean(move: move, at: at, x: p("x"), y: p("pieds") + falls, side: v["S"] ?? 0, turn: p("r"), stretch: p("e", 1), shade: behind ? 0 : p("ombre"),
                     flies: t < number(g, "touche") || t >= number(g, "saute") || out > 0, behind: behind), uncovered)
    }
    private func little(_ t: Double, box: Double, foot: Double) -> Bean? {
        guard let g = place.little, t >= leaves else { return nil }
        let end = length - 20, full = lengths[move] ?? 0, begins = number(gesture, "de")
        if t >= end { // la dernière image tombe sur la même grille que celle de la page, qui prend sa place
            func grid(_ x: Double) -> Double { (x * pixel).rounded() / pixel }
            let x = grid(g.minX), side = grid(g.maxX) - x
            return Bean(move: move, at: full, x: x + side / 2, y: grid(g.minY) + side * foot / box, side: side, behind: true, under: !over)
        }
        func p(_ key: String, _ still: Double = 0) -> Double { small[key].map { GrainCurve.read($0, t) } ?? still }
        let at = path(recoil * p("cache")), side = g.width, act = begins + (full - begins) * read(play("petit")["geste"], (t - leaves) / (end - leaves))
        return Bean(move: move, at: act, x: at.x, y: at.y + (foot / box - 0.5) * side + (over ? p("bas") : -p("sommet") * number(gesture, "sommet")) * side, side: side, turn: p("r"), stretch: p("e", 1), flies: t < lands, behind: true, under: !over)
    }

    /// Le contour de la feuille, autour de son milieu : sa déchirure `line` (`torn`), montée de `cut`, et le coin de droite soulevé de `curl`.
    func outline(_ line: [CGPoint], cut: Double, curl: Double) -> [CGPoint] {
        let w = place.photo.width / 2, h = place.photo.height / 2, over = number(fields("papiers", "feuille"), "deborde"), at = h + over - cut * (2 * h + over + 6), fold = fold(curl)
        return [CGPoint(x: w, y: -h), CGPoint(x: -w, y: -h)] + line.map { p in
            let x = max(-w, min(w, p.x)), y = max(-h, p.y + at)
            return CGPoint(x: x, y: fold > 0.5 && w - x < fold ? min(y, h + over - fold + w - x) : y) // seuls les points sous le pli bougent
        }
    }
    private func fold(_ curl: Double) -> Double { curl * min(60, 0.17 * place.photo.width) }
    /// Le dos du coin, replié, et son ombre. nil : il est à plat.
    func corner(_ curl: Double) -> (back: [CGPoint], shade: [CGPoint])? {
        let fold = fold(curl), w = place.photo.width / 2, low = place.photo.height / 2 + number(fields("papiers", "feuille"), "deborde"); guard fold > 0.5 else { return nil }
        let tip = CGPoint(x: w - fold * 0.8, y: low - fold * 0.8)
        return ([CGPoint(x: w - fold, y: low), CGPoint(x: w, y: low - fold), tip], [CGPoint(x: w - fold - 4, y: low), CGPoint(x: w, y: low - fold - 4), CGPoint(x: tip.x - 11, y: tip.y - 9)])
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
