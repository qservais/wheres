import SwiftUI
import UIKit

// Les dessins de la maison qui ne sont ni une pose du grain (GrainPose) ni un picto (KitIcon). Pris tels quels dans public/brand, rangés dans Assets.xcassets/Ame.
// Le code nomme un dessin ici, jamais par une chaîne : un nom faux ne compile pas.

/// Valeur : le nom de l'image dans le catalogue.
enum AmeArt: String, CaseIterable, Identifiable {
    // Marque : vectoriels, nets à toute taille.
    /// Le « W? » Crema des couvertures : à poser sur un aplat.
    case wQuestion = "WQuestion"
    /// « WHERE'S COFFEE? » dessiné, sur une ligne, en Cobalt (logo-horizontal.svg, 720 × 120).
    case enseigne = "Enseigne"
    case badgeNew = "BadgeNew", badgeInstitution = "BadgeInstitution", badgePopular = "BadgePopular"
    /// Le jeton « ? ». Il ne dit rien d'un sticker secret : ni nombre, ni indice.
    case mystere = "Mystere"
    case tasseCouronnee = "TasseCouronnee"
    /// Le grain découpé à la pancarte « À bientôt ! », penché et lettré dans le dessin : le pied d'une fiche, et là seulement (brand/originaux/2027-01-02-fiche-a-bientot).
    case grainABientot = "GrainABientot"
    // Carte : à leur taille exacte (32 et 62 pt de large, 114 pour les rayons), car MapLibre veut des pixels.
    // La pointe touche le bas de l'image, à 1,3 pt près : ancre `bottom`, sans décalage.
    case pinUnvisited = "PinUnvisited", pinVisited = "PinVisited", pinSelected = "PinSelected"
    /// Les six rayons derrière l'épingle choisie.
    case spark = "Spark"
    // Accueil.
    /// Le plan illustré de Liège, 690 × 559 pt, 14 Mo une fois décodé : le préparer hors du fil principal (`await uiImage?.byPreparingForDisplay()`) et ne le monter que visible.
    /// Il porte ses noms de quartiers : le lire à VoiceOver revient à l'écran.
    case liegeCarte = "LiegeCarte"
    /// « Comment ça marche », pour l'invité, hors ligne compris : 150 pt. Ailleurs, un sticker vient de l'API (`StickerView`).
    case stickerPepites = "Sticker-22-pepites", stickerTamponne = "Sticker-12-tamponne", stickerFirstSip = "Sticker-01-first-sip"
    // Photo : les replis du site, 480 × 184. Pour un cadre debout, `PhotoFallback` les recompose.
    case repliPraline = "RepliPraline", repliCrema = "RepliCrema"

    var id: String { rawValue }

    /// Muette pour VoiceOver. Pour la cadrer : `.resizable().scaledToFit()`.
    var image: Image { Image(decorative: rawValue) }
    /// Pour MapLibre et les dessins hors écran. Nil seulement si le catalogue a perdu l'image.
    var uiImage: UIImage? { UIImage(named: rawValue) }

    /// Le badge d'une distinction.
    static func badge(_ mark: PhotoMark) -> AmeArt {
        switch mark {
        case .new: .badgeNew
        case .institution: .badgeInstitution
        case .popular: .badgePopular
        }
    }
}
