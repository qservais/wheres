import CoreText
import SwiftUI
import UIKit

// Le kit en SwiftUI (docs/DESIGN-SYSTEM.md). Une seule source pour les valeurs : design/tokens.json, généré dans DesignTokens.
// Ici, on leur donne leur rôle. Une vue ne choisit ni couleur, ni taille de titre, ni durée, ni vibration : elle prend un nom.

extension Color {
    /// 0xRRGGBB, la forme des couleurs de DesignTokens.
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
    /// Une teinte qui se renforce toute seule quand l'iPhone demande « Augmenter le contraste ».
    init(_ usual: UIColor, strong: UIColor) { self.init(uiColor: UIColor { $0.accessibilityContrast == .high ? strong : usual }) }
}

extension UIColor {
    convenience init(hex: UInt32) { self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1) }
}

/// Couleurs, espacements, rayons et hauteurs.
enum T {
    // Couleurs de la maison.
    static let crema = Color(hex: DesignTokens.crema), cobalt = Color(hex: DesignTokens.cobalt), miel = Color(hex: DesignTokens.miel)
    static let tomate = Color(hex: DesignTokens.tomate), praline = Color(hex: DesignTokens.praline), espresso = Color(hex: DesignTokens.espresso)
    /// Les petits textes posés sur Praline.
    static let encrePraline = Color(hex: DesignTokens.encrePraline)
    /// La tomate qui se lit en petit, et l'aplat d'une suppression.
    static let tomateText = Color(hex: DesignTokens.tomateText)
    /// Papier clair des commandes, papier foncé des pistes et des photos qui arrivent.
    static let paperHi = Color(hex: DesignTokens.paperHi), paperLo = Color(hex: DesignTokens.paperLo)
    /// Texte secondaire et filet : pleins Cobalt en contraste accru.
    static let muted = Color(UIColor(hex: DesignTokens.muted), strong: UIColor(hex: DesignTokens.cobalt))
    static let hairline = Color(UIColor(hex: DesignTokens.cobalt).withAlphaComponent(DesignTokens.hairlineAlpha), strong: UIColor(hex: DesignTokens.cobalt))

    // Espacements.
    static let s1 = DesignTokens.s1, s2 = DesignTokens.s2, s3 = DesignTokens.s3, s4 = DesignTokens.s4, s5 = DesignTokens.s5, s6 = DesignTokens.s6
    // Hauteurs et traits. Les commandes sont des pilules (Capsule), le contenu garde ses bords nets : il n'y a pas d'autre rayon.
    static let actionH = DesignTokens.actionH, rowH = DesignTokens.rowH, tap = DesignTokens.tap, stroke = DesignTokens.stroke
    /// Le filet d'une action et d'une pastille ; `stroke` reste celui des capsules découpées.
    static let strokeBold = DesignTokens.strokeBold
    /// La semelle d'une action principale, et la marge claire d'une commande découpée.
    static let sole = DesignTokens.sole, cut = DesignTokens.cut
}

/// Typographie : Bowlby One pour les titres, la police du système pour le texte (styles `.body`, `.headline`, `.subheadline`, `.footnote`).
/// Tout suit la taille de texte de l'iPhone.
extension Font {
    private static let displayName = "BowlbyOne-Regular"
    /// Le titre d'un écran ou d'un café : une affiche.
    static let poster = custom(displayName, size: DesignTokens.fsPoster, relativeTo: .title)
    /// Le nom d'un café en tête de quartier.
    static let lead = custom(displayName, size: DesignTokens.fsLg, relativeTo: .title2)
    /// Une section, et le titre d'une racine dans la barre.
    static let section = custom(displayName, size: DesignTokens.fsSection, relativeTo: .title3)
    /// Le titre compact d'une fiche : la barre du système ne grandit pas avec le texte, son titre non plus.
    static let barTitle = barTitle(1)
    static func barTitle(_ k: CGFloat) -> Font { custom(displayName, fixedSize: DesignTokens.fsBar * k) }
    /// Le titre compact d'un écran qui a défilé.
    static let bar = custom(displayName, size: DesignTokens.fsBar, relativeTo: .headline)

    /// Bowlby One (SIL OFL 1.1, public/fonts/LICENSES.md), le fichier déjà embarqué par le widget. Inscrite à l'exécution : Info.plist reste tel quel.
    static func registerHouse() {
        guard let url = Bundle.main.url(forResource: displayName, withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

extension String {
    /// Bowlby One se compose en capitales, accents compris.
    var poster: String { uppercased(with: Locale(identifier: "fr")) }
}

/// Mouvements : des noms, aucun rebond, sauf le cœur. « Réduire les animations » garde le changement et retire le déplacement.
enum Motion {
    private static func house(_ seconds: Double) -> Animation { let c = DesignTokens.easeOut; return .timingCurve(c.x1, c.y1, c.x2, c.y2, duration: seconds) }
    /// L'appui d'un doigt.
    static let touch = house(DesignTokens.tTouch)
    /// Un état qui change : filtre, message, vue.
    static let change = house(DesignTokens.tChange)
    /// Un tampon ou un sticker qui touche le papier : il tombe, et s'arrête net.
    static let press = Animation.easeIn(duration: DesignTokens.tTouch)
    /// La barre qui devient grain, la pastille qui glisse. Un ressort critique : interrompu, il repart d'où il est, à la vitesse où il est.
    static let morph = Animation.spring(response: DesignTokens.tMorph, dampingFraction: 1)
    /// Le cœur qu'on donne : le seul rebond de la maison (demande #219, point 6).
    static let beat = Animation.spring(response: DesignTokens.tMorph, dampingFraction: 0.5)
}

/// Vibrations : une par signification, et une seule façon de la demander.
@MainActor enum Haptic {
    /// Un choix change (onglet, filtre, vue).
    static func choice() { UISelectionFeedbackGenerator().selectionChanged() }
    /// Une action part (tampon, cœur, signet, itinéraire).
    static func action() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    /// Le serveur a confirmé un gain. Jamais avant sa réponse.
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
