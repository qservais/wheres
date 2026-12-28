import SwiftUI

/// L'espace gérant : mes fiches, mes demandes, et la vérification d'un bon au comptoir.
struct OwnerHomeView: View {
    let active: Bool
    @StateObject private var desk = Desk<OwnerHome>()
    var body: some View {
        PageFrame(title: "Espace gérant", active: active, read: { await desk.follow("/api/owner/") }, compact: true) {
            DeskGate(desk: desk, guest: "Connecte-toi avec le compte qui gère ton café.", absent: ("Espace indisponible", "Ce compte n’y a pas accès.")) { home in
                if home.cafes.isEmpty, home.claims.isEmpty {
                    StateMessage(title: "Aucune fiche pour l’instant", text: "Depuis la page de ton café, touche «\u{00A0}Tu tiens cet établissement\u{00A0}?\u{00A0}» pour la revendiquer gratuitement.", drawing: "Vide") { EmptyView() }
                }
                if !home.cafes.isEmpty {
                    VoucherCheck(desk: desk, cafes: home.cafes)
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
struct VoucherCheck: View {
    @ObservedObject var desk: Desk<OwnerHome>
    /// Où l'offre se sert : dit avant le code.
    let cafes: [OwnerHome.Cafe]
    @State private var code = ""
    @State private var asking = false
    @State private var good: String?
    @State private var problem: String?
    /// Le code d'un envoi resté sans réponse : un « déjà utilisé » vient alors sans doute de lui.
    @State private var lost: String?
    @FocusState private var focused: Bool

    var body: some View {
        MeGroup(title: "Valider un bon") {
            VStack(alignment: .leading, spacing: T.s3) {
                Label(cafes.map(\.name).joined(separator: ", "), systemImage: "storefront").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                Text("Recopie le code que ton client te montre.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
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
                code = ""; lost = nil; let place = cafes.count > 1 ? cafes.first { $0.id == body["cafeId"] as? String }.map { " chez \($0.name)" } ?? "" : ""
                good = "Code valide\(place) : « \(body["title"] as? String ?? "") ». Tu peux servir l’offre."
                Haptic.success(); announce(good!)
            case .refused(let text): fail(lost == code && text.contains("déjà utilisé") ? "\(text) C’est sans doute ton premier envoi, resté sans réponse, qui l’a validé : regarde avec ton client avant de refuser l’offre." : text)
            case .signIn: break
            default: lost = code; fail("Le service ne répond pas. Ce bon est peut-être déjà validé\u{00A0}: essaie encore, tu sauras s’il a servi.")
            }
        }
    }
    private func fail(_ text: String) { problem = text; announce(text) }
}
