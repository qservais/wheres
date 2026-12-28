import SwiftUI

// Les états d'un écran : vide, chargement, erreur, hors ligne, message bref. Un état dit ce qui se passe et quoi faire (docs/TON.md).

/// Vide ou erreur : un titre, une phrase, une action. Le dessin est une pose de la mascotte, telle quelle, décorative.
struct StateMessage<Action: View>: View {
    let title: String
    let text: String
    var drawing: String?
    @ViewBuilder var action: Action
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(spacing: T.s3) {
            if let drawing { Image(drawing).resizable().scaledToFit().frame(height: size.isAccessibilitySize ? 72 : 132) // la place va aux mots et à l'action
                .accessibilityHidden(true) }
            SectionTitle(text: title).multilineTextAlignment(.center)
            Text(text).font(.body).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            action.padding(.top, T.s2).frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, T.s5)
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
    var text: String {
        switch self {
        case .offline: "Active le Wi-Fi ou les données mobiles, puis réessaie."
        case .silent: "Réessaie dans un moment."
        case .gone: "Elle a changé d’adresse, ou elle n’existe plus."
        }
    }
}

/// Un écran ou une partie qui n'a pas pu être lu : le grain sous son parapluie, la cause, une action. Le réseau revient : la cause suit.
struct Unavailable<Action: View>: View {
    /// nil : la lecture a échoué, le réseau du téléphone dit pourquoi.
    var cause: Trouble?
    /// Ce qui reste vrai malgré tout : « Tes bons sont toujours à toi. »
    var kept: String?
    @ViewBuilder var action: Action
    @ObservedObject private var dock = AppRouter.shared.dock
    var body: some View {
        let why = cause ?? .now
        StateMessage(title: why.title, text: [kept, why.text].compactMap { $0 }.joined(separator: " "), drawing: why == .gone ? "Vide" : "Pluie") { action }
    }
}
extension Unavailable where Action == RetryButton {
    /// La forme courante : une seule action, « Réessayer ».
    init(kept: String? = nil, retry: @escaping () -> Void) { self.init(cause: nil, kept: kept) { RetryButton(act: retry) } }
}
struct RetryButton: View {
    let act: () -> Void
    var body: some View { Button("Réessayer", action: act).buttonStyle(ActStyle()) }
}

/// Chargement d'une page entière. Il n'apparaît qu'après une demi-seconde : en deçà, il ne ferait que clignoter.
struct Waiting: View {
    let label: String
    /// Dès l'ouverture : une feuille vide une demi-seconde semble cassée.
    var atOnce = false
    @State private var slow = false
    var body: some View {
        ZStack { if slow || atOnce { ProgressView().tint(T.cobalt).controlSize(.large) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel(label)
            .task { try? await Task.sleep(nanoseconds: 500_000_000); slow = true }
    }
}

/// Chargement d'une page dont on connaît la forme : elle se dessine en gris, et rien ne saute quand le vrai contenu arrive.
struct PageShape<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) { content }.foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
            .redacted(reason: .placeholder).opacity(0.6).allowsHitTesting(false)
            .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
}

/// Hors ligne, au-dessus d'un contenu gardé : panneau Miel à bords nets.
struct OfflineBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "wifi.slash").accessibilityHidden(true)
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
            .padding(.horizontal, T.s4).padding(.vertical, T.s3).background(Capsule().fill(T.espresso)).padding(.horizontal, T.s4)
            .accessibilityHidden(true)
    }
}

/// Le message bref par-dessus une feuille : sous sa barre, pour ne cacher ni « Fermer » ni l'action du bas.
struct HeldNotice: ViewModifier {
    @ObservedObject private var dock = AppRouter.shared.dock
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let held = dock.held { Notice(text: held).padding(.top, 72).allowsHitTesting(false).transition(still ? .opacity : .move(edge: .top).combined(with: .opacity)) }
        }
        .animation(Motion.change, value: dock.held)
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
