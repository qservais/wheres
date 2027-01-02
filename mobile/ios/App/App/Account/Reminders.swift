import SwiftUI
import UserNotifications

/// Les rappels de cet iPhone. Le choix du membre est gardé par l'app (Rappel.Choix, dans les préférences de l'iPhone) : un interrupteur se lit et se
/// change sans la page du site ni le réseau, et dit toujours ce qui est programmé. Le stockage local de la webview, où le site l'écrit aussi, est
/// recopié dès que la page répond : l'app d'avant le relit tel quel. L'app programme elle-même les notifications, avec les identifiants du site (Rappel).
@MainActor
final class Reminders: ObservableObject {
    /// nil : jamais su. Seulement avant la toute première réponse de la page du site, qui dit ce que l'app d'avant avait allumé.
    @Published private(set) var on: Set<Rappel>?
    /// Ce qu'on vient de demander, le temps que ce soit fait : l'interrupteur le montre et attend.
    @Published private(set) var asked: [Rappel: Bool] = [:]
    @Published private(set) var problems: [Rappel: String] = [:]
    /// Ce qu'iOS surveille vraiment autour de moi.
    @Published private(set) var watch: String?
    private unowned let router: AppRouter
    private var choix: Rappel.Choix {
        didSet { if choix != oldValue { UserDefaults.standard.set(choix.stored, forKey: Self.kept); if on != choix.on { on = choix.on } } }
    }
    static let kept = "rappels.choix"
    init(router: AppRouter) {
        self.router = router
        choix = UserDefaults.standard.dictionary(forKey: Self.kept).flatMap(Rappel.Choix.init) ?? Rappel.Choix()
        on = choix.on
    }

    private var center: UNUserNotificationCenter { .current() }
    private static let hour: Double = 3_600_000
    /// La sélection ne garde que les cafés ouverts : elle se refait plus souvent que les bons (NEARBY_FRESH, src/scripts/native.ts).
    private static let quarter: Double = 900_000
    private struct Failed: Error { let text: String }

    // MARK: Lire

    /// Ce que l'iPhone garde se montre tout de suite ; la page du site, si elle vient, ajoute ce qu'elle seule sait.
    func read() async {
        await look()
        await meet(tries: 30)
        await look()
    }
    private func look() async { watch = on?.contains(.nearby) == true ? Rappel.watch(await NearbyPlugin.status()) : nil }

    private var flags: [String: String] { choix.flags }
    /// Noté dans l'iPhone d'abord : rien ne dépend de la page. Elle le recopie si elle est là, sinon à sa prochaine réponse.
    private func flag(_ key: String, _ value: String?) async {
        choix.set(key, value)
        await meet()
    }
    private static let nearbyMe = "wc:app:nearby-me"
    private static let keys = Rappel.allCases.map(\.flag) + [nearbyMe]

    #if DEBUG && canImport(Capacitor)
    /// Faux site local (-WCStampBase) : aucune page ne répond jamais. On fait comme si elle tenait ce que l'iPhone garde (rien, la première fois) :
    /// vide, elle éteindrait à la lecture suivante ce qu'on vient d'allumer.
    private var noPage: [String: Any]? { Debug.stampBase != nil ? flags : nil }
    #else
    private var noPage: [String: Any]? { nil }
    #endif
    /// La page du site écrit ce que l'app a décidé sans elle, puis dit ce qu'elle tient. `tries` : le temps qu'on lui laisse pour arriver (siteBack) ;
    /// 0 : seulement si elle est déjà là. Absente : l'iPhone garde tout, et ce qui lui est dû attend. Vrai : elle a répondu.
    @discardableResult private func meet(tries: Int = 0) async -> Bool {
        if tries > 0, !(await router.siteBack(tries: tries)) { return false }
        let sent = choix.toWrite
        let answer = await router.call("""
        for (const [k, v] of Object.entries(put)) { if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); }
        return Object.fromEntries(keys.map((k) => [k, localStorage.getItem(k)]).filter(([, v]) => v !== null));
        """, arguments: ["put": sent.mapValues { $0.map { $0 as Any } ?? NSNull() }, "keys": Self.keys])
        guard let page = (answer ?? noPage)?.compactMapValues({ $0 as? String }) else { return false }
        choix.meet(page: page, sent: sent, keys: Self.keys)
        // Coupé pendant que la page était absente : une page du site a pu reprogrammer la série entre-temps (keepBons, native.ts).
        for r in Rappel.allCases where sent[r.flag] == .some(nil) && flags[r.flag] == nil {
            if r == .nearby { await NearbyPlugin.disarm() } else { center.removePendingNotificationRequests(withIdentifiers: r.ids) }
        }
        return true
    }

    // MARK: Proposer

    static let offered = "rappels.bons.propose"
    /// Un bon vient d'arriver : faut-il demander « Te prévenir… ? » (Rappel.offersBons). Vrai une seule fois sur cet iPhone : posée, la question est comptée,
    /// qu'on y réponde ou non. Elle n'allume rien : c'est `set(.bons, true)`, le même geste que l'interrupteur des réglages.
    func offersBons() async -> Bool {
        let refused = await center.notificationSettings().authorizationStatus == .denied
        guard Rappel.offersBons(on: on, asked: UserDefaults.standard.bool(forKey: Self.offered), refused: refused) else { return false }
        UserDefaults.standard.set(true, forKey: Self.offered)
        return true
    }

    // MARK: Changer

    func set(_ r: Rappel, _ want: Bool) {
        guard asked[r] == nil else { return }
        asked[r] = want
        Haptic.choice()
        problems[r] = nil
        Task {
            await inTurn { [self] in
                do { try await want ? turnOn(r) : turnOff(r) } catch {
                    let text = (error as? Failed)?.text ?? (r == .nearby ? "Pas de position ou pas de réseau. Réessaie dans un instant." : "Impossible de l’activer. Réessaie.")
                    problems[r] = text
                    if want, r != .nearby, flags[r.flag] == nil { center.removePendingNotificationRequests(withIdentifiers: r.ids) } // une série à moitié posée ne sonne pas, interrupteur éteint
                    UIAccessibility.post(notification: .announcement, argument: text)
                }
                await look() // l'interrupteur, lui, a déjà suivi
            }
            asked[r] = nil
        }
    }

    private func turnOn(_ r: Rappel) async throws {
        if r != .nearby, try await !center.requestAuthorization(options: [.alert, .sound, .badge]) { throw Failed(text: "Les notifications sont refusées. Autorise-les dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}».") }
        try await arm(r, ask: true)
        if r == .weekend, dailyOn { try await arm(.daily, ask: false) } // une seule notification le samedi à 10 h
    }
    private func turnOff(_ r: Rappel) async throws {
        await flag(r.flag, nil)
        if r == .nearby { return await NearbyPlugin.disarm() }
        center.removePendingNotificationRequests(withIdentifiers: r.ids)
        if r == .weekend, dailyOn { try await arm(.daily, ask: false) }
    }
    private var dailyOn: Bool { flags[Rappel.daily.flag] != nil }

    /// Programme la série entière, à la place de la précédente, puis note l'heure et le compte.
    private func arm(_ r: Rappel, ask: Bool) async throws {
        let who = router.who ?? "", now = Date(), ms = String(Int(now.timeIntervalSince1970 * 1000))
        switch r {
        case .weekend:
            let content = Self.content("Le week-end commence bien", "Le prochain café est peut-être tout près. Ouvre la carte et ajoute un tampon à ton passeport.", "https://wheres.coffee/fr/carte/", .weekend) // il parle de la carte : il l’ouvre
            try await center.add(UNNotificationRequest(identifier: r.ids[0], content: content, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 10, minute: 0, weekday: 7), repeats: true)))
            await flag(r.flag, "1")
        case .daily:
            let saturday = flags[Rappel.weekend.flag] != nil
            try await schedule(Rappel.daily(from: now, skipSaturday: saturday), .pause)
            await flag(r.flag, Self.day(now))
        case .bons:
            let life = life
            guard let answer = await router.relay("/api/shop/"), answer.status == 200 else { throw Failed(text: "Le service ne répond pas. Réessaie dans un instant.") }
            guard life == self.life, router.who ?? "" == who else { return } // un autre compte est arrivé entre-temps : la prochaine mise à jour est la sienne
            center.removePendingNotificationRequests(withIdentifiers: r.ids)
            try await schedule(Rappel.bons((answer.body["redemptions"] as? [[String: Any]] ?? []).compactMap(Rappel.Bon.init), now: now), .bon)
            guard life == self.life else { return center.removePendingNotificationRequests(withIdentifiers: r.ids) } // parti pendant la programmation
            await flag(r.flag, "\(ms) \(who)")
        case .nearby:
            let life = life
            let me = await router.relay("/api/proximite.json").flatMap { $0.status == 200 ? try? JSONSerialization.data(withJSONObject: $0.body) : nil } // sans réponse : messages neutres
            guard life == self.life else { return } // les mots préparés pour le membre d'avant ne se posent pas
            guard try await NearbyPlugin.arm(ask: ask, me: me) else {
                guard ask else { return } // en silence, le choix reste : la surveillance reprend quand l'autorisation revient
                await flag(r.flag, nil)
                throw Failed(text: "Impossible de l’activer. Dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}», autorise les notifications et la position exacte, puis réessaie.")
            }
            guard life == self.life else { return }
            await flag(r.flag, ms)
            await flag(Self.nearbyMe, who)
        }
    }
    private func schedule(_ list: [Rappel.Notice], _ art: Vignette) async throws {
        for n in list {
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: n.at)
            try await center.add(UNNotificationRequest(identifier: n.id, content: Self.content(n.title, n.body, n.url, art), trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }
    /// `cap_extra` : la forme lue par le plugin LocalNotifications, qui mène le toucher à cette adresse (comme NearbyPlugin).
    static func content(_ title: String, _ body: String, _ url: String?, _ art: Vignette) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title.insecable; c.body = body.insecable; c.sound = .default
        #if canImport(Capacitor) // les dessins sont dans l’app, pas dans le test en ligne de commande
        c.attachments = [art.piece()].compactMap { $0 }
        #endif
        if let url { c.userInfo = ["cap_extra": ["url": url]] }
        return c
    }
    /// « Mon Dec 28 2026 », comme Date.toDateString() du site.
    private static func day(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE MMM dd yyyy"
        return f.string(from: date)
    }

    // MARK: Tenir à jour

    /// Le membre est parti : ses bons et ses cafés proches se taisent tout de suite, sans attendre la page ni le réseau. Les choix de l'iPhone restent,
    /// et keep() reprogramme ce qui vaut encore. Les autres rappels ne disent rien du membre : ils ne bougent pas.
    func forget() {
        life += 1
        dropped = [.bons, .nearby]
        center.removePendingNotificationRequests(withIdentifiers: Rappel.bons.ids)
        center.removeDeliveredNotifications(withIdentifiers: Rappel.bons.ids)
        NearbyPlugin.forget()
        keep()
    }
    /// Change à chaque départ : ce qui se préparait pour le membre d'avant s'arrête.
    private var life = 0
    /// Retirés au départ, pas encore reprogrammés : le même membre qui revient dans l'heure les retrouve.
    private var dropped: Set<Rappel> = []

    /// Retour dans l'app, connexion, départ : les séries repartent d'aujourd'hui, et celles d'un autre compte s'en vont. Une panne : la prochaine fois.
    func keep() {
        Task {
            await inTurn { [self] in
                let there = await meet(tries: 30)
                guard on != nil else { return } // jamais su : rien à tenir
                let f = flags, now = Date().timeIntervalSince1970 * 1000
                if let last = f[Rappel.daily.flag], last != Self.day(Date()) { try? await arm(.daily, ask: false) }
                guard there else { return } // les bons et les cafés proches se relisent sur le site
                if let kept = f[Rappel.bons.flag]?.split(separator: " ", omittingEmptySubsequences: false) {
                    let moved = dropped.contains(.bons) || router.who.map { $0 != (kept.count > 1 ? String(kept[1]) : "") } ?? false
                    if moved { center.removePendingNotificationRequests(withIdentifiers: Rappel.bons.ids) }
                    if moved || now - (Double(kept[0]) ?? 0) >= Self.hour { await again(.bons) }
                }
                if let last = f[Rappel.nearby.flag] {
                    let moved = dropped.contains(.nearby) || router.who.map { $0 != f[Self.nearbyMe] ?? "" } ?? false
                    if moved { await NearbyPlugin.disarm() } // si l'armement échoue, rien de l'autre compte ne reste
                    if moved || now - (Double(last) ?? 0) >= Self.quarter { await again(.nearby) }
                }
            }
        }
    }

    private func again(_ r: Rappel) async {
        let life = life
        do { try await arm(r, ask: false); if life == self.life { dropped.remove(r) } } catch {} // une panne : la prochaine fois
    }

    /// Une vraie notification dans dix secondes, le temps de verrouiller.
    func test() async -> String {
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return "Les notifications sont refusées. Autorise-les dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}»." }
        let content = Self.content("Ça marche", "Tes notifications arrivent bien. Touche celle-ci\u{00A0}: elle doit ouvrir l’app.", "https://wheres.coffee/fr/explore/", .essai)
        let sent: Void? = try? await center.add(UNNotificationRequest(identifier: "1002", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)))
        return sent == nil ? "Impossible pour le moment. Réessaie." : "Verrouille ton iPhone\u{00A0}: elle arrive dans dix secondes."
    }

    /// Un changement à la fois : couper pendant une mise à jour attend qu'elle finisse, puis annule tout.
    private var last: Task<Void, Never>?
    private func inTurn(_ work: @escaping () async -> Void) async {
        let before = last, mine = Task { await before?.value; await work() }
        last = mine
        await mine.value
    }
}

/// Le dessin d'une notification : une pose du grain, rognée sur son aplat (Assets.xcassets/Ame/Avis, 5 à 8 Ko). Il est posé à la programmation :
/// rien ne se télécharge ni ne s'exécute quand elle sonne, donc rien ne coûte en batterie.
enum Vignette: String { case pause, weekend, bon, proche, essai }

extension String {
    /// Les espaces de la typographie française (docs/TON.md) : un « ? » ou un guillemet ne passe jamais seul à la ligne.
    var insecable: String {
        ["?", "!", ":", ";", "»"].reduce(replacingOccurrences(of: "« ", with: "«\u{00A0}")) { $0.replacingOccurrences(of: " \($1)", with: "\u{00A0}\($1)") }
    }
}
