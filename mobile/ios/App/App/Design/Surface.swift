import SwiftUI

/// La surface d'une commande flottante : l'autocollant découpé (`CutSurface`, Ame/Ecrans/Chrome.swift), opaque sur toutes les versions d'iOS.
/// Jamais sur du contenu : photos, listes, tickets et panneaux restent en aplats à bords nets.
extension View {
    /// `tint` nil : papier Crema. Une couleur : la commande se teinte (le grain en Cobalt).
    func commandSurface<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View { cutSurface(shape, fill: tint ?? T.crema) }
}

// MARK: En attendant que chaque écran ait son haut maison

// Les écrans qui gardent la barre du système lisent encore ceci : à partir d'iOS 26, elle pose elle-même une matière sous ses boutons.
// À supprimer avec le dernier appel ; un écran passé à `screenTop` n'en a plus besoin.
enum Surface {
    /// Le système ne dessine rien sous les boutons de sa barre : avant iOS 26. `-WCOldBars YES` (debug) force ce rendu sur un simulateur récent.
    static let plain: Bool = {
        if #available(iOS 26.0, *) {
            #if DEBUG
            return UserDefaults.standard.bool(forKey: "WCOldBars")
            #else
            return false
            #endif
        }
        return true
    }()
}

/// Le rond Crema d'un bouton de la barre du système posé sur une photo, là où elle n'en dessine pas.
struct BarDisc: ViewModifier {
    func body(content: Content) -> some View {
        if Surface.plain { content.background(Capsule().fill(T.crema)) } else { content }
    }
}
