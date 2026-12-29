import SwiftUI

/// L'espace gérant : la vérification d'un bon au comptoir, mes fiches, mes demandes.
struct OwnerHomeView: View {
    let active: Bool
    @StateObject private var desk = Desk<OwnerHome>()
    /// La page montre déjà une scène, avec son grain : la tête garde le titre seul.
    private var staged: Bool {
        if desk.absent { return true }
        switch desk.heard.shown { case .guest, .failed: return true; default: return false }
    }
    var body: some View {
        DeskPage(title: "Espace gérant", active: active, read: { await desk.follow("/api/owner/") }) {
            Affiche(tone: .praline, title: "Espace\ngérant", pose: staged ? nil : .owner, place: .beside, edge: .torn, top: 72, side: 150, cap: 54)
        } content: {
            DeskGate(desk: desk, guest: "Connecte-toi avec le compte qui gère ton café.", absent: ("Espace indisponible", "Ce compte n’y a pas accès.")) { home in
                if home.cafes.isEmpty, home.claims.isEmpty {
                    StateMessage(title: "Aucune fiche pour l’instant", text: "Depuis la page de ton café, touche «\u{00A0}Tu tiens cet établissement\u{00A0}?\u{00A0}» pour la revendiquer gratuitement.") { EmptyView() }.padding(.horizontal, -T.s4)
                }
                if !home.cafes.isEmpty {
                    VoucherCheck(desk: desk, cafes: home.cafes)
                    OwnedCafes(cafes: home.cafes, store: AppRouter.shared.store)
                }
                if !home.claims.isEmpty {
                    DeskGroup(title: "Tes demandes") {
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

/// Mes cafés, en photo. Un seul prend toute la largeur, son nom posé sur le bas du tirage ; plusieurs se rangent en lignes, chacun avec sa vignette.
private struct OwnedCafes: View {
    let cafes: [OwnerHome.Cafe]
    @ObservedObject var store: ExploreStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        DeskGroup(title: cafes.count > 1 ? "Tes fiches" : "Ta fiche") {
            ForEach(cafes) { cafe in
                Button { router.go("/fr/proprietaire/\(cafe.id)/") } label: { if cafes.count == 1, !size.isAccessibilitySize { poster(cafe) } else { line(cafe) } }
                    .buttonStyle(PressStyle()).accessibilityLabel("\(cafe.name), \(cafe.address)")
            }
        }
    }
    /// La photo de la liste publique ; une fiche pas encore en ligne a le dessin de repli.
    private func print(_ cafe: OwnerHome.Cafe, width: Int, ratio: CGFloat?) -> PrintedPhoto {
        let known = store.cafes.first { $0.id == cafe.id }
        return PrintedPhoto(known?.photo, key: known?.slug ?? cafe.id, width: width, ratio: ratio)
    }
    private func poster(_ cafe: OwnerHome.Cafe) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Dans son cadre (le format de la photo, borné, 4:5 par défaut) et à une taille que le site fabrique : à fond perdu en 1,34, une photo
            // debout était amputée, et la taille 960, qui n'existe pas, laissait la vignette agrandie. 12 pt d'air sous le filet de l'intertitre.
            print(cafe, width: 1080, ratio: PhotoFrame.own).frame(maxWidth: 300).padding(.top, T.s1)
                .overlay(alignment: .bottomLeading) { NameTag(cafe.name, size: 26).padding(.trailing, T.s6).offset(y: 18) }
            address(cafe).padding(.top, T.s6)
        }
    }
    private func line(_ cafe: OwnerHome.Cafe) -> some View {
        SideBySide(alignment: .center) {
            print(cafe, width: 320, ratio: PhotoFrame.portrait).frame(width: 84, height: 105)
            VStack(alignment: .leading, spacing: 2) { Text(cafe.name).font(.body.bold()); address(cafe) }
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }
    }
    private func address(_ cafe: OwnerHome.Cafe) -> some View {
        HStack(spacing: T.s3) {
            Text(cafe.address).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            KitIcon(.chevronRight, size: 16)
        }
        .foregroundStyle(T.cobalt)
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
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle("Valider un bon", tilt: -2, size: .points(26)).padding(.top, -T.s2)
            Label(cafes.map(\.name).joined(separator: ", "), kit: .store).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            Text("Recopie le code que ton client te montre.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            CodeLine(code: $code, focused: $focused)
                .onChange(of: code) { typed in
                    let clean = VoucherCode.clean(typed)
                    if clean != typed { code = clean }
                    if !clean.isEmpty { good = nil; problem = nil }
                }
            if let good {
                Label(good, kit: .checkCircle).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.miel).transition(.unveil(.top))
            }
            if let problem { Problem(text: problem) }
            Button("Valider ce bon") { focused = false; asking = true }
                .buttonStyle(ActStyle(main: true, busy: desk.sending)).disabled(!VoucherCode.isWhole(code) || desk.sending).accessibilityLabel(desk.sending ? "Vérification" : "Valider ce bon")
        }
        .animation(still ? nil : Motion.change, value: good)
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
                good = "Code valide\(place)\u{00A0}: «\u{00A0}\(body["title"] as? String ?? "")\u{00A0}». Tu peux servir l’offre."
                Haptic.success(); announce(good!)
            case .refused(let text): fail(lost == code && text.contains("déjà utilisé") ? "\(text) C’est sans doute ton premier envoi, resté sans réponse, qui l’a validé\u{00A0}: regarde avec ton client avant de refuser l’offre." : text)
            case .signIn: break
            default: lost = code; fail("Le service ne répond pas. Ce bon est peut-être déjà validé\u{00A0}: essaie encore, tu sauras s’il a servi.")
            }
        }
    }
    private func fail(_ text: String) { problem = text; announce(text) }
}

/// Vide, elle montre huit traits à remplir : un code d'exemple, puis des points, se prenaient pour un code tapé. En très grand : il se relit d'un coup d'œil entre deux personnes, par-dessus un comptoir.
private struct CodeLine: View {
    @Binding var code: String
    var focused: FocusState<Bool>.Binding
    @ScaledMetric(relativeTo: .title) private var side: CGFloat = 38
    private var points: CGFloat { min(side, 50) }
    var body: some View {
        PaperBox(label: "Code", focused: focused.wrappedValue, named: false) {
            TextField("", text: $code)
                .font(.system(size: points, weight: .bold, design: .monospaced)).minimumScaleFactor(0.6)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable).focused(focused).submitLabel(.done)
                .frame(minHeight: DesignTokens.actionH)
                .background(alignment: .leading) { if code.isEmpty { places } }
        }
        .contentShape(Rectangle()).onTapGesture { focused.wrappedValue = true }
    }
    /// Quatre et quatre, au pas des lettres, sur une seule ligne ; la place du tiret reste vide : dessiné à mi-hauteur, il flottait au-dessus des
    /// huit traits. Dessinés : tapés, les tirets bas se touchent.
    private var places: some View {
        HStack(spacing: 4) {
            ForEach(0..<9, id: \.self) { n in
                Rectangle().fill(n == 4 ? Color.clear : T.muted).frame(maxWidth: points * 0.6 - 4).frame(height: 3).padding(.horizontal, n == 4 ? 4 : 0).offset(y: points * 0.42)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
