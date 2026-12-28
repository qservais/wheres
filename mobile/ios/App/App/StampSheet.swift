import CoreLocation
import SwiftUI
import WebKit

/// « Ma visite » : la feuille du tampon, en natif. Membre connecté, position déjà permise : « Tamponner » puis « Confirmer sur place »,
/// deux gestes, sans page web. Les règles restent au serveur (Stamp, CafeGuide.swift) ; la feuille n'affiche que ce qu'il répond.
struct StampSheet: View {
    let cafe: Cafe
    /// Le passage du jour lu sur le site juste avant d'ouvrir : déjà noté, la feuille ne propose que « Confirmer sur place ».
    let before: Stamp.Day
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var flow = Stamp.Flow()
    /// Le bouton touché : l'attente et la suite se disent chez lui.
    @State private var touched = Stamp.Mode.onsite
    @State private var message: String?
    @State private var ticket: Stamp.Ticket?
    /// nil tant que le membre n'a pas touché au calendrier : le serveur prend son jour (Stamp.visitedOn).
    @State private var day: Date?
    @State private var opened = Heure.key(Date())
    /// Ce qu'une relecture a appris après une réponse perdue : la visite du jour est notée.
    @State private var noted = false
    /// La réponse perdue portait sur un autre jour : c'est le journal du site qui dira si la visite y est.
    @State private var lostOtherDay = false
    @State private var tall: CGFloat = 0
    /// Le jour du dernier envoi : passé minuit, « rien aujourd'hui » n'en dit plus rien.
    @State private var sentOn = ""
    @State private var refused = false

    private var confirmOnly: Bool { noted || before.confirmed == false }

    private static var locationAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(CLLocationManager().authorizationStatus) }

    /// Rien d'autre à lire ni à décider : le ticket.
    private var title: String? { ticket != nil ? nil : flow.phase == .done ? "Tamponné aujourd’hui" : before.confirmed == true ? nil : "Ma visite" }
    var body: some View {
        VStack(spacing: 0) {
            head.background(Measure())
            if let ticket { StampMoment(ticket: ticket, cafe: cafe, passport: router.passport) { foot(ticket) }.zIndex(1) } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: T.s4) { if flow.phase == .done { known } else if before.confirmed == true { again } else { choose } }
                        .padding(.horizontal, T.s4).padding(.top, T.s1).padding(.bottom, T.s4).background(Measure())
                }
            }
        }
        .onPreferenceChange(Tall.self) { tall = $0 }
        #if DEBUG
        .frame(maxWidth: ShellView.asked("WCWidth"), maxHeight: ShellView.asked("WCHeight")).frame(maxWidth: .infinity) // le même petit écran que la coque
        #endif
        .background(T.crema.ignoresSafeArea())
        .presentationDetents(size.isAccessibilitySize || ticket?.fresh == true ? [.large] : tall > 0 ? [.height(tall)] : [.medium]) // à la taille de ce qu'elle dit ; plus haut que l'écran, elle défile
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(flow.busy) // pas de retour pendant l'envoi
        .onChange(of: flow.busy) { router.stampBusy = $0 }
        .onChange(of: flow.busy || ticket != nil) { router.covers.keeps(Covers.sheet, $0) } // une demande venue d'ailleurs attend la fin de l'envoi, puis que le ticket soit fermé
        .onDisappear { router.stampBusy = false }
        .onChange(of: phase) { if $0 == .active, refused, Self.locationAllowed { refused = false; message = nil } } // la position vient d'être permise dans les réglages
        .tint(T.cobalt)
        #if DEBUG
        .onChange(of: router.anchor) { step in // pilote de debug : « scroll:feuille:confirmer », « scroll:feuille:noter », « scroll:feuille:fermer »
            guard let step, step.hasPrefix("feuille:") else { return }
            if step == "feuille:fermer" { dismiss() } else if step == "feuille:verifier" { verify() } else if !Debug.mayWrite(step) {} else if step == "feuille:confirmer" { confirm(); confirm() } else if step == "feuille:noter" { note() } else if step == "feuille:hier" { day = Date().addingTimeInterval(-86400) } // deux touchers : un seul envoi
            router.anchor = nil
        }
        #endif
    }

    /// Le café, et « Fermer » toujours au même endroit, même en très grand texte.
    private var head: some View {
        HStack(alignment: .top, spacing: T.s3) {
            VStack(alignment: .leading, spacing: 2) {
                if let title { SectionTitle(text: title) }
                Text(cafe.shortName).font(.subheadline.weight(.semibold)).foregroundStyle(title == nil ? T.cobalt : T.muted).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
            CloseDisc { dismiss() }.disabled(flow.busy).opacity(flow.busy ? 0.4 : 1)
        }
        .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s2)
    }

    // MARK: Choisir

    /// Une autre date qu'aujourd'hui : elle se note, elle ne se confirme pas (Stamp.fields).
    private var past: Bool { day.map { Heure.key($0) != Heure.key(Date()) } ?? false }

    /// Du toucher à la réponse, rien ne bouge : l'attente prend la place du titre dans le bouton touché, l'échec celle de la ligne sous lui.
    @ViewBuilder private var choose: some View {
        if before.confirmed == false { Label("Visite notée aujourd’hui", systemImage: "book.closed").font(.subheadline.bold()).foregroundStyle(T.cobalt) }
        VStack(alignment: .leading, spacing: T.s2) {
            if !past {
                VStack(alignment: .leading, spacing: T.s2) {
                    act(.onsite, "Confirmer sur place", icon: "location.fill", main: true, confirm)
                    under(.onsite, Self.locationAllowed ? "Ta position est lue une fois, quand tu touches, puis oubliée." : AppRouter.isV3 ? "Demande ta position\u{00A0}: elle est lue une fois, puis oubliée." : "La position se permet sur la page du café\u{00A0}: «\u{00A0}Confirmer sur place\u{00A0}» t’y emmène.")
                }
            }
            if before.confirmed != false { // une visite déjà notée aujourd'hui se confirme aujourd'hui
                VStack(alignment: .leading, spacing: T.s2) {
                    act(.declared, "Noter ma visite", main: past, note)
                    when
                    under(.declared, "Sans position\u{00A0}: elle remplit ton passeport, pas le classement.")
                }
            }
        }
    }

    /// Un bouton de la feuille, toujours à la même place et à la même taille. Touché, il dit l'attente ; sans réponse, il devient « Vérifier »,
    /// qui relit sans rien renvoyer : l'envoi ne revient que si le site dit que la visite n'y est pas. Position refusée : lui seul mène aux réglages.
    private func act(_ mode: Stamp.Mode, _ title: String, icon: String? = nil, main: Bool, _ go: @escaping () -> Void) -> some View {
        let mine = touched == mode, waits = mine && flow.busy, lost = mine && flow.phase == .lost
        var (title, icon, go) = (title, icon, go)
        if lost {
            icon = nil
            if lostOtherDay { title = "Vérifier dans mon journal"; go = { dismiss(); router.journalPage() } } // la fiche ne parle que d'aujourd'hui : une visite d'un autre jour se retrouve dans le journal
            else if AppRouter.isV3 { title = "Vérifier"; go = verify }
            else { title = "Vérifier sur la fiche du site"; go = { dismiss(); router.stampOnSite(cafe, fresh: true) } }
        } else if mode == .onsite, refused, !waits {
            title = "Ouvrir les réglages"; icon = nil
            go = { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
        }
        return Button(action: go) {
            Group { if let icon { Label(title, systemImage: icon) } else { Text(title) } }
                .frame(maxWidth: .infinity).opacity(waits ? 0 : 1)
                .overlay {
                    if waits, let message {
                        HStack(spacing: T.s2) {
                            if !size.isAccessibilitySize { ProgressView().tint(T.cobalt).controlSize(.small) }
                            Text(message).lineLimit(size.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.5)
                        }
                    }
                }
                .transaction { $0.animation = nil } // le doigt qui se lève anime le bouton : sans ça, les deux textes se superposent
        }
        .buttonStyle(ActStyle(main: main || lost)).accessibilityLabel(waits ? message ?? title : title)
        .allowsHitTesting(!waits).disabled(!mine && flow.phase != .idle || mode == .declared && noted)
    }

    /// Sous un bouton : sa précision, ou ce qui n'a pas marché. La plus longue réponse y a déjà sa place ; en très grand texte, la feuille est pleine et défile.
    private func under(_ mode: Stamp.Mode, _ usual: String?, room: [String] = [Stamp.Failure.unknown, Stamp.Failure.otherDay]) -> some View {
        let said = { (text: String) in Text(text).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
        return ZStack(alignment: .topLeading) {
            if !size.isAccessibilitySize { ForEach(room, id: \.self) { said($0).hidden() } }
            if touched == mode, !flow.busy, let message { said(message) }
            else if let usual { Text(usual).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// La date, en une ligne : aujourd'hui, ou celle d'une visite passée. Le jour est celui de Bruxelles, comme au serveur, où que soit le téléphone.
    private var when: some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s1)) : AnyLayout(HStackLayout(spacing: T.s2))
        return line {
            Text("Date de ta visite").font(.subheadline).foregroundStyle(T.cobalt).accessibilityHidden(true)
            if !size.isAccessibilitySize { Spacer(minLength: T.s2) }
            DatePicker("Date de ta visite", selection: Binding { day ?? Date() } set: { day = $0 }, in: (Heure.date("2000-01-01") ?? .distantPast)...Date(), displayedComponents: .date).labelsHidden()
                .environment(\.locale, Locale(identifier: "fr_BE")).environment(\.calendar, Cafe.calendar).environment(\.timeZone, Cafe.calendar.timeZone)
        }
        .frame(minHeight: T.tap).disabled(flow.phase != .idle || noted)
    }

    /// « Confirmer sur place » : une lecture de position, une seule. Pas encore permise : le téléphone pose sa question (V2 : la page du café la pose).
    private func confirm() {
        guard flow.begin(locating: true) else { return }
        touched = .onsite
        let who = router.who // celui du geste : la position peut prendre dix secondes
        Perf.mark("stamp-confirm")
        guard AppRouter.isV3 || Stamp.confirm(locationAllowed: Self.locationAllowed) == .read else {
            flow.failed()
            dismiss()
            return router.stampOnSite(cafe)
        }
        say("On cherche où tu es…")
        Task {
            // La position ne sert qu'à cet envoi : ni gardée, ni journalisée.
            guard let here = await router.readPosition(ask: AppRouter.isV3), Stamp.usable(accuracy: here.horizontalAccuracy) else {
                flow.failed()
                refused = !Self.locationAllowed
                return say(before.confirmed == true ? Stamp.Back.failed : confirmOnly ? Stamp.Failure.positionNoted : Stamp.Failure.position)
            }
            refused = false
            flow.located()
            await send(.onsite, by: who, (here.coordinate.latitude, here.coordinate.longitude, here.horizontalAccuracy))
        }
    }

    private func note() {
        guard flow.begin(locating: false) else { return }
        touched = .declared
        let who = router.who
        Task { await send(.declared, by: who, nil) }
    }

    private func send(_ mode: Stamp.Mode, by who: String?, _ position: (lat: Double, lon: Double, accuracy: Double)?) async {
        say("Enregistrement de ta visite…")
        let on = before.confirmed == true ? opened : Stamp.visitedOn(chosen: day, openedOn: opened) // un retour ne vaut que pour le jour du premier tampon
        sentOn = Heure.key(Date())
        let life = router.passport.life
        let sent = await router.sendVisit(by: who, Stamp.fields(cafeId: cafe.id, next: cafe.url.path + "/", mode: mode, visitedOn: on, position: position))
        if case .answer(status: 200, body: let body) = sent, let got = Stamp.Ticket(body) {
            guard life == router.passport.life else { return flow.finished() } // le membre a changé, la feuille est fermée : ni rond ni sticker chez l'autre
            if before.confirmed == true, !got.back { flow.failed(); return say(Stamp.Back.failed) } // trop loin, ou trop tôt pour le serveur : rien n'a bougé
            flow.finished()
            Perf.mark("stamp-ticket")
            message = nil
            router.store.visited([cafe.id])
            router.webStale = true
            router.map.visited.insert(cafe.id) // son rond passe en Tomate sur la Carte
            if !got.back { router.visitRecorded(confirmed: got.status == .confirmed) }
            router.passport.won(got.won, given: Passport.gains(body))
            router.passport.keep(Stamp.Trace(got, now: Date()), cafe.id)
            ticket = got // la suite est à StampMoment : le cachet, les stickers, les woffees
            UIAccessibility.post(notification: .screenChanged, argument: "\(got.title) \(got.text)") // un nouvel écran : VoiceOver s'y pose
            return
        }
        var status: Int?, left = true
        if case .answer(status: let s, body: _) = sent, s != 200 { status = s } // 200 illisible : comme une réponse perdue, la visite existe peut-être
        if case .notSent = sent { left = false }
        switch Stamp.Failure.from(sent: left, status: status) {
        case .signIn: flow.failed(); dismiss(); router.signIn(for: cafe, stamp: true)
        case .retry(let text): flow.failed(); say(text)
        case .lost where before.confirmed == true: flow.failed(); say(Stamp.Back.lost) // la visite du jour y est déjà : le site fusionne un nouvel essai
        case .lost: await recover(otherDate: !on.isEmpty)
        }
    }

    /// La requête est partie et sa réponse manque : on ne renvoie pas à l'aveugle, on relit le passage du jour (Stamp.afterLost).
    private func recover(otherDate: Bool) async {
        flow.lostAnswer()
        say("La réponse n’est pas arrivée. On vérifie…")
        await reread(otherDate: otherDate)
    }
    /// « Vérifier » : la même relecture, jamais un envoi.
    private func verify() {
        guard flow.recheck() else { return }
        say("On vérifie…")
        Task { _ = await router.siteBack(tries: 40); await reread(otherDate: false) } // la page repart peut-être : muet, « Vérifier » semblait ne rien faire
    }
    private func reread(otherDate: Bool) async {
        let life = router.passport.life, day = otherDate ? nil : await router.visitDay(cafeId: cafe.id)
        let later = Heure.key(Date()) != sentOn
        if AppRouter.isV3, !otherDate, !later, day?.signedIn == false { flow.failed(); dismiss(); return router.signIn(for: cafe, stamp: true) } // au retour, la feuille se rouvre sur ce que le site sait
        let found = Stamp.afterLost(day: day, otherDate: otherDate, dayChanged: later)
        flow.checked(found)
        if case .recorded = found, life == router.passport.life { router.store.visited([cafe.id]); router.webStale = true; router.passport.keep(Stamp.Trace(day, now: Date()), cafe.id) }
        switch found {
        case .site: lostOtherDay = otherDate || later; say(lostOtherDay ? Stamp.Failure.otherDay : Stamp.Failure.unknown)
        case .retry: say(Stamp.Failure.nothing)
        case .recorded(confirmed: false): noted = true; say(Stamp.Failure.noted)
        case .recorded(confirmed: true): message = nil; UIAccessibility.post(notification: .screenChanged, argument: "Tamponné aujourd’hui. \(Self.knownText)")
        }
    }

    private func say(_ text: String) {
        message = text
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    // MARK: Rebonjour

    /// Déjà confirmé aujourd'hui : quand repasser, puis « Tamponner à nouveau ». L'heure tourne pendant que la feuille est ouverte.
    private var again: some View {
        TimelineView(.everyMinute) { tick in
            let state = Stamp.Back(first: before.confirmedAt, held: router.passport.stickers.contains { $0.id == "rebonjour" }, now: tick.date), copy = state.copy(first: before.confirmedAt)
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(text: copy.title)
                if !copy.text.isEmpty { Text(copy.text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                VStack(alignment: .leading, spacing: T.s2) {
                    if state == .ready { act(.onsite, message == nil || flow.busy ? "Tamponner à nouveau" : "Réessayer", icon: "location.fill", main: true, confirm) }
                    if state == .held { Button("Voir mon journal") { dismiss(); router.journal(of: cafe) }.buttonStyle(ActStyle(main: true)) }
                    if state == .stale { Button("Actualiser") { dismiss(); router.stamp(cafe) }.buttonStyle(ActStyle(main: true)) } // minuit est passé
                    if state == .ready || message != nil { under(.onsite, nil, room: [Stamp.Back.failed, Stamp.Back.lost]) }
                }
            }
        }
    }

    // MARK: Ticket

    private static let knownText = "La réponse s’était perdue, mais ta visite est bien enregistrée et confirmée."
    /// La réponse s'est perdue, la relecture dit que la visite du jour est confirmée : on le dit, sans ticket deviné ni cachet.
    @ViewBuilder private var known: some View {
        Text(Self.knownText).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if AppRouter.isV3 { Button("Voir mon journal") { dismiss(); router.journal(of: cafe) }.buttonStyle(ActStyle(main: true)) }
        else { Button("Voir sur la fiche du site") { dismiss(); router.stampOnSite(cafe, fresh: true) }.buttonStyle(ActStyle(main: true)) }
    }

    /// Toujours en vue, quel que soit le ticket.
    @ViewBuilder private func foot(_ t: Stamp.Ticket) -> some View {
        Group {
            if AppRouter.isV3 {
                Button("Compléter mon passage") { dismiss(); router.write(.visit(t.visitId)) }.buttonStyle(ActStyle(main: true)).accessibilityHint("Boisson, note et photo, facultatives")
            } else if let url = t.url(cafe: cafe.url) {
                Button("Voir mon ticket") { dismiss(); router.passport.shownOnSite(t.won); router.showTicket(cafe, url) }.buttonStyle(ActStyle(main: true))
                    .accessibilityHint("Ouvre le ticket complet sur le site\u{00A0}: stickers, note, photo")
            }
        }
    }
}

/// La hauteur de la feuille : la somme de ses trois étages.
struct Tall: PreferenceKey { static var defaultValue: CGFloat { 0 }; static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() } }
struct Measure: View { var body: some View { GeometryReader { g in Color.clear.preference(key: Tall.self, value: g.size.height) } } }

/// Le ticket demande si le bon de ce café vient de servir : personne d'autre ne peut le dire. Il se déclare sur le bon, qui redemande.
struct BonAsk: View {
    let title: String
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text("Tu as utilisé ton bon «\u{00A0}\(title)\u{00A0}»\u{00A0}?").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            Button("Ouvrir mon bon", action: open).buttonStyle(SmallAct())
        }
    }
}

/// La question facultative du site après une visite confirmée. Une seule réponse, la première ; elle ne change rien à la fiche.
struct QuestionAsk: View {
    let question: Stamp.Question
    let visit: String
    @EnvironmentObject private var router: AppRouter
    @State private var said: String?
    @State private var wrong = false
    @State private var busy = false
    @State private var over = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if !over {
            VStack(alignment: .leading, spacing: T.s2) {
                Text(question.text).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                if !question.slots.isEmpty { Text("\(Heure.jours[question.weekday].capitalized) : \(question.slots.joined(separator: ", "))").font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                if let said { Text(said).font(.subheadline.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                if said == nil || said == Self.failed {
                    Flow { ForEach([(Stamp.Question.Answer.yes, "Oui"), (.no, "Non"), (.unknown, "Je ne sais pas"), (.skip, "Passer")], id: \.0) { a in Button(a.1) { answer(a.0) }.buttonStyle(SmallAct()) } }.disabled(busy)
                } else if wrong {
                    Button("Corriger les horaires") { dismiss(); router.write(.propose(cafe: question.cafeId, kind: "hours", day: question.weekday)) }.buttonStyle(SmallAct())
                }
            }
        }
    }
    private static let failed = "Pas enregistré. Réessaie."
    private func answer(_ a: Stamp.Question.Answer) {
        busy = true
        let who = router.who
        Task {
            let sent = Verdict(await router.submit("/api/contributions/question/", by: who, [("visite", visit), ("reponse", a.rawValue)]))
            busy = false
            if a == .skip { over = true; return }
            wrong = a == .no && question.field == "hours"
            said = sent == .done ? "Merci, c’est noté." : Self.failed
            UIAccessibility.post(notification: .announcement, argument: said)
        }
    }
}

/// « Où es-tu ? » : le tampon central sur Explorer, quand la position est déjà permise. Les cafés à portée, du plus proche au plus loin,
/// calculés sur l'appareil ; on choisit, puis la feuille du tampon s'ouvre. Jamais de tampon sans « Confirmer ».
struct NearbySheet: View {
    let near: [(cafe: Cafe, meters: Double)]
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: T.s3) { SectionTitle(text: "Où es-tu\u{00A0}?").frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading); CloseDisc { dismiss() } }
                VStack(spacing: 0) {
                    ForEach(near, id: \.cafe.id) { item in
                        Button { router.stamp(item.cafe) } label: { // la feuille du tampon remplace celle-ci (AppRouter.Sheet)
                            NavRow(title: item.cafe.shortName, detail: [item.cafe.branch, item.cafe.quartier].compactMap { $0 }.joined(separator: " · "),
                                   value: Cafes.label(meters: item.meters), busy: router.opening == item.cafe.id)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine).accessibilityHint("Ouvre le tampon de ce café")
                    }
                }
                Button("Un autre café") { if !AppRouter.isV3 { dismiss() }; router.stampPicker() }.buttonStyle(ActStyle())
            }
            .padding(.horizontal, T.s4).padding(.top, 28).padding(.bottom, 16)
        }
        .background(T.crema.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(T.cobalt)
    }
}

// MARK: Entrées du tampon

/// Le tampon, à part du routeur : deux entrées (`stamp(_:)` pour un café, `stampNearby()` sans café), la lecture du passage du jour,
/// l'envoi et la reprise après connexion. Du routeur, il ne lui faut que le relais vers le site (`call`, `siteReady`), l'endroit où l'on
/// est (`place`), la feuille présentée (`sheet`) et les chemins du site (`stampOnSite`, `signIn`, `stampPicker`).
extension AppRouter {
    static let locatingText = "On cherche où tu es…"

    /// Une demande de tampon commence : elle annule la précédente (un autre café touché entre-temps) et dit qu'elle attend.
    private func ask(_ text: String) -> Int {
        stampAsk += 1
        opening = nil
        waiting = text
        UIAccessibility.post(notification: .announcement, argument: text)
        return stampAsk
    }
    /// Vrai si cette demande est toujours la dernière ; elle est alors finie, l'attente s'efface.
    private func answered(_ ask: Int) -> Bool {
        guard ask == stampAsk, login.opened == nil else { return false } // « Compte ouvert » passe avant
        waiting = nil
        opening = nil
        return true
    }

    /// Tampon sans café (tampon central hors d'une fiche). Position déjà permise : les cafés à portée, calculés sur l'appareil (la position
    /// ne part nulle part). Un seul : sa feuille ; plusieurs : on choisit. Aucun à portée, sans permission, ou position trop vague : la
    /// recherche (V2 : la feuille « Où es-tu ? » du site). La lecture se voit, et rien ne s'ouvre si l'écran a changé entre-temps.
    func stampNearby() {
        guard Self.nativeStamp || Self.isV3, Self.locationAllowed else { return stampPicker() }
        let mine = ask(Self.locatingText), at = place
        Task {
            let here = await readPosition()
            guard answered(mine), at == place else { return } // autre demande, ou l'écran a changé pendant la lecture : rien ne s'ouvre par-dessus
            guard let here else { return stampPicker() }
            let near = Stamp.nearby(store.cafes, meters: { $0.meters(from: here) }, accuracy: here.horizontalAccuracy)
            if let only = Stamp.direct(near) { stamp(only) } else if near.isEmpty { stampPicker() } else { show(.nearby(near)) }
        }
    }

    /// « Tamponner » : le site dit d'abord où en est le passage du jour (GET /api/visits/?cafeId=). Pas de passage : la feuille native ;
    /// déjà noté : la feuille, pour confirmer seulement ; déjà confirmé, ou état inconnu : la fiche du site (« Rebonjour ! ») ; invité : la
    /// connexion du site, puis retour et feuille rouverte (Stamp.path). La lecture se voit ; un autre café touché pendant qu'elle dure la
    /// remplace, et rien ne s'ouvre si l'écran a changé.
    func stamp(_ cafe: Cafe) {
        Haptic.action()
        if case .stamp = sheet { return }
        let mine = ask("Un instant…"), at = place
        opening = cafe.id
        Task {
            let closed = cafe.status == "closed"
            if Self.isV3, !closed { _ = await siteBack(tries: 20) } // un lien reçu au lancement arrive avant la page du site
            let day = (Self.nativeStamp || Self.isV3) && !closed ? await visitDay(cafeId: cafe.id) : nil
            guard answered(mine), at == place else { return }
            switch Self.isV3 ? Stamp.shell(closed: closed, day: day) : Stamp.path(native: Self.nativeStamp, closed: closed, day: day) {
            case .back: if let day { show(.stamp(cafe, day, mine)) }
            case .closed: sheet = nil; say("Ce café est fermé pour de bon\u{00A0}: il ne se tamponne plus.")
            case .unknown: sheet = nil; say("Le site ne répond pas. Rien n’est enregistré, réessaie dans un instant.")
            case .sheet: if let day { show(.stamp(cafe, day, mine)) }
            case .signIn: sheet = nil; signIn(for: cafe, stamp: true)
            case .web: sheet = nil; stampOnSite(cafe)
            }
        }
    }

    /// Mes passages dans ce café.
    func journal(of cafe: Cafe) { nav.push(.passport(.journal(JournalFilter(cafe: cafe.id)))) }

    /// Le passage du jour du membre dans ce café (GET /api/visits/?cafeId=), par le relais. nil : pas de réponse lisible. Dit aussi si
    /// quelqu'un est connecté.
    func visitDay(cafeId: String) async -> Stamp.Day? {
        var json: [String: Any]?
        #if DEBUG
        if Debug.stampBase != nil { json = await Debug.site("api/visits/?cafeId=\(cafeId)", post: nil).flatMap { $0.status == 200 ? $0.body : nil } } else { json = await call(Self.dayScript, cafeId: cafeId) }
        #else
        json = await call(Self.dayScript, cafeId: cafeId)
        #endif
        guard let day = Stamp.Day(json) else { return nil }
        learned(signedIn: day.signedIn)
        return day
    }
    private static let dayScript = """
    try { const r = await fetch('/api/visits/?cafeId=' + encodeURIComponent(id), { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) }); return r.ok ? await r.json() : null; } catch (e) { return null; }
    """

    /// POST /api/visits/, par le relais : les champs du formulaire du site, liés en arguments. Un seul envoi à la fois (Stamp.Flow).
    /// La page du site n'est pas prête : rien ne part (`notSent`). Partie sans réponse au bout de 20 s : `lost`, la feuille ne reste jamais bloquée.
    func sendVisit(by author: String?, _ fields: [String: String]) async -> Stamp.Sent {
        #if DEBUG
        if Debug.stampBase != nil { return await Debug.site("api/visits/", post: fields).map { .answer(status: $0.status, body: $0.body) } ?? .lost }
        #endif
        guard let r = await post("/api/visits/", by: author, fields.map { ($0.key, $0.value) }) else { return .lost }
        return r.status > 0 ? .answer(status: r.status, body: r.body) : .notSent // hors ligne ou page pas prête : rien n'est parti
    }

    /// Le site émet « wc:visit » après une visite (CafeActions.astro) : un Coffee Tour en cours avance, la mesure la compte. Le même
    /// événement, dans le monde de la page, avec le seul champ que le site y met. Pas pour un retour (« Rebonjour ! »), comme le site.
    func visitRecorded(confirmed: Bool) {
        #if DEBUG
        if Debug.stampBase != nil { return } // faux site : rien ne part vers la page du vrai
        #endif
        web.webView?.evaluateJavaScript("document.dispatchEvent(new CustomEvent('wc:visit', { detail: { confirmed: \(confirmed) } }))")
    }

    /// Connecté pour tamponner : la page du site charge encore quand la fiche native reprend. On relit jusqu'à une réponse (10 s au plus),
    /// puis la feuille s'ouvre si cette fiche est toujours l'écran du dessus et que le site y invite (Stamp.path).
    func reopenStamp(_ cafe: Cafe) {
        Task {
            let mine = stampAsk, at = place, until = Date().addingTimeInterval(10)
            var day: Stamp.Day?
            while day == nil, Date() < until {
                day = await visitDay(cafeId: cafe.id)
                if day == nil { try? await Task.sleep(nanoseconds: 400_000_000) }
            }
            guard mine == stampAsk, sheet == nil, login.opened == nil, at == place else { return }
            guard let day else { return say("Le site ne répond pas encore. Touche «\u{00A0}Tamponner\u{00A0}» pour reprendre.") } // l'intention n'est pas perdue en silence
            switch Self.isV3 ? Stamp.shell(closed: cafe.status == "closed", day: day) : Stamp.path(native: Self.nativeStamp, closed: cafe.status == "closed", day: day) {
            case .sheet, .back: show(.stamp(cafe, day, mine))
            default: break
            }
        }
    }
}

/// La première réponse de `work`, ou nil après `seconds` : une page qui navigue, un processus web suspendu ou une lecture de position
/// peuvent ne jamais répondre ; l'appelant, lui, reprend la main.
@MainActor func firstAnswer<T>(within seconds: Double, _ work: @escaping @MainActor () async -> T?) async -> T? {
    let once = Once()
    return await withCheckedContinuation { (waiting: CheckedContinuation<T?, Never>) in
        @MainActor func end(_ out: T?) { if once.open { once.open = false; waiting.resume(returning: out) } }
        Task { @MainActor in end(await work()) }
        Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); end(nil) }
    }
}
@MainActor private final class Once { var open = true }
