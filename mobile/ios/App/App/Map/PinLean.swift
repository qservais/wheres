import CoreGraphics

/// L'épingle du café choisi quand sa pointe tombe sur le rond « Toi » : son dessin s'écarte, sa coordonnée ne change pas.
/// Un filet la relie à sa vraie place, et le rond reste entier dessous. Sans interface : prouvé dans mobile/ios/tests/carte-epingle-test.swift.
struct PinLean: Equatable {
    /// En deçà, la pointe touche le rond (14 pt de rayon, son bord clair compris) ou s'y colle.
    static let touch: CGFloat = 20
    /// Où la pointe dessinée se pose, depuis ta position : au-dessus du rond, un peu du côté du café.
    static let rest = CGPoint(x: 12, y: -30)
    /// Le déplacement du dessin, depuis l'ancre.
    let shift: CGVector
    /// La pointe dessinée, depuis ta position : l'étiquette « Toi » s'en écarte (MeMark).
    let drawn: CGPoint

    /// `tip` : la vraie pointe de l'épingle, depuis ta position. nil : pas de position, pas de café choisi, ou assez d'air entre les deux.
    init?(tip: CGPoint?) {
        guard let tip, hypot(tip.x, tip.y) < Self.touch else { return nil }
        drawn = CGPoint(x: tip.x < 0 ? -Self.rest.x : Self.rest.x, y: Self.rest.y)
        shift = CGVector(dx: drawn.x - tip.x, dy: drawn.y - tip.y)
    }
}
