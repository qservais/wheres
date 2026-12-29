import SwiftUI

/// Le bon et ce qu'on en fait : le présenter, ses conditions, le ranger une fois servi. Le code ne se montre qu'au comptoir, et ne reste que le temps de cet écran : il quitte la mémoire à la
/// fermeture, et l'écran le couvre dès que l'app n'est plus devant (sélecteur d'apps, appel, centre de contrôle).
struct BonView: View {
    let id: String
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var asking = false
    @State private var note: String?

    private var guest: Bool { router.signedIn == false }
    private var lost: Bool { !guest && model.bon == nil && model.bonState == .failed }
    private var gone: Bool { !guest && model.bon == nil && model.bonState == .missing }

    var body: some View {
        ShopPage(title: "Mon bon", tone: gone ? .praline : .miel, lost: lost, kept: "Ton bon est toujours à toi.", active: active, read: { await model.present(id) }, retry: model.retry) {
            if guest {
                SceneState(tone: .miel, title: "Ton passeport t’attend", text: "Connecte-toi pour présenter ton bon.", pose: .welcome) { Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true)) }.topTitle()
            } else if let open = model.bon, active {
                TimelineView(.everyMinute) { tick in page(open, now: Clock.now(tick.date)) }
            } else if gone {
                SceneState(tone: .praline, title: "Bon introuvable", text: "Il n’est pas dans tes bons.", pose: .empty) { Button("Voir mes bons") { router.nav.path = Stack.onTop(.shop(.bons), in: Array(router.nav.path.dropLast())) }.buttonStyle(ActStyle(main: true)) }.topTitle()
            } else {
                BonCounter(seed: id) { EmptySlot(.rect, tone: .miel).frame(height: 300) }
                Waiting(label: "Chargement de ton bon").frame(height: 160)
            }
        }
        .onChange(of: active) { if !$0 { model.close(id) } }
        .onDisappear { model.close(id) }
        #if DEBUG
        .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("bon:"), Debug.mayWrite(step) else { return }; router.anchor = nil; if step == "bon:demander" { asking = true } else if step == "bon:presenter" { model.counter = .init(id: id, forgets: false) } else { use(); use() } }
        #endif
    }

    /// Le bon posé sur le comptoir Miel, un seul grand ticket ; ce qu'il faut savoir, dessous, sur le papier.
    private func page(_ open: BonOuvert, now: Date) -> some View {
        let bon = open.bon, today = Heure.key(now), usable = bon.usable(on: today), big = size.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            BonCounter(seed: id) {
                if model.bonState == .failed { Caution(text: "\(Trouble.now.title)\u{00A0}: on n’a pas pu vérifier si ce bon a déjà servi.") }
                if usable, big { present } // très grand texte : l'action avant le ticket, qui prend tout l'écran
                TicketCard(notch: 11) { face(bon, usable: usable, now: now) } stub: { foot(bon, usable: usable, now: now, acts: usable && !big) }
                    .foregroundStyle(T.cobalt)
            }
            VStack(alignment: .leading, spacing: T.s5) {
                if let note { Text(note).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).id(note).transition(.asymmetric(insertion: .unveil(.top), removal: .identity)) } // la réponse se découvre, bord net
                HStack(alignment: .top, spacing: T.s5) {
                    about(open, usable: usable, now: now).frame(maxWidth: .infinity, alignment: .leading)
                    if !big, let photo = router.store.cafe(bon.cafe.route)?.photo { // l'endroit où il sert, à reconnaître dans la rue
                        PrintedPhoto(photo, key: bon.cafe.slug, width: 480, ratio: PhotoFrame.portrait).taped(3).frame(width: 132).accessibilityHidden(true)
                    }
                }
                VStack(spacing: 0) {
                    if let cafe = router.store.cafe(bon.cafe.route) { Button { router.route(cafe.url, fromWeb: true) } label: { NavRow(title: "Voir \(bon.cafe.name)", kit: .coffee) }.buttonStyle(PressStyle()) }
                    if usable, bon.counter { manage }
                }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5)
        }
        .onChange(of: today) { model.lapse(on: $0) }
    }
    private func face(_ bon: Shop.Bon, usable: Bool, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            Text(bon.cafe.name).font(.headline)
            PosterFit(CouponTitle.cut(bon.title), tone: .crema, cap: 74).topTitle()
            if !usable { Text(bon.said(now: now)).font(.title3.bold()) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2)
    }
    private func foot(_ bon: Shop.Bon, usable: Bool, now: Date, acts: Bool) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            VStack(alignment: .leading, spacing: 2) {
                if usable { BonUntil(bon: bon, now: now).font(.body.bold()) }
                Text(bon.cafe.address).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
            if acts { present }
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, T.s1)
    }
    private func about(_ open: BonOuvert, usable: Bool, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if let about = open.about { Text(about) }
            if usable { Text("Un bon sert une seule fois, uniquement dans ce café.") }
            if let got = open.gotOn { Text("Obtenu le \(Shop.day(got, now: now)).") }
        }
        .font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }

    private var present: some View {
        Button("Présenter") { Haptic.action(); model.counter = .init(id: id, forgets: false) }.buttonStyle(ActStyle(main: true, on: size.isAccessibilitySize ? .miel : .crema)).accessibilityHint("Affiche le code en grand, pour le comptoir")
    }

    /// Le ranger n'est pas le présenter : avec un code comptoir, personne d'autre que le membre ne dit au site qu'il a servi.
    private var manage: some View {
        Button { asking = true } label: { NavRow(title: "Je l’ai utilisé", kit: .check, busy: model.busy == id, leads: false) }
            .buttonStyle(PressStyle()).disabled(model.busy != nil)
            .alert("Tu as utilisé ce bon\u{00A0}?", isPresented: $asking) {
                Button("Je l’ai utilisé") { use() }
                Button("Annuler", role: .cancel) {}
            } message: { Text("Le café ne nous prévient pas, c’est à toi de le dire. Ton bon passera dans «\u{00A0}Utilisés ou expirés\u{00A0}» et son code ne s’affichera plus. C’est définitif.") }
    }

    private func use() {
        note = nil
        Task {
            guard let out = await model.use(id) else { return }
            if out == .guest { return router.learned(signedIn: false) }
            withAnimation(still ? nil : Motion.change) { note = out == .done ? "C’est noté. Ton bon est rangé dans «\u{00A0}Utilisés ou expirés\u{00A0}»." : out.saidOfUse }
            if let note { UIAccessibility.post(notification: .announcement, argument: note) }
        }
    }
}

/// Le comptoir Miel où le bon est posé, déchiré en bas.
private struct BonCounter<Content: View>: View {
    let seed: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) { content }
            .padding(.horizontal, T.s4).padding(.top, 68).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
            .background { T.miel.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(seed))) }
    }
}

/// Le code, entier : le plus grand qui tienne sur une ligne ; trop long même en petit, il passe à la ligne. Couvert dès que l'app n'est plus devant.
struct BonCode: View {
    let code: String
    private static let sizes: [CGFloat] = [120, 108, 96, 86, 78, 70, 62, 54, 46, 40, 34, 28]
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let front = phase == .active
        VStack(alignment: .leading, spacing: T.s1) {
            Text("Ton code").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            Group {
                if front {
                    ViewThatFits(in: .horizontal) {
                        ForEach(Self.sizes, id: \.self) { Text(code).font(face($0)).lineLimit(1).fixedSize() }
                        Text(code).font(face(34)).multilineTextAlignment(.leading)
                    }
                    .textSelection(.enabled)
                } else { Text("Code masqué").font(face(24)) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .accessibilityLabel(front ? BonOuvert.spelled(code) : "Code masqué")
        }
        .transaction { $0.animation = nil } // la photo du sélecteur d'apps se prend tout de suite : rien ne s'efface en fondu
        .accessibilityElement(children: .combine)
    }
    private func face(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
}

/// Au comptoir : un écran entier de Miel, le code sur une bande de papier d'un bord à l'autre, puis ce que c'est, où, jusqu'à quand.
/// Lisible à bout de bras, sans barre, sans mascotte, sans mouvement, et rien d'autre à toucher que la sortie.
struct CounterView: View {
    let id: String
    @ObservedObject var model: ShopModel
    /// Ouvert d'un ticket : le code part avec l'écran, et ses conditions restent à portée. Depuis le détail, c'est le détail qui le garde.
    var forgets = false
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    /// Le détail prend la suite : le code lui reste.
    @State private var handed = false

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let open = model.bon, open.bon.id == id { TimelineView(.everyMinute) { tick in counter(open, now: Clock.now(tick.date), tall: g.size.height) } }
                    else if model.bonState == .failed { Unavailable(kept: "Ton bon est toujours à toi.") { Task { await model.present(id) } }.padding(.top, T.s5) }
                    else if model.bonState == .missing { StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", pose: .empty) { EmptyView() }.padding(.top, T.s5) }
                    else { waiting }
                }
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .top)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack { Spacer(); CloseCut { dismiss() } }
                .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.miel)
        }
        .background(T.miel.ignoresSafeArea()).tint(T.cobalt)
        .task(id: router.rereads) { await model.present(id) } // de retour dans l'app : il a pu servir entre-temps
        .onDisappear { if forgets, !handed { model.close(id) } }
        .accessibilityAction(.escape) { dismiss() }
    }

    private var waiting: some View {
        VStack(spacing: T.s5) {
            EmptySlot(.rect, tone: .miel).frame(height: 190).padding(.horizontal, T.s4)
            Waiting(label: "Chargement de ton bon").frame(height: 160)
        }
        .padding(.top, T.s5)
    }

    private func counter(_ open: BonOuvert, now: Date, tall: CGFloat) -> some View {
        let bon = open.bon, today = Heure.key(now), usable = bon.usable(on: today)
        return VStack(alignment: .leading, spacing: T.s5) {
            if model.bonState == .failed { Caution(text: "\(Trouble.now.title)\u{00A0}: on n’a pas pu vérifier si ce bon a déjà servi.").padding(.horizontal, T.s4) }
            band(open, usable: usable, now: now)
            place(bon, usable: usable, now: now).padding(.horizontal, T.s4)
            Spacer(minLength: 0)
            if forgets { Button { handed = true; dismiss(); router.nav.push(.shop(.bon(id))) } label: { MoreText(text: "Détails du bon") }.buttonStyle(PressStyle()).padding(.horizontal, T.s4) }
        }
        .foregroundStyle(T.cobalt).padding(.top, T.s3).padding(.bottom, T.s4).frame(minHeight: tall, alignment: .top)
        .onChange(of: today) { model.lapse(on: $0) }
    }
    /// Le papier du code : d'un bord à l'autre, bords nets. Rien ne le penche, rien ne le tamponne.
    private func band(_ open: BonOuvert, usable: Bool, now: Date) -> some View {
        let bon = open.bon
        return VStack(alignment: .leading, spacing: T.s3) {
            if usable, let code = open.code { BonCode(code: code) } else { Text(bon.said(now: now)).font(.title2.bold()) }
            if usable { Text(bon.counter ? "Le café encode ce code à sa caisse." : "Le café valide le bon avec ce code.").font(.body.weight(.semibold)) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, T.s4).padding(.vertical, T.s6).frame(maxWidth: .infinity, alignment: .leading).background(T.paperHi)
        .overlay(alignment: .top) { T.cobalt.frame(height: T.strokeBold) }.overlay(alignment: .bottom) { T.cobalt.frame(height: T.strokeBold) }
    }
    private func place(_ bon: Shop.Bon, usable: Bool, now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterFit(CouponTitle.cut(bon.title), tone: .miel, cap: 58, slams: false)
            VStack(alignment: .leading, spacing: T.s1) {
                Text(bon.cafe.name).font(.title2.bold())
                Text(bon.cafe.address).font(.body)
            }
            if usable { BonUntil(bon: bon, now: now).font(.title3.bold()) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}

private struct BonUntil: View {
    let bon: Shop.Bon, now: Date
    var body: some View { Text(bon.lastDay.map { Shop.until($0, now: now, long: true) } ?? "Sans date limite") }
}
