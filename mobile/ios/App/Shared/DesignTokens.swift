// FICHIER GÉNÉRÉ, ne pas modifier à la main.
// Source : design/tokens.json. Régénérer : node scripts/design-tokens.mjs

import CoreGraphics

enum DesignTokens {
    static let version = 1

    // Couleurs de marque, 0xRRGGBB.
    static let crema: UInt32 = 0xF5EDDA
    static let espresso: UInt32 = 0x1B1714
    static let tomate: UInt32 = 0xEC4C2F
    static let cobalt: UInt32 = 0x2044B8
    static let miel: UInt32 = 0xF5C232
    static let praline: UInt32 = 0xF3A5BC
    static let encrePraline: UInt32 = 0x183893
    static let tomateText: UInt32 = 0xB8381F
    static let paperHi: UInt32 = 0xFFFDF7
    static let muted: UInt32 = 0x4D5A94

    // Rôles.
    static let paper = crema
    static let ink = cobalt
    static let accent = tomate
    static let action = cobalt
    static let cta = miel
    static let focus = cobalt
    static let error = tomate

    // Kit d'interface, en points.
    static let actionH: CGFloat = 54
    static let radiusControl: CGFloat = 999
    static let radiusSeg: CGFloat = 999
    static let iconRow: CGFloat = 24
    static let rowH: CGFloat = 56
    static let tap: CGFloat = 44
    static let tabbarH: CGFloat = 60

    // Espacements, en points.
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 24
    static let s6: CGFloat = 32
    static let s8: CGFloat = 72

    // Tailles de texte de base, en points (à passer par Dynamic Type).
    static let fs2xs: CGFloat = 12
    static let fsXs: CGFloat = 13
    static let fsSm: CGFloat = 15
    static let fsMd: CGFloat = 17
    static let fsLg: CGFloat = 24
    static let fsSub: CGFloat = 28

    // Valeurs dérivées de tokens.css (color-mix, filet).
    static let paperLo: UInt32 = 0xE4DCCA
    static let hairlineAlpha: Double = 0.23

    // Courbe de la maison : cubic-bezier.
    static let easeOut: (x1: Double, y1: Double, x2: Double, y2: Double) = (0.22, 1, 0.36, 1)

    // Propres à l'app iPhone : tailles en points, durées (t…) en secondes.
    static let stroke: CGFloat = 1.5
    static let strokeBold: CGFloat = 2
    static let sole: CGFloat = 3
    static let cut: CGFloat = 3
    static let fieldH: CGFloat = 48
    static let stamp: CGFloat = 56
    static let stampRise: CGFloat = 10
    static let dockRoom: CGFloat = 82
    static let grain: CGFloat = 48
    static let grainFoot: CGFloat = 16
    static let dockMax: CGFloat = 416
    static let dockFoot: CGFloat = 22
    static let dockFootPlain: CGFloat = 12
    static let dockAir: CGFloat = 20
    static let fsPoster: CGFloat = 30
    static let fsSection: CGFloat = 20
    static let fsBar: CGFloat = 16
    static let tTouch: Double = 0.15
    static let tChange: Double = 0.24
    static let tMorph: Double = 0.38
    static let tNotice: Double = 3
}
