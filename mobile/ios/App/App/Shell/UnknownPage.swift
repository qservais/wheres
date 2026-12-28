import SwiftUI

/// Une adresse du site que l'app ne connaît pas (page plus récente qu'elle, lien inventé). Jamais de page du site dans le cadre : Safari, si on le demande.
struct UnknownPage: View {
    let path: String
    /// Une adresse personnelle (jeton, code, page d'un membre) ne sort pas de l'app.
    private var safe: Bool { !SitePath.isPrivate(path) }
    var body: some View {
        ScrollView {
            StateMessage(title: "Cette page n’existe pas dans l’app", text: safe ? "Tu peux l’ouvrir sur le site, dans Safari." : "Reviens en arrière pour continuer.", drawing: "Vide") {
                if safe { Button("Ouvrir dans Safari") { UIApplication.shared.open(SitePath.url(path)) }.buttonStyle(ActStyle()) }
            }
            .padding(.vertical, T.s6)
        }
        .background(T.crema.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(T.crema, for: .navigationBar)
    }
}
