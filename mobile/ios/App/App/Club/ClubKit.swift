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
        case .city(let city): CityView(city: city, active: active).onAppear { AppRouter.shared.accueil.follow(city) }
        case .theme(let city, let path, _) where path.hasPrefix("selections/"): SelectionView(city: city, id: String(path.dropFirst(11)), active: active, store: store).onAppear { AppRouter.shared.accueil.follow(city) }
        case .theme(let city, let path, let first): ThemeView(city: city, path: path, first: first ?? [], active: active, store: store).onAppear { AppRouter.shared.accueil.follow(city) }
        case .openDay(let city, let day): OpenDayView(day: day, active: active, store: store).onAppear { AppRouter.shared.accueil.follow(city) }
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
            StateMessage(title: absent.title, text: absent.text, pose: .lookout) { EmptyView() }.modifier(GateScene())
        } else {
            switch desk.heard.shown {
            case .waiting: FormWaiting()
            case .guest:
                StateMessage(title: "Ton passeport t’attend", text: guest, pose: .welcome) { Button("Me connecter") { Haptic.action(); router.openLogin(.sheet(next: nil), follow: false) }.buttonStyle(ActStyle(main: true)) }.modifier(GateScene())
            case .failed:
                Unavailable(kept: "Rien n’est perdu.") { desk.retry() }.modifier(GateScene())
            case .ready(let value):
                VStack(alignment: .leading, spacing: T.s5) { // pas la pile paresseuse de PageFrame : une feuille ou une saisie posée plus bas doit exister dès l'ouverture
                    if desk.heard.late { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
                    content(value)
                }
            }
        }
    }
}

/// Une scène posée dans une page qui a déjà ses marges : elle porte les siennes.
private struct GateScene: ViewModifier { func body(content: Content) -> some View { content.padding(.horizontal, -T.s4).padding(.vertical, T.s4) } }

/// Une lecture publique (textes, villes) : la dernière copie reçue reste sur le téléphone, et se montre sans réseau.
@MainActor final class Shelf<Value: Decodable & Equatable>: ObservableObject {
    enum State { case waiting, failed, absent, ready }
    @Published private(set) var value: Value?
    @Published private(set) var state = State.waiting
    /// Le site ne répond pas : ce qu'on montre est la copie.
    @Published private(set) var old = false
    /// Le site a répondu depuis l'ouverture : ce qu'on montre n'est plus la copie.
    @Published private(set) var fresh = false

    private var wanted = ""
    func clear() { value = nil; state = .waiting; old = false; fresh = false }
    /// `path` : « api/pages/methode.json ».
    func load(_ path: String) async {
        wanted = path
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(path.replacingOccurrences(of: "/", with: "-"))
        if value == nil, let data = try? Data(contentsOf: file), let copy = try? JSONDecoder().decode(Value.self, from: data) { value = copy; state = .ready }
        do {
            let data = try await API.get(API.base.appendingPathComponent(path)), new = try JSONDecoder().decode(Value.self, from: data)
            guard wanted == path else { return } // une autre page a été demandée depuis
            if value != new { value = new }
            state = .ready; old = false; fresh = true
            try? data.write(to: file, options: .atomic)
        } catch {
            if Task.isCancelled || wanted != path { return }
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
        } else if shelf.state == .waiting { FormWaiting() }
        else if shelf.state == .absent { Unavailable(cause: .gone) { EmptyView() }.modifier(GateScene()) }
        else { Unavailable { router.reread() }.modifier(GateScene()) }
    }
}

/// Une ligne vers une adresse du site : l'écran natif s'il existe.
struct SiteRow: View {
    let title: String
    var icon: String?
    var kit: KitIcon.Name?
    var detail: String?
    var value: String?
    let path: String
    @EnvironmentObject private var router: AppRouter
    var body: some View { Button { router.go(path) } label: { NavRow(title: title, icon: icon, kit: kit, detail: detail, value: value) }.buttonStyle(PressStyle()) }
}

/// Les chiffres et les noms d'un classement, d'une page de membre : la police des titres, à la taille du texte.
extension Font {
    static func bowlby(_ size: CGFloat, _ style: Font.TextStyle = .title3) -> Font { .custom("BowlbyOne-Regular", size: size, relativeTo: style) }
}

/// Un pseudo imprimé en capitales. Il ne se coupe qu'après un tiret. Sans tiret et trop long, il passe en texte : réduit, on ne le lirait plus.
struct HandlePoster: View {
    let handle: String
    var tone = Tone.crema
    let cap: CGFloat
    var ink: Color?
    /// Au-delà de tant de signes, il passe à la ligne après un tiret.
    var most = 12
    var slams = false
    var body: some View {
        if Self.longest(handle, most) > (cap > 40 ? 18 : max(most, 14)) {
            Text(handle).font(cap > 40 ? .title.bold() : .headline).foregroundStyle(ink ?? tone.title).fixedSize(horizontal: false, vertical: true)
        } else { PosterFit(Self.cut(handle, most), tone: tone, cap: cap, ink: ink, slams: slams) }
    }
    /// « lou-fictive » : « lou-\nfictive ». Les morceaux courts restent ensemble.
    static func cut(_ handle: String, _ most: Int) -> String { pieces(handle, most).joined(separator: "\n") }
    static func longest(_ handle: String, _ most: Int) -> Int { pieces(handle, most).map(\.count).max() ?? 0 }
    private static func pieces(_ handle: String, _ most: Int) -> [String] {
        guard handle.count > most else { return [handle] }
        let words = handle.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        var lines = [""]
        for (n, word) in words.enumerated() {
            let part = n < words.count - 1 ? word + "-" : word
            if let last = lines.last, last.isEmpty || last.count + part.count <= most { lines[lines.count - 1] = last + part } else { lines.append(part) }
        }
        return lines
    }
}

/// Une place dans un classement : le rang, le nom, puis la mesure, nommée. La mienne se voit d'un coup d'œil : une bande Miel, et « Toi ».
struct RankLine: View {
    let rank: Int
    let name: String
    let cafes: Int
    let me: Bool
    var detail: String?
    var body: some View {
        SideBySide(alignment: .firstTextBaseline, stacked: 2) {
            Text("\(rank)").font(.bowlby(rank <= 3 ? 26 : 17)).frame(minWidth: 40, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                if me { Text("Toi".poster).font(.bowlby(19)) } else { Text(name).font(.body.weight(.semibold)) }
                if let detail { Text(detail).font(.subheadline).foregroundStyle(me ? T.cobalt : T.muted) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(plural(cafes, "café", "cafés")).font(.body.monospacedDigit().weight(me ? .bold : .regular))
        }
        .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(minHeight: 48).contentShape(Rectangle())
        .overlay(alignment: .bottom) { if !me { Hairline() } }
        .background { if me { T.miel.padding(.horizontal, -T.s4) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.said(rank, me ? "toi" : name, cafes, detail))
    }
    /// Ce que VoiceOver lit d'une place, en grand comme en ligne.
    static func said(_ rank: Int, _ name: String, _ cafes: Int, _ detail: String?) -> String {
        ["Rang \(rank)", name, plural(cafes, "café", "cafés"), detail].compactMap { $0 }.joined(separator: ", ")
    }
}
