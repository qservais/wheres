import Capacitor
import CoreLocation
import UserNotifications
import WidgetKit

// « Arrête-toi pour un café » : iOS surveille lui-même les abords des cafés et affiche la notification, app fermée, sans position en arrière-plan
// (UNLocationNotificationTrigger se contente de « Lorsque l'app est active »). Le web décide quand armer (src/scripts/native.ts).
@objc(NearbyPlugin)
final class NearbyPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "NearbyPlugin"
    let jsName = "Nearby"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "arm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "disarm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "askLocation", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "position", returnType: CAPPluginReturnPromise)
    ]
    private static let prefix = "nearby-"

    /// Change à chaque arm() et disarm() : un armement lent (position, réseau) s'efface si le membre a coupé entre-temps.
    @MainActor private static var generation = 0
    private struct Failed: Error {}

    /// { ask } → { on } : `ask` autorise les demandes du système (geste du membre), sinon on réarme en silence.
    /// on = false : autorisation refusée. Rejet : pas de position ou de réseau, l'état précédent reste valable.
    @objc func arm(_ call: CAPPluginCall) {
        let ask = call.getBool("ask") ?? false
        Task { @MainActor in
            do { call.resolve(["on": try await Self.schedule(ask: ask)]) } catch { call.reject("Cafés à proximité indisponibles") }
        }
    }

    @objc func disarm(_ call: CAPPluginCall) {
        Task { @MainActor in
            Self.generation += 1
            await Self.clear()
            call.resolve()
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

    private static func clear() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    @MainActor private static func schedule(ask: Bool) async throws -> Bool {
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
        await clear()
        guard mine == generation else { throw Failed() }
        // iOS surveille 20 zones au plus par app.
        Cafes.spread(cafes, around: here, gap: 500, max: 20).forEach(watch)
        return true
    }

    /// Sans attente : rien ne s'intercale entre la vérification ci-dessus et l'ajout des zones.
    private static func watch(_ cafe: Cafe) {
        let content = UNMutableNotificationContent()
        content.title = "Arrête-toi pour un café"
        content.body = "\(cafe.shortName) est tout près : \(cafe.address). Touche pour voir ses horaires." // iOS déclenche sans nous demander l'heure
        content.sound = .default
        content.threadIdentifier = "nearby"
        // Forme lue par le plugin LocalNotifications, qui transmet le toucher au web avec notification.extra.url.
        content.userInfo = ["cap_extra": ["url": cafe.url.absoluteString]]

        let region = CLCircularRegion(center: cafe.coordinate, radius: 150, identifier: prefix + cafe.slug)
        region.notifyOnEntry = true
        region.notifyOnExit = false
        // repeats: false : une fois par café, jusqu'au prochain armement (au plus un par jour, côté web).
        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: region.identifier, content: content, trigger: trigger), withCompletionHandler: nil)
    }
}
