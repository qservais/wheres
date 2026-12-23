import Capacitor
import CoreLocation
import UserNotifications

// « Arrête-toi pour un café » : iOS surveille lui-même les abords des cafés et affiche la notification, app fermée, sans position en arrière-plan
// (UNLocationNotificationTrigger se contente de « Lorsque l'app est active »). Le web décide quand armer (src/scripts/native.ts).
@objc(NearbyPlugin)
final class NearbyPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "NearbyPlugin"
    let jsName = "Nearby"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "arm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "disarm", returnType: CAPPluginReturnPromise)
    ]
    private static let prefix = "nearby-"

    /// { ask } → { on } : `ask` autorise les demandes du système (geste du membre), sinon on ne fait que réarmer en silence.
    @objc func arm(_ call: CAPPluginCall) {
        let ask = call.getBool("ask") ?? false
        Task {
            call.resolve(["on": await Self.schedule(ask: ask)])
        }
    }

    @objc func disarm(_ call: CAPPluginCall) {
        Task {
            await Self.clear()
            call.resolve()
        }
    }

    private static func clear() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    private static func schedule(ask: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        if ask { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return false }

        let location = await MainActor.run { OneShotLocation() }
        guard await location.allowed(ask: ask), location.isPrecise,
              let here = await location.current(),
              let cafes = try? await Cafes.load() else { return false }

        await clear()
        // iOS surveille 20 zones au plus par app.
        for cafe in Cafes.spread(cafes, around: here, gap: 500, max: 20) {
            let content = UNMutableNotificationContent()
            content.title = "Arrête-toi pour un café"
            content.body = "\(cafe.shortName) est tout près : \(cafe.address)."
            content.sound = .default
            content.threadIdentifier = "nearby"
            // Forme lue par le plugin LocalNotifications, qui transmet le toucher au web avec notification.extra.url.
            content.userInfo = ["cap_extra": ["url": cafe.url.absoluteString]]

            let region = CLCircularRegion(center: cafe.coordinate, radius: 150, identifier: prefix + cafe.slug)
            region.notifyOnEntry = true
            region.notifyOnExit = false
            // repeats: false : une fois par café, jusqu'au prochain armement (au plus un par jour, côté web).
            let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: region.identifier, content: content, trigger: trigger))
        }
        return true
    }
}
