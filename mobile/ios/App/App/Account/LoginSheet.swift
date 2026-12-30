import AuthenticationServices
import SwiftUI

/// Se connecter, ou créer son passeport : c'est le même geste, le site ouvre le compte à la première connexion.
/// Une affiche Cobalt, déchirée sur le papier où l'on répond. Clavier levé, elle se réduit à son titre : le champ et son bouton restent en vue.
struct LoginSheet: View {
    @ObservedObject var model: LoginModel
    let turn: Int
    /// En plein écran, le Cobalt monte sous l'heure ; en feuille, le système laisse une bande au-dessus.
    var whole = false
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var typing: Bool
    /// À part : le champ de l'adresse, en partant, reprenait au code le clavier qu'il venait d'avoir.
    @FocusState private var coding: Bool
    /// Les conditions se lisent par-dessus, sans perdre ce qui est tapé.
    @State private var reading: Page?
    private struct Page: Identifiable { let id: String }

    /// Où l'on en est. Chaque étape a son affiche ; toutes ont le même titre, à la même taille.
    private enum Step: Equatable { case start, code, link, opened }
    private var step: Step { model.opened != nil ? .opened : model.link != nil || model.doing == .link ? .link : model.codeFor != nil ? .code : .start }
    private var held: Bool { model.doing == .link }

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head(g.size.width).zIndex(1)
                    VStack(alignment: .leading, spacing: T.s4) { answers }
                        .padding(.horizontal, T.s4).padding(.top, T.s4).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading).background(T.crema)
                }
                .animation(still ? nil : Motion.change, value: typing || coding)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .overlay(alignment: .top) { if !(typing || coding) { Color.clear.frame(height: T.s4 + T.tap + T.s1).background(T.cobalt.ignoresSafeArea(edges: .top)).allowsHitTesting(false).accessibilityHidden(true) } } // la page défile sous la croix, jamais ses mots ; clavier levé, le titre est à côté d'elle
        .overlay(alignment: .topLeading) { CloseCut { dismiss() }.disabled(held).padding(.top, T.s4).padding(.leading, T.s4) }
        .overlay(alignment: .top) {
            if whole { StatusPaper(tone: .cobalt) }
            else { SheetHandle(ink: T.crema).padding(.top, T.s2) } // la poignée des autres feuilles, dans l'encre de celle-ci
        }
        .pullsDown(locked: held)
        .background { VStack(spacing: 0) { T.cobalt.frame(height: 260); T.crema }.ignoresSafeArea() } // tirée vers le bas, l'affiche continue
        .tint(T.cobalt)
        .environment(\.shellTab, nil)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden).modifier(SharpSheet())
        .interactiveDismissDisabled(held) // le lien est parti : on attend de pouvoir dire quel compte il a ouvert
        .sheet(item: $reading) { ReadingSheet(path: $0.id).covering() }
        .onDisappear { model.closed(turn) }
    }

    // MARK: L'affiche

    /// Le titre de l'étape, coupé à la main : des lignes assez courtes pour garder toutes la même taille.
    private var title: String {
        switch step {
        case .opened: "Compte\nouvert"
        case .link: "Se connecter\navec\nce lien\u{00A0}?"
        case .code: "Tape\nton code"
        case .start: model.confirming != nil ? "C’est bien\ntoi\u{00A0}?" : aim?.title ?? "Chaque café,\nune page\nde plus"
        }
    }
    private var pose: GrainPose {
        switch step {
        case .opened: .approved
        case .link, .code: .message
        case .start: model.confirming != nil ? .locked : .checkIn
        }
    }
    private func head(_ width: CGFloat) -> some View {
        LoginPoster(title: title, note: step == .start && model.confirming == nil ? aim?.what : nil, pose: pose, wide: step == .start && model.confirming == nil && aim == nil, small: typing || coding, width: width)
    }

    // MARK: Le papier

    @ViewBuilder private var answers: some View {
        switch step {
        case .opened: arrived(model.opened ?? "")
        case .link: question
        case .code: code(model.codeFor ?? "")
        case .start: start
        }
    }
    private func text(_ text: String) -> some View { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }

    // MARK: Un lien reçu

    @ViewBuilder private var question: some View {
        if router.signedIn != false { text(router.signedIn == true ? "Un compte est déjà ouvert sur cet iPhone. Celui du lien prendra sa place." : "Si un compte est ouvert sur cet iPhone, celui du lien prendra sa place.") }
        text("Continue seulement si tu viens de demander ce lien toi-même.")
        if let error = model.error { Problem(text: error) }
        if held { wait("On ouvre ton lien…") } else {
            Button("Me connecter") { model.acceptLink() }.buttonStyle(ActStyle(main: true)).padding(.top, T.s2)
            Button("Ne pas l’ouvrir") { dismiss() }.buttonStyle(ActStyle())
        }
    }
    @ViewBuilder private func arrived(_ email: String) -> some View {
        Group {
            if email.isEmpty { text("Un compte est ouvert sur cet iPhone, mais le site n’a pas dit son adresse. Vérifie-la dans Réglages.") } else {
                text("Tu es connecté avec cette adresse\u{00A0}:")
                Text(email).font(.title3.bold()).foregroundStyle(T.cobalt).textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.paperHi)
            }
        }
        .onAppear { model.told() }
        if model.unsaved { text(LoginModel.nothing) }
        Button("Continuer") { model.keepOpened() }.buttonStyle(ActStyle(main: true)).padding(.top, T.s2)
        Button("Ce n’est pas mon compte") { model.refuseOpened() }.buttonStyle(ActStyle()).accessibilityHint("Le ferme sur cet iPhone")
    }

    // MARK: Choisir comment

    /// Ce qu'on voulait faire en arrivant ici. L'écran d'où l'on vient le reprend, et le redemande si ça engage (AppRouter.wish).
    private var aim: (title: String, what: String?)? {
        switch router.wish {
        case .stamp(let cafe): ("Connecte-toi\npour\ntamponner", cafe.shortName)
        case .favorite(let cafe): ("Connecte-toi\npour garder\nce café", cafe.shortName)
        case .exchange(let id): ("Connecte-toi\npour\néchanger", router.shop.shop?.item(id)?.name)
        case .write: ("Connecte-toi\npour écrire", nil)
        case nil: nil
        }
    }

    @ViewBuilder private var start: some View {
        if model.confirming != nil { text(model.reason.ask) } else if !size.isAccessibilitySize { pitch } // très grand texte : il remplissait la feuille, il passe après les boutons
        if let error = model.error { Problem(text: error) }
        VStack(spacing: T.s3) {
            AppleButton(height: appleH) { model.apple() }.frame(height: appleH).accessibilityHidden(model.doing == .apple).overlay { if model.doing == .apple { appleBusy } }
            Button { model.google() } label: {
                HStack(spacing: T.s2) { Image("IconGoogle").resizable().frame(width: 20, height: 20).accessibilityHidden(true); Text("Continuer avec Google") }
            }
            .buttonStyle(ActStyle(busy: model.doing == .google))
        }
        HStack(spacing: T.s3) { Hairline(); Text("ou par e-mail").font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: !size.isAccessibilitySize, vertical: true).layoutPriority(1); Hairline() }.accessibilityElement(children: .combine)
        Field(label: "Adresse e-mail", focused: typing) {
            TextField("", text: $model.email, prompt: Text("toi@exemple.be").foregroundColor(T.muted))
                .textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.send).focused($typing).onSubmit { model.sendCode() }
        }
        Button("Recevoir un code") { typing = false; model.sendCode() }
            .buttonStyle(ActStyle(main: true, busy: model.doing == .code)).disabled(model.email.isEmpty)
        if model.full { Button("Taper le dernier code reçu") { typing = false; model.useLastCode() }.buttonStyle(SmallAct()).disabled(model.doing != nil) }
        if model.confirming == nil, size.isAccessibilitySize { pitch }
        legal
    }
    /// Le libellé d'Apple suit la hauteur de son bouton, pas la taille du texte.
    private var appleH: CGFloat { size.isAccessibilitySize ? 76 : T.actionH }
    private var pitch: some View {
        text(aim != nil ? "Ouvre ou crée ton passeport\u{00A0}: on revient juste après là où tu en étais. Pas de mot de passe à retenir." : "Ouvre ou crée ton passeport\u{00A0}: gagne des stickers et des woffees, les points de la maison. Pas de mot de passe à retenir.")
    }

    /// Une phrase, ses deux liens dedans. VoiceOver la lit d'un trait, puis chaque lien.
    private var legal: some View {
        Flow(spacing: T.s1) {
            words("En continuant, tu acceptes nos", said: "En continuant, tu acceptes nos conditions et notre politique de confidentialité.")
            page("conditions", "/fr/conditions/")
            words("et notre politique de")
            page("confidentialité", end: ".", "/fr/confidentialite/")
        }
        .font(.footnote).foregroundStyle(T.muted).accessibilityElement(children: .contain)
    }
    /// Un mot par vue, pour passer à la ligne avec les liens. `said` : la phrase entière, portée par le premier.
    private func words(_ text: String, said: String? = nil) -> some View {
        ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { n, word in Text(word).accessibilityLabel(said ?? "").accessibilityHidden(n > 0 || said == nil) }
    }
    /// Le doigt a 13 pt de plus au-dessus et en dessous, sans écarter les lignes.
    private func page(_ name: String, end: String = "", _ path: String) -> some View {
        Button { reading = Page(id: path) } label: { (Text(name).bold().underline().foregroundColor(T.cobalt) + Text(end)).padding(.vertical, 13) }
            .buttonStyle(PressStyle()).padding(.vertical, -13).accessibilityLabel(name.capitalized)
    }

    // MARK: Le code

    @ViewBuilder private func code(_ to: String) -> some View {
        text((model.full ? "Tape le dernier code reçu à \(to)." : "Un code à 6 chiffres part vers \(to).") + " Il est valable 10 minutes et ne sert qu’une fois.")
        if let error = model.error { Problem(text: error) }
        if let notice = model.notice { Label(notice, kit: .check, size: 18).font(.subheadline.bold()).foregroundStyle(T.cobalt) }
        Field(label: "Code à 6 chiffres", focused: coding, tall: 72, wrong: model.error != nil) {
            TextField("", text: $model.code)
                .textContentType(.oneTimeCode).keyboardType(.numberPad).font(.largeTitle.bold().monospacedDigit()).multilineTextAlignment(.center)
                .focused($coding)
                .onChange(of: model.code) { typed in
                    let digits = CodeMail.digits(typed)
                    if digits != typed { model.code = digits } else if digits.count == CodeMail.length { model.verify() } // collé ou proposé par iOS : il part tout seul
                }
        }
        .task { coding = true }
        Button("Valider") { model.verify() }
            .buttonStyle(ActStyle(main: true, busy: model.doing == .verify)).disabled(model.code.count < CodeMail.length)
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
    private static func wait(_ seconds: Int) -> String { seconds < 90 ? "\(seconds)\u{00A0}s" : "\((seconds + 59) / 60)\u{00A0}min" }

    // MARK: Attendre

    /// Par-dessus le bouton d'Apple, dans ses couleurs, le temps de la réponse.
    private var appleBusy: some View {
        Capsule().fill(.black).overlay { HStack(spacing: T.s2) { GrainTurn(); Text("Un instant").font(.body.bold()) }.foregroundStyle(.white) }
            .accessibilityElement(children: .ignore).accessibilityLabel("Un instant")
    }
    private func wait(_ label: String) -> some View { HStack(spacing: T.s3) { GrainTurn(side: 24); Text(label).font(.body.bold()) }.foregroundStyle(T.cobalt).accessibilityElement(children: .combine).padding(.vertical, T.s4) }
}

/// L'affiche d'une étape : le titre, ce qu'on allait faire, et le grain dans son disque Miel, coupé par le bord et posé sur la déchirure.
private struct LoginPoster: View {
    let title: String
    /// Le café ou l'offre qu'on allait toucher.
    let note: String?
    let pose: GrainPose
    /// L'accueil : ses deux dernières lignes sont courtes, le disque monte à côté d'elles sans les toucher. La feuille tient ainsi jusqu'à sa mention légale.
    let wide: Bool
    /// Le clavier est levé.
    let small: Bool
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still

    /// Tout suit la largeur : 43 pour le titre sur 393 pt, moins sur un petit iPhone.
    private var k: CGFloat { min(1, max(0.7, width / 393)) }
    private var disc: CGFloat { (wide ? 132 : 120) * k }
    /// Le papier reste le même d'une étape à l'autre : seuls le titre et le grain changent.
    private static let edge = TornEdge(.bottom, depth: 10, seed: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterFit(small ? title.replacingOccurrences(of: "\n", with: " ") : title, tone: .cobalt, cap: small ? 24 : 43 * k, lines: 1...2)
                .id(title) // une autre étape : le titre se découvre de nouveau
                .padding(.leading, small ? T.tap + T.s4 : 0)
                .frame(maxWidth: .infinity, minHeight: small ? T.tap : nil, alignment: .leading)
            if !small { foot.transition(.asymmetric(insertion: .identity, removal: still ? .identity : .unveil(.top))) }
        }
        .padding(.top, small ? T.s4 : 68).padding(.horizontal, T.s4).padding(.bottom, small ? T.s5 : size.isAccessibilitySize ? T.s5 + 10 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { T.cobalt.clipShape(Self.edge).background { T.crema.padding(.top, T.s5).padding(.bottom, -1) }.ignoresSafeArea(edges: .top) }
    }
    /// Le clavier levé le couvre par le bas ; il revient avec son grain.
    @ViewBuilder private var foot: some View {
        if size.isAccessibilitySize { words } else {
            HStack(alignment: .bottom, spacing: T.s3) {
                words.padding(.bottom, T.s5)
                Spacer(minLength: 0)
                grain.id(pose).unveil(from: .trailing)
            }
            .padding(.top, wide ? -disc * 0.6 : 0)
        }
    }
    @ViewBuilder private var words: some View {
        if let note { Text(note).font(.bowlby(20)).foregroundStyle(T.miel).fixedSize(horizontal: false, vertical: true).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0) }
    }
    /// L'écran coupe le disque, jamais le grain : il se tient un peu à gauche du centre.
    private var grain: some View {
        GrainView(pose).frame(width: disc * 0.94).offset(x: -disc * 0.08).frame(width: disc, height: disc).background(T.miel, in: Circle())
            .padding(.trailing, -T.s4 - disc * 0.11).accessibilityHidden(true)
    }
}

/// Une feuille de papier : ses coins restent vifs.
private struct SharpSheet: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 16.4, *) { content.presentationCornerRadius(0) } else { content } }
}

/// Le bouton d'Apple, dessiné et traduit par iOS : ni sa forme, ni ses mots, ni ses couleurs ne nous appartiennent.
private struct AppleButton: UIViewRepresentable {
    let height: CGFloat, action: () -> Void
    init(height: CGFloat, action: @escaping () -> Void) { self.height = height; self.action = action }
    func makeCoordinator() -> Target { Target(action) }
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .black)
        button.cornerRadius = height / 2
        button.addTarget(context.coordinator, action: #selector(Target.tap), for: .touchUpInside)
        return button
    }
    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) { context.coordinator.action = action; button.cornerRadius = height / 2 }
    final class Target: NSObject {
        var action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}
