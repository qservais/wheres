import SwiftUI

/// L'écran natif demandé.
struct ClubDestination: View {
    let screen: ClubScreen
    let active: Bool
    let store: ExploreStore
    var body: some View {
        switch screen {
        case .member(let handle): MemberView(handle: handle, active: active)
        case .ranking(let filter): RankingView(filter: filter, active: active)
        case .text(let page, let anchor): TextPageView(page: page, anchor: anchor, active: active)
        case .city(let city): CityView(city: city, active: active)
        case .theme(let city, let path): ThemeView(city: city, path: path, active: active, store: store)
        case .openDay(_, let day): OpenDayView(day: day, active: active, store: store)
        case .owner: OwnerHomeView(active: active)
        case .managed(let id): OwnerCafeView(id: id, active: active)
        case .claim(let route): ClaimView(route: route, active: active, store: store)
        case .queue(let filter): QueueView(filter: filter, active: active)
        case .proposal(let id): ProposalView(id: id, active: active)
        case .decisions: DecisionsView(active: active)
        }
    }
}

/// Ce qui appartient au membre connecté : effacé avec lui, et sans foi dès qu'une page du site a pu le changer.
@MainActor protocol Forgets: AnyObject { func forget(); func doubt() }

/// La lecture d'un écran, et ses envois. En mémoire, le temps de l'écran. Une réponse demandée pour le membre d'avant n'est pas gardée ; une panne
/// ne fait jamais disparaître ce qu'on montrait, ni passer pour une déconnexion.
@MainActor final class Desk<Value: Decodable & Equatable>: ObservableObject, Forgets {
    @Published private(set) var heard = Heard<Value>()
    /// Privé, inconnu ou sans droit.
    @Published private(set) var absent = false
    @Published private(set) var sending = false

    /// Vrai : la page est publique, un invité la lit aussi.
    private let open: Bool
    private var path: String?
    /// `life` : une réponse en route date d'avant. `member` : elle est d'un autre.
    private var life = 0, member = 0, round = 0
    private let reading = Lecture()
    private let router = AppRouter.shared

    init(open: Bool = false) { self.open = open; router.mine.desks.add(self) }

    func forget() { doubt(); member += 1; heard = Heard(); absent = false }
    func doubt() { life += 1; reading.drop() }

    /// L'écran est affiché : sa lecture, réessayée tant que le site ne répond pas (Relire).
    func follow(_ path: String) async {
        if path != self.path { if self.path != nil { doubt(); heard = Heard(); absent = false }; self.path = path }
        await Relire.follow(clock: { ProcessInfo.processInfo.systemUptime }, sleep: { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) },
                            read: { _ in await self.read() }, warn: { if !self.absent { self.heard.hear(nil) { _ in nil } } })
    }
    func retry() { heard.retrying(); router.reread() }

    /// Vrai : le site a répondu, fût-ce par une panne.
    private func read() async -> Bool {
        if !open, router.signedIn == false { heard = Heard(); heard.hear(Self.guest) { _ in nil }; return true }
        return await reading.run(turn: router.rereads + round) { [self] in
            let now = (life, round)
            guard let path, let answer = await router.relay(path, tries: 4), now == (life, round) else { return false }
            take(answer)
            return true
        }
    }
    private static var guest: SiteAnswer { SiteAnswer(status: 200, body: ["signedIn": false]) }
    private func take(_ answer: SiteAnswer) {
        switch Lu(status: answer.status) {
        case .guest: router.learned(signedIn: false); heard = Heard(); heard.hear(Self.guest) { _ in nil }
        case .absent: absent = true; heard = Heard()
        case .heard:
            var answer = answer
            if answer.status == 200 { absent = false; router.learned(signedIn: answer.body["signedIn"] as? Bool) }
            if open { answer.body["signedIn"] = nil }
            heard.hear(answer) { decoded($0) }
        }
    }

    /// Un envoi à la fois, puis une relecture : elle seule dit ce qui est vrai. nil : un autre envoi est en route, ou le membre a changé.
    /// `kept` : ce que le oui du site change à l'écran, posé tout de suite, sans attendre la relecture.
    /// `unless` : relit l'écran juste avant, et n'envoie rien si la réponse manque ou si elle dit pourquoi ne pas envoyer.
    func send(_ path: String, _ fields: FormFields, file: FormFile? = nil, unless: ((Value) -> String?)? = nil, kept: ((inout Value) -> Void)? = nil) async -> (sent: Sent, body: [String: Any])? {
        guard !sending else { return nil }
        sending = true
        defer { sending = false }
        Haptic.action()
        let mine = member, who = router.who
        guard await router.siteThere() else { return (.refused("Pas de réseau. Rien n’est parti."), [:]) }
        if let unless, let page = self.path {
            let now = await router.relay(page, tries: 4)
            guard mine == member else { return nil }
            guard let now, Lu(status: now.status) != .heard || now.status == 200 else { return (.refused("La fiche n’a pas pu être relue. Rien n’est parti\u{00A0}: réessaie."), [:]) }
            life += 1; take(now) // l'écran montre ce qui vient d'être lu ; une lecture plus ancienne ne l'écrase pas
            guard now.status == 200, let value: Value = decoded(now.body) else { return (.refused("La fiche n’a pas pu être relue. Rien n’est parti."), [:]) }
            if let why = unless(value) { return (.refused(why), [:]) }
        }
        let answer = await router.form(path, by: who, fields, file: file)
        guard mine == member else { return nil }
        let sent = Sent(answer)
        if sent == .signIn { router.learned(signedIn: false); return (sent, [:]) }
        if sent == .done, let kept { heard.grow(kept) }
        round += 1
        if await !read(), mine == member { heard.hear(nil) { _ in nil } } // ce qu'on montre date d'avant l'envoi : le dire
        guard mine == member else { return nil }
        if sent == .done, let kept { heard.grow(kept) } // une copie relue en retard ne le défait pas
        return (sent, answer?.body ?? [:])
    }
    /// La suite d'une liste.
    func grow(_ change: (inout Value) -> Void) { heard.grow(change) }
}

/// Attente, invité, panne, introuvable, ou le contenu.
struct DeskGate<Value: Decodable & Equatable, Content: View>: View {
    @ObservedObject var desk: Desk<Value>
    /// Ce que la connexion apporte ici.
    var guest = "Connecte-toi pour continuer."
    let absent: (title: String, text: String)
    @ViewBuilder let content: (Value) -> Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        if desk.absent {
            StateMessage(title: absent.title, text: absent.text, drawing: "Vide") { EmptyView() }.padding(.vertical, T.s4)
        } else {
            switch desk.heard.shown {
            case .waiting: Waiting(label: "Chargement").frame(height: 240)
            case .guest:
                StateMessage(title: "Ton passeport t’attend", text: guest) { Button("Me connecter") { Haptic.action(); router.openLogin(.sheet(next: nil), follow: false) }.buttonStyle(ActStyle(main: true)) }.padding(.vertical, T.s4)
            case .failed:
                Unavailable(kept: "Rien n’est perdu.") { desk.retry() }.padding(.vertical, T.s4)
            case .ready(let value):
                VStack(alignment: .leading, spacing: T.s5) { // pas la pile paresseuse de PageFrame : une feuille ou une saisie posée plus bas doit exister dès l'ouverture
                    if desk.heard.late { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
                    content(value)
                }
            }
        }
    }
}

/// Une lecture publique (textes, villes) : la dernière copie reçue reste sur le téléphone, et se montre sans réseau.
@MainActor final class Shelf<Value: Decodable & Equatable>: ObservableObject {
    enum State { case waiting, failed, absent, ready }
    @Published private(set) var value: Value?
    @Published private(set) var state = State.waiting
    /// Le site ne répond pas : ce qu'on montre est la copie.
    @Published private(set) var old = false

    /// `path` : « api/pages/methode.json ».
    func load(_ path: String) async {
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(path.replacingOccurrences(of: "/", with: "-"))
        if value == nil, let data = try? Data(contentsOf: file), let copy = try? JSONDecoder().decode(Value.self, from: data) { value = copy; state = .ready }
        do {
            let data = try await API.get(API.base.appendingPathComponent(path)), new = try JSONDecoder().decode(Value.self, from: data)
            if value != new { value = new }
            state = .ready; old = false
            try? data.write(to: file, options: .atomic)
        } catch {
            if Task.isCancelled { return }
            if (error as? URLError)?.code == .fileDoesNotExist { value = nil; state = .absent } else if value == nil { state = .failed } else { old = true }
        }
    }
}

struct ShelfGate<Value: Decodable & Equatable, Content: View>: View {
    @ObservedObject var shelf: Shelf<Value>
    @ViewBuilder let content: (Value) -> Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        if let value = shelf.value {
            if shelf.old { OfflineBanner(text: "Hors ligne\u{00A0}: voici la dernière version reçue.") }
            content(value)
        } else if shelf.state == .waiting { Waiting(label: "Chargement").frame(height: 240) }
        else if shelf.state == .absent { Unavailable(cause: .gone) { EmptyView() }.padding(.vertical, T.s4) }
        else { Unavailable { router.reread() }.padding(.vertical, T.s4) }
    }
}

/// Une ligne vers une adresse du site : l'écran natif s'il existe.
struct SiteRow: View {
    let title: String
    var icon: String?
    var detail: String?
    var value: String?
    let path: String
    @EnvironmentObject private var router: AppRouter
    var body: some View { Button { router.go(path) } label: { NavRow(title: title, icon: icon, detail: detail, value: value) }.buttonStyle(PressStyle()) }
}

/// Une place dans un classement : le rang, le nom, puis la mesure, nommée. La mienne se voit d'un coup d'œil : papier plus soutenu, trait Cobalt.
struct RankLine: View {
    let rank: Int
    let name: String
    let cafes: Int
    let me: Bool
    var detail: String?
    var body: some View {
        SideBySide(alignment: .center, stacked: 2) {
            Text("\(rank)").font(rank <= 3 ? .lead : .body.bold().monospacedDigit()).padding(me ? T.s1 : 0).frame(minWidth: 40, minHeight: 40, alignment: me ? .center : .leading)
                .background { if me { Capsule().fill(T.miel).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: 2)) } } // « Toi », comme sur la Carte
            VStack(alignment: .leading, spacing: 2) {
                Text(me ? "Toi" : name).font(me ? .body.bold() : .body)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(T.muted) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(plural(cafes, "café", "cafés")).font(.body.bold().monospacedDigit())
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: T.rowH).contentShape(Rectangle()).overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Rang \(rank)", me ? "toi" : name, plural(cafes, "café", "cafés"), detail].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Un cachet sans date, dans les matrices de CachetView : au centre, le grain pour un ami (sa date ne se partage pas), rien tant qu'aucun tampon n'est posé.
struct CachetBare: View {
    let id: String
    let side: CGFloat
    var bean = false
    var body: some View {
        let c = Cachet(id)
        ZStack {
            CachetEdge(frame: c.frame).stroke(lineWidth: side * 0.032)
            CachetEdge(frame: c.frame).scale(0.87).stroke(lineWidth: max(0.75, side * 0.01))
            if bean { Image("NavBean").resizable().frame(width: side * 0.4, height: side * 0.4) }
        }
        .foregroundStyle(c.ink.color).frame(width: side, height: side).rotationEffect(.degrees(c.tilt)).opacity(0.92).accessibilityHidden(true)
    }
}
