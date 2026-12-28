import SwiftUI

// Les états d'un écran : vide, chargement, erreur, hors ligne, message bref. Un état dit ce qui se passe et quoi faire (docs/TON.md).

/// Vide ou erreur : un titre, une phrase, une action. Le dessin est une pose de la mascotte, telle quelle, décorative.
struct StateMessage<Action: View>: View {
    let title: String
    let text: String
    var drawing: String?
    @ViewBuilder var action: Action
    var body: some View {
        VStack(spacing: T.s3) {
            if let drawing { Image(drawing).resizable().scaledToFit().frame(height: 132).accessibilityHidden(true) }
            SectionTitle(text: title).multilineTextAlignment(.center)
            Text(text).font(.body).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            action.padding(.top, T.s2).frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, T.s5)
    }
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
