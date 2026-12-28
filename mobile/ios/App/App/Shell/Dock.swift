import SwiftUI

/// L'état de la barre basse : repliée en grain ou ouverte, effacée pendant une saisie, un message bref au-dessus. À part du routeur : le repli
/// change souvent, et ne doit réévaluer que la barre. Les seuils sont ceux du site (Grain, CafeGuide.swift).
@MainActor
final class Dock: ObservableObject {
    @Published private(set) var collapsed = false
    /// Une saisie est en cours (clavier levé) : rien ne se replie, et la barre s'efface.
    @Published var typing = false
    @Published private(set) var notice: String?
    private var grain = Grain()

    func scrolled(to y: Double, end: Double) {
        grain.scrolled(to: y, end: end, held: typing || UIAccessibility.isVoiceOverRunning) // VoiceOver garde ses onglets sous le doigt
        if grain.collapsed != collapsed { collapsed = grain.collapsed }
    }
    func open() { grain.open(); if collapsed { collapsed = false } }

    /// Dit à l'écran et à VoiceOver.
    func say(_ text: String) {
        notice = text
        UIAccessibility.post(notification: .announcement, argument: text)
        Task { try? await Task.sleep(nanoseconds: UInt64(DesignTokens.tNotice * 1e9)); if notice == text { notice = nil } }
    }
}
