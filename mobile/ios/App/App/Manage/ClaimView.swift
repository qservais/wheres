import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// « Tu tiens cet établissement ? » : la demande, puis où elle en est.
struct ClaimView: View {
    let route: CafeRoute
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var desk = Desk<ClaimState>()
    private var id: String? { store.cafe(route)?.id }

    var body: some View {
        PageFrame(title: "Ton établissement", active: active, key: id ?? "", read: { if let id { await desk.follow("/api/claims/?cafeId=\(id)") } else { await store.refresh() } }) {
            if id == nil {
                if store.phase == .failed { StateMessage(title: "Pas de réponse du site", text: "Vérifie ta connexion, puis tire vers le bas pour réessayer.", drawing: "Pluie") { EmptyView() } } else { Waiting(label: "Chargement").frame(height: 240) }
            } else {
                DeskGate(desk: desk, guest: "Connecte-toi pour revendiquer ta fiche. C’est gratuit.", absent: ("Fiche introuvable", "Ce café n’est plus sur Where’s Coffee?.")) { state in
                    switch state.state {
                    case .manager:
                        PosterText(text: "Tu gères \(state.cafe.name)", font: .lead).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
                        SiteRow(title: "Ouvrir l’espace gérant", icon: "storefront", path: "/fr/proprietaire/\(state.cafe.id)/")
                    case .pending: ClaimSent(state: state)
                    case .none: ClaimForm(desk: desk, state: state).id(state.cafe.id)
                    }
                }
            }
        }
    }
}

private struct ClaimSent: View {
    let state: ClaimState
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterText(text: "Demande bien reçue", font: .lead).accessibilityAddTraits(.isHeader)
            if let claim = state.claim { Text("Envoyée le \(Jour.full(claim.sentOn)). Réponse à \(claim.proEmail).").font(.body) }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if let token = state.claim?.challengeToken, let domain = state.domain {
            MeGroup(title: "Il reste une étape", note: "Pose ce code sur ton site, d’une façon ou de l’autre. Ton webmaster peut le faire.") {
                CopyLine(label: "Le code", text: token)
                CopyLine(label: "Enregistrement DNS de type TXT, au nom", text: "_wheres-coffee.\(domain)")
                CopyLine(label: "Ou un fichier texte, à l’adresse", text: "https://\(domain)/.well-known/wheres-coffee.txt")
            }
        }
        SiteRow(title: "Voir mes demandes", icon: "storefront", path: "/fr/proprietaire/")
    }
}
private struct CopyLine: View {
    let label: String, text: String
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(label).font(.subheadline).foregroundStyle(T.muted)
            Text(text).font(.body.monospaced()).textSelection(.enabled)
            Button("Copier") { UIPasteboard.general.string = text; Haptic.action(); router.say("Copié.") }.buttonStyle(SmallAct()).accessibilityLabel("Copier : \(label)")
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
}

private struct ClaimForm: View {
    @ObservedObject var desk: Desk<ClaimState>
    let state: ClaimState
    @State private var role = ""
    @State private var email: String
    @State private var proof: ClaimProof?
    @State private var phone = ""
    @State private var paper: FormFile?
    @State private var paperName = ""
    @State private var loading = false
    @State private var item: PhotosPickerItem?
    @State private var picking = false
    @State private var problem: String?

    init(desk: Desk<ClaimState>, state: ClaimState) { self.desk = desk; self.state = state; _email = State(initialValue: state.email) }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterText(text: "Tu tiens \(state.cafe.name)\u{00A0}?", font: .lead).accessibilityAddTraits(.isHeader)
            Text("L’espace propriétaire est gratuit. Tu y tiens à jour tes horaires, tes coordonnées et tes photos, et tu réponds aux avis.").font(.body)
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        DeskField(label: "Ton rôle", hint: "Gérant, propriétaire", text: $role, limit: 80)
        DeskField(label: "E-mail professionnel", text: $email, keyboard: .emailAddress, content: .emailAddress)
        Choices(label: "Comment le prouver", items: ClaimProof.offered(state).map { ($0, title($0)) }, on: $proof)
        switch proof {
        case .domain: hint("On te donne un code à poser sur \(state.domain ?? "ton site").")
        case .phone: DeskField(label: "Numéro du café", text: $phone, limit: 25, keyboard: .phonePad, content: .telephoneNumber); hint("On appelle ce numéro pour vérifier.")
        case .document:
            hint("Extrait BCE, facture d’énergie ou bail au nom du café. Examiné à la main, supprimé 90 jours après la décision.")
            if loading { ProgressView().tint(T.cobalt).accessibilityLabel("Lecture de la photo") }
            if let paper {
                Label(paperName, systemImage: "checkmark.circle.fill").font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityLabel("Document choisi : \(paperName)")
                if let image = UIImage(data: paper.data) { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200).accessibilityLabel("Aperçu du document") }
            }
            Button("Choisir un fichier") { picking = true }.buttonStyle(ActStyle())
            PhotosPicker(selection: $item, matching: .images) { Text("Choisir une photo du document") }.buttonStyle(ActStyle())
        case nil: EmptyView()
        }
        if let problem { Problem(text: problem) }
        Button(action: send) { if desk.sending { ProgressView().tint(T.cobalt).accessibilityLabel("Envoi") } else { Text("Envoyer la demande") } }.buttonStyle(ActStyle(main: true)).disabled(desk.sending || loading && proof == .document)
        hint("Revendiquer ne donne accès ni au classement ni aux visites des membres.")
            .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .jpeg, .png]) { read($0) }
            .task(id: item) {
                guard let item else { loading = false; return }
                loading = true; paper = nil; problem = nil // jamais l'ancien document à la place de celui qu'on vient de choisir
                let data = await Shot.load(item)
                guard !Task.isCancelled else { return } // un autre choix l'a remplacée
                loading = false
                if let data { paper = FormFile(field: "document", name: "document.jpg", type: "image/jpeg", data: data); paperName = "Photo du document" } else { problem = "Cette photo n’a pas pu être lue." }
            }
    }
    private func hint(_ text: String) -> some View { Text(text).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
    private func title(_ p: ClaimProof) -> String { switch p { case .domain: "Par mon site"; case .phone: "Par téléphone"; case .document: "Par un document" } }

    private func read(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 8 << 20 else { problem = "Ce fichier dépasse 8 Mo, ou ne se lit pas."; return }
        guard let data = try? Data(contentsOf: url) else { problem = "Ce fichier n’a pas pu être lu."; return }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/pdf"
        paper = FormFile(field: "document", name: "document.\(url.pathExtension)", type: type, data: data); paperName = url.lastPathComponent; problem = nil
        item = nil; loading = false // une photo encore en lecture ne prend plus sa place
    }
    private func send() {
        let blank = { (s: String) in s.trimmingCharacters(in: .whitespaces).isEmpty }
        problem = blank(role) ? "Dis ton rôle dans le café." : !email.contains("@") ? "Écris ton e-mail professionnel." : proof == nil ? "Choisis comment le prouver."
            : proof == .phone && blank(phone) ? "Écris le numéro du café." : proof == .document && paper == nil ? "Choisis un document." : nil
        guard problem == nil, let proof else { return announce(problem ?? "") }
        let fields: FormFields = [("cafeId", state.cafe.id), ("role", role), ("proEmail", email), ("proofType", proof.rawValue)] + (proof == .phone ? [("proofRef", phone)] : [])
        Task {
            guard let (sent, _) = await desk.send("/api/claims/", fields, file: proof == .document ? paper : nil) else { return }
            switch sent { // reçue : l'écran relu le montre lui-même
            case .done: Haptic.success(); announce("Demande bien reçue")
            case .refused(let text), .confirm(let text): problem = text; announce(text)
            case .unknown: problem = Sent.lost; announce(Sent.lost)
            case .signIn: break
            }
        }
    }
}
