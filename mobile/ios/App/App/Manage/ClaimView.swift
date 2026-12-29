import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// « Tu tiens cet établissement ? » : la demande, puis où elle en est.
struct ClaimView: View {
    let route: CafeRoute
    let active: Bool
    @ObservedObject var store: ExploreStore
    @StateObject private var desk = Desk<ClaimState>()
    @ObservedObject private var model = AppRouter.shared.write
    @EnvironmentObject private var router: AppRouter
    @State private var paper: FormFile?
    @State private var paperName = ""
    @State private var loading = false
    @State private var item: PhotosPickerItem?
    @State private var picking = false
    @State private var fault: Fault?
    private var id: String? { store.cafe(route)?.id }
    /// La page montre déjà une scène, avec son grain : la tête garde le titre seul.
    private var staged: Bool {
        if id == nil { return store.phase == .failed || !store.cafes.isEmpty }
        if desk.absent { return true }
        switch desk.heard.shown { case .guest, .failed: return true; default: return false }
    }
    /// La demande à écrire : le café est au guide, et personne ne l'a encore demandé avec ce compte.
    private var open: ClaimState? { desk.absent || router.signedIn == false ? nil : desk.heard.value.flatMap { $0.state == .none ? $0 : nil } }

    var body: some View {
        DeskPage(title: "Ton établissement", active: active, key: id ?? "", read: { if let id { await desk.follow("/api/claims/?cafeId=\(id)") } else { await store.refresh() } }) {
            let name = store.cafe(route)?.shortName
            if staged { ShortHead(title: "Ton établissement", detail: name) }
            else { ShortHead(title: "Ton établissement", detail: name, pose: desk.heard.value?.state == .pending ? .approved : .owner, side: 124) }
        } content: {
            if id == nil {
                if store.phase == .failed { Unavailable { Task { await store.refresh() } }.padding(.horizontal, -T.s4) } else if !store.cafes.isEmpty { Unavailable(cause: .gone) { EmptyView() }.padding(.horizontal, -T.s4) } else { FormWaiting() }
            } else {
                DeskGate(desk: desk, guest: "Connecte-toi pour revendiquer ta fiche. C’est gratuit.", absent: ("Fiche introuvable", "Ce café n’est plus sur Where’s Coffee?.")) { state in
                    switch state.state {
                    case .manager:
                        SectionTitle(text: "Tu gères \(state.cafe.name)")
                        SiteRow(title: "Ouvrir l’espace gérant", kit: .store, path: "/fr/proprietaire/\(state.cafe.id)/")
                    case .pending: ClaimSent(state: state)
                    case .none: form(state)
                    }
                }
            }
        }
        .modifier(FaultScroll(fault: $fault, filled: draft))
        .actionFooter(actions)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .jpeg, .png]) { read($0) }
        .task(id: item) {
            guard let item else { loading = false; return }
            loading = true; paper = nil; fault = nil // jamais l'ancien document à la place de celui qu'on vient de choisir
            let data = await Shot.load(item)
            guard !Task.isCancelled else { return } // un autre choix l'a remplacée, ou le membre est parti
            loading = false
            if let data { paper = FormFile(field: "document", name: "document.jpg", type: "image/jpeg", data: data); paperName = "Photo du document" } else { fault = Fault("Cette photo n’a pas pu être lue.", at: Self.document) }
        }
        .onReceive(router.passport.$life.dropFirst()) { _ in paper = nil; paperName = ""; item = nil; picking = false; fault = nil } // une pièce d'un autre membre ne reste pas
    }

    // MARK: La demande

    private var actions: [DockAction] {
        guard let open else { return [] }
        return [DockAction(title: "Envoyer la demande", main: true, busy: desk.sending, enabled: !(loading && way == .document)) { send(open) }]
    }

    private static let proof = "Comment le prouver", document = "Document"
    private var draft: ClaimDraft { id.flatMap { model.drafts.claims[$0] } ?? ClaimDraft() }
    private var way: ClaimProof? { draft.proof.flatMap(ClaimProof.init) }
    private func field<V>(_ path: WritableKeyPath<ClaimDraft, V>) -> Binding<V> {
        Binding { draft[keyPath: path] } set: { v in if let id { var d = draft; d[keyPath: path] = v; model.drafts.claims[id] = d } }
    }

    @ViewBuilder private func form(_ state: ClaimState) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            SectionTitle(text: "Tu tiens \(state.cafe.name)\u{00A0}?")
            Text("L’espace propriétaire est gratuit. Tu y tiens à jour tes horaires, tes coordonnées et tes photos, et tu réponds aux avis.").font(.body)
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        DeskField(label: "Ton rôle", hint: "Gérant, propriétaire", text: field(\.role), limit: 80)
        DeskField(label: "E-mail professionnel", text: Binding { draft.email ?? state.email } set: { field(\.email).wrappedValue = $0 }, keyboard: .emailAddress, content: .emailAddress)
        Choices(label: Self.proof, items: ClaimProof.offered(state).map { ($0, title($0)) }, on: Binding { way } set: { field(\.proof).wrappedValue = $0?.rawValue })
        switch way {
        case .domain: hint("On te donne un code à poser sur \(state.domain ?? "ton site").")
        case .phone: DeskField(label: "Numéro du café", text: field(\.phone), limit: 25, keyboard: .phonePad, content: .telephoneNumber); hint("On appelle ce numéro pour vérifier.")
        case .document:
            hint("Extrait BCE, facture d’énergie ou bail au nom du café. Examiné à la main, supprimé 90 jours après la décision.")
            VStack(alignment: .leading, spacing: T.s3) {
                if loading { GrainTurn(side: 26).foregroundStyle(T.cobalt).accessibilityElement().accessibilityLabel("Lecture de la photo") }
                if let paper {
                    Label(paperName, kit: .checkCircle).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityLabel("Document choisi : \(paperName)")
                    if paper.type.hasPrefix("image/") { Thumb(data: paper.data, whole: 200, label: "Aperçu du document") }
                }
                Flow(spacing: T.s2) {
                    Button("Choisir un fichier") { picking = true }.buttonStyle(SmallAct())
                    PhotosPicker(selection: $item, matching: .images) { Text("Choisir une photo") }.buttonStyle(SmallAct()).accessibilityLabel("Choisir une photo du document")
                }
            }
            .modifier(FaultMark(label: Self.document))
        case nil: EmptyView()
        }
        FaultEnd()
        hint("Revendiquer ne donne accès ni au classement ni aux visites des membres.")
    }
    private func hint(_ text: String) -> some View { Text(text).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
    private func title(_ p: ClaimProof) -> String { switch p { case .domain: "Par mon site"; case .phone: "Par téléphone"; case .document: "Par un document" } }

    private func read(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 8 << 20 else { fault = Fault("Ce fichier dépasse 8 Mo, ou ne se lit pas.", at: Self.document); return }
        guard let data = try? Data(contentsOf: url) else { fault = Fault("Ce fichier n’a pas pu être lu.", at: Self.document); return }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/pdf"
        paper = FormFile(field: "document", name: "document.\(url.pathExtension)", type: type, data: data); paperName = url.lastPathComponent; fault = nil
        item = nil; loading = false // une photo encore en lecture ne prend plus sa place
    }
    private func send(_ state: ClaimState) {
        let blank = { (s: String) in s.trimmingCharacters(in: .whitespaces).isEmpty }
        let d = draft, email = d.email ?? state.email
        fault = blank(d.role) ? Fault("Dis ton rôle dans le café.", at: "Ton rôle") : !email.contains("@") ? Fault("Écris ton e-mail professionnel.", at: "E-mail professionnel")
            : way == nil ? Fault("Choisis comment le prouver.", at: Self.proof) : way == .phone && blank(d.phone) ? Fault("Écris le numéro du café.", at: "Numéro du café")
            : way == .document && paper == nil ? Fault("Choisis un document.", at: Self.document) : nil
        guard fault == nil, let proof = way else { return }
        let fields: FormFields = [("cafeId", state.cafe.id), ("role", d.role), ("proEmail", email), ("proofType", proof.rawValue)] + (proof == .phone ? [("proofRef", d.phone)] : [])
        Task {
            guard let (sent, _) = await desk.send("/api/claims/", fields, file: proof == .document ? paper : nil) else { return }
            switch sent { // reçue : l'écran relu le montre lui-même
            case .done: Haptic.success(); announce("Demande bien reçue"); model.drafts.claims[state.cafe.id] = nil; paper = nil
            case .refused(let text), .confirm(let text): fault = Fault(text)
            case .unknown: fault = Fault(Sent.lost)
            case .signIn: break
            }
        }
    }
}

private struct ClaimSent: View {
    let state: ClaimState
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            SectionTitle(text: "Demande bien reçue")
            if let claim = state.claim { Text("Envoyée le \(Jour.full(claim.sentOn)). Réponse à \(claim.proEmail).").font(.body) }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if let token = state.claim?.challengeToken, let domain = state.domain {
            DeskGroup(title: "Il reste une étape", note: "Pose ce code sur ton site, d’une façon ou de l’autre. Ton webmaster peut le faire.") {
                CopyLine(label: "Le code", text: token)
                CopyLine(label: "Enregistrement DNS de type TXT, au nom", text: "_wheres-coffee.\(domain)")
                CopyLine(label: "Ou un fichier texte, à l’adresse", text: "https://\(domain)/.well-known/wheres-coffee.txt")
            }
        }
        SiteRow(title: "Voir mes demandes", kit: .store, path: "/fr/proprietaire/")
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
