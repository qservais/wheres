import SwiftUI
import UIKit

// Le bouton « Partager » de la maison : la feuille d'iOS, avec un titre et une vignette au lieu d'une adresse nue. Ce qui part ne change pas : le même
// lien, ou le même texte. La vignette sert à la feuille ; dans la conversation, la carte du lien reste celle que le site prépare (og:image).
//   Partager(cafe.url, .cafe(cafe)) { … }
//   Partager(lien, .profil(member.handle)) { … }
//   Partager(texte: text, .bilan("Mon mois en cafés")) { … }

/// Ce que montre la feuille avant l'envoi. Rien ici que le lien ou le texte ne dise déjà.
enum Apercu: Equatable {
    case cafe(nom: String, photo: URL?)
    case profil(String)
    case bilan(String)

    static func cafe(_ cafe: Cafe) -> Apercu { .cafe(nom: cafe.shortName, photo: Site.media(cafe.photo?.thumb ?? cafe.photo?.url)) }

    var titre: String {
        switch self {
        case .cafe(let nom, _): nom
        case .profil(let pseudo): pseudo.isEmpty ? "Un passeport de cafés" : "Le passeport \(Self.elide(pseudo) ? "d’" : "de ")\(pseudo)"
        case .bilan(let titre): titre
        }
    }
    /// « d’Élise », « de Léa ». Devant un h, on n'élide pas : rien ne dit s'il est muet.
    private static func elide(_ nom: String) -> Bool { nom.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).first.map { "aeiou".contains($0) } ?? false }
    var photo: URL? { if case .cafe(_, let photo) = self { photo } else { nil } }

    /// La pose de la maison : toujours là, sans attendre ni réseau.
    var dessin: String { switch self { case .cafe: "Partage-cafe"; case .profil: "Partage-profil"; case .bilan: "Partage-bilan" } }
}

struct Partager<Label: View>: View {
    private enum Envoi { case lien(URL), texte(String) }
    private let envoi: Envoi, apercu: Apercu, label: Label
    @State private var tirage: UIImage?

    init(_ lien: URL, _ apercu: Apercu, @ViewBuilder label: () -> Label) { envoi = .lien(lien); self.apercu = apercu; self.label = label() }
    init(texte: String, _ apercu: Apercu, @ViewBuilder label: () -> Label) { envoi = .texte(texte); self.apercu = apercu; self.label = label() }

    private var preview: SharePreview<Image, Never> { SharePreview(apercu.titre, image: tirage.map { Image(uiImage: $0) } ?? Image(apercu.dessin)) }

    var body: some View {
        Group {
            switch envoi {
            case .lien(let url): ShareLink(item: url, preview: preview) { label }
            case .texte(let texte): ShareLink(item: texte, preview: preview) { label }
            }
        }
        .task(id: apercu.photo) {
            tirage = nil
            guard let url = apercu.photo, let photo = await RemoteImage.load(url), !Task.isCancelled else { return }
            tirage = Self.tirage(photo)
        }
    }

    /// La photo du café en tirage carré : une marge de papier, l'image centrée à bords nets, et le grain dans son coin. Lisible à 60 pt.
    private static func tirage(_ photo: UIImage) -> UIImage {
        let side: CGFloat = 300, frame = CGRect(x: 0, y: 0, width: side, height: side), window = frame.insetBy(dx: 14, dy: 14), disc = CGRect(x: 192, y: 192, width: 96, height: 96)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: frame.size, format: format).image { ctx in
            UIColor(hex: DesignTokens.crema).setFill()
            ctx.fill(frame)
            ctx.cgContext.saveGState()
            ctx.clip(to: window)
            let k = max(window.width / max(photo.size.width, 1), window.height / max(photo.size.height, 1)), size = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            photo.draw(in: CGRect(x: window.midX - size.width / 2, y: window.midY - size.height / 2, width: size.width, height: size.height))
            ctx.cgContext.restoreGState()
            UIColor(hex: DesignTokens.crema).setFill()
            UIBezierPath(ovalIn: disc.insetBy(dx: -8, dy: -8)).fill()
            UIColor(hex: DesignTokens.miel).setFill()
            UIBezierPath(ovalIn: disc).fill()
            UIImage(named: "NavBean")?.withTintColor(UIColor(hex: DesignTokens.cobalt)).draw(in: disc.insetBy(dx: 18, dy: 18))
        }
    }
}
