#if canImport(Capacitor) // absent du test en ligne de commande (mobile/ios/tests/depart-test.swift)
import Capacitor
#endif
import CoreLocation
@preconcurrency import UserNotifications
import WidgetKit

// « Arrête-toi pour un café » : iOS surveille lui-même les abords des cafés et affiche la notification, app fermée, sans position en arrière-plan
// (UNLocationNotificationTrigger se contente de « Lorsque l'app est active »). Le web décide quand armer (src/scripts/native.ts).
@objc(NearbyPlugin)
final class NearbyPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "NearbyPlugin"
    let jsName = "Nearby"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "arm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "disarm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "askLocation", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "position", returnType: CAPPluginReturnPromise)
    ]
    private static let prefix = "nearby-"

    /// Change à chaque arm() et disarm() : un armement lent (position, réseau) s'efface si le membre a coupé entre-temps.
    @MainActor private static var generation = 0
    private struct Failed: Error {}

    // Mémoire de l'appareil, jamais envoyée : zones posées, cafés qui ont sonné (et quand), dernier armement, refus du système.
    private static let store = UserDefaults.standard
    private static var armed: [String] { get { store.stringArray(forKey: "nearby.armed") ?? [] } set { store.set(newValue, forKey: "nearby.armed") } }
    private static var rang: [String: Double] { get { store.dictionary(forKey: "nearby.rang") as? [String: Double] ?? [:] } set { store.set(newValue, forKey: "nearby.rang") } }
    /// Un café qui a sonné se tait une semaine, son voisinage aussi (Cafes.hush).
    private static let quiet = 7 * 86400.0

    /// { ask, me } → { on } : `ask` autorise les demandes du système (geste du membre), sinon on réarme en silence.
    /// `me` : réponse de /api/proximite.json, facultative. on = false : autorisation refusée. Rejet : pas de position ou de réseau, l'état précédent reste valable.
    @objc func arm(_ call: CAPPluginCall) {
        let ask = call.getBool("ask") ?? false
        let me = call.getString("me").map { Data($0.utf8) }
        Task { @MainActor in
            do { call.resolve(["on": try await Self.arm(ask: ask, me: me)]) } catch { call.reject("Cafés à proximité indisponibles") }
        }
    }
    private struct Me: Decodable { let cafes: [String: Hint] }
    @MainActor static func arm(ask: Bool, me: Data?) async throws -> Bool { try await schedule(ask: ask, hints: me.flatMap { try? JSONDecoder().decode(Me.self, from: $0).cafes } ?? [:]) }

    /// Le diagnostic de Paramètres : ce qu'iOS a vraiment gardé, pas ce qu'on lui a demandé.
    @objc func status(_ call: CAPPluginCall) { Task { @MainActor in call.resolve(await Self.status()) } }
    @MainActor static func status() async -> [String: Any] {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let location = OneShotLocation()
        let allowed = await location.allowed(ask: false)
        let cafes = await pending().map { ["name": $0.content.userInfo["name"] as? String ?? "", "url": ($0.content.userInfo["cap_extra"] as? [String: String])?["url"] ?? ""] }
        return [
            "notifications": settings.authorizationStatus == .authorized,
            "lockScreen": settings.lockScreenSetting != .disabled,
            "location": allowed,
            "precise": location.isPrecise,
            "armedAt": store.double(forKey: "nearby.at") * 1000,
            "failed": store.integer(forKey: "nearby.failed"),
            "quiet": rang.values.filter { $0 > Date().timeIntervalSince1970 - quiet }.count,
            "cafes": cafes
        ]
    }

    @objc func disarm(_ call: CAPPluginCall) {
        Task { @MainActor in await Self.disarm(); call.resolve() }
    }
    @MainActor static func disarm() async { generation += 1; await clear() }

    /// Le membre est parti : zones et notifications affichées s'en vont dans la foulée, sans rien attendre. Les deux mémoires de l'appareil les nomment
    /// toutes ; le balai qui suit rattrape une notification affichée depuis plus d'une semaine.
    @MainActor static func forget() {
        generation += 1
        let center = UNUserNotificationCenter.current(), ids = Set(armed).union(rang.keys).map { prefix + $0 }
        armed = [] // elles n'ont pas sonné : on les retire
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        center.getDeliveredNotifications { shown in
            let old = shown.map(\.request.identifier).filter { $0.hasPrefix(prefix) && !ids.contains($0) }
            if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
        }
    }

    /// → { on }. Pose la question du système si elle ne l'a jamais été ; le widget, qui partage l'accord, se remplit dans la foulée.
    @objc func askLocation(_ call: CAPPluginCall) {
        Task { @MainActor in
            let location = OneShotLocation()
            let first = location.isUndecided
            let on = await location.allowed(ask: true)
            if first && on { WidgetCenter.shared.reloadAllTimelines() }
            call.resolve(["on": on])
        }
    }

    /// { precise } → { lat, lon, accuracy }. Rejet avec les codes de l'API web : « 1 » refusée, « 2 » introuvable.
    @objc func position(_ call: CAPPluginCall) {
        let precise = call.getBool("precise") ?? false
        Task { @MainActor in
            let location = OneShotLocation()
            guard await location.allowed(ask: true) else { return call.reject("Position refusée", "1") }
            guard let here = await location.current(precise: precise) else { return call.reject("Position introuvable", "2") }
            call.resolve(["lat": here.coordinate.latitude, "lon": here.coordinate.longitude, "accuracy": here.horizontalAccuracy])
        }
    }

    private static func pending() async -> [UNNotificationRequest] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
    }

    /// Une zone posée qui n'attend plus a sonné : on le note avant de tout retirer.
    @MainActor private static func clear() async {
        let ids = await pending().map(\.identifier)
        let now = Date().timeIntervalSince1970
        var heard = rang.filter { $0.value > now - quiet }
        for id in armed where !ids.contains(prefix + id) { heard[id] = now }
        rang = heard
        armed = []
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    @MainActor private static func schedule(ask: Bool, hints: [String: Hint]) async throws -> Bool {
        generation += 1
        let mine = generation
        let center = UNUserNotificationCenter.current()
        if ask { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
        let location = OneShotLocation()
        guard await center.notificationSettings().authorizationStatus == .authorized,
              await location.allowed(ask: ask), location.isPrecise else {
            await clear()
            return false
        }
        guard let here = await location.current() else { throw Failed() }
        let cafes = try await Cafes.load()
        guard mine == generation else { throw Failed() }
        await clear()
        guard mine == generation else { throw Failed() }
        let list = Cafes.watchList(cafes, around: here, hints: hints, rang: Set(rang.keys), now: Date())
        armed = list.map(\.id)
        let refused = await add(list.map { request($0, hints[$0.id]) })
        guard mine == generation else { throw Failed() }
        armed.removeAll { refused.contains(prefix + $0) } // refusée par iOS : elle n'a pas sonné
        store.set(refused.count, forKey: "nearby.failed")
        store.set(Date().timeIntervalSince1970, forKey: "nearby.at")
        return true
    }

    /// Toutes les demandes partent d'un trait : rien ne s'intercale entre la vérification ci-dessus et l'ajout des zones. Rend celles qu'iOS refuse.
    @MainActor private static func add(_ requests: [UNNotificationRequest]) async -> Set<String> {
        await withCheckedContinuation { done in
            let group = DispatchGroup()
            var refused = Set<String>()
            for request in requests {
                group.enter()
                UNUserNotificationCenter.current().add(request) { error in
                    DispatchQueue.main.async {
                        if error != nil { refused.insert(request.identifier) }
                        group.leave()
                    }
                }
            }
            group.notify(queue: .main) { done.resume(returning: refused) }
        }
    }

    private static func request(_ cafe: Cafe, _ hint: Hint?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let words = cafe.notice(hint)
        content.title = words.title.insecable; content.body = words.body.insecable
        #if canImport(Capacitor)
        content.attachments = [Vignette.proche.piece()].compactMap { $0 }
        #endif
        if hint?.goal != nil { content.sound = .default } // les autres s'affichent sans bruit
        content.threadIdentifier = "nearby"
        // Forme lue par le plugin LocalNotifications, qui transmet le toucher au web avec notification.extra.url.
        content.userInfo = ["cap_extra": ["url": cafe.url.absoluteString], "name": cafe.shortName]

        let region = CLCircularRegion(center: cafe.coordinate, radius: Cafes.zoneRadius, identifier: prefix + cafe.id)
        region.notifyOnEntry = true
        region.notifyOnExit = false
        // repeats: false : une fois par café, jusqu'au prochain armement.
        return UNNotificationRequest(identifier: region.identifier, content: content, trigger: UNLocationNotificationTrigger(region: region, repeats: false))
    }
}
