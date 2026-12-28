import SwiftUI

/// L'espace gérant : mes fiches, mes demandes, et la vérification d'un bon au comptoir.
struct OwnerHomeView: View {
    let active: Bool
    @StateObject private var desk = Desk<OwnerHome>()
    var body: some View {
        PageFrame(title: "Espace gérant", active: active, read: { await desk.follow("/api/owner/") }) {
            DeskGate(desk: desk, guest: "Connecte-toi avec le compte qui gère ton café.", absent: ("Espace indisponible", "Ce compte n’y a pas accès.")) { home in
                if home.cafes.isEmpty, home.claims.isEmpty {
                    StateMessage(title: "Aucune fiche pour l’instant", text: "Depuis la page de ton café, touche « Tu tiens cet établissement ? » pour la revendiquer gratuitement.", drawing: "Vide") { EmptyView() }
                }
                if !home.cafes.isEmpty {
                    VoucherCheck(desk: desk)
                    MeGroup(title: home.cafes.count > 1 ? "Tes fiches" : "Ta fiche") { ForEach(home.cafes) { SiteRow(title: $0.name, icon: "storefront", detail: $0.address, path: "/fr/proprietaire/\($0.id)/") } }
                }
                if !home.claims.isEmpty {
                    MeGroup(title: "Tes demandes") {
                        ForEach(home.claims) { c in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.cafeName).font(.body.bold())
                                Text("\(c.statusLabel) · envoyée le \(Jour.full(c.sentOn))").font(.subheadline).foregroundStyle(T.muted)
                            }
                            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }
}

/// Un code du comptoir ne sert qu'une fois : on le confirme avant, et on ne dit « valide » que si le site l'a dit.
struct VoucherCheck<Value: Decodable & Equatable>: View {
    @ObservedObject var desk: Desk<Value>
    @State private var code = ""
    @State private var asking = false
    @State private var good: String?
    @State private var problem: String?
    /// Le code d'un envoi resté sans réponse : un « déjà utilisé » vient alors sans doute de lui.
    @State private var lost: String?
    @FocusState private var focused: Bool

    var body: some View {
        MeGroup(title: "Valider un bon", note: "Recopie le code que ton client te montre.") {
            VStack(alignment: .leading, spacing: T.s3) {
                Field(label: "Code", focused: focused) {
                    TextField("K7MZ-3QXA", text: $code).font(.title3.bold().monospaced()).textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable).focused($focused).submitLabel(.done)
                }
                .onChange(of: code) { typed in
                    let clean = VoucherCode.clean(typed)
                    if clean != typed { code = clean }
                    if !clean.isEmpty { good = nil; problem = nil }
                }
                if let good { Label(good, systemImage: "checkmark.circle.fill").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                if let problem { Problem(text: problem) }
                Button { focused = false; asking = true } label: { if desk.sending { ProgressView().tint(T.cobalt).accessibilityLabel("Vérification") } else { Text("Valider ce bon") } }
                    .buttonStyle(ActStyle(main: true)).disabled(!VoucherCode.isWhole(code) || desk.sending)
            }
            .padding(.top, T.s2)
        }
        .alert("Valider \(code)\u{00A0}?", isPresented: $asking) {
            Button("Valider") { send() }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Il ne servira qu’une fois. Fais-le quand tu sers l’offre.") }
    }
    private func send() {
        good = nil; problem = nil
        Task {
            guard let (sent, body) = await desk.send("/api/shop/validate/", [("code", code)]) else { return }
            switch sent {
            case .done where body["title"] is String:
                code = ""; lost = nil; good = "Code valide : « \(body["title"] as? String ?? "") ». Tu peux servir l’offre."
                Haptic.success(); announce(good!)
            case .refused(let text): fail(lost == code && text.contains("déjà utilisé") ? "\(text) C’est sans doute ton premier envoi, resté sans réponse, qui l’a validé : regarde avec ton client avant de refuser l’offre." : text)
            case .signIn: break
            default: lost = code; fail("Pas de réponse du site. Ce bon est peut-être déjà validé : essaie encore, le site dira s’il a servi.")
            }
        }
    }
    private func fail(_ text: String) { problem = text; announce(text) }
}
