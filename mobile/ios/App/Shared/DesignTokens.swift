import SwiftUI

// Provisoire : ce fichier sera remplacé par la sortie générée depuis la source commune des valeurs de design (issue 219).
// Mêmes noms que cette sortie, valeurs de src/styles/tokens.css. Ce qui n'y est pas annoncé vit dans NativeKit.swift.
enum DesignTokens {
    static let crema = Color(red: 0xF5 / 255, green: 0xED / 255, blue: 0xDA / 255)
    static let cobalt = Color(red: 0x20 / 255, green: 0x44 / 255, blue: 0xB8 / 255)
    static let miel = Color(red: 0xF5 / 255, green: 0xC2 / 255, blue: 0x32 / 255)
    static let tomate = Color(red: 0xEC / 255, green: 0x4C / 255, blue: 0x2F / 255)
    static let espresso = Color(red: 0x1B / 255, green: 0x17 / 255, blue: 0x14 / 255)
    /// --action-h : hauteur d'une action en pilule.
    static let actionH: CGFloat = 54
    /// --row-h : hauteur d'une ligne tactile.
    static let rowH: CGFloat = 56
    /// --tap : cible tactile et pilule compacte.
    static let tap: CGFloat = 44
    /// --s-4 : marge de page.
    static let s4: CGFloat = 16
    /// --fs-md : texte courant.
    static let fsMd: CGFloat = 17
}
