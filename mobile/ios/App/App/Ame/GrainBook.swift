import CoreGraphics
import Foundation

/// Les gestes du grain, calculés par le moteur du site (`src/scripts/grain`) et lus tels quels : `design/grain/gestes.json` et `gestes.bin`.
/// Que des formes remplies, trente instants par seconde ; entre deux, les points glissent en ligne droite. Quand une forme en devient une autre (une main
/// se ferme, un bras passe devant), tout le dessin attend l'instant le plus proche : sinon le bras glisse sans sa main. Aucun geste ne s'invente ici.
struct GrainBook: Sendable {
    struct Gesture: Sendable { let length: Double, times: [Double], frames: [[Int]]
        /// Les mêmes instants quand il ne touche plus le sol : sans son trait de sol. nil : ce geste reste posé.
        let air: [[Int]]?
        /// De cet instant au suivant, chaque forme reste la même.
        func slides(_ n: Int) -> Bool { let a = frames[n], b = frames[n + 1]; return a.count == b.count && stride(from: 0, to: a.count, by: 2).allSatisfy { a[$0] == b[$0] } }
    }
    struct Drawing { var shapes: [(path: CGPath, ink: Int)] = [], whole = CGMutablePath() }

    static let shared = Bundle.main.url(forResource: "gestes", withExtension: "json", subdirectory: "grain").flatMap { try? GrainBook(folder: $0.deletingLastPathComponent()) }
    static let side = 256.0

    /// Les couleurs des formes ; le papier découpé et la largeur de son bord.
    let inks: [UInt32], paper: UInt32, border: Double
    let gestures: [String: Gesture]
    private let traces: [(ops: [UInt8], ink: Int)], points: [Int16]

    init(folder: URL) throws {
        struct File: Decodable {
            struct Paper: Decodable { let couleur: String, contour: Double }
            struct Trace: Decodable { let ops: String, couleur: Int }
            struct Geste: Decodable { let duree: Double, instants: [Double], images: [[Int]], enLAir: [[Int]]? }
            let papier: Paper, couleurs: [String], traces: [Trace], gestes: [String: Geste]
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: folder.appendingPathComponent("gestes.json")))
        func hex(_ s: String) -> UInt32 { UInt32(s.dropFirst(), radix: 16) ?? 0 }
        inks = file.couleurs.map(hex); paper = hex(file.papier.couleur); border = file.papier.contour
        traces = file.traces.map { (Array($0.ops.utf8), $0.couleur) }
        gestures = file.gestes.mapValues { Gesture(length: $0.duree, times: $0.instants, frames: $0.images, air: $0.enLAir) }
        points = try Data(contentsOf: folder.appendingPathComponent("gestes.bin")).withUnsafeBytes { $0.bindMemory(to: Int16.self).map(Int16.init(littleEndian:)) }
        // Un dessin qui sort du fichier : pas de grain, plutôt qu'une app qui s'arrête.
        let needs = traces.map { t in t.ops.reduce(0) { $0 + ($1 == UInt8(ascii: "C") ? 6 : $1 == UInt8(ascii: "Z") ? 0 : 2) } }
        for g in gestures.values {
            for list in [g.frames, g.air ?? g.frames] {
                guard list.count == g.times.count, list.allSatisfy({ f in f.count % 2 == 0 && stride(from: 0, to: f.count, by: 2).allSatisfy { traces.indices.contains(f[$0]) && f[$0 + 1] >= 0 && f[$0 + 1] + needs[f[$0]] <= points.count } })
                else { throw CocoaError(.fileReadCorruptFile) }
            }
        }
        guard traces.allSatisfy({ inks.indices.contains($0.ink) }) else { throw CocoaError(.fileReadCorruptFile) }
    }

    /// Le dessin d'un geste à l'instant `ms`, dans un carré de 256 placé par `place`. `whole` : tous ses contours, pour le papier.
    /// `with` : le geste dessiné en même temps que lui, au même instant (ses gants, son corps).
    func drawing(_ name: String, at ms: Double, with other: String? = nil, flies: Bool = false, place: CGAffineTransform = .identity) -> Drawing {
        var out = Drawing()
        guard let g = gestures[name], let last = g.times.indices.last else { return out }
        let t = min(g.length, max(0, ms)), frames = flies ? g.air ?? g.frames : g.frames
        var n = g.times.lastIndex { $0 <= t } ?? 0, share = n < last ? (t - g.times[n]) / (g.times[n + 1] - g.times[n]) : 0
        if n < last, !g.slides(n) || other.flatMap({ gestures[$0] }).map({ $0.times == g.times && !$0.slides(n) }) == true { if share >= 0.5 { n += 1 }; share = 0 }
        let a = frames[n], b = n < last ? frames[n + 1] : a
        for k in stride(from: 0, to: a.count - 1, by: 2) {
            let trace = traces[a[k]], path = CGMutablePath()
            var from = a[k + 1], to = share > 0 ? b[k + 1] : a[k + 1]
            func point() -> CGPoint {
                defer { from += 2; to += 2 }
                func at(_ i: Int) -> Double { let p = Double(points[from + i]); return (p + (Double(points[to + i]) - p) * share) / 64 }
                return CGPoint(x: at(0), y: at(1)).applying(place)
            }
            for op in trace.ops {
                switch op {
                case UInt8(ascii: "M"): path.move(to: point())
                case UInt8(ascii: "L"): path.addLine(to: point())
                case UInt8(ascii: "C"): let p = point(), q = point(); path.addCurve(to: point(), control1: p, control2: q)
                default: path.closeSubpath()
                }
            }
            out.shapes.append((path, trace.ink)); out.whole.addPath(path)
        }
        return out
    }
}

/// La courbe des gestes, la même que `lirePiste` (src/scripts/grain/moteur.ts) : une grandeur passe par chaque clé sans la dépasser.
/// `hard` : elle y arrive vite et s'arrête net.
enum GrainCurve {
    typealias Key = (at: Double, value: Double, hard: Bool)

    static func read(_ l: [Key], _ t: Double) -> Double {
        guard let first = l.first, let end = l.last else { return 0 }
        if l.count == 1 || t <= first.at { return first.value }; if t >= end.at { return end.value }
        let i = l.lastIndex { $0.at <= t } ?? 0
        func wide(_ j: Int) -> Double { l[j + 1].at - l[j].at }
        func slope(_ j: Int) -> Double { (l[j + 1].value - l[j].value) / wide(j) }
        func tangent(_ j: Int, leaving: Bool) -> Double {
            if j == 0 || j == l.count - 1 { return 0 }
            if l[j].hard { return leaving ? 0 : slope(j - 1) * 1.6 }
            let p = slope(j - 1), q = slope(j); if p * q <= 0 { return 0 }
            let a = 2 * wide(j) + wide(j - 1), b = wide(j) + 2 * wide(j - 1)
            return (a + b) / (a / p + b / q)
        }
        let e = wide(i), u = (t - l[i].at) / e, u2 = u * u, u3 = u2 * u
        return (2 * u3 - 3 * u2 + 1) * l[i].value + (u3 - 2 * u2 + u) * e * tangent(i, leaving: true) + (3 * u2 - 2 * u3) * l[i + 1].value + (u3 - u2) * e * tangent(i + 1, leaving: false)
    }
}
