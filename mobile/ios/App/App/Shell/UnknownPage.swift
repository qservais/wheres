import SwiftUI

/// Une adresse du site que l'app ne connaît pas (page plus récente qu'elle, lien inventé). Jamais de page du site dans le cadre : Safari, si on le demande.
/// Une scène entière, comme tout écran sans contenu : un aplat, un grain qui cherche sa route, une phrase, une action.
struct UnknownPage: View {
    let path: String
    /// Une adresse personnelle (jeton, code, page d'un membre) ne sort pas de l'app.
    private var safe: Bool { !SitePath.isPrivate(path) }
    var body: some View {
        ScrollView {
            SceneState(tone: .praline, title: "Cette page n’est pas dans l’app", text: safe ? "Tu peux l’ouvrir dans Safari." : "Reviens en arrière pour continuer.", pose: .orient) {
                if safe { Button("Ouvrir dans Safari") { UIApplication.shared.open(SitePath.url(path)) }.buttonStyle(ActStyle(main: true)) }
            }
            .topTitle()
            .background(alignment: .top) { Tone.praline.ground.frame(height: 600).offset(y: -600).accessibilityHidden(true) } // tirée vers le bas, la page garde son aplat
        }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: "Page du site", tone: .praline)
    }
}
