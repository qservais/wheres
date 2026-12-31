import Foundation

// L'intro native lit la partition comme le site : les mêmes places, image par image, que src/scripts/intro-scene.ts (fixtures/intro-places.json, faite par intro-places.ts).
@main enum IntroTest {
    static func main() throws {
        let args = CommandLine.arguments
        func read(_ path: String) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any] }
        let json = try read(args[1]), cases = try read(args[2])["cas"] as! [[String: Any]]
        var seen = 0
        for one in cases {
            let d = one["donnees"] as! [String: Any], p = d["photo"] as! [String: Any], g = d["grain"] as! [String: Any]
            func n(_ f: [String: Any], _ k: String) -> Double { (f[k] as! NSNumber).doubleValue }
            let box = CGRect(x: n(p, "cx") - n(p, "w") / 2, y: n(p, "cy") - n(p, "h") / 2, width: n(p, "w"), height: n(p, "h"))
            let score = IntroScore(json, first: one["premiere"] as! Bool, move: d["geste"] as! String, screen: CGSize(width: n(d, "largeur"), height: n(d, "hauteur")), top: n(d, "haut"),
                                   place: .init(photo: box, tilt: n(p, "angle"), little: CGRect(x: n(g, "x"), y: n(g, "y"), width: n(g, "taille"), height: n(g, "taille"))))
            for want in one["images"] as! [[String: Any]] {
                let f = score.frame(n(want, "ms"), wait: n(want, "attente"), out: n(want, "sortie"))
                let got: [String: [Double]?] = [
                    "haut": [f.top], "sol": f.ground.map { [$0.x, $0.y, $0.turn] },
                    "bande1": f.strips[0].map { [$0.x, $0.y, $0.turn, $0.size, $0.shade] }, "bande2": f.strips[1].map { [$0.x, $0.y, $0.turn, $0.size, $0.shade] },
                    "grain": f.bean.map { b in [(128.0, 240.0), (128, 0), (256, 240)].flatMap { x, y -> [Double] in let p = CGPoint(x: x, y: y).applying(b.place(box: 256, foot: 240)); return [p.x, p.y] } + [b.shade > 0.2 ? b.shade : 0] },
                    "feuille": f.sheet.map { [$0.x, $0.y, $0.turn, $0.size, $0.shade] }, "bord": [f.edge]]
                for (piece, mine) in got {
                    let site = want[piece] as? [NSNumber], at = "échec : \(d["geste"]!) à \(want["ms"]!) ms, \(piece), app \(String(describing: mine)) site \(String(describing: site))"
                    precondition((mine == nil) == (site == nil), at)
                    for (a, b) in zip(mine ?? [], site ?? []) { precondition(abs(a - b.doubleValue) < 0.05, at) }
                    seen += 1
                }
                let act = want["dessin"] as? [Any]
                precondition(f.bean?.move == act?[0] as? String && abs((f.bean?.at ?? 0) - ((act?[1] as? NSNumber)?.doubleValue ?? 0)) < 0.05 && (f.bean?.flies ?? false) == (act?[2] as? Bool ?? false), "échec : geste à \(want["ms"]!) ms, app \(String(describing: f.bean)) site \(String(describing: act))")
                precondition(f.bean?.gloves == want["gants"] as? String, "échec : gants à \(want["ms"]!) ms, \(String(describing: f.bean?.gloves)) \(String(describing: want["gants"]))")
                precondition(f.sparks == want["eclats"] as? String, "échec : éclats à \(want["ms"]!) ms")
            }
        }
        let edge = IntroScore.torn(-40, 100, seed: 23, teeth: 3.4, fibre: 8, down: true)
        precondition(edge.ink.count == edge.fibre.count && zip(edge.ink, edge.ink.dropFirst()).allSatisfy { $0.x < $1.x })
        let box = IntroScore.path("M240 110.7H307Q316 110.7 316.8 120L321 132V216H240Z").boundingBox
        precondition(box == CGRect(x: 240, y: 110.7, width: 81, height: 216 - 110.7), "échec : tracé \(box)")
        // Les gestes : la dernière image de chacun est le dessin fixe du site, forme par forme.
        let book = try GrainBook(folder: URL(fileURLWithPath: args[3])), stills = URL(fileURLWithPath: args[4])
        precondition(book.gestures.count == 15)
        for (name, gesture) in book.gestures {
            precondition(gesture.times.count == gesture.frames.count && gesture.air.map { $0.count == gesture.times.count } ?? true && zip(gesture.times, gesture.times.dropFirst()).allSatisfy { $0 < $1 } && gesture.times.last == gesture.length, "échec : instants de \(name)")
            // Celui qui colle la une lève les bras bien au-dessus de sa case, et finit hors de vue : pas de dessin fixe.
            let paste = name.hasPrefix("paste"), room = paste ? CGRect(x: -270, y: -270, width: 560, height: 546) : CGRect(x: -20, y: -20, width: 296, height: 296)
            for t in stride(from: 0, through: gesture.length, by: 7) { precondition(room.contains(book.drawing(name, at: t).whole.boundingBoxOfPath), "échec : \(name) sort de sa case à \(t) ms") }
            if paste { continue }
            let svg = try String(contentsOf: stills.appendingPathComponent("\(name).svg"), encoding: .utf8), drawn = book.drawing(name, at: gesture.length).shapes
            let site = svg.components(separatedBy: "<path d=\"").dropFirst().map { IntroScore.path($0.components(separatedBy: "\"")[0]).boundingBoxOfPath }
            precondition(site.count == drawn.count, "échec : \(name), \(drawn.count) formes, \(site.count) sur le site")
            for (a, b) in zip(drawn.map(\.path.boundingBoxOfPath), site) { precondition(abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.maxX - b.maxX) + abs(a.maxY - b.maxY) < 0.5, "échec : \(name), \(a) \(b)") }
        }
        // Une main qui se ferme : le bras et le gant attendent ensemble, aucun ne part seul.
        func same(_ a: GrainBook.Drawing, _ b: GrainBook.Drawing) -> Bool { a.shapes.count == b.shapes.count && zip(a.shapes, b.shapes).allSatisfy { $0.path == $1.path } }
        let hand = book.gestures["paste-hands"]!, closes = hand.times.indices.dropLast().filter { !hand.frames[$0].isEmpty && !hand.frames[$0 + 1].isEmpty && !hand.slides($0) }
        precondition(!closes.isEmpty)
        for n in closes { for (name, other) in [("paste", "paste-hands"), ("paste-hands", "paste")] { for part in [0.2, 0.8] {
            let at = hand.times[n] + (hand.times[n + 1] - hand.times[n]) * part
            precondition(same(book.drawing(name, at: at, with: other), book.drawing(name, at: hand.times[part < 0.5 ? n : n + 1], with: other)), "échec : \(name) glisse seul à \(at) ms")
        } } }
        // Il change de place sans saut, et une coupure part de là où il est.
        func score(_ h: Double) -> IntroScore { IntroScore(json, first: false, move: "photo", screen: CGSize(width: 375, height: 667), top: 20, place: .init(photo: CGRect(x: 14, y: 190, width: 347, height: h), tilt: -1.5, little: nil)) }
        let old = score(220), new = score(330), start = old.hold
        func gap(_ a: IntroScore.Bean?, _ b: IntroScore.Bean?) -> Double { abs(a!.x - b!.x) + abs(a!.y - b!.y) + abs(a!.side - b!.side) }
        precondition(gap(old.frame(start).bean, new.frame(start).bean) > 10 && gap(old.frame(start).bean, new.frame(start, from: old, since: start).bean) < 0.01 && gap(new.frame(start + 100).bean, new.frame(start + 100, from: old, since: start).bean) < 0.01)
        for k in [0.0, 50, 90] { precondition(gap(new.frame(start + k, from: old, since: start).bean, new.frame(start + k, out: 0.001, from: old, since: start).bean) < 1, "échec : coupé à \(k) ms, il saute") }
        precondition(seen > 1500); print("intro : \(seen) places identiques au site, \(book.gestures.count) gestes")
    }
}
