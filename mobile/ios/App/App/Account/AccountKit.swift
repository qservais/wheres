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

struct Problem: View {
    let text: String
    var body: some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true) }
            .font(.subheadline.bold()).foregroundStyle(T.cobalt).accessibilityElement(children: .combine)
    }
}

/// Un champ : son nom au-dessus, la pilule de la maison, le contour qui s'épaissit quand on y écrit.
struct Field<Input: View>: View {
    let label: String
    let focused: Bool
    @ViewBuilder let input: Input
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(label).font(.body.bold()).foregroundStyle(T.cobalt).accessibilityHidden(true)
            input.font(.body).foregroundStyle(T.cobalt).accessibilityLabel(label)
                .padding(.horizontal, T.s4).frame(maxWidth: .infinity, minHeight: T.actionH)
                .background(Capsule().fill(T.paperHi)).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: focused ? 2 : T.stroke))
        }
    }
}

/// Une action sans retour : contour Tomate, jamais l'aplat Miel d'une action qu'on encourage.
struct DangerStyle: ButtonStyle {
    @Environment(\.level) private var level
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.bold()).foregroundStyle(T.cobalt).multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, T.s2).frame(maxWidth: .infinity, minHeight: T.actionH, maxHeight: level ? .infinity : nil)
            .background(Capsule().fill(T.paperHi)).overlay(Capsule().strokeBorder(T.tomate, lineWidth: 2)).contentShape(Capsule())
            .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.7 : 1).animation(Motion.touch, value: configuration.isPressed)
    }
}

/// Conditions et confidentialité, dans le Safari du système, au-dessus de la feuille : la webview de l'app garde la connexion en cours.
struct LegalPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ page: SFSafariViewController, context: Context) {}
}
