import SwiftUI

/// La surface d'une commande flottante : verre du système à partir d'iOS 26, aplat de la maison avant et avec « Réduire la transparence ».
/// Jamais sur du contenu : photos, listes, tickets et panneaux restent en aplats à bords nets.
struct CommandSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    /// nil : papier clair. Une couleur : la commande se teinte (le grain en Cobalt).
    var tint: Color?
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !opaque, !Surface.plain {
            // Teinté de papier : ce qui passe dessous se devine, les libellés restent lisibles sur une photo comme sur la page.
            content.glassEffect(.regular.tint(tint ?? T.paperHi.opacity(contrast == .increased ? 0.95 : 0.72)).interactive(), in: shape)
        } else {
            content.background(shape.fill(tint ?? T.paperHi)).overlay(shape.strokeBorder(T.cobalt, lineWidth: T.stroke))
        }
    }
}

extension View {
    func commandSurface<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View { modifier(CommandSurface(shape: shape, tint: tint)) }
}

enum Surface {
    /// Le système ne dessine pas de verre : avant iOS 26. `-WCOldBars YES` (debug) force ce rendu pour le voir sur un simulateur récent.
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

/// Le rond Crema d'un bouton de barre posé sur une photo (`.act-round` du site), là où le système n'en dessine pas.
struct BarDisc: ViewModifier {
    func body(content: Content) -> some View {
        if Surface.plain { content.background(Capsule().fill(T.crema)) } else { content }
    }
}
