import Foundation

// L'intro native lit la partition comme le site : les mêmes places, image par image, que scene.js (fixtures/intro-places.json, faite par intro-places.mjs).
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
                    "grand": f.bean.map { [$0.x, $0.y, $0.turn, $0.shade, $0.size] }, "petit": f.little.map { [$0.x, $0.y, $0.turn] },
                    "feuille": f.sheet.map { [$0.x, $0.y, $0.turn, $0.size, $0.shade] }, "bord": [f.edge]]
                for (piece, mine) in got {
                    let site = want[piece] as? [NSNumber], at = "échec : \(d["geste"]!) à \(want["ms"]!) ms, \(piece), app \(String(describing: mine)) site \(String(describing: site))"
                    precondition((mine == nil) == (site == nil), at)
                    for (a, b) in zip(mine ?? [], site ?? []) { precondition(abs(a - b.doubleValue) < 0.05, at) }
                    seen += 1
                }
                precondition(f.bean?.art == want["dessin"] as? String, "échec : dessin à \(want["ms"]!) ms")
                precondition(f.sparks == want["eclats"] as? String, "échec : éclats à \(want["ms"]!) ms")
            }
        }
        let edge = IntroScore.torn(-40, 100, seed: 23, teeth: 3.4, fibre: 8, down: true)
        precondition(edge.ink.count == edge.fibre.count && zip(edge.ink, edge.ink.dropFirst()).allSatisfy { $0.x < $1.x })
        let box = IntroScore.path("M240 110.7H307Q316 110.7 316.8 120L321 132V216H240Z").boundingBox
        precondition(box == CGRect(x: 240, y: 110.7, width: 81, height: 216 - 110.7), "échec : tracé \(box)")
        precondition(seen > 500); print("intro : \(seen) places identiques au site")
    }
}
