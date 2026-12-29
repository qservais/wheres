import SwiftUI

/// La surface d'une commande flottante : l'autocollant découpé (`CutSurface`, Ame/Ecrans/Chrome.swift), opaque sur toutes les versions d'iOS.
/// Jamais sur du contenu : photos, listes, tickets et panneaux restent en aplats à bords nets.
extension View {
    /// `tint` nil : papier Crema. Une couleur : la commande se teinte (le grain en Cobalt).
    func commandSurface<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View { cutSurface(shape, fill: tint ?? T.crema) }
}
