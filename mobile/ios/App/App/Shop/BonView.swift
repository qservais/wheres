import SwiftUI

/// Le bon et ce qu'on en fait : le présenter, ses conditions, le ranger une fois servi. Le code ne se montre qu'au comptoir, et ne reste que le temps de cet écran : il quitte la mémoire à la
/// fermeture, et l'écran le couvre dès que l'app n'est plus devant (sélecteur d'apps, appel, centre de contrôle).
struct BonView: View {
    let id: String
    @ObservedObject var model: ShopModel
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @State private var asking = false
    @State private var note: String?
    /// Le bon a été vu encore bon sur cet écran : son cachet se frappe sous les yeux. Sinon il est déjà sec.
    @State private var seen = false
    @State private var blow = 1.0

    var body: some View {
        PageFrame(title: "Mon bon", active: active, read: { await model.present(id) }) {
            if router.signedIn == false {
                StateMessage(title: "Ton passeport t’attend", text: "Connecte-toi pour présenter ton bon.") { Button("Me connecter") { Haptic.action(); router.signIn() }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
            } else if let open = model.bon, active {
                TimelineView(.everyMinute) { tick in ticket(open, now: Clock.now(tick.date)) }
            } else {
                switch model.bonState {
                case .missing: StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", drawing: "Vide") { Button("Voir mes bons") { router.nav.path = Stack.onTop(.shop(.bons), in: Array(router.nav.path.dropLast())) }.buttonStyle(ActStyle()) }.padding(.vertical, T.s4)
                case .failed: Unavailable(kept: "Ton bon est toujours à toi.") { model.retry() }.padding(.vertical, T.s4)
                case .waiting, .read: Waiting(label: "Chargement de ton bon").frame(height: 240)
                }
            }
        }
        .modifier(Hammer(share: blow))
        .onChange(of: active) { if !$0 { model.close(id); seen = false } }
        .onDisappear { model.close(id) }
        #if DEBUG
        .onChange(of: router.anchor) { step in guard active, let step, step.hasPrefix("bon:"), Debug.mayWrite(step) else { return }; router.anchor = nil; if step == "bon:demander" { asking = true } else if step == "bon:presenter" { model.counter = .init(id: id, forgets: false) } else { use(); use() } }
        #endif
    }

    private func ticket(_ open: BonOuvert, now: Date) -> some View {
        let bon = open.bon, today = Heure.key(now), usable = bon.usable(on: today)
        return VStack(alignment: .leading, spacing: T.s5) {
            if model.bonState == .failed { OfflineBanner(text: "\(Trouble.now.title)\u{00A0}: on n’a pas pu vérifier si ce bon a déjà servi.") }
            if usable, size.isAccessibilitySize { present } // très grand texte : l'action avant le ticket, qui prend tout l'écran
            TicketCard {
                VStack(spacing: T.s3) {
                    Text(bon.cafe.name).font(.headline)
                    PosterText(text: bon.title, font: .lead).accessibilityLabel(bon.title).accessibilityAddTraits(.isHeader)
                    if !usable { BonCachet(bon: bon, side: 176, now: now, live: seen && model.counter == nil, blow: $blow) } // sous l'écran du comptoir, c'est lui qui frappe
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2)
            } stub: {
                VStack(spacing: 2) {
                    BonUntil(bon: bon, now: now).font(.subheadline.bold())
                    Text(bon.cafe.address).font(.subheadline)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(T.cobalt).modifier(Dent(share: blow)).onAppear { if usable { seen = true } }
            if let note { Text(note).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            if usable, !size.isAccessibilitySize { present }
            VStack(alignment: .leading, spacing: T.s2) {
                if let about = open.about { Text(about) }
                if usable { Text("Un bon sert une seule fois, uniquement chez \(bon.cafe.name).") }
                if let got = open.gotOn { Text("Obtenu le \(Shop.day(got, now: now)).") }
            }
            .font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                if let cafe = router.store.cafe(bon.cafe.route) { Button { router.route(cafe.url, fromWeb: true) } label: { NavRow(title: "Voir \(bon.cafe.name)", icon: "cup.and.saucer") }.buttonStyle(PressStyle()) }
                if usable, bon.counter { manage }
            }
        }
        .onChange(of: today) { model.lapse(on: $0) }
    }

    private var present: some View {
        Button("Présenter") { Haptic.action(); model.counter = .init(id: id, forgets: false) }.buttonStyle(ActStyle(main: true)).accessibilityHint("Affiche le code en grand, pour le comptoir")
    }

    /// Le ranger n'est pas le présenter : avec un code comptoir, personne d'autre que le membre ne dit au site qu'il a servi.
    private var manage: some View {
        Button { asking = true } label: { NavRow(title: "Je l’ai utilisé", icon: "checkmark", busy: model.busy == id, leads: false) }
            .buttonStyle(PressStyle()).disabled(model.busy != nil)
            .alert("Tu as utilisé ce bon ?", isPresented: $asking) {
                Button("Je l’ai utilisé") { use() }
                Button("Annuler", role: .cancel) {}
            } message: { Text("Le café ne nous prévient pas, c’est à toi de le dire. Ton bon passera dans « Utilisés ou expirés » et son code ne s’affichera plus. C’est définitif.") }
    }

    private func use() {
        note = nil
        Task {
            guard let out = await model.use(id) else { return }
            if out == .guest { return router.learned(signedIn: false) }
            note = out == .done ? "C’est noté. Ton bon est rangé dans « Utilisés ou expirés »." : out.saidOfUse
            if out != .done, let note { UIAccessibility.post(notification: .announcement, argument: note) }
        }
    }
}

/// Le code, entier : le plus grand qui tienne sur une ligne ; trop long même en petit, il passe à la ligne. Couvert dès que l'app n'est plus devant.
struct BonCode: View {
    let code: String
    private static let sizes: [CGFloat] = [120, 108, 96, 86, 78, 70, 62, 54, 46, 40, 34, 28]
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let front = phase == .active
        VStack(spacing: T.s1) {
            Text("Ton code").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            Group {
                if front {
                    ViewThatFits(in: .horizontal) {
                        ForEach(Self.sizes, id: \.self) { Text(code).font(face($0)).lineLimit(1).fixedSize() }
                        Text(code).font(face(34)).multilineTextAlignment(.center)
                    }
                    .textSelection(.enabled)
                } else { Text("Code masqué").font(face(24)) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 72)
            .accessibilityLabel(front ? BonOuvert.spelled(code) : "Code masqué")
        }
        .transaction { $0.animation = nil } // la photo du sélecteur d'apps se prend tout de suite : rien ne s'efface en fondu
        .accessibilityElement(children: .combine)
    }
    private func face(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
}

/// Au comptoir : le code, le café, jusqu'à quand. Lisible à bout de bras, sans barre, et rien d'autre à toucher que la sortie.
struct CounterView: View {
    let id: String
    @ObservedObject var model: ShopModel
    /// Ouvert d'un ticket : le code part avec l'écran, et ses conditions restent à portée. Depuis le détail, c'est le détail qui le garde.
    var forgets = false
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    /// Le détail prend la suite : le code lui reste.
    @State private var handed = false
    /// Le code a été montré ici : s'il sert maintenant, le cachet se frappe à sa place. Rouvert plus tard, il est déjà sec.
    @State private var seen = false
    @State private var blow = 1.0
    @State private var codeH: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: T.s5) {
                    if let open = model.bon, open.bon.id == id { TimelineView(.everyMinute) { tick in ticket(open, now: Clock.now(tick.date), room: g.size) } }
                    else if model.bonState == .failed { Unavailable(kept: "Ton bon est toujours à toi.") { Task { await model.present(id) } } }
                    else if model.bonState == .missing { StateMessage(title: "Bon introuvable", text: "Il n’est pas dans tes bons.", drawing: "Vide") { EmptyView() } }
                    else { Waiting(label: "Chargement de ton bon").frame(height: 240) }
                }
                .padding(.horizontal, T.s4).padding(.bottom, T.s4).frame(maxWidth: .infinity, minHeight: g.size.height)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.body.bold()).dynamicTypeSize(.large).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).background(Circle().fill(T.paperHi)).overlay(Circle().strokeBorder(T.hairline, lineWidth: T.stroke)).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel("Fermer")
            }
            .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.crema)
        }
        .modifier(Hammer(share: blow))
        .background(T.crema.ignoresSafeArea()).tint(T.cobalt)
        .task(id: router.rereads) { await model.present(id) } // de retour dans l'app : il a pu servir entre-temps
        .onDisappear { if forgets, !handed { model.close(id) } }
        .accessibilityAction(.escape) { dismiss() }
    }

    @ViewBuilder private func ticket(_ open: BonOuvert, now: Date, room: CGSize) -> some View {
        let bon = open.bon, today = Heure.key(now), usable = bon.usable(on: today), side = max(140, min(248, room.width * 0.66, room.height * 0.34))
        if model.bonState == .failed { OfflineBanner(text: "\(Trouble.now.title)\u{00A0}: on n’a pas pu vérifier si ce bon a déjà servi.") }
        TicketCard {
            VStack(spacing: T.s5) {
                Spacer(minLength: 0)
                ZStack { // le code et le cachet à la même place, de la même hauteur : la ligne de découpe ne bouge pas
                    if !usable { BonCachet(bon: bon, side: side, now: now, live: seen, blow: $blow) }
                    else if let code = open.code {
                        BonCode(code: code).background { GeometryReader { c in Color.clear.onAppear { codeH = c.size.height; seen = true }.onChange(of: c.size.height) { codeH = $0 } } }
                    } else { Text(bon.said(now: now)).font(.title2.bold()) }
                }
                .frame(maxWidth: .infinity, minHeight: max(side * 0.86, codeH))
                if size.isAccessibilitySize { place(bon, now) } else { gift(bon, usable) } // très grand texte : où et jusqu'à quand, avant le reste
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.center).padding(.vertical, T.s2)
        } stub: {
            VStack(spacing: T.s2) { if size.isAccessibilitySize { gift(bon, usable) } else { place(bon, now) } }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s4)
        }
        .foregroundStyle(T.cobalt).modifier(Dent(share: blow)).onChange(of: today) { model.lapse(on: $0) }
        if forgets { Button { handed = true; dismiss(); router.nav.push(.shop(.bon(id))) } label: { MoreText(text: "Détails du bon") }.buttonStyle(PressStyle()) }
    }
    @ViewBuilder private func gift(_ bon: Shop.Bon, _ usable: Bool) -> some View {
        PosterText(text: bon.title, font: .poster).fixedSize(horizontal: false, vertical: true).accessibilityLabel(bon.title).accessibilityAddTraits(.isHeader)
        Text(bon.counter ? "Le café encode ce code à sa caisse." : "Le café valide le bon avec ce code.").font(.body).fixedSize(horizontal: false, vertical: true).opacity(usable ? 1 : 0).accessibilityHidden(!usable) // sa place reste
    }
    private func place(_ bon: Shop.Bon, _ now: Date) -> some View {
        VStack(spacing: T.s1) {
            Text(bon.cafe.name).font(.title2.bold())
            Text(bon.cafe.address).font(.title3)
            BonUntil(bon: bon, now: now).font(.title3.bold()).padding(.top, T.s2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Jusqu'à quand : imprimé sur le ticket, il y reste sous le cachet.
private struct BonUntil: View {
    let bon: Shop.Bon, now: Date
    var body: some View { Text(bon.lastDay.map { "Valable jusqu’au \(Shop.day($0, now: now)) compris" } ?? "Sans date limite").accessibilityHidden(bon.usedOn != nil) }
}

/// Le cachet d'un bon qui a servi, ou dépassé : l'encre et le coup du Passeport. `live` : il vient de changer sous les yeux. Utilisé, le tampon frappe ; expiré, une encre pâle se pose, sans coup.
private struct BonCachet: View {
    let bon: Shop.Bon, side: CGFloat, now: Date, live: Bool
    /// Le temps du coup : l'outil et le papier, plus haut dans l'écran, lisent le même.
    @Binding var blow: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = false
    @State private var wet = 0.0
    @State private var shock = Premier()
    private var used: Bool { bon.usedOn != nil }

    var body: some View {
        CachetView(id: bon.id, day: used ? bon.usedOn : bon.lastDay, side: side, pale: !used, word: used ? "Utilisé" : "Expiré", wet: wet)
            .modifier(Strike(share: blow, side: side, inks: true) { if shock.come() { StampShock.hit() } })
            .opacity(shown || !live ? 1 : 0)
            .frame(height: side * 0.86)
            .anchorPreference(key: Hammer.Spot.self, value: .bounds) { $0 }
            .accessibilityElement(children: .ignore).accessibilityLabel(bon.said(now: now))
            .task {
                guard live, !shown else { return }
                UIAccessibility.post(notification: .announcement, argument: bon.said(now: now))
                guard used, !still, !UIAccessibility.isVoiceOverRunning else {
                    withAnimation(Motion.change) { shown = true }
                    if used { Haptic.success() }
                    return
                }
                StampShock.ready()
                blow = 0; wet = 1; shown = true
                try? await Task.sleep(nanoseconds: 320_000_000)
                withAnimation(.linear(duration: Blow.seconds)) { blow = 1 }
                try? await Task.sleep(nanoseconds: UInt64(Blow.seconds * 0.9 * 1_000_000_000))
                withAnimation(.easeOut(duration: 1.4)) { wet = 0 }
            }
    }
}

/// L'outil tombe par-dessus tout l'écran, hors de ce qui défile : rien ne lui coupe la tête.
private struct Hammer: ViewModifier {
    struct Spot: PreferenceKey { static var defaultValue: Anchor<CGRect>? { nil }; static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() } }
    let share: Double
    func body(content: Content) -> some View {
        content.overlayPreferenceValue(Spot.self) { spot in
            GeometryReader { g in
                if let spot { let r = g[spot], side = r.height / 0.86; Color.clear.frame(width: side, height: side).modifier(Falling(share: share, side: side)).position(x: r.midX, y: r.midY) }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
