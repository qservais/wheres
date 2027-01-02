import CoreLocation
import SwiftUI
import WebKit

/// « Ma visite » : la feuille du tampon, en natif. Membre connecté, position déjà permise : « Tamponner » puis « Confirmer sur place »,
/// deux gestes, sans page web. Les règles restent au serveur (Stamp, CafeGuide.swift) ; la feuille n'affiche que ce qu'il répond.
/// Elle prend tout l'écran dès l'ouverture et n'en change plus : la scène est à StampMoment, les actions ont leur place en bas.
struct StampSheet: View {
    let cafe: Cafe
    /// Le passage du jour lu sur le site juste avant d'ouvrir : déjà noté, la feuille ne propose que « Confirmer sur place ».
    let before: Stamp.Day
    /// En plein écran (ShellView) : le Cobalt monte jusque sous l'heure.
    var whole = false
    init(cafe: Cafe, before: Stamp.Day, whole: Bool = false) { self.cafe = cafe; self.before = before; self.whole = whole; _opened = State(initialValue: Heure.key(Date(), in: cafe.calendar)) }
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var flow = Stamp.Flow()
    @State private var message: String?
    @State private var ticket: Stamp.Ticket?
    /// nil tant que le membre n'a pas touché au calendrier : le serveur prend son jour (Stamp.visitedOn).
    @State private var day: Date?
    @State private var opened: String
    /// Ce qu'une relecture a appris après une réponse perdue : la visite du jour est notée.
    @State private var noted = false
    /// La réponse perdue portait sur un autre jour : c'est le journal du site qui dira si la visite y est.
    @State private var lostOtherDay = false
    /// Le jour du dernier envoi : passé minuit, « rien aujourd'hui » n'en dit plus rien.
    @State private var sentOn = ""
    @State private var refused = false
    @State private var picking = false
    /// L'aplat d'un sticker qui se révèle couvre toute la page, heure comprise.
    @State private var revealed = false
    /// Le même, monté jusqu'à l'heure : d'ici là, elle reste claire sur le Cobalt.
    @State private var flooded = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var flying = false
    /// Le réseau du téléphone (Dock.online). Lu à part : le repli de la barre ne redessine pas la feuille.
    @State private var online = AppRouter.shared.dock.online
    /// Un essai n'a pas pu partir. Avec `online`, les deux états de la fiche (FicheTrouble) : sans réseau, « Réessayer » prend la place de
    /// l'action ; du réseau mais pas de réponse, l'essai reste permis et l'avertissement est à côté.
    @State private var unsent = false
    /// « Réessayer » a eu une réponse alors que le téléphone se dit sans réseau : on le croit, jusqu'à ce que le réseau change.
    @State private var proved = false
    @State private var trying = false

    private var confirmOnly: Bool { noted || before.confirmed == false }

    private static var locationAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(CLLocationManager().authorizationStatus) }

    private var big: Bool { size.isAccessibilitySize }
    private var again: Bool { before.confirmed == true }
    private var title: String { flow.phase == .done && ticket == nil ? "Tamponné aujourd’hui" : "Ma visite" }
    /// Pendant l'envoi, c'est la place du tampon qui parle : rien ne s'ajoute, rien ne bouge.
    private var place: VisitCard.Place {
        if again || flow.phase == .done { return .stamped(id: before.id, day: opened) }
        if flow.busy { return .busy(message ?? "Un instant…") }
        return confirmOnly ? .noted : .empty
    }
    /// Ce qui s'est passé, et quoi faire. L'attente, elle, est déjà sur le billet.
    private var told: String? { flow.busy && !again ? nil : message }
    /// Tamponner est impossible : rien ne part sans réseau. Jamais pendant un envoi, ni quand tout est dit.
    private var cut: Bool { unsent && !online && !flow.busy && flow.phase != .done && ticket == nil }
    /// Le service seul répond mal : on peut réessayer.
    private var silent: Bool { unsent && online && !flow.busy && flow.phase != .done && ticket == nil }

    var body: some View {
        StampMoment(ticket: ticket, cafe: cafe, place: place, passport: router.passport, news: told) { head } under: { below } foot: { foot }
        .onPreferenceChange(RevealUp.self) { revealed = $0 }.onPreferenceChange(ToolUp.self) { flying = $0 }
        .overlay(alignment: .top) { if whole, !flooded { StatusPaper(tone: .cobalt).opacity(flying || revealed ? 0 : 1) } }
        .task(id: revealed) {
            if revealed, !still { do { try await Task.sleep(nanoseconds: 200_000_000) } catch { return } }
            flooded = revealed
        }
        .overlay(alignment: .topTrailing) { // hors du défilement : « Fermer » reste au même endroit, même en très grand texte
            if ticket == nil { CloseCut { dismiss() }.disabled(flow.busy).padding(.top, 18).padding(.trailing, T.s4).transition(.unveil(.top)) }
        }
        .animation(Motion.sheetOut, value: ticket == nil)
        #if DEBUG
        .frame(maxWidth: ShellView.asked("WCWidth"), maxHeight: ShellView.asked("WCHeight")).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) // le même petit écran que la coque
        #endif
        .pullsDown(locked: flow.busy)
        .modifier(FlatSheet(paper: T.cobalt))
        .presentationDetents([.large]) // une seule taille, de l'ouverture au ticket rangé
        .presentationDragIndicator(.hidden) // sa teinte n'est pas à nous ; « Fermer » et le geste restent
        .interactiveDismissDisabled(flow.busy) // pas de retour pendant l'envoi
        .onChange(of: flow.busy) { router.stampBusy = $0 }
        .onChange(of: flow.busy || ticket != nil) { router.covers.keeps(Covers.sheet, $0) } // une demande venue d'ailleurs attend la fin de l'envoi, puis que le ticket soit fermé
        .onDisappear { router.stampBusy = false }
        .onReceive(router.dock.$online.removeDuplicates()) { up in if up != online { online = up; proved = false } } // le réseau revient ou s'en va : un papier remplace l'autre
        .sheet(isPresented: $picking) { DayPage(day: $day, zone: cafe.calendar) }
        .tint(T.cobalt)
        #if DEBUG
        .onChange(of: router.anchor) { step in // pilote de debug : « scroll:feuille:confirmer », « scroll:feuille:noter », « scroll:feuille:fermer », « scroll:feuille:muet » (un essai qui n'a pas pu partir)
            guard let step, step.hasPrefix("feuille:") else { return }
            if step == "feuille:fermer" { dismiss() } else if step == "feuille:verifier" { verify() } else if step == "feuille:muet" { held() } else if !Debug.mayWrite(step) {} else if step == "feuille:confirmer" { confirm(); confirm() } else if step == "feuille:noter" { note() } else if step == "feuille:hier" { day = Date().addingTimeInterval(-86400) } // deux touchers : un seul envoi
            router.anchor = nil
        }
        #endif
    }

    private var head: some View {
        PosterText(text: title, font: .section).foregroundStyle(T.crema) // discret : c'est le nom du café, sur le billet, qui domine
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
            .padding(.trailing, T.tap + T.s3).padding(.top, 18).padding(.bottom, T.s4)
    }

    /// En très grand texte : les phrases et l'autre façon, sous le billet.
    @ViewBuilder private var below: some View {
        if big {
            VStack(alignment: .leading, spacing: T.s4) {
                words
                if asks { asking }
                if !confirmOnly, !again, flow.phase != .lost, flow.phase != .done { beside }
            }
            .animation(Motion.change, value: told)
        }
    }

    // MARK: Le bas de la page

    /// Les actions, et ce qu'il faut savoir pour les toucher. En très grand texte, les phrases passent sous le billet : l'action reste en vue.
    private var foot: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if !big { words }
            if flow.phase == .done { known } else if cut { reach.transition(.unveil(.bottom)) } else if again { retry } else if flow.phase == .lost { lost } else { choose }
        }
        .foregroundStyle(T.crema).frame(maxWidth: .infinity, alignment: .leading)
        .animation(Motion.change, value: told).animation(Motion.change, value: past).animation(Motion.change, value: refused)
        .animation(Motion.change, value: cut).animation(Motion.change, value: silent)
    }
    @ViewBuilder private var words: some View {
        if flow.phase == .done { say(it: Self.knownText) } else if again { back }
        // Les deux papiers de la fiche, aux mêmes mots, juste au-dessus de l'action.
        if cut { StampTrouble(cause: .offline).transition(.unveil(.top)) } else if silent { StampTrouble(cause: .silent).transition(.unveil(.top)) }
        if let told {
            SideBySide(alignment: .center, gap: T.s3) {
                HStack(spacing: 10) {
                    if flow.busy { GrainTurn().foregroundStyle(T.crema) }
                    Text(told).font(.subheadline.weight(.semibold)).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine).frame(maxWidth: .infinity, alignment: .leading)
                if refused, !flow.busy { settings }
            }
            .id(told).transition(.nextStep)
        }
    }
    private func say(it text: String) -> some View { Text(text).font(.body).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }

    // MARK: Sans réseau

    /// « Réessayer », à la place de l'action et sans le Miel, comme sur la fiche (FicheActions). Il relit le passage du jour : une réponse, et
    /// l'action revient. Vu une demi-seconde au moins : sans réseau l'échec est immédiat, le bouton ne ferait que clignoter.
    private var reach: some View {
        Button {
            Haptic.action()
            trying = true
            Task {
                let began = ProcessInfo.processInfo.systemUptime
                let day = await router.reachDay(cafeId: cafe.id, within: 4)
                let left = 0.5 - (ProcessInfo.processInfo.systemUptime - began)
                if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
                trying = false
                if day != nil { proved = true; unsent = false; UIAccessibility.post(notification: .announcement, argument: "Le réseau est revenu.") }
                else { UIAccessibility.post(notification: .announcement, argument: StampTrouble.spoken(online ? .silent : .offline)) }
            }
        } label: { Label("Réessayer", kit: .refresh) }
        .buttonStyle(ActStyle(busy: trying, on: .cobalt)).disabled(trying).accessibilityHint("Relit ton passage du jour. \(StampTrouble.cut)")
    }
    /// Le téléphone se dit sans réseau : rien ne part, ni lecture de position pour rien. Les deux papiers disent pourquoi.
    private func reachable() -> Bool {
        if online || proved { unsent = false; return true }
        held()
        return false
    }
    /// Rien n'est parti.
    private func held() {
        message = nil
        unsent = true
        UIAccessibility.post(notification: .announcement, argument: StampTrouble.spoken(online ? .silent : .offline))
    }

    // MARK: Choisir

    /// Ni réponse, ni relecture : on relit encore, sans rien renvoyer. L'envoi ne revient que si le site dit que la visite n'y est pas.
    @ViewBuilder private var lost: some View {
        if lostOtherDay { // la fiche ne parle que d'aujourd'hui : une visite d'un autre jour se retrouve dans le journal
            Button("Vérifier dans mon journal") { dismiss(); router.journalPage() }.buttonStyle(ActStyle(main: true, on: .cobalt))
        } else if AppRouter.isV3 {
            Button("Vérifier") { verify() }.buttonStyle(ActStyle(main: true, busy: flow.busy, on: .cobalt)).disabled(flow.busy)
        } else {
            Button("Vérifier sur la fiche du site") { dismiss(); router.stampOnSite(cafe, fresh: true) }.buttonStyle(ActStyle(main: true, on: .cobalt)).disabled(flow.busy)
        }
    }

    /// Le jour civil de la ville du café, comme sur le site.
    private func key(_ date: Date) -> String { Heure.key(date, in: cafe.calendar) }
    /// Une autre date qu'aujourd'hui : elle se note, elle ne se confirme pas (Stamp.fields).
    private var past: Bool { day.map { key($0) != key(Date()) } ?? false }

    @ViewBuilder private var choose: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            if past {
                if !confirmOnly { Button { note() } label: { Text("Noter ma visite") }.buttonStyle(ActStyle(main: true, busy: flow.busy, on: .cobalt)).disabled(flow.busy) }
            } else {
                Button { confirm() } label: { Label("Confirmer sur place", kit: .visitOnsite, size: 22) }.buttonStyle(ActStyle(main: true, busy: flow.busy, on: .cobalt)).disabled(flow.busy)
                if !big, asks { asking.padding(.top, T.s1) }
            }
            if !confirmOnly, !big { beside } // une visite déjà notée aujourd'hui se confirme aujourd'hui
        }
    }
    /// Permise, la phrase ne se redit pas à chaque visite (docs/TON.md) ; refusée, le téléphone ne demandera plus rien : le message et « Ouvrir les réglages » le disent.
    private var asks: Bool { !past && !again && !refused && flow.phase != .lost && flow.phase != .done && !Self.locationAllowed }
    private var asking: some View {
        fine(AppRouter.isV3 ? "Demande ta position\u{00A0}: elle est lue une fois, puis oubliée." : "La position se permet sur la page du café\u{00A0}: «\u{00A0}Confirmer sur place\u{00A0}» t’y emmène.")
    }
    private func fine(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true) }

    /// L'autre façon : sans position, et pour un autre jour.
    private var beside: some View {
        VStack(alignment: .leading, spacing: 0) {
            SideBySide(alignment: .center, gap: T.s3, stacked: 0) {
                if !past { CobaltLink("Noter ma visite") { note() } }
                if !big { Spacer(minLength: 0) }
                when
            }
            fine("Une visite notée remplit ton passeport, pas le classement.")
        }
        .frame(maxWidth: .infinity, alignment: .leading).disabled(flow.busy).opacity(flow.busy ? 0.5 : 1)
    }

    /// Le jour, en un mot : aujourd'hui, ou celui d'une visite passée.
    private var when: some View {
        let said = past ? Jour.full(day.map(key)) : "Aujourd’hui"
        return Button { Haptic.choice(); picking = true } label: {
            HStack(spacing: T.s2) { KitIcon(.calendar, size: 20); Text(said).font(.subheadline.bold()).multilineTextAlignment(.leading) }
                .foregroundStyle(T.crema).frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Date de ta visite").accessibilityValue(said).accessibilityHint("Choisit un autre jour")
    }

    /// « Confirmer sur place » : une lecture de position, une seule. Pas encore permise : le téléphone pose sa question (V2 : la page du café la pose).
    private func confirm() {
        guard !flow.busy, reachable(), flow.begin(locating: true) else { return }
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
        guard !flow.busy, reachable(), flow.begin(locating: false) else { return }
        let who = router.who
        Task { await send(.declared, by: who, nil) }
    }

    private func send(_ mode: Stamp.Mode, by who: String?, _ position: (lat: Double, lon: Double, accuracy: Double)?) async {
        say("Enregistrement de ta visite…")
        let on = before.confirmed == true ? opened : Stamp.visitedOn(chosen: day, openedOn: opened, in: cafe.calendar) // un retour ne vaut que pour le jour du premier tampon
        sentOn = key(Date())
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
            router.passport.keep(Stamp.Trace(got, now: Clock.now(), in: cafe.calendar), cafe.id)
            router.accueil.stamped()
            ticket = got // la suite est à StampMoment : le cachet, les stickers, les woffees
            UIAccessibility.post(notification: .screenChanged, argument: "\(got.title) \(got.text)") // un nouvel écran : VoiceOver s'y pose
            return
        }
        var status: Int?, left = true
        if case .answer(status: let s, body: _) = sent, s != 200 { status = s } // 200 illisible : comme une réponse perdue, la visite existe peut-être
        if case .notSent = sent { left = false }
        switch Stamp.Failure.from(sent: left, status: status) {
        case .signIn: flow.failed(); dismiss(); router.signIn(for: cafe, stamp: true)
        case .retry where !left: flow.failed(); proved = false; held() // rien n'est parti : sans réseau ou service muet, comme sur la fiche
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
        guard online || proved else { return held() } // une relecture demande aussi du réseau
        guard flow.recheck() else { return }
        say("On vérifie…")
        Task { _ = await router.siteBack(tries: 40); await reread(otherDate: false) } // la page repart peut-être : muet, « Vérifier » semblait ne rien faire
    }
    private func reread(otherDate: Bool) async {
        let life = router.passport.life, day = otherDate ? nil : await router.visitDay(cafeId: cafe.id)
        let later = key(Date()) != sentOn
        if AppRouter.isV3, !otherDate, !later, day?.signedIn == false { flow.failed(); dismiss(); return router.signIn(for: cafe, stamp: true) } // au retour, la feuille se rouvre sur ce que le site sait
        let found = Stamp.afterLost(day: day, otherDate: otherDate, dayChanged: later)
        flow.checked(found)
        if case .recorded = found, life == router.passport.life { router.store.visited([cafe.id]); router.webStale = true; router.passport.keep(Stamp.Trace(day, now: Clock.now(), in: cafe.calendar), cafe.id); router.accueil.stamped() }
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

    /// Position refusée au téléphone : lui seul peut la rendre. À côté de la phrase, pour ne pas faire un second lien souligné sous le bouton.
    private var settings: some View {
        Button(big ? "Ouvrir les réglages" : "Réglages") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
            .buttonStyle(SmallAct()).fixedSize(horizontal: !big, vertical: false).accessibilityLabel("Ouvrir les réglages")
    }

    // MARK: Rebonjour

    /// Déjà confirmé aujourd'hui : quand repasser, puis « Tamponner à nouveau ». L'heure tourne pendant que la feuille est ouverte.
    private func state(_ now: Date) -> Stamp.Back { Stamp.Back(first: before.confirmedAt, held: router.passport.stickers.contains { $0.id == "rebonjour" }, now: now, in: cafe.calendar) }
    private var back: some View {
        TimelineView(.everyMinute) { tick in
            let copy = state(tick.date).copy(first: before.confirmedAt, in: cafe.calendar)
            VStack(alignment: .leading, spacing: T.s2) {
                PosterText(text: copy.title, font: .section).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !copy.text.isEmpty { say(it: copy.text) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var retry: some View {
        TimelineView(.everyMinute) { tick in
            let now = state(tick.date)
            VStack(alignment: .leading, spacing: T.s2) {
                if now == .ready {
                    Button { confirm() } label: { Label(message == nil || flow.busy ? "Tamponner à nouveau" : "Réessayer", kit: .visitOnsite, size: 22) }.buttonStyle(ActStyle(main: true, busy: flow.busy, on: .cobalt))
                }
                if now == .held { Button("Voir mon journal") { dismiss(); router.journal(of: cafe) }.buttonStyle(ActStyle(main: true, on: .cobalt)) }
                if now == .stale { Button("Actualiser") { dismiss(); router.stamp(cafe) }.buttonStyle(ActStyle(main: true, on: .cobalt)) } // minuit est passé
            }
            .disabled(flow.busy)
        }
    }

    // MARK: La réponse perdue, puis retrouvée

    private static let knownText = "La réponse s’était perdue, mais ta visite est bien enregistrée et confirmée."
    /// La réponse s'est perdue, la relecture dit que la visite du jour est confirmée : on le dit, sans ticket deviné.
    @ViewBuilder private var known: some View {
        if AppRouter.isV3 { Button("Voir mon journal") { dismiss(); router.journal(of: cafe) }.buttonStyle(ActStyle(main: true, on: .cobalt)) }
        else { Button("Voir sur la fiche du site") { dismiss(); router.stampOnSite(cafe, fresh: true) }.buttonStyle(ActStyle(main: true, on: .cobalt)) }
    }
}

/// Tamponner sans réseau, ou quand le service répond mal : les mots et les deux papiers de la fiche (FicheTrouble, Fiche/Decider.swift), pour la
/// feuille du tampon et pour le tampon de la barre. Sans réseau : le panneau Miel, et « Réessayer » a pris la place de l'action. Du réseau mais
/// pas de réponse : un papier clair barré de Tomate, l'essai reste permis.
struct StampTrouble: View {
    /// `.offline` ou `.silent`.
    let cause: Trouble
    static let cut = "Tamponner demande du réseau."
    static let unsent = "Rien n’est parti. Tu peux réessayer."
    static let unread = "Rien n’est enregistré, réessaie dans un instant."
    /// Sous la cause, dans la feuille.
    static func rest(_ cause: Trouble) -> String { cause == .offline ? cut : unsent }
    /// La phrase entière : VoiceOver dans la feuille.
    static func spoken(_ cause: Trouble) -> String { "\(cause.title). \(rest(cause))" }
    /// Le message bref du tampon de la barre et du bouton de la fiche, quand le passage du jour n'a pas pu être lu.
    @MainActor static var notice: String { Trouble.now == .offline ? "\(Trouble.offline.title). \(cut)" : "\(Trouble.silent.title). \(unread)" }

    var body: some View {
        let off = cause == .offline, ink = off ? T.cobalt : T.tomateText
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            KitIcon(off ? .offline : .alert, size: 18, relativeTo: .footnote).foregroundStyle(ink)
            VStack(alignment: .leading, spacing: 1) {
                Text(cause.title).font(.footnote.bold()).foregroundStyle(ink)
                Text(Self.rest(cause)).font(.footnote).foregroundStyle(T.cobalt)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(cause))
        .padding(.vertical, off ? T.s3 : T.s2).padding(.leading, off ? T.s3 : T.s3 + 4).padding(.trailing, T.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(off ? T.miel : T.paperHi)
        .overlay(alignment: .leading) { if !off { Rectangle().fill(T.tomate).frame(width: 4).accessibilityHidden(true) } }
    }
}

/// La date d'une visite passée, sur son propre papier. Le jour est celui de la ville du café, comme au serveur, où que soit le téléphone.
private struct DayPage: View {
    @Binding var day: Date?
    let zone: Calendar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    private static let first = Heure.date("2000-01-01") ?? .distantPast

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            HStack(alignment: .top, spacing: T.s3) {
                SectionTitle(text: "Date de ta visite").frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
                CloseCut { dismiss() }
            }
            ScrollView { calendar }
            Button("Choisir ce jour") { dismiss() }.buttonStyle(ActStyle(main: true))
        }
        .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s3)
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .modifier(FlatSheet(paper: T.crema))
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(530)])
        .presentationDragIndicator(.hidden).tint(T.cobalt)
    }
    private var calendar: some View {
        let picked = Binding { day ?? Date() } set: { day = $0 }
        return DatePicker("Date de ta visite", selection: picked, in: Self.first...Date(), displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden().environment(\.colorScheme, .light)
            .environment(\.locale, Locale(identifier: "fr_BE")).environment(\.calendar, zone).environment(\.timeZone, zone.timeZone)
    }
}

/// Une feuille en aplat, coins vifs là où l'iPhone le permet.
private struct FlatSheet: ViewModifier {
    let paper: Color
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) { content.background(paper.ignoresSafeArea()).presentationCornerRadius(0).presentationBackground(paper) } else { content.background(paper.ignoresSafeArea()) }
    }
}

/// Sous le ticket, sur le Cobalt. Il demande si le bon de ce café vient de servir : personne d'autre ne peut le dire. Il se déclare sur le bon, qui redemande.
struct BonAsk: View {
    let title: String
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text("Tu as utilisé ton bon «\u{00A0}\(title)\u{00A0}»\u{00A0}?").font(.body).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true)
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
                Text(question.text).font(.body.bold()).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true)
                if !question.slots.isEmpty { Text("\(Heure.jours[question.weekday].capitalized) : \(question.slots.joined(separator: ", "))").font(.subheadline).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true) }
                if let said { Text(said).font(.subheadline.bold()).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true) }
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
            VStack(alignment: .leading, spacing: 0) {
                Affiche(tone: .miel, title: "Où es-tu\u{00A0}?", lines: 1...1, pose: .orient, place: .beside, top: 64, side: 108, cap: 48)
                VStack(alignment: .leading, spacing: T.s4) {
                    VStack(spacing: 0) { ForEach(near, id: \.cafe.id) { one in row(one.cafe, one.meters).nearest(one.cafe.id == near.first?.cafe.id) } }.padding(.horizontal, -T.s4)
                    Button("Un autre café") { if !AppRouter.isV3 { dismiss() }; router.stampPicker() }.buttonStyle(ActStyle())
                }
                .padding(.horizontal, T.s4).padding(.top, T.s3).padding(.bottom, T.s4)
            }
        }
        .overlay(alignment: .topTrailing) { CloseCut { dismiss() }.padding(.top, T.s4).padding(.trailing, T.s4) }
        .background(T.crema.ignoresSafeArea())
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDetents([.large]).presentationDragIndicator(.hidden).squareSheet()
        .tint(T.cobalt)
    }
    private func row(_ cafe: Cafe, _ meters: Double) -> some View {
        Button { router.stamp(cafe) } label: { // la feuille du tampon remplace celle-ci (AppRouter.Sheet)
            NavRow(title: cafe.shortName, detail: [cafe.branch, cafe.quartier].compactMap { $0 }.joined(separator: " · "),
                   value: Cafes.label(meters: meters), busy: router.opening == cafe.id)
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre le tampon de ce café")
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
        // Sans réseau, on ne fait pas choisir un café pour le dire ensuite : les mots de la fiche, tout de suite. Sur une fiche, `stamp` essaie d'abord.
        guard dock.online else { return say(StampTrouble.notice) }
        guard Self.nativeStamp || Self.isV3, Self.locationAllowed else { return stampPicker() }
        let mine = ask(Self.locatingText), at = place
        Task {
            let here = await readPosition()
            guard answered(mine), at == place else { return } // autre demande, ou l'écran a changé pendant la lecture : rien ne s'ouvre par-dessus
            guard let here else { return stampPicker() }
            store.found(here) // « Où es-tu ? » range sa liste avec, sans relire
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
            // Le téléphone se dit sans réseau : un seul essai, court, au lieu d'attendre la page du site. S'il répond quand même, on le croit.
            let cut = !dock.online
            if Self.isV3, !closed, !cut { _ = await siteBack(tries: 20) } // un lien reçu au lancement arrive avant la page du site
            var day: Stamp.Day?
            if (Self.nativeStamp || Self.isV3) && !closed { day = cut ? await reachDay(cafeId: cafe.id, within: 2.5) : await visitDay(cafeId: cafe.id) }
            guard answered(mine), at == place else { return }
            passport.keep(Stamp.Trace(day, now: Clock.now(), in: cafe.calendar), cafe.id) // tamponné ailleurs : la fiche le sait aussi
            switch Self.isV3 ? Stamp.shell(closed: closed, day: day) : Stamp.path(native: Self.nativeStamp, closed: closed, day: day) {
            case .back: if let day { show(.stamp(cafe, day, mine)) }
            case .closed: sheet = nil; say("Ce café est fermé pour de bon\u{00A0}: il ne se tamponne plus.")
            case .unknown: sheet = nil; say(StampTrouble.notice) // les mots de la fiche : pas de réseau, ou le service ne répond pas
            case .sheet: if let day { show(.stamp(cafe, day, mine)) }
            case .signIn: sheet = nil; signIn(for: cafe, stamp: true)
            case .web: sheet = nil; stampOnSite(cafe)
            }
        }
    }

    /// Le passage du jour quand le téléphone se dit sans réseau : un essai court, qui ne laisse pas attendre. Une réponse, et on la croit.
    func reachDay(cafeId: String, within seconds: Double) async -> Stamp.Day? {
        #if DEBUG
        if Debug.stampBase != nil { return nil } // le faux site répond toujours : « horsligne » et « reseau:0 » coupent pour de bon
        #endif
        return await firstAnswer(within: seconds) { await self.visitDay(cafeId: cafeId) }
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
            guard let day else { if Self.isV3 { nav.path = Stack.onTop(.cafe(cafe.route), in: nav.path) }; return say(dock.online ? "\(Trouble.silent.title) encore. Touche «\u{00A0}Tamponner\u{00A0}» pour reprendre." : StampTrouble.notice) } // l'intention n'est pas perdue en silence
            switch Self.isV3 ? Stamp.shell(closed: cafe.status == "closed", day: day) : Stamp.path(native: Self.nativeStamp, closed: cafe.status == "closed", day: day) {
            case .sheet, .back: show(.stamp(cafe, day, mine))
            case let path:
                guard Self.isV3 else { return }
                nav.path = Stack.onTop(.cafe(cafe.route), in: nav.path)
                say(path == .closed ? "Ce café est fermé pour de bon\u{00A0}: il ne se tamponne plus." : "Ta connexion n’est pas encore reconnue. Touche «\u{00A0}Tamponner\u{00A0}» pour reprendre.")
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
