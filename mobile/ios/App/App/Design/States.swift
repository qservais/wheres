import SwiftUI

// Les états d'un écran : vide, chargement, erreur, hors ligne, message bref. Un état dit ce qui se passe et quoi faire (docs/TON.md).

/// Vide ou erreur dans une partie d'écran : un titre, une phrase, une action, et le grain s'il a sa place. C'est `SceneState` sans aplat.
/// `drawing` : les deux dessins d'avant, « Vide » et « Pluie ». Un appel neuf donne une `pose`.
struct StateMessage<Action: View>: View {
    let title: String
    let text: String
    var drawing: String?
    var pose: GrainPose?
    @ViewBuilder var action: Action
    var body: some View {
        SceneNote(title: title, text: text, pose: pose ?? drawing.map { $0 == "Pluie" ? .rain : .empty }) { action }
    }
}

/// Ce qui n'a pas pu être lu. Trois causes, dites juste, jamais « le site » : l'app n'en est pas un.
enum Trouble {
    /// Le téléphone n'a pas de réseau.
    case offline
    /// Il en a un, et rien n'est revenu.
    case silent
    /// La réponse est claire : ce n'est plus là.
    case gone

    /// La cause d'une lecture ratée, selon le réseau du téléphone en ce moment.
    @MainActor static var now: Trouble { AppRouter.shared.dock.online ? .silent : .offline }
    var title: String { switch self { case .offline: "Pas de réseau"; case .silent: "Le service ne répond pas"; case .gone: "Page introuvable" } }
    /// Le titre en plein écran, sa coupe écrite : laissé seul, il isolerait « Le », ou tiendrait en petit sur une ligne.
    var poster: String { switch self { case .offline: "Pas de\nréseau"; case .silent: "Le service\nne répond pas"; case .gone: "Page\nintrouvable" } }
    var text: String {
        switch self {
        case .offline: "Active le Wi-Fi ou les données mobiles, puis réessaie."
        case .silent: "Réessaie dans un moment."
        case .gone: "Elle a changé d’adresse, ou elle n’existe plus."
        }
    }
    /// Son aplat et son grain, en plein écran.
    var tone: Tone { switch self { case .offline: .cobalt; case .silent: .tomate; case .gone: .praline } }
    var pose: GrainPose { switch self { case .offline: .rain; case .silent: .maintenance; case .gone: .empty } }
}

/// Un écran ou une partie qui n'a pas pu être lu : le grain, la cause, une action. Le réseau revient : la cause suit.
struct Unavailable<Action: View>: View {
    /// nil : la lecture a échoué, le réseau du téléphone dit pourquoi.
    var cause: Trouble?
    /// Ce qui reste vrai malgré tout : « Tes bons sont toujours à toi. »
    var kept: String?
    /// Rien d'autre à l'écran : la scène entière, bord à bord, donc hors des marges. Jamais quand un contenu gardé peut se lire.
    var full = false
    @ViewBuilder var action: Action
    @ObservedObject private var dock = AppRouter.shared.dock

    init(cause: Trouble? = nil, kept: String? = nil, full: Bool = false, @ViewBuilder action: () -> Action) {
        self.cause = cause; self.kept = kept; self.full = full; self.action = action()
    }
    var body: some View {
        let why = cause ?? .now, text = [kept, why == .silent && kept != nil ? nil : why.text].compactMap { $0 }.joined(separator: " ") // « Réessaie dans un moment » au-dessus de « Réessayer » : ce qui reste vrai suffit
        SceneState(tone: why.tone, title: full ? why.poster : why.title, text: text, pose: why.pose, compact: !full) { action }
            .environment(\.actTone, full && why == .offline ? .cobalt : .crema)
    }
}
extension Unavailable where Action == RetryButton {
    /// La forme courante : une seule action, « Réessayer », la principale quand la scène est entière.
    init(kept: String? = nil, full: Bool = false, retry: @escaping () -> Void) { self.init(cause: nil, kept: kept, full: full) { RetryButton(main: full, act: retry) } }
}
/// L'aplat sous l'action d'une scène : la cause peut changer, et l'aplat avec elle.
extension EnvironmentValues { @Entry var actTone: Tone = .crema }
struct RetryButton: View {
    var main = false
    /// nil : celui de la scène.
    var tone: Tone?
    let act: () -> Void
    @Environment(\.actTone) private var ground
    var body: some View { Button("Réessayer", action: act).buttonStyle(ActStyle(main: main, on: tone ?? ground)) }
}

/// Chargement d'une page entière. Il n'apparaît qu'après une demi-seconde : en deçà, il ne ferait que clignoter.
/// Le grain passe une fois, au bout de sa traînée, puis il attend. Dans un bouton, l'attente reste une roue.
struct Waiting: View {
    let label: String
    /// Dès l'ouverture : une feuille vide une demi-seconde semble cassée.
    var atOnce = false
    @State private var slow = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack { if slow || atOnce { Trail().transition(still ? .identity : .unveil(.leading)) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel(label)
            .task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if !Task.isCancelled { withAnimation(still ? nil : Motion.unveil) { slow = true } }
            }
    }
    /// Cinq grains semés derrière lui, un pas à gauche, un pas à droite ; moins si la place manque, le marcheur garde sa taille.
    private struct Trail: View {
        var body: some View {
            HStack(alignment: .bottom, spacing: T.s2) {
                ViewThatFits(in: .horizontal) { beans(5); beans(4); beans(3); beans(2) }.foregroundStyle(T.espresso).padding(.bottom, T.s5)
                GrainPlayer(.walk).frame(width: 142).frame(maxHeight: 142)
            }
        }
        private func beans(_ count: Int) -> some View {
            HStack(spacing: T.s5) {
                ForEach(0..<count, id: \.self) { n in
                    Image(decorative: "NavBean").renderingMode(.template).resizable().scaledToFit().frame(width: 22, height: 22)
                        .rotationEffect(.degrees(n.isMultiple(of: 2) ? -20 : 30)).offset(y: n.isMultiple(of: 2) ? 0 : -12)
                }
            }
        }
    }
}

/// Chargement d'une page dont on connaît la forme : la vraie tête, puis des `EmptySlot` et des `EmptyLine` aux vraies places. Rien ne saute ensuite.
/// Un texte posé ici tient sa place en aplat, sans se lire : seul un titre déjà sûr s'écrit, avec `.unredacted()`.
struct PageShape<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) { content }.foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
            .redacted(reason: .placeholder).allowsHitTesting(false)
            .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
}

/// Hors ligne, au-dessus d'un contenu gardé : panneau Miel à bords nets.
struct OfflineBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            KitIcon(.offline, size: 18, relativeTo: .footnote)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt)
        .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel)
        .accessibilityElement(children: .combine)
    }
}

/// Un message bref au-dessus de la barre basse. VoiceOver l'a déjà entendu (AppRouter.say).
struct Notice: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline.bold()).foregroundStyle(T.crema).multilineTextAlignment(.center)
            .padding(.horizontal, T.s4).padding(.vertical, T.s3).background(RoundedRectangle(cornerRadius: T.tap / 2).fill(T.espresso)).padding(.horizontal, T.s4) // une pilule ; sur deux lignes, un bout rond mangerait les lettres
            .accessibilityHidden(true)
    }
}

// MARK: L'erreur d'un formulaire, au champ en cause (`Fault`, Shared/Manage.swift)

extension EnvironmentValues { @Entry var fault: Fault? }
struct FaultMark: ViewModifier {
    let label: String
    @Environment(\.fault) private var fault
    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: T.s2) { content; if let fault, fault.at == label { Problem(text: fault.text) } }.id(label)
    }
}
/// À poser autour d'un défilement : il va au champ en cause. `filled` : ce qui est rempli ; dès qu'il change, l'erreur s'efface. Une règle, ici, pour tous les formulaires.
struct FaultScroll<Filled: Equatable>: ViewModifier {
    @Binding var fault: Fault?
    let filled: Filled
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.environment(\.fault, fault).onChange(of: filled) { _ in fault = nil }
                .onChange(of: fault) { now in if let now { withAnimation(still ? nil : Motion.change) { proxy.scrollTo(now.at ?? FaultEnd.id, anchor: .center) }; announce(now.text) } }
        }
    }
}
/// La phrase qui ne vise aucun champ, en fin de contenu.
struct FaultEnd: View {
    static let id = "fin"
    @Environment(\.fault) private var fault
    var body: some View { if let fault, fault.at == nil { Problem(text: fault.text).id(Self.id) } }
}
