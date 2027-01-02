import SwiftUI

/// Une action d'un écran de décision, telle que la barre la dessine (DockActions, Design/Controls.swift).
struct DockAction: Identifiable, Equatable {
    let title: String
    var main = false
    var busy = false
    /// Une suppression ou un refus : Tomate foncé.
    var danger = false
    var enabled = true
    /// Ce que dit VoiceOver quand le titre ne suffit pas.
    var spoken: String?
    /// Plusieurs issues derrière un seul bouton : un menu, et `act` ne sert pas.
    var choices: [DockAction] = []
    var act: () -> Void = {}
    var id: String { title }
    /// Ce qui se voit : deux actions de même visage ne redessinent pas la barre.
    static func == (a: DockAction, b: DockAction) -> Bool {
        a.title == b.title && a.main == b.main && a.busy == b.busy && a.danger == b.danger && a.enabled == b.enabled && a.spoken == b.spoken && a.choices == b.choices
    }
}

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
    /// Le téléphone a un réseau (AppRouter.watchNetwork).
    @Published var online = true
    private var grain = Grain()
    /// Ce dont le grain replié monte pour ne couvrir aucune commande à l'arrêt.
    @Published private(set) var aside: CGFloat = 0
    private var settling: Task<Void, Never>?

    /// Très grand texte : la navigation a sa bande de papier sous le contenu, qui s'arrête au-dessus d'elle (DockRoom). Se replier ne rendrait aucune
    /// place à la lecture : la barre reste ouverte, avec ses noms. C'est la barre qui le dit, à l'affichage et quand le réglage change.
    @Published private(set) var apart = false
    func set(apart on: Bool) {
        guard apart != on else { return }
        apart = on
        if on { open() }
    }

    func scrolled(to y: Double, end: Double) {
        // VoiceOver garde ses onglets sous le doigt ; une décision reste atteignable ; en très grand texte, rien à gagner.
        grain.scrolled(to: y, end: end, held: typing || apart || UIAccessibility.isVoiceOverRunning || !actions(for: AppRouter.shared.nav.tab).isEmpty)
        if grain.collapsed != collapsed { collapsed = grain.collapsed }
        settle()
    }
    func open() { grain.open(); if collapsed { collapsed = false }; settle() }
    /// La page s'est arrêtée : le grain se range hors des commandes. Rouverte, la barre reprend sa place tout de suite.
    private func settle() {
        settling?.cancel()
        guard collapsed else { if aside != 0 { aside = 0 }; return }
        settling = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 160_000_000)
            // shortcut: une seule revérification, à relancer sur la hauteur de la page si une photo arrive encore plus tard
            for again in [true, false] { // une fois posé, on revérifie : une photo ou un texte arrivé entre-temps a pu glisser une commande dessous
                guard !Task.isCancelled, let self, self.collapsed, let screen = Self.screen else { return }
                let up = DockMetrics(screen: screen.width, home: Self.safeBottom > 0).aside(in: screen, commands: GrainAside.frames(on: AppRouter.shared.nav.tab), now: self.aside)
                if up != self.aside { self.aside = up }
                if again { try? await Task.sleep(nanoseconds: 700_000_000) }
            }
        }
    }
    /// L'écran où la barre se dessine. En debug, celui que la coque a rapetissé (`-WCWidth`, `-WCHeight`) : le grain y cherchait sa place dans l'écran du simulateur.
    private static var screen: CGRect? {
        guard let whole = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.bounds else { return nil }
        #if DEBUG
        let width = min(whole.width, ShellView.asked("WCWidth"))
        return CGRect(x: whole.midX - width / 2, y: 0, width: width, height: min(whole.height, ShellView.asked("WCHeight")))
        #else
        return whole
        #endif
    }
    #if DEBUG
    func fold() { if !apart { collapsed = true; settle() } } // pilote : replier où que l'on soit, même en plein mouvement
    #endif

    // MARK: Les actions d'un écran, à la place des onglets

    /// La barre dessine-t-elle `actions(for:)` ? Faux : chaque écran garde sa capsule d'actions, posée au-dessus de la barre. Un seul endroit à changer,
    /// quand DockBar sait le faire ; c'est aussi le repli si les onglets doivent rester visibles.
    static var takesActions = true
    @Published private var seats = Seats<AppTab, [DockAction]>()
    func actions(for tab: AppTab) -> [DockAction] { seats.top(tab) ?? [] }
    func set(_ actions: [DockAction], for tab: AppTab, id: AnyHashable) {
        guard !actions.isEmpty else { return clear(for: tab, id: id) }
        let first = self.actions(for: tab).isEmpty
        seats.set(actions, tab, id)
        if first, tab == AppRouter.shared.nav.tab { open() } // arrivées pendant la lecture, elles ne restent pas cachées dans le grain
    }
    func clear(for tab: AppTab, id: AnyHashable) { seats.clear(tab, id) }

    /// La zone de l'indicateur d'accueil ; zéro sur un iPhone à bouton. À lire à l'apparition : interrogée pendant le rendu, la fenêtre fige la barre.
    static var safeBottom: CGFloat {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "WCHeight") != nil { return 0 }
        #endif
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.bottom ?? 0
    }

    /// Les écrans affichés qui portent leur action en bas (ActionFooter), par onglet.
    @Published private var feet = Feet()
    /// Ce qu'il prend au-dessus de la barre ou du clavier : un message bref se pose plus haut.
    func footing(_ tab: AppTab) -> CGFloat { feet.height(tab) }
    func foot(_ tab: AppTab?, _ id: UUID, _ height: CGFloat) { if let tab, feet.height(id, tab) != height { feet.set(id, tab, height) } }

    func keyboard(up: Bool, inSheet: Bool) { if typing != up { typing = up }; if lifted != (up && !inSheet) { lifted = up && !inSheet } }

    /// Dit à l'écran et à VoiceOver.
    func say(_ text: String) {
        notice = text
        UIAccessibility.post(notification: .announcement, argument: text)
        Task { try? await Task.sleep(nanoseconds: UInt64(DesignTokens.tNotice * 1e9)); if notice == text { notice = nil } }
    }
}
