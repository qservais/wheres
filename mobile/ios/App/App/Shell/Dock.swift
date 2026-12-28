import SwiftUI

/// L'état de la barre basse : repliée en grain ou ouverte, effacée pendant une saisie, un message bref au-dessus. À part du routeur : le repli
/// change souvent, et ne doit réévaluer que la barre. Les seuils sont ceux du site (Grain, CafeGuide.swift).
@MainActor
final class Dock: ObservableObject {
    @Published private(set) var collapsed = false
    /// Une saisie est en cours (clavier levé) : rien ne se replie, et la barre s'efface.
    @Published private(set) var typing = false
    /// Le clavier est levé dans l'écran, pas dans une feuille posée dessus : la place de la barre lui revient.
    @Published private(set) var lifted = false
    @Published private(set) var notice: String?
    /// Le même message, au-dessus de la feuille qui fait attendre une demande (HeldNotice).
    @Published private(set) var held: String?
    /// Le téléphone a un réseau (AppRouter.watchNetwork).
    @Published var online = true
    private var grain = Grain()

    func scrolled(to y: Double, end: Double) {
        grain.scrolled(to: y, end: end, held: typing || UIAccessibility.isVoiceOverRunning) // VoiceOver garde ses onglets sous le doigt
        if grain.collapsed != collapsed { collapsed = grain.collapsed }
    }
    func open() { grain.open(); if collapsed { collapsed = false } }
    #if DEBUG
    func fold() { collapsed = true } // pilote : replier où que l'on soit, même en plein mouvement
    #endif

    /// Les écrans affichés qui portent leur action en bas (ActionFooter), par onglet : la coupe est la leur, la tranche n'en trace pas une seconde.
    @Published private var feet = Feet()
    func footed(_ tab: AppTab) -> Bool { feet.on(tab) }
    /// Ce qu'il prend au-dessus de la barre ou du clavier : un message bref se pose plus haut.
    func footing(_ tab: AppTab) -> CGFloat { feet.height(tab) }
    func foot(_ tab: AppTab?, _ id: UUID, _ height: CGFloat) { if let tab, feet.height(id, tab) != height { feet.set(id, tab, height) } }

    func keyboard(up: Bool, inSheet: Bool) { if typing != up { typing = up }; if lifted != (up && !inSheet) { lifted = up && !inSheet } }

    /// Dit à l'écran et à VoiceOver.
    func say(_ text: String) { show(text, \.notice) }
    func hold(_ text: String) { show(text, \.held) }
    private func show(_ text: String, _ place: ReferenceWritableKeyPath<Dock, String?>) {
        self[keyPath: place] = text
        UIAccessibility.post(notification: .announcement, argument: text)
        Task { try? await Task.sleep(nanoseconds: UInt64(DesignTokens.tNotice * 1e9)); if self[keyPath: place] == text { self[keyPath: place] = nil } }
    }
}
