import ActivityKit
import Capacitor

// Activité en direct du Coffee Tour, sans push : le web décide quand elle commence, avance et finit (src/scripts/coffee-tour.ts).
@available(iOS 16.2, *)
@objc(TourPlugin)
final class TourPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "TourPlugin"
    let jsName = "Tour"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "update", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "end", returnType: CAPPluginReturnPromise)
    ]
    /// Change à chaque start() et end() : un départ lent (réseau) s'efface si le tour a été arrêté entre-temps.
    @MainActor private static var generation = 0

    /// { label, path, ids, seen, until } → { on } ; faux si les activités en direct sont coupées.
    @objc func start(_ call: CAPPluginCall) {
        guard let label = call.getString("label"), let path = call.getString("path"), path.hasPrefix("/"),
              let url = URL(string: "https://wheres.coffee" + path) else { return call.reject("Tour illisible") }
        Task { @MainActor in
            Self.generation += 1
            let mine = Self.generation
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return call.resolve(["on": false]) }
            let content = await Self.content(call)
            await Self.endAll() // un seul tour à la fois
            guard mine == Self.generation else { return call.reject("Tour arrêté") }
            let activity = try? Activity.request(attributes: TourAttributes(label: label, url: url), content: content, pushType: nil)
            call.resolve(["on": activity != nil])
        }
    }

    /// { ids, seen, until }. Sans activité (balayée par le membre) : rien, on ne la remet pas.
    @objc func update(_ call: CAPPluginCall) {
        Task { @MainActor in
            let running = Activity<TourAttributes>.activities // avant l'attente : jamais celles d'un tour lancé depuis
            let content = running.isEmpty ? nil : await Self.content(call)
            if let content {
                for activity in running {
                    if content.state.isFinished {
                        await activity.end(content, dismissalPolicy: .after(.now.addingTimeInterval(600))) // le temps de voir « Tour terminé »
                    } else {
                        await activity.update(content)
                    }
                }
            }
            call.resolve()
        }
    }

    @objc func end(_ call: CAPPluginCall) {
        #if DEBUG
        // Recette des surfaces (SurfacesGalerie.swift) : le tour inventé n'est pas celui du site, qui dit « fin » dès qu'une page s'ouvre sans tour.
        if UserDefaults.standard.string(forKey: "WCTour") != nil { return call.resolve() }
        #endif
        Task { @MainActor in
            Self.generation += 1
            await Self.endAll()
            call.resolve()
        }
    }

    private static func endAll() async {
        for activity in Activity<TourAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Liste publique injoignable : la progression reste juste, sans prochain café.
    private static func content(_ call: CAPPluginCall) async -> ActivityContent<TourState> {
        let cafes = (try? await Cafes.load()) ?? []
        let (state, closing) = TourState.at(.now, ids: call.getArray("ids", String.self) ?? [], seen: Set(call.getArray("seen", String.self) ?? []), cafes: cafes)
        let expiry = Date(timeIntervalSince1970: (call.getDouble("until") ?? 0) / 1000)
        return ActivityContent(state: state, staleDate: state.isFinished ? nil : min(closing ?? expiry, expiry))
    }
}
