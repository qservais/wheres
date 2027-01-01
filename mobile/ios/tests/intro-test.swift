import CoreGraphics
import Foundation

// L'intro native lit la partition comme le site : les mêmes places, image par image, que src/scripts/intro-scene.ts (fixtures/intro-places.json, faite par intro-places.ts).
@main enum IntroTest {
    static func main() throws {
        let args = CommandLine.arguments
        func read(_ path: String) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any] }
        let json = try read(args[1]), file = try read(args[2]), cases = file["cas"] as! [[String: Any]], paper = (json["papiers"] as! [String: Any])["feuille"] as! [String: Any]
        let book = try GrainBook(folder: URL(fileURLWithPath: args[3])), stills = URL(fileURLWithPath: args[4]), lengths = book.gestures.mapValues(\.length)
        for (name, length) in file["gestes"] as! [String: NSNumber] { precondition(lengths[name] == length.doubleValue, "échec : durée de \(name)") }
        var seen = 0
        let none: [Double]? = nil
        for one in cases {
            let d = one["donnees"] as! [String: Any], p = d["photo"] as! [String: Any], g = d["grain"] as! [String: Any]
            func n(_ f: [String: Any], _ k: String) -> Double { (f[k] as! NSNumber).doubleValue }
            let w = n(p, "w"), box = CGRect(x: n(p, "cx") - w / 2, y: n(p, "cy") - n(p, "h") / 2, width: w, height: n(p, "h")), high = n(d, "hauteur")
            var score = IntroScore(json, first: one["premiere"] as! Bool, move: d["geste"] as! String, screen: CGSize(width: n(d, "largeur"), height: high), top: n(d, "haut"),
                                   place: .init(photo: box, tilt: n(p, "angle"), little: CGRect(x: n(g, "x"), y: n(g, "y"), width: n(g, "taille"), height: n(g, "taille"))))
            score.lengths = lengths
            let tear = IntroScore.torn(-w / 2 - 6, w / 2 + 6, seed: Int(n(paper, "graine")), teeth: n(paper, "dents"), fibre: n(paper, "fibre"), down: true), paperEdge = IntroScore.torn(-40, n(d, "largeur") + 40, seed: 23, teeth: 3.4, fibre: 8, down: true).ink.last!.y
            func flat(_ l: [CGPoint]) -> [Double] { l.flatMap { [$0.x, $0.y] } }
            /// Trois points de la pièce, comme le site les note.
            func three(_ p: IntroScore.Paper?) -> [Double]? { p.map { p in let m = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: p.turn * .pi / 180).scaledBy(x: p.size, y: p.size); return flat([(0, 0), (100, 0), (0, 100)].map { CGPoint(x: $0.0, y: $0.1).applying(m) }) } }
            func left(_ p: IntroScore.Paper?) -> [Double]? { three(p).map { l in let k = n(d, "largeur") / 200; return (0..<6).map { l[$0] - (l[2 + $0 % 2] - l[$0 % 2]) * k } } } // noté depuis le bord gauche
            for want in one["images"] as! [[String: Any]] {
                let f = score.frame(n(want, "ms"), out: n(want, "sortie")), shown = f.sheet != nil && f.cut < 1.05
                var got: [String: [Double]?] = [
                    "bande1": left(f.strips[0]), "bande2": left(f.strips[1]),
                    "grain": f.bean.map { b in flat([(128.0, 240.0), (128, 0), (256, 240)].map { CGPoint(x: $0.0, y: $0.1).applying(b.place(box: 256, foot: 240)) }) + [b.shade > 0.2 ? b.shade : 0] },
                    "feuille": shown ? three(f.sheet) : none, "contour": shown ? flat(score.outline(tear.ink, cut: f.cut, curl: f.curl)) : none, "coin": shown ? score.corner(f.curl).map { flat($0.back) } : none]
                if f.slit != nil || want["fente"] != nil { got["fente"] = f.slit.flatMap { y in let m = CGAffineTransform(translationX: box.midX, y: box.midY).rotated(by: n(p, "angle") * .pi / 180); return flat([0.0, 100, 0].enumerated().map { CGPoint(x: $0.element, y: y + ($0.offset == 2 ? 100 : 0)).applying(m) }) } }
                // Hors de l'écran, le site ne dessine plus : ni le papier, ni le sol.
                if want["haut"] != nil { got["haut"] = [f.top + paperEdge] } else { precondition(f.top <= -30, "échec : papier à \(want["ms"]!) ms") }
                if want["sol"] != nil || f.ground == nil { got["sol"] = left(f.ground) } else { precondition(f.ground!.y >= high + 40, "échec : sol à \(want["ms"]!) ms") }
                for (piece, mine) in got {
                    let site = want[piece] as? [NSNumber], at = "échec : \(d["geste"]!) à \(want["ms"]!) ms (sortie \(want["sortie"]!)), \(piece), app \(String(describing: mine?.prefix(8))) site \(String(describing: site?.prefix(8)))"
                    precondition((mine == nil) == (site == nil) && mine?.count == site?.count, at)
                    // Le site pose son atelier sur la grille des pixels ; le grain, lui, garde sa place au centième.
                    for (a, b) in zip(mine ?? [], site ?? []) { precondition(abs(a - b.doubleValue) < 0.05, at) }
                    seen += 1
                }
                let act = want["dessin"] as? [Any]
                precondition(f.bean?.move == act?[0] as? String && abs((f.bean?.at ?? 0) - ((act?[1] as? NSNumber)?.doubleValue ?? 0)) < 0.05 && (f.bean?.flies ?? false) == (act?[2] as? Bool ?? false), "échec : geste à \(want["ms"]!) ms, app \(String(describing: f.bean)) site \(String(describing: act))")
                // Derrière la feuille, ou devant : le même calque des deux côtés.
                if let b = f.bean, shown { precondition(b.behind == (act?[3] as? Bool), "échec : profondeur à \(want["ms"]!) ms") }
                precondition(f.sparks == want["eclats"] as? String, "échec : éclats à \(want["ms"]!) ms")
            }
        }
        let edge = IntroScore.torn(-40, 100, seed: 23, teeth: 3.4, fibre: 8, down: true)
        precondition(edge.ink.count == edge.fibre.count && zip(edge.ink, edge.ink.dropFirst()).allSatisfy { $0.x < $1.x })
        let box = IntroScore.path("M240 110.7H307Q316 110.7 316.8 120L321 132V216H240Z").boundingBox
        precondition(box == CGRect(x: 240, y: 110.7, width: 81, height: 216 - 110.7), "échec : tracé \(box)")
        // Les gestes : la dernière image de chacun est le dessin fixe du site, forme par forme.
        precondition(book.gestures.count == 15)
        for (name, gesture) in book.gestures {
            precondition(gesture.times.count == gesture.frames.count && gesture.air.map { $0.count == gesture.times.count } ?? true && zip(gesture.times, gesture.times.dropFirst()).allSatisfy { $0 < $1 } && gesture.times.last == gesture.length, "échec : instants de \(name)")
            // Celui qui colle la une lève les bras bien au-dessus de sa case, et finit hors de vue : pas de dessin fixe.
            let paste = name.hasPrefix("paste"), room = paste ? CGRect(x: -270, y: -270, width: 560, height: 546) : CGRect(x: -20, y: -20, width: 296, height: 296)
            for t in stride(from: 0, through: gesture.length, by: 7) { precondition(room.contains(book.drawing(name, at: t).whole.boundingBoxOfPath), "échec : \(name) sort de sa case à \(t) ms") }
            // Il saute : sans ses dessins en l'air, ses pieds resteraient collés au sol et ses jambes s'étireraient.
            if paste { precondition(gesture.air != nil, "échec : \(name) saute sans quitter le sol"); continue }
            let svg = try String(contentsOf: stills.appendingPathComponent("\(name).svg"), encoding: .utf8), drawn = book.drawing(name, at: gesture.length).shapes
            let site = svg.components(separatedBy: "<path d=\"").dropFirst().map { IntroScore.path($0.components(separatedBy: "\"")[0]).boundingBoxOfPath }
            precondition(site.count == drawn.count, "échec : \(name), \(drawn.count) formes, \(site.count) sur le site")
            for (a, b) in zip(drawn.map(\.path.boundingBoxOfPath), site) { precondition(abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.maxX - b.maxX) + abs(a.maxY - b.maxY) < 0.5, "échec : \(name), \(a) \(b)") }
        }
        // Entre deux instants qui n'ont pas les mêmes formes (ses pieds quittent le sol), le dessin est l'un des deux : jamais un mélange, qui le noircit.
        for (name, g) in book.gestures { for (list, flies) in [(g.frames, false), (g.air ?? g.frames, true)] { for n in g.times.indices.dropLast() {
            func kinds(_ f: [Int]) -> [Int] { f.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) }
            let a = kinds(list[n]), b = kinds(list[n + 1]), from = g.times[n], long = g.times[n + 1] - from
            if a == b { continue }
            func at(_ share: Double) -> CGPath { book.drawing(name, at: from + long * share, flies: flies).whole }
            precondition(at(0.3) == at(0) && at(0.7) == at(1), "échec : \(name) mélange deux dessins à \(g.times[n]) ms")
        } } }
        // Il change de place sans saut, et une coupure part de là où il est.
        func score(_ h: Double) -> IntroScore { IntroScore(json, first: false, move: "photo", screen: CGSize(width: 375, height: 667), top: 20, place: .init(photo: CGRect(x: 14, y: 190, width: 347, height: h), tilt: -1.5, little: nil)) }
        let old = score(220), new = score(330), start = 300.0
        func gap(_ a: IntroScore.Bean?, _ b: IntroScore.Bean?) -> Double { abs(a!.x - b!.x) + abs(a!.y - b!.y) + abs(a!.side - b!.side) }
        precondition(gap(old.frame(start).bean, new.frame(start).bean) > 10 && gap(old.frame(start).bean, new.frame(start, from: old, since: start).bean) < 0.01 && gap(new.frame(start + 100).bean, new.frame(start + 100, from: old, since: start).bean) < 0.01)
        for k in [0.0, 50, 90] { precondition(gap(new.frame(start + k, from: old, since: start).bean, new.frame(start + k, out: 0.001, from: old, since: start).bean) < 1, "échec : coupé à \(k) ms, il saute") }
        // Tant qu'on le voit en grand, sa taille ne change pas ; le petit ne paraît qu'une fois le grand caché.
        for first in [true, false] { let s = IntroScore(json, first: first, move: "photo", screen: CGSize(width: 390, height: 844), top: 47, place: .init(photo: CGRect(x: 14, y: 216, width: 362, height: 350), tilt: -1.5, little: CGRect(x: 232, y: 470, width: 152, height: 152)))
            let sides = stride(from: 0, to: s.length, by: 4).compactMap { s.frame($0).bean }.map(\.side)
            precondition(Set(sides).count == 2 && s.length <= (first ? 2000 : 1000), "échec : \(Set(sides))") }
        precondition(seen > 1500); print("intro : \(seen) places identiques au site, \(book.gestures.count) gestes")
    }
}
