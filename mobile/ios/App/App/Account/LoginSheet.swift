import AuthenticationServices
import SwiftUI

/// Se connecter, ou créer son passeport : c'est le même geste, le site ouvre le compte à la première connexion.
struct LoginSheet: View {
    @ObservedObject var model: LoginModel
    let turn: Int
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    /// À part : le champ de l'adresse, en partant, reprenait au code le clavier qu'il venait d'avoir.
    @FocusState private var coding: Bool
    /// Les conditions se lisent par-dessus, sans perdre ce qui est tapé.
    @State private var reading: Page?
    private struct Page: Identifiable { let id: String }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: T.s4) {
                    if let opened = model.opened { arrived(opened) } else if model.link != nil || model.doing == .link { question } else if let to = model.codeFor { code(to) } else { start }
                }
                .padding(.horizontal, T.s4).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(T.crema.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() }.foregroundStyle(model.doing == .link ? T.muted : T.cobalt).disabled(model.doing == .link) } }
            .toolbarBackground(T.crema, for: .navigationBar)
        }
        .tint(T.cobalt)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.doing == .link) // le lien est parti : on attend de pouvoir dire quel compte il a ouvert
        .sheet(item: $reading) { ReadingSheet(path: $0.id).covering() }
        .onDisappear { model.closed(turn) }
    }

    private func title(_ text: String) -> some View { PosterText(text: text, font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
    private func text(_ text: String) -> some View { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }

    // MARK: Un lien reçu

    @ViewBuilder private var question: some View {
        title("Se connecter avec ce lien\u{00A0}?")
        if router.signedIn != false { text(router.signedIn == true ? "Un compte est déjà ouvert sur cet iPhone. Celui du lien prendra sa place." : "Si un compte est ouvert sur cet iPhone, celui du lien prendra sa place.") }
        text("Continue seulement si tu viens de demander ce lien toi-même.")
        if let error = model.error { Problem(text: error) }
        if model.doing == .link { wait("On ouvre ton lien…") } else {
            Button("Me connecter") { model.acceptLink() }.buttonStyle(ActStyle(main: true)).padding(.top, T.s2)
            Button("Ne pas l’ouvrir") { dismiss() }.buttonStyle(ActStyle())
        }
    }
    @ViewBuilder private func arrived(_ email: String) -> some View {
        title("Compte ouvert").onAppear { model.told() }
        if email.isEmpty { text("Un compte est ouvert sur cet iPhone, mais le site n’a pas dit son adresse. Vérifie-la dans Réglages.") } else { text("Tu es connecté avec cette adresse\u{00A0}:"); Text(email).font(.title3.bold()).foregroundStyle(T.cobalt).textSelection(.enabled) }
        if model.unsaved { text(LoginModel.nothing) }
        Button("Continuer") { model.keepOpened() }.buttonStyle(ActStyle(main: true)).padding(.top, T.s2)
        Button("Ce n’est pas mon compte") { model.refuseOpened() }.buttonStyle(ActStyle()).accessibilityHint("Le ferme sur cet iPhone")
    }

    // MARK: Choisir comment

    /// Ce qu'on voulait faire en arrivant ici. L'écran d'où l'on vient le reprend, et le redemande si ça engage (AppRouter.wish).
    private var aim: (title: String, what: String?)? {
        switch router.wish {
        case .stamp(let cafe): ("Connecte-toi pour tamponner", cafe.shortName)
        case .favorite(let cafe): ("Connecte-toi pour garder ce café", cafe.shortName)
        case .exchange(let id): ("Connecte-toi pour échanger", router.shop.shop?.item(id)?.name)
        case .write: ("Connecte-toi pour écrire", nil)
        case nil: nil
        }
    }

    @ViewBuilder private var start: some View {
        if model.confirming != nil {
            title("C’est bien toi\u{00A0}?")
            text(model.reason.ask)
        } else {
            title(aim?.title ?? "Chaque café, une page de plus")
            if let what = aim?.what { Text(what).font(.headline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            text(aim != nil ? "Ouvre ou crée ton passeport\u{00A0}: on revient juste après là où tu en étais. Pas de mot de passe à retenir." : "Ouvre ou crée ton passeport\u{00A0}: tamponne tes visites au comptoir, gagne des stickers et des woffees. Pas de mot de passe à retenir.")
        }
        if let error = model.error { Problem(text: error) }
        Group {
            VStack(spacing: T.s3) {
                AppleButton { model.apple() }.frame(height: T.actionH).overlay { if model.doing == .apple { busy(.white, on: .black) } }
                Button { model.google() } label: {
                    HStack(spacing: T.s2) { Image("IconGoogle").resizable().frame(width: 20, height: 20).accessibilityHidden(true); Text("Continuer avec Google") }
                }
                .buttonStyle(ActStyle()).overlay { if model.doing == .google { busy(T.cobalt, on: T.paperHi) } }
            }
            .padding(.top, T.s2)
            HStack(spacing: T.s3) { Hairline(); Text("ou par e-mail").font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(); Hairline() }.accessibilityElement(children: .combine)
            Field(label: "Adresse e-mail", focused: typing) {
                TextField("", text: $model.email, prompt: Text("toi@exemple.be").foregroundColor(T.muted))
                    .textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.send).focused($typing).onSubmit { model.sendCode() }
            }
            Button { typing = false; model.sendCode() } label: { waiting("Recevoir un code", .code) }
                .buttonStyle(ActStyle(main: true)).disabled(model.email.isEmpty)
            if model.full { Button("Taper le dernier code reçu") { typing = false; model.useLastCode() }.buttonStyle(SmallAct()).disabled(model.doing != nil) }
            legal
        }
    }

    private var legal: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("En continuant, tu acceptes nos conditions et notre politique de confidentialité.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            Button { reading = Page(id: "/fr/conditions/") } label: { NavRow(title: "Conditions") }.buttonStyle(PressStyle())
            Button { reading = Page(id: "/fr/confidentialite/") } label: { NavRow(title: "Confidentialité") }.buttonStyle(PressStyle())
        }
    }

    // MARK: Le code

    @ViewBuilder private func code(_ to: String) -> some View {
        title("Tape ton code")
        text((model.full ? "Tape le dernier code reçu à \(to)." : "Un code à 6 chiffres part vers \(to).") + " Il est valable 10 minutes et ne sert qu’une fois.")
        if let error = model.error { Problem(text: error) }
        if let notice = model.notice { Label(notice, systemImage: "checkmark").font(.subheadline.bold()).foregroundStyle(T.cobalt) }
        Field(label: "Code à 6 chiffres", focused: coding) {
            TextField("", text: $model.code)
                .textContentType(.oneTimeCode).keyboardType(.numberPad).font(.title.bold().monospacedDigit()).multilineTextAlignment(.center)
                .focused($coding)
                .onChange(of: model.code) { typed in
                    let digits = CodeMail.digits(typed)
                    if digits != typed { model.code = digits } else if digits.count == CodeMail.length { model.verify() } // collé ou proposé par iOS : il part tout seul
                }
        }
        .task { coding = true }
        Button { model.verify() } label: { waiting("Valider", .verify) }
            .buttonStyle(ActStyle(main: true)).disabled(model.code.count < CodeMail.length)
        VStack(alignment: .leading, spacing: T.s3) {
            Text("Rien reçu\u{00A0}? Regarde dans les indésirables, et vérifie l’adresse.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: T.s2) {
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    let left = Int(model.nextCode.timeIntervalSince(tick.date).rounded(.up))
                    Button(left > 0 ? "Nouveau code dans \(Self.wait(left))" : "Renvoyer un code") { model.sendCode(again: true) }.buttonStyle(SmallAct()).monospacedDigit().disabled(left > 0 || model.doing != nil)
                }
                Button("Changer d’adresse") { model.changeEmail() }.buttonStyle(SmallAct()).disabled(model.doing != nil)
            }
        }
    }
    private static func wait(_ seconds: Int) -> String { seconds < 90 ? "\(seconds) s" : "\((seconds + 59) / 60) min" }

    // MARK: Attendre

    private func waiting(_ label: String, _ ask: LoginAsk) -> some View {
        HStack(spacing: T.s2) { if model.doing == ask { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") }; Text(label) }
    }
    private func busy(_ tint: Color, on color: Color) -> some View { Capsule().fill(color).overlay(ProgressView().tint(tint)).accessibilityElement().accessibilityLabel("Un instant") }
    private func wait(_ label: String) -> some View { HStack(spacing: T.s3) { ProgressView().tint(T.cobalt); Text(label).font(.body.bold()).foregroundStyle(T.cobalt) }.accessibilityElement(children: .combine).padding(.vertical, T.s4) }
}

/// Le bouton d'Apple, dessiné et traduit par iOS : ni sa forme, ni ses mots, ni ses couleurs ne nous appartiennent.
private struct AppleButton: UIViewRepresentable {
    let action: () -> Void
    func makeCoordinator() -> Target { Target(action) }
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .black)
        button.cornerRadius = T.actionH / 2
        button.addTarget(context.coordinator, action: #selector(Target.tap), for: .touchUpInside)
        return button
    }
    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) { context.coordinator.action = action }
    final class Target: NSObject {
        var action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}
