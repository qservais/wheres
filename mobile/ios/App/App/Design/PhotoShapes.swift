import Foundation

// Le format des photos : le cadre se choisit avant l'image, et ne change plus sous le doigt. Aucune interface ici (mobile/ios/tests/photo-test.swift).

/// Le format réel (largeur / hauteur) de chaque photo déjà décodée. L'API ne le donne pas : `RemoteImage` le note, le téléphone le garde.
enum PhotoShapes {
    /// Le cadre d'une photo dont on ne sait rien : 27 des 38 photos du guide sont debout.
    static let portrait: CGFloat = 4 / 5
    /// Les bornes d'un cadre public. `duo` : le plus large quand deux photos se partagent la ligne.
    static let narrowest: CGFloat = 0.72, widest: CGFloat = 1.34, duo: CGFloat = 1.05

    private static let book = PhotoShapeBook(file: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("photo-shapes.json"))

    /// Le format retenu, ou nil. Il peut arriver pendant qu'un écran est affiché : une mise en page lit `frame(for:)`, ou le lit une seule fois.
    static func ratio(for url: URL) -> CGFloat? { book.ratio(for: url) }
    static func note(_ size: CGSize, for url: URL) { book.note(size, for: url) }

    /// Le cadre d'un format : 4:5 s'il est inconnu, sinon le sien, borné.
    static func frame(_ ratio: CGFloat?, widest: CGFloat = widest) -> CGFloat {
        guard let ratio, ratio.isFinite, ratio > 0 else { return portrait }
        return min(max(ratio, narrowest), widest)
    }
    /// Le cadre de cette photo, le même au catalogue, à la Carte et sur la fiche. La première réponse vaut jusqu'à `rearrange()`.
    static func frame(for url: URL?, widest: CGFloat = widest) -> CGFloat { frame(url.flatMap(book.settled), widest: widest) }
    /// La liste se range à nouveau (ouverture, tri, filtre) : les formats appris depuis peuvent servir.
    static func rearrange() { book.rearrange() }
}

/// Le carnet lui-même. Appelé du fil principal comme des chargements : un verrou, et l'écriture du fichier à part.
final class PhotoShapeBook: @unchecked Sendable {
    private let file: URL?
    private let lock = NSLock()
    private let disk = DispatchQueue(label: "coffee.wheres.photo-shapes", qos: .utility)
    private var known: [String: Double]
    /// Ce qui a déjà été répondu, inconnu compris (NaN).
    private var told: [String: CGFloat] = [:]
    /// La clé d'une adresse, calculée une fois : une carte la redemande à chaque dessin.
    private var keys: [URL: String] = [:]
    private var writing = false

    init(file: URL?) {
        self.file = file
        let kept = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]
        known = kept.filter { $0.value.isFinite && $0.value > 0 }
    }

    /// La même photo en 320, 640 ou 1080 px (`1.w320.webp`) n'a qu'un format. `?v=` reste : une photo remplacée est une autre photo.
    static func key(_ url: URL) -> String {
        let path = url.path.replacingOccurrences(of: #"\.w\d+(?=\.[A-Za-z]+$)"#, with: "", options: .regularExpression)
        return url.query.map { "\(path)?\($0)" } ?? path
    }

    func ratio(for url: URL) -> CGFloat? { lock.withLock { known[key(of: url)].map { CGFloat($0) } } }

    func settled(_ url: URL) -> CGFloat? {
        lock.withLock {
            let key = key(of: url), answer = told[key] ?? known[key].map { CGFloat($0) } ?? .nan
            told[key] = answer
            return answer.isNaN ? nil : answer
        }
    }

    /// Verrou tenu.
    private func key(of url: URL) -> String {
        if let key = keys[url] { return key }
        let key = Self.key(url)
        keys[url] = key
        return key
    }

    func rearrange() { lock.withLock { told = [:] } }

    func note(_ size: CGSize, for url: URL) {
        let ratio = Double(size.width / size.height), key = Self.key(url)
        guard size.width > 0, size.height > 0, ratio.isFinite else { return }
        let write: Bool = lock.withLock {
            if let old = known[key], abs(old - ratio) < 0.01 { return false } // une vignette arrondit ses côtés
            if known.count >= 2000 { known = [:]; keys = [:] } // un cache : il se refait
            known[key] = ratio
            defer { writing = true }
            return !writing && file != nil
        }
        if write { disk.asyncAfter(deadline: .now() + 1) { [self] in save() } } // une page de photos, une écriture
    }

    func save() {
        let copy = lock.withLock { writing = false; return known }
        guard let file, let data = try? JSONEncoder().encode(copy) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

/// Où tombe la photo dans son cadre. Même règle que `object-position` sur le site (focus, src/domain/cafes.ts) : à 0,85, le point situé à 85 % de
/// la photo se pose à 85 % du cadre. L'API ne donne pas ce point : sans lui, on centre, et c'est le format du cadre qui protège le sujet.
enum PhotoCrop {
    static func rect(image: CGSize, in frame: CGSize, focus: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CGRect {
        guard image.width > 0, image.height > 0 else { return CGRect(origin: .zero, size: frame) }
        let k = max(frame.width / image.width, frame.height / image.height)
        let size = CGSize(width: image.width * k, height: image.height * k)
        return CGRect(origin: CGPoint(x: (frame.width - size.width) * focus.x, y: (frame.height - size.height) * focus.y), size: size)
    }
}
