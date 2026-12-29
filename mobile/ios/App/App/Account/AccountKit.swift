import SafariServices
import SwiftUI

// Les pièces du compte : un interrupteur, un champ, une erreur, une action qui efface.

/// Un réglage et l'interrupteur du système. `on` est la vraie valeur, ou celle qu'on vient de demander tant que le site n'a pas répondu.
struct SwitchRow: View {
    let title: String
    let detail: String
    let on: Bool
    var enabled = true
    /// Ce que le site ou l'iPhone a refusé.
    var problem: String?
    let set: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Toggle(isOn: Binding(get: { on }, set: { set($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.bold()).foregroundStyle(T.cobalt)
                    Text(detail).font(.subheadline).foregroundStyle(T.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(T.cobalt).disabled(!enabled)
            if let problem { Problem(text: problem) }
        }
        .padding(.vertical, T.s3).frame(minHeight: T.rowH)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

/// Ce qui a été refusé : une marge Tomate foncé, le signe, la phrase. La couleur ne le dit jamais seule.
struct Problem: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: T.s2) {
            KitIcon(.alert, size: 20, relativeTo: .subheadline).foregroundStyle(T.tomateText)
            Text(text).font(.subheadline.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, T.s3).padding(.vertical, T.s1)
        .overlay(alignment: .leading) { Rectangle().fill(T.tomateText).frame(width: 4).accessibilityHidden(true) }
        .accessibilityElement(children: .combine)
    }
}

/// Un champ : son nom au-dessus, un papier clair à bords nets, et la ligne d'encre sur laquelle on écrit. Elle s'épaissit sous le doigt.
struct Field<Input: View>: View {
    let label: String
    let focused: Bool
    /// Le code reçu se tape en grand.
    var tall: CGFloat = 52
    /// Refusé : la ligne passe en Tomate foncé, la phrase est dessous (`Problem`).
    var wrong = false
    @ViewBuilder let input: Input
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(label).font(.body.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true)
            input.font(.body).foregroundStyle(T.cobalt).accessibilityLabel(label)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: tall)
                .background(T.paperHi)
                .overlay(alignment: .bottom) { Rectangle().fill(wrong ? T.tomateText : T.cobalt).frame(height: focused ? 4 : 2).allowsHitTesting(false).accessibilityHidden(true) }
                .animation(still ? nil : Motion.touch, value: focused)
        }
    }
}

/// Une action sans retour : l'aplat Tomate foncé, jamais le Miel d'une action qu'on encourage.
struct DangerStyle: ButtonStyle {
    var busy = false
    func makeBody(configuration: Configuration) -> some View { ActStyle(busy: busy, danger: true).makeBody(configuration: configuration) }
}

/// Conditions et confidentialité, dans le Safari du système, au-dessus de la feuille : la webview de l'app garde la connexion en cours.
struct LegalPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ page: SFSafariViewController, context: Context) {}
}
